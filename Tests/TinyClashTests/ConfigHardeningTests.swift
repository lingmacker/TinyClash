import Foundation
import XCTest
@testable import TinyClash

/// Inputs that previously crashed the app or silently corrupted YAML on edit.
final class ConfigHardeningTests: XCTestCase {
    // MARK: Subscription header

    func testOutOfRangeSubscriptionValuesDoNotCrash() throws {
        let info = try XCTUnwrap(SubscriptionInfo(header: "upload=1e30; download=inf; total=9223372036854775807; expire=nan"))
        XCTAssertGreaterThan(info.total, 0)
        XCTAssertEqual(info.download, 0)
        XCTAssertNil(info.expire)
        XCTAssertGreaterThan(info.used, 0, "upload + download must not overflow")
    }

    func testSubscriptionHeaderParsesNormalValues() throws {
        let info = try XCTUnwrap(SubscriptionInfo(header: "Upload=1024; download=2048 ;total=4096; expire=1700000000"))
        XCTAssertEqual(info.upload, 1024)
        XCTAssertEqual(info.download, 2048)
        XCTAssertEqual(info.total, 4096)
        XCTAssertEqual(info.used, 3072)
        XCTAssertEqual(info.remaining, 1024)
        XCTAssertEqual(info.remainingRatio, 0.25, accuracy: 0.0001)
        XCTAssertEqual(info.expire, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(SubscriptionInfo(header: "upload=-5")?.upload, 0)
    }

    func testSubscriptionRemainingHandlesBoundaryAndOverflowValues() {
        let full = SubscriptionInfo(upload: 0, download: 0, total: 1_000)
        XCTAssertEqual(full.remaining, 1_000)
        XCTAssertEqual(full.remainingRatio, 1.0, accuracy: 0.0001)

        let low = SubscriptionInfo(upload: 305, download: 600, total: 1_000)
        XCTAssertEqual(low.remaining, 95)
        XCTAssertEqual(low.remainingRatio, 0.095, accuracy: 0.0001)

        let exhausted = SubscriptionInfo(upload: 600, download: 600, total: 1_000)
        XCTAssertEqual(exhausted.remaining, 0)
        XCTAssertEqual(exhausted.remainingRatio, 0.0, accuracy: 0.0001)

        let zeroTotal = SubscriptionInfo(upload: 100, download: 200, total: 0)
        XCTAssertEqual(zeroTotal.remaining, 0)
        XCTAssertEqual(zeroTotal.remainingRatio, 0.0, accuracy: 0.0001)

        let overflowing = SubscriptionInfo(upload: Int64.max, download: 100, total: 1_000)
        XCTAssertEqual(overflowing.used, Int64.max)
        XCTAssertEqual(overflowing.remaining, 0)
        XCTAssertEqual(overflowing.remainingRatio, 0.0, accuracy: 0.0001)
    }

    func testClashConfigDetectionIgnoresSubstrings() {
        XCTAssertFalse(ProfileStore.looksLikeClashConfig("<html>transport: none</html>"))
        XCTAssertTrue(ProfileStore.looksLikeClashConfig("# sub\nmixed-port: 7890\n"))
        XCTAssertTrue(ProfileStore.looksLikeClashConfig("proxies:\n  - name: a\n"))
    }

    // MARK: Groups

    func testBlockScalarFilterIsNotEditable() {
        let yaml = """
        proxy-groups:
          - name: HK
            type: url-test
            include-all: true
            filter: >-
              (?i)港|HK
        """
        XCTAssertNil(ConfigOverlay.group(named: "HK", in: yaml))
        var group = CustomGroup()
        group.name = "HK"
        group.type = "url-test"
        XCTAssertThrowsError(try ConfigOverlay.replaceGroup(named: "HK", with: group, in: yaml)) { error in
            guard case ConfigOverlay.OverlayError.unsupportedGroup("HK") = error else { return XCTFail("\(error)") }
        }
    }

    func testAliasAnchorAndMergeKeysAreNotEditable() {
        for body in ["    proxies: *common", "    <<: *base", "    type: !!str select"] {
            let yaml = "proxy-groups:\n  - name: G\n" + (body.contains("type") ? "" : "    type: select\n") + body + "\n"
            XCTAssertNil(ConfigOverlay.group(named: "G", in: yaml), body)
        }
    }

    func testYAMLFlowMappingGroupIsEditable() throws {
        let yaml = "proxy-groups:\n  - {name: G, type: select, proxies: [DIRECT, 'A B'], lazy: true}\nrules: []\n"
        let group = try XCTUnwrap(ConfigOverlay.group(named: "G", in: yaml))
        XCTAssertEqual(group.proxies, ["DIRECT", "A B"])
        var edited = group
        edited.proxies = ["REJECT"]
        let result = try ConfigOverlay.replaceGroup(named: "G", with: edited, in: yaml)
        XCTAssertTrue(result.contains("- REJECT"))
        XCTAssertTrue(result.contains("lazy: true"))
        XCTAssertFalse(result.contains("DIRECT"))
    }

    func testGroupEditKeepsMemberAndFieldComments() throws {
        let yaml = """
        proxy-groups:
          - name: G
            # 手动选择
            type: select
            proxies:
              # 主力
              - A # primary
              - B
              # 末尾说明
        """
        let group = try XCTUnwrap(ConfigOverlay.group(named: "G", in: yaml))
        var edited = group
        edited.proxies = ["B", "A"]
        let result = try ConfigOverlay.replaceGroup(named: "G", with: edited, in: yaml)
        XCTAssertTrue(result.contains("# 手动选择"))
        XCTAssertTrue(result.contains("# 主力\n      - A # primary"))
        XCTAssertTrue(result.contains("# 末尾说明"))
    }

    // MARK: Rules & sections

    func testRuntimeRuleTypesDisplayInYAMLSpelling() {
        let pairs = ["DomainSuffix": "DOMAIN-SUFFIX", "IPCIDR": "IP-CIDR", "GeoIP": "GEOIP", "Process": "PROCESS-NAME",
                     "RuleSet": "RULE-SET", "Match": "MATCH", "SrcIPCIDR": "SRC-IP-CIDR", "Custom": "CUSTOM"]
        for (api, yaml) in pairs { XCTAssertEqual(ConfigOverlay.yamlRuleType(api), yaml, api) }
        // Round trip with the YAML → runtime mapping used for matching.
        for name in RuleEditorPage.types.map(\.name) {
            XCTAssertEqual(ConfigOverlay.yamlRuleType(ConfigOverlay.apiRuleType(name)), name)
        }
    }

    func testStaleIndexDoesNotDeleteWrongCompoundRule() throws {
        let yaml = """
        rules:
          - AND,((DOMAIN,new.com),(NETWORK,TCP)),DIRECT
          - AND,((DOMAIN,old.com),(NETWORK,UDP)),DIRECT
          - MATCH,DIRECT
        """
        // Runtime still shows old.com at index 0 because the file changed externally.
        let target = ConfigOverlay.RuleTarget(index: 0, type: "AND", payload: "((Domain,old.com) && (Network,UDP))", proxy: "DIRECT")
        let result = try ConfigOverlay.removeRule(target, from: yaml)
        XCTAssertTrue(result.contains("new.com"))
        XCTAssertFalse(result.contains("old.com"))
    }

    func testQuotedTopLevelKeyIsFound() throws {
        let yaml = "\"rules\":\n  - MATCH,DIRECT\n"
        let result = try ConfigOverlay.addRule("DOMAIN,a.com,DIRECT", to: yaml)
        XCTAssertEqual(result.components(separatedBy: "rules").count, 2, "must not append a duplicate rules key")
        XCTAssertTrue(result.contains("- DOMAIN,a.com,DIRECT"))
    }

    func testMixedNewlinesAndNextLineFlowAreRejected() {
        XCTAssertThrowsError(try ConfigOverlay.addRule("MATCH,DIRECT", to: "mixed-port: 1\r\nproxies: []\nrules:\n  - MATCH,DIRECT\n")) { error in
            guard case ConfigOverlay.OverlayError.mixedNewlines = error else { return XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try ConfigOverlay.addRule("MATCH,DIRECT", to: "rules:\n  [DOMAIN,a.com,DIRECT]\n")) { error in
            guard case ConfigOverlay.OverlayError.flowStyle = error else { return XCTFail("\(error)") }
        }
    }

    func testAddRuleBeforeMatchKeepsMatchCommentAndFallback() throws {
        let yaml = "rules:\n  - DOMAIN,a.com,DIRECT\n  # fallback\n  - MATCH,Proxy\nother: 1\n"
        let result = try ConfigOverlay.addRule("DOMAIN,b.com,DIRECT", beforeMatch: true, to: yaml)
        XCTAssertEqual(result, "rules:\n  - DOMAIN,a.com,DIRECT\n  - DOMAIN,b.com,DIRECT\n  # fallback\n  - MATCH,Proxy\nother: 1\n")
    }

    func testAddRuleBeforeMatchAppendsWithoutFallback() throws {
        let yaml = "rules:\n  - DOMAIN,a.com,DIRECT\n\nother: 1\n"
        let result = try ConfigOverlay.addRule("DOMAIN,b.com,DIRECT", beforeMatch: true, to: yaml)
        XCTAssertEqual(result, "rules:\n  - DOMAIN,a.com,DIRECT\n  - DOMAIN,b.com,DIRECT\n\nother: 1\n")
    }

    func testAddRuleBeforeMatchInFlowList() throws {
        let flow = "rules: ['DOMAIN,a.com,DIRECT', 'MATCH,DIRECT']\n"
        let result = try ConfigOverlay.addRule("DOMAIN,b.com,DIRECT", beforeMatch: true, to: flow)
        let a = try XCTUnwrap(result.range(of: "a.com")).lowerBound
        let b = try XCTUnwrap(result.range(of: "b.com")).lowerBound
        let m = try XCTUnwrap(result.range(of: "MATCH")).lowerBound
        XCTAssertTrue(a < b && b < m, result)
    }

    func testReorderRulesPreservesCommentsBlankLinesCRLFAndExtraOptions() throws {
        let yaml = [
            "mixed-port: 7890",
            "rules:",
            "  # 顶部说明（与规则隔空行，保持原位）",
            "",
            "  - DOMAIN-SUFFIX,alpha.com,DIRECT # inline-a",
            "  # 关联到 beta 的注释",
            "  - 'IP-CIDR,10.0.0.0/8,DIRECT,no-resolve'",
            "  # 兜底规则",
            "  - MATCH,Proxy",
            "  # 底部说明",
            "other: 1",
            "",
        ].joined(separator: "\r\n")

        let editable = try ConfigOverlay.editableRules(in: yaml)
        XCTAssertEqual(editable.map(\.originalIndex), [0, 1, 2])
        XCTAssertEqual(editable.map(\.rule.payload), ["alpha.com", "10.0.0.0/8", ""])
        XCTAssertEqual(editable.map(\.rule.proxy), ["DIRECT", "DIRECT", "Proxy"])

        let reordered = try ConfigOverlay.reorderRules([1, 0, 2], in: yaml)
        let expected = [
            "mixed-port: 7890",
            "rules:",
            "  # 顶部说明（与规则隔空行，保持原位）",
            "",
            "  # 关联到 beta 的注释",
            "  - 'IP-CIDR,10.0.0.0/8,DIRECT,no-resolve'",
            "  - DOMAIN-SUFFIX,alpha.com,DIRECT # inline-a",
            "  # 兜底规则",
            "  - MATCH,Proxy",
            "  # 底部说明",
            "other: 1",
            "",
        ].joined(separator: "\r\n")
        XCTAssertEqual(reordered, expected)
    }

    func testReorderRulesInSingleLineFlowList() throws {
        let yaml = "rules: ['DOMAIN,a.com,DIRECT', 'DOMAIN,b.com,Proxy', 'MATCH,DIRECT'] # flow\n"
        let editable = try ConfigOverlay.editableRules(in: yaml)
        XCTAssertEqual(editable.map(\.rule.payload), ["a.com", "b.com", ""])

        let reordered = try ConfigOverlay.reorderRules([1, 0, 2], in: yaml)
        XCTAssertEqual(reordered, "rules: ['DOMAIN,b.com,Proxy', 'DOMAIN,a.com,DIRECT', 'MATCH,DIRECT'] # flow\n")
    }

    func testReorderRulesIdentityPermutationReturnsUnchangedYAML() throws {
        let yaml = "rules:\n  - DOMAIN,a.com,DIRECT\n  - MATCH,Proxy\n"
        XCTAssertEqual(try ConfigOverlay.reorderRules([0, 1], in: yaml), yaml)
    }

    func testReorderRulesRejectsInvalidOrStalePermutations() {
        let yaml = "rules:\n  - DOMAIN,a.com,DIRECT\n  - DOMAIN,b.com,Proxy\n  - MATCH,DIRECT\n"
        for invalid in [[0, 1], [0, 0, 1], [0, 1, 3], [-1, 0, 1]] {
            XCTAssertThrowsError(try ConfigOverlay.reorderRules(invalid, in: yaml)) { error in
                guard case ConfigOverlay.OverlayError.staleRuleOrder = error else { return XCTFail("\(error)") }
            }
        }
    }

    func testEditableAndReorderRulesRejectUnsupportedSyntax() {
        let mixed = "mixed-port: 7890\r\nrules:\n  - DOMAIN,a.com,DIRECT\n  - MATCH,DIRECT\n"
        XCTAssertThrowsError(try ConfigOverlay.editableRules(in: mixed)) { error in
            guard case ConfigOverlay.OverlayError.mixedNewlines = error else { return XCTFail("\(error)") }
        }

        let nextLineFlow = "rules:\n  ['DOMAIN,a.com,DIRECT', 'MATCH,DIRECT']\n"
        XCTAssertThrowsError(try ConfigOverlay.editableRules(in: nextLineFlow)) { error in
            guard case ConfigOverlay.OverlayError.flowStyle = error else { return XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try ConfigOverlay.reorderRules([1, 0], in: nextLineFlow)) { error in
            guard case ConfigOverlay.OverlayError.flowStyle = error else { return XCTFail("\(error)") }
        }

        let blockScalar = "rules:\n  - |\n    DOMAIN,a.com,DIRECT\n  - MATCH,DIRECT\n"
        XCTAssertThrowsError(try ConfigOverlay.editableRules(in: blockScalar)) { error in
            guard case ConfigOverlay.OverlayError.flowStyle = error else { return XCTFail("\(error)") }
        }

        let aliasRule = "rules:\n  - *shared\n  - MATCH,DIRECT\n"
        XCTAssertThrowsError(try ConfigOverlay.reorderRules([1, 0], in: aliasRule)) { error in
            guard case ConfigOverlay.OverlayError.flowStyle = error else { return XCTFail("\(error)") }
        }
    }
}
