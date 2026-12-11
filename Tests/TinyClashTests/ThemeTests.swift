import AppKit
import SwiftUI
import XCTest
@testable import TinyClash

final class ThemeTests: XCTestCase {
    private func resolve(_ token: Color, in name: NSAppearance.Name) throws -> NSColor {
        let appearance = try XCTUnwrap(NSAppearance(named: name))
        var resolved: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            resolved = NSColor(token).usingColorSpace(.sRGB)
        }
        return try XCTUnwrap(resolved)
    }

    private func luminance(_ color: NSColor) -> CGFloat {
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.redComponent)
            + 0.7152 * linear(color.greenComponent)
            + 0.0722 * linear(color.blueComponent)
    }

    private func contrast(_ first: NSColor, _ second: NSColor) -> CGFloat {
        let l1 = luminance(first)
        let l2 = luminance(second)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private func blend(_ foreground: NSColor, over background: NSColor, alpha: CGFloat) -> NSColor {
        NSColor(
            srgbRed: foreground.redComponent * alpha + background.redComponent * (1 - alpha),
            green: foreground.greenComponent * alpha + background.greenComponent * (1 - alpha),
            blue: foreground.blueComponent * alpha + background.blueComponent * (1 - alpha),
            alpha: 1
        )
    }

    func testSpectralSodiumAccentRampIsUnifiedAcrossAppearances() throws {
        // 589 nm 钠金脉冲渐变两端不随外观变化
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let top = try resolve(Theme.accentHighlight, in: name)
            XCTAssertEqual(top.redComponent, 240 / 255, accuracy: 0.0001)
            XCTAssertEqual(top.greenComponent, 211 / 255, accuracy: 0.0001)
            XCTAssertEqual(top.blueComponent, 121 / 255, accuracy: 0.0001)

            let bottom = try resolve(Theme.brandPulseBottom, in: name)
            XCTAssertEqual(bottom.redComponent, 201 / 255, accuracy: 0.0001)
            XCTAssertEqual(bottom.greenComponent, 157 / 255, accuracy: 0.0001)
            XCTAssertEqual(bottom.blueComponent, 44 / 255, accuracy: 0.0001)

            // 设置页控件与全应用 589 nm 主校准色统一
            let accent = try resolve(Theme.accent, in: name)
            let settingsTint = try resolve(Theme.settingsControlTint, in: name)
            XCTAssertEqual(accent.redComponent, settingsTint.redComponent, accuracy: 0.0001)
            XCTAssertEqual(accent.greenComponent, settingsTint.greenComponent, accuracy: 0.0001)
            XCTAssertEqual(accent.blueComponent, settingsTint.blueComponent, accuracy: 0.0001)

            let accentFg = try resolve(Theme.accentForeground, in: name)
            let settingsFg = try resolve(Theme.settingsActionForeground, in: name)
            XCTAssertEqual(accentFg.redComponent, settingsFg.redComponent, accuracy: 0.0001)
            XCTAssertEqual(accentFg.greenComponent, settingsFg.greenComponent, accuracy: 0.0001)
            XCTAssertEqual(accentFg.blueComponent, settingsFg.blueComponent, accuracy: 0.0001)
        }

        let darkAccent = try resolve(Theme.accent, in: .darkAqua)
        XCTAssertEqual(darkAccent.redComponent, 226 / 255, accuracy: 0.0001)
        XCTAssertEqual(darkAccent.greenComponent, 188 / 255, accuracy: 0.0001)
        XCTAssertEqual(darkAccent.blueComponent, 82 / 255, accuracy: 0.0001)

        let lightAccent = try resolve(Theme.accent, in: .aqua)
        XCTAssertEqual(lightAccent.redComponent, 176 / 255, accuracy: 0.0001)
        XCTAssertEqual(lightAccent.greenComponent, 133 / 255, accuracy: 0.0001)
        XCTAssertEqual(lightAccent.blueComponent, 24 / 255, accuracy: 0.0001)
    }

    func testStatusAndSelectedControlsMaintainReadableContrastInBothAppearances() throws {
        let pairs: [(Color, Color, String)] = [
            (Theme.inkPrimary, Theme.canvas, "inkPrimary/canvas"),
            (Theme.inkPrimary, Theme.shell, "inkPrimary/shell"),
            (Theme.inkPrimary, Theme.panel, "inkPrimary/panel"),
            (Theme.inkSecondary, Theme.canvas, "inkSecondary/canvas"),
            (Theme.inkSecondary, Theme.shell, "inkSecondary/shell"),
            (Theme.inkSecondary, Theme.panel, "inkSecondary/panel"),
            (Theme.accentForeground, Theme.canvas, "accentFg/canvas"),
            (Theme.accentForeground, Theme.shell, "accentFg/shell"),
            (Theme.accentForeground, Theme.panel, "accentFg/panel"),
            (Theme.accentForeground, Theme.controlFill, "accentFg/controlFill"),
            (Theme.accentForeground, Theme.selectedSurface, "accentFg/selectedSurface"),
            (Theme.settingsActionForeground, Theme.panel, "settingsActionFg/panel"),
            (Theme.statusActive, Theme.statusActiveFill, "statusActive/statusActiveFill"),
            (Theme.active, Theme.controlFillSecondary, "active/controlFillSecondary"),
            (Theme.download, Theme.panel, "download/panel"),
            (Theme.upload, Theme.panel, "upload/panel"),
            (Theme.active, Theme.panel, "active/panel"),
            (Theme.warning, Theme.panel, "warning/panel"),
            (Theme.warningText, Theme.panel, "warningText/panel"),
            (Theme.failure, Theme.panel, "failure/panel"),
            (Theme.chartLabel, Theme.panel, "chartLabel/panel"),
            (Theme.toolbarHoverForeground, Theme.canvas, "toolbarHover/canvas"),
            (Theme.ruleTypeTint("DOMAIN"), Theme.panel, "DOMAIN/panel"),
            (Theme.ruleTypeTint("IP-CIDR"), Theme.panel, "IP-CIDR/panel"),
            (Theme.ruleTypeTint("RULE-SET"), Theme.panel, "RULE-SET/panel"),
            (Theme.ruleTypeTint("MATCH"), Theme.panel, "MATCH/panel"),
        ]
        let tagTints: [(Color, String)] = [
            (Theme.accentForeground, "accentForeground"),
            (Theme.active, "active"),
            (Theme.warning, "warning"),
            (Theme.download, "download"),
            (Theme.upload, "upload"),
            (Theme.ruleTypeTint("IP-CIDR"), "IP-CIDR"),
            (Theme.ruleTypeTint("RULE-SET"), "RULE-SET"),
            (Theme.ruleTypeTint("MATCH"), "MATCH"),
        ]

        for name in [NSAppearance.Name.aqua, .darkAqua] {
            for (foreground, background, label) in pairs {
                let fg = try resolve(foreground, in: name)
                let bg = try resolve(background, in: name)
                XCTAssertGreaterThanOrEqual(contrast(fg, bg), 4.5, "Contrast < 4.5 for \(label) in \(name.rawValue)")
                XCTAssertEqual(bg.alphaComponent, 1)
            }
            let panel = try resolve(Theme.panel, in: name)
            let tagAlpha: CGFloat = name == .darkAqua ? 0.12 : 0.10
            for (tint, label) in tagTints {
                let fg = try resolve(tint, in: name)
                let tagBg = blend(fg, over: panel, alpha: tagAlpha)
                XCTAssertGreaterThanOrEqual(contrast(fg, tagBg), 4.5, "Tag contrast < 4.5 for \(label) in \(name.rawValue)")
            }
        }
    }

    func testContinuumSurfacesAreOpaqueInBothAppearances() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            for color in [Theme.canvas, Theme.shell, Theme.panel, Theme.controlFill, Theme.controlFillSecondary, Theme.selectedSurface, Theme.statusActiveFill] {
                XCTAssertEqual(try resolve(color, in: name).alphaComponent, 1)
            }
        }
    }

    func testControlFillsCarrySubtleSpectralWarmthAndEmeraldTints() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let sodiumFill = try resolve(Theme.controlFill, in: name)
            XCTAssertGreaterThan(sodiumFill.redComponent, sodiumFill.blueComponent)
            XCTAssertGreaterThan(sodiumFill.greenComponent, sodiumFill.blueComponent)

            let emeraldFill = try resolve(Theme.controlFillSecondary, in: name)
            XCTAssertGreaterThan(emeraldFill.greenComponent, emeraldFill.redComponent)
        }
    }

    func testOutboundNodeAndNetworkTintsFollowSpectralRoles() {
        XCTAssertEqual(Theme.outboundNodeTint("DIRECT"), Theme.active)
        XCTAssertEqual(Theme.outboundNodeTint("REJECT"), Theme.failure)
        XCTAssertEqual(Theme.outboundNodeTint("REJECT-DROP"), Theme.failure)
        XCTAssertEqual(Theme.outboundNodeTint("香港 ISP 5"), Theme.accentForeground)
        XCTAssertEqual(Theme.outboundNodeTint("未知策略"), Theme.inkSecondary)

        XCTAssertEqual(Theme.networkTint("tcp"), Theme.download)
        XCTAssertEqual(Theme.networkTint("UDP"), Theme.upload)
        XCTAssertEqual(Theme.networkTint("icmp"), Theme.inkSecondary)
    }

    func testPanelTabIndicesAreStrictlySequentialForDirectionalTransitions() {
        let indices = PanelTab.allCases.map(\.index)
        XCTAssertEqual(indices, Array(0..<PanelTab.allCases.count))
    }

    func testSubscriptionUsageBarTintAndFillFollowRemainingQuota() {
        XCTAssertEqual(SubscriptionUsageBar.tint(forRemainingRatio: 1.0), Theme.accent)
        XCTAssertEqual(SubscriptionUsageBar.tint(forRemainingRatio: 0.25), Theme.accent)
        XCTAssertEqual(SubscriptionUsageBar.tint(forRemainingRatio: 0.249), Theme.warning)
        XCTAssertEqual(SubscriptionUsageBar.tint(forRemainingRatio: 0.1), Theme.warning)
        XCTAssertEqual(SubscriptionUsageBar.tint(forRemainingRatio: 0.095), Theme.failure)
        XCTAssertEqual(SubscriptionUsageBar.tint(forRemainingRatio: 0.0), Theme.failure)

        XCTAssertEqual(SubscriptionUsageBar.fillWidth(trackWidth: 160, remainingRatio: 0), 0)
        XCTAssertEqual(SubscriptionUsageBar.fillWidth(trackWidth: 160, remainingRatio: 0.001), 3)
        XCTAssertEqual(SubscriptionUsageBar.fillWidth(trackWidth: 160, remainingRatio: 0.095), 15.2, accuracy: 0.01)
        XCTAssertEqual(SubscriptionUsageBar.fillWidth(trackWidth: 160, remainingRatio: 1.0), 160)
        XCTAssertEqual(SubscriptionUsageBar.fillWidth(trackWidth: 2, remainingRatio: 0.5), 2)
    }
}
