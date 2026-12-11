import SwiftUI

// MARK: - 添加规则

struct RuleEditorPage: View {
    struct RuleType: Hashable {
        var name: String
        var example: String
        var noResolve = false
    }

    static let types: [RuleType] = [
        .init(name: "DOMAIN-SUFFIX", example: "google.com"),
        .init(name: "DOMAIN", example: "www.google.com"),
        .init(name: "DOMAIN-KEYWORD", example: "google"),
        .init(name: "DOMAIN-WILDCARD", example: "*.google.com"),
        .init(name: "DOMAIN-REGEX", example: "^.*\\.google\\.com$"),
        .init(name: "GEOSITE", example: "google"),
        .init(name: "IP-CIDR", example: "8.8.8.0/24", noResolve: true),
        .init(name: "IP-CIDR6", example: "2001:4860::/32", noResolve: true),
        .init(name: "IP-SUFFIX", example: "8.8.8.8/24", noResolve: true),
        .init(name: "IP-ASN", example: "15169", noResolve: true),
        .init(name: "GEOIP", example: "CN", noResolve: true),
        .init(name: "SRC-IP-CIDR", example: "192.168.1.100/32"),
        .init(name: "SRC-PORT", example: "7777"),
        .init(name: "DST-PORT", example: "443"),
        .init(name: "PROCESS-NAME", example: "Telegram"),
        .init(name: "PROCESS-PATH", example: "/Applications/Telegram.app/Contents/MacOS/Telegram"),
        .init(name: "NETWORK", example: "udp"),
        .init(name: "RULE-SET", example: "rule-providers 中的名称", noResolve: true),
    ]

    /// 编辑已有规则：运行时规则定位 + 配置文件中的原始文本
    struct Editing {
        var target: ConfigOverlay.RuleTarget
        var original: String
    }

    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var editing: Editing?
    var canEdit = true
    var back: () -> Void
    @State private var type: RuleType
    @State private var payload: String
    @State private var policy: String
    @State private var noResolve: Bool
    /// 表单未覆盖的附加参数（如 src），原样保留
    @State private var extras: [String]
    @State private var saving = false
    @State private var error: String?
    /// 策略与规则集名称在停核时要读取解析 YAML，缓存起来，避免每次输入都重读文件
    @State private var policyNames: [String] = AppState.builtinPolicies
    @State private var ruleProviderNames: [String] = []
    /// 新规则的插入位置：最前面（默认，优先匹配）或兜底 MATCH 之前
    @AppStorage("ruleInsertBeforeMatch") private var insertBeforeMatch = false

    init(editing: Editing? = nil, canEdit: Bool = true, back: @escaping () -> Void) {
        self.editing = editing
        self.canEdit = canEdit
        self.back = back
        var type = Self.types[0], payload = "", policy = "DIRECT", noResolve = false, extras: [String] = []
        if let original = editing?.original {
            var fields = ConfigOverlay.splitTopLevelCommas(original).map { $0.trimmingCharacters(in: .whitespaces) }
            let name = fields.removeFirst().uppercased()
            if !Self.isMatch(name), !fields.isEmpty { payload = fields.removeFirst() }
            if !fields.isEmpty { policy = fields.removeFirst() }
            noResolve = fields.contains { $0.lowercased() == "no-resolve" }
            extras = fields.filter { $0.lowercased() != "no-resolve" }
            type = Self.types.first { $0.name == name } ?? RuleType(name: name, example: "", noResolve: noResolve)
        }
        _type = State(initialValue: type)
        _payload = State(initialValue: payload)
        _policy = State(initialValue: policy)
        _noResolve = State(initialValue: noResolve)
        _extras = State(initialValue: extras)
    }

    private static func isMatch(_ name: String) -> Bool { name == "MATCH" || name == "FINAL" }

    /// 编辑时若原规则类型不在常用列表中（如 AND、MATCH），把它加进选项
    private var typeOptions: [RuleType] {
        Self.types.contains(type) ? Self.types : Self.types + [type]
    }

    private var policyOptions: [String] {
        policyNames.contains(policy) ? policyNames : policyNames + [policy]
    }

    private var hasPayload: Bool { !Self.isMatch(type.name) }

    private struct OptionsKey: Equatable {
        var revision: Int
        var groups: [String]
        var nodeCount: Int
    }

    private func loadOptions() {
        policyNames = state.policyNames
        ruleProviderNames = ((try? state.ruleProviderDefinitions()) ?? []).map(\.name)
        if type.name == "RULE-SET", payload.isEmpty { payload = ruleProviderNames.first ?? "" }
    }

    private var ruleProviderOptions: [String] {
        let names = ruleProviderNames
        return payload.isEmpty || names.contains(payload) ? names : names + [payload]
    }

    private var rule: String {
        var parts = [type.name]
        if hasPayload { parts.append(payload.trimmingCharacters(in: .whitespaces)) }
        parts.append(policy.trimmingCharacters(in: .whitespaces))
        if type.noResolve && noResolve { parts.append("no-resolve") }
        return (parts + extras).joined(separator: ",")
    }

    private var isValid: Bool {
        (!hasPayload || !payload.trimmingCharacters(in: .whitespaces).isEmpty) &&
            !policy.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        VStack(spacing: 0) {
            SubpageHeader(title: editing == nil ? "添加规则" : "编辑规则", back: back) {
                ZStack {
                    if saving {
                        ProgressView().controlSize(.small)
                            .transition(slotTransition)
                    } else {
                        HStack(spacing: 10) {
                            if editing != nil {
                                Button(role: .destructive) {
                                    guard let editing else { return }
                                    state.confirm("删除这条规则？", message: "\(editing.original)\n会从当前配置的 YAML 中删除。") {
                                        delete(editing.target)
                                    }
                                } label: { Image(systemName: "trash") }
                                    .buttonStyle(IconActionStyle(hoverTint: Theme.failure))
                                    .help("从配置中删除规则")
                                    .accessibilityLabel("删除规则")
                                    .disabled(!canEdit)
                            }
                            Button(editing == nil ? "添加" : "保存") { save() }
                                .buttonStyle(.toolbarButton)
                                .toolbarAction(prominent: true)
                                .keyboardShortcut(.defaultAction)
                                .disabled(!isValid || !canEdit || rule == editing?.original)
                        }
                        .transition(slotTransition)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: saving)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    PanelSection {
                        PanelRow(title: "类型") {
                            Picker("类型", selection: $type) {
                                ForEach(typeOptions, id: \.self) { Text($0.name).tag($0) }
                            }
                            .panelPicker()
                        }
                        if hasPayload {
                            PanelRow(title: "内容") {
                                if type.name == "RULE-SET", !ruleProviderNames.isEmpty {
                                    Picker("规则集", selection: $payload) {
                                        if payload.isEmpty { Text("选择规则集").tag("") }
                                        ForEach(ruleProviderOptions, id: \.self) { Text($0).tag($0) }
                                    }
                                    .panelPicker()
                                } else {
                                    TextField(type.example, text: $payload).panelField().frame(width: PanelMetrics.fieldWidth)
                                }
                            }
                        }
                        PanelRow(title: "策略", divider: type.noResolve || editing == nil) {
                            if policyNames.count > AppState.builtinPolicies.count {
                                Picker("策略", selection: $policy) {
                                    ForEach(policyOptions, id: \.self) { Text($0).tag($0) }
                                }
                                .panelPicker()
                            } else {
                                TextField("DIRECT / 分组名", text: $policy).panelField().frame(width: PanelMetrics.fieldWidth)
                            }
                        }
                        if type.noResolve {
                            PanelRow(title: "no-resolve", divider: editing == nil) {
                                Toggle("no-resolve", isOn: $noResolve).labelsHidden().toggleStyle(.settingsSwitch)
                            }
                        }
                        if editing == nil {
                            PanelRow(title: "位置", divider: false) {
                                Picker("位置", selection: $insertBeforeMatch) {
                                    Text("最前面").tag(false)
                                    Text("MATCH 之前").tag(true)
                                }
                                .panelPicker()
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("预览").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.inkSecondary)
                        Text(rule).font(.system(.caption, design: .monospaced)).foregroundStyle(Theme.inkPrimary).textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous).strokeBorder(Theme.panelBorder, lineWidth: 0.5))
                    }
                    .padding(.horizontal, 2)
                    if let error {
                        Text(error).font(.caption).foregroundStyle(Theme.failure).textSelection(.enabled).padding(.horizontal, 4)
                            .transition(.opacity)
                    }
                    if type.name == "RULE-SET", ruleProviderNames.contains(payload) {
                        RuleSetContentsSection(name: payload)
                            .transition(.opacity)
                    }
                }
                .padding(14)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: type)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: error != nil)
            }
        }
        .disabled(saving)
        .onAppear(perform: loadOptions)
        .onChange(of: OptionsKey(revision: state.profileRevision, groups: state.groupNames, nodeCount: state.proxies.count)) {
            loadOptions()
        }
        .onChange(of: type) {
            if !type.noResolve { noResolve = false }
            if type.name == "RULE-SET", !ruleProviderNames.contains(payload) {
                payload = ruleProviderNames.first ?? ""
            }
        }
    }

    private func save() {
        let newRule = rule
        saving = true
        error = nil
        Task {
            do {
                if let editing {
                    try await state.updateRule(editing.target, to: newRule)
                } else {
                    try await state.addRule(newRule, beforeMatch: insertBeforeMatch)
                }
                back()
            } catch let e {
                error = e.localizedDescription
            }
            saving = false
        }
    }

    private func delete(_ target: ConfigOverlay.RuleTarget) {
        saving = true
        error = nil
        Task {
            if await state.deleteRule(target) {
                back()
            } else {
                error = state.errorMessage
                state.errorMessage = nil
            }
            saving = false
        }
    }
}

// MARK: - 添加策略组

struct GroupEditorPage: View {
    static let typeTitles = [
        "select": "手动选择",
        "url-test": "自动选择（延迟最低）",
        "fallback": "故障转移",
        "load-balance": "负载均衡",
    ]

    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 编辑模式下为配置文件中的原始定义；名称不可修改，避免规则与其他分组的引用失效
    var original: CustomGroup?
    var canEdit = true
    var onDeleted: () -> Void = {}
    var back: () -> Void
    @State private var group: CustomGroup
    @State private var search = ""
    @State private var saving = false
    @State private var error: String?
    /// 候选成员与节点名在节点很多时计算量大，只在节点或分组变化时重算
    @State private var allCandidates: [String] = []
    @State private var takenNames: Set<String> = []

    init(original: CustomGroup? = nil, canEdit: Bool = true, onDeleted: @escaping () -> Void = {}, back: @escaping () -> Void) {
        self.original = original
        self.canEdit = canEdit
        self.onDeleted = onDeleted
        self.back = back
        _group = State(initialValue: original ?? CustomGroup())
    }

    private var typeOptions: [String] {
        CustomGroup.types.contains(group.type) ? CustomGroup.types : CustomGroup.types + [group.type]
    }

    private var candidates: [String] {
        search.isEmpty ? allCandidates : allCandidates.filter { $0.localizedCaseInsensitiveContains(search) }
    }

    private func loadCandidates() {
        let nodes = state.nodeNames
        let configuredGroups = state.configuredGroupNames
        let groups = configuredGroups.filter { $0 != original?.name }
        var all = ["DIRECT", "REJECT"] + groups + nodes
        var seen = Set(all)
        // 保留配置中已有但当前未加载的成员，便于取消勾选
        all += (original?.proxies ?? []).filter { seen.insert($0).inserted }
        allCandidates = all
        takenNames = Set(configuredGroups).union(["GLOBAL"]).union(AppState.builtinPolicies).union(nodes)
    }

    private var validationMessage: String? {
        let name = group.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return "请输入分组名称" }
        if original == nil, takenNames.contains(name) {
            return "名称「\(name)」已被分组或节点使用"
        }
        if group.proxies.isEmpty && !group.includeAll { return "请至少选择一个成员，或开启「包含全部节点」" }
        return nil
    }

    var body: some View {
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        VStack(spacing: 0) {
            SubpageHeader(title: original == nil ? "添加策略组" : "编辑策略组", back: back) {
                ZStack {
                    if saving {
                        ProgressView().controlSize(.small)
                            .transition(slotTransition)
                    } else {
                        HStack(spacing: 10) {
                            if let original {
                                Button(role: .destructive) {
                                    state.confirm("删除策略组「\(original.name)」？",
                                                  message: "会从当前配置的 YAML 中删除该策略组；仍被规则或其他策略组引用时不会删除。") {
                                        delete(original.name)
                                    }
                                } label: { Image(systemName: "trash") }
                                    .buttonStyle(IconActionStyle(hoverTint: Theme.failure))
                                    .help("从配置中删除策略组")
                                    .accessibilityLabel("删除策略组")
                                    .disabled(!canEdit)
                            }
                            Button(original == nil ? "添加" : "保存") { save() }
                                .buttonStyle(.toolbarButton)
                                .toolbarAction(prominent: true)
                                .keyboardShortcut(.defaultAction)
                                .disabled(validationMessage != nil || !canEdit || group == original)
                        }
                        .transition(slotTransition)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: saving)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    PanelSection {
                        PanelRow(title: "名称") {
                            if original == nil {
                                TextField("例如 我的香港", text: $group.name).panelField().frame(width: PanelMetrics.fieldWidth)
                            } else {
                                Text(group.name).foregroundStyle(Theme.inkSecondary).lineLimit(1).truncationMode(.middle)
                            }
                        }
                        PanelRow(title: "类型", divider: group.isAutoTest) {
                            Picker("类型", selection: $group.type) {
                                ForEach(typeOptions, id: \.self) { Text(Self.typeTitles[$0] ?? $0).tag($0) }
                            }
                            .panelPicker()
                        }
                        if group.isAutoTest {
                            PanelRow(title: "测速地址") {
                                TextField(state.delayTestURL, text: $group.url).panelField().frame(width: PanelMetrics.fieldWidth)
                            }
                            PanelRow(title: "间隔（秒）", divider: false) {
                                TextField("300", value: $group.interval, format: .number.grouping(.never))
                                    .panelField().frame(width: 70)
                            }
                        }
                    }
                    PanelSection(footer: "包含全部节点会引入所有节点（含订阅集合），配合正则筛选可按地区分组。") {
                        PanelRow(title: "包含全部节点") {
                            Toggle("包含全部节点", isOn: $group.includeAll).labelsHidden().toggleStyle(.settingsSwitch)
                        }
                        PanelRow(title: "筛选（正则）", divider: false) {
                            TextField("香港|HK", text: $group.filter).panelField().frame(width: PanelMetrics.fieldWidth)
                        }
                    }
                    PanelSection(title: "成员（已选 \(group.proxies.count)）") {
                        TextField("搜索", text: $search).textFieldStyle(.plain).padding(.horizontal, 12).frame(height: 34)
                            .accessibilityLabel("搜索成员")
                        Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
                        if state.proxies.isEmpty {
                            Text("内核未运行，无法列出节点").font(.caption).foregroundStyle(Theme.inkSecondary).padding(12)
                        }
                        let selected = Set(group.proxies)
                        LazyVStack(spacing: 0) {
                            ForEach(candidates, id: \.self) { name in
                                Toggle(isOn: Binding(
                                    get: { selected.contains(name) },
                                    set: { on in
                                        if on { group.proxies.append(name) } else { group.proxies.removeAll { $0 == name } }
                                    }
                                )) {
                                    HStack {
                                        Text(name).font(.callout).lineLimit(1).truncationMode(.middle).help(name)
                                        Spacer()
                                        Text(state.proxies[name]?.type ?? "").font(.caption2).foregroundStyle(Theme.inkSecondary)
                                    }
                                }
                                .toggleStyle(.checkbox)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .hoverHighlight(cornerRadius: 0)
                            }
                        }
                    }
                    if let msg = error ?? validationMessage {
                        Text(msg).font(.caption).foregroundStyle(error != nil ? Theme.failure : Theme.inkSecondary)
                            .textSelection(.enabled).padding(.horizontal, 4)
                            .transition(.opacity)
                    }
                    ConfigWriteNotice(placement: original == nil ? "策略组追加到 proxy-groups 末尾。" : "保存后原位替换该策略组，未在此显示的字段（如 use、lazy）保持不变。")
                }
                .padding(14)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: group.isAutoTest)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: error)
            }
        }
        .disabled(saving)
        .onAppear(perform: loadCandidates)
        .onChange(of: state.profileRevision) { loadCandidates() }
        .onChange(of: state.groupNames) { loadCandidates() }
        .onChange(of: state.proxies.count) { loadCandidates() }
    }

    private func save() {
        saving = true
        error = nil
        var g = group
        g.name = g.name.trimmingCharacters(in: .whitespaces)
        if g.isAutoTest && g.url.isEmpty { g.url = state.delayTestURL }
        Task {
            do {
                if let original {
                    try await state.updateGroup(named: original.name, to: g)
                } else {
                    try await state.addGroup(g)
                }
                back()
            } catch let e {
                error = e.localizedDescription
            }
            saving = false
        }
    }

    private func delete(_ name: String) {
        saving = true
        error = nil
        Task {
            if await state.deleteGroup(named: name) {
                onDeleted()
                back()
            } else {
                error = state.errorMessage
                state.errorMessage = nil
            }
            saving = false
        }
    }
}

struct ConfigWriteNotice: View {
    @Environment(AppState.self) private var state
    let placement: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("直接写入「\(state.selectedProfile?.name ?? "当前配置")」的 YAML 文件。\(placement)保存前用内核校验，内核运行时会自动重新加载配置。")
            if state.selectedProfile?.kind == .remote {
                Text("订阅更新会覆盖本地修改：修改后自动更新会暂停，手动更新前会提示并备份。").foregroundStyle(Theme.warningText)
            }
        }
        .font(.caption2).foregroundStyle(Theme.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 2)
    }
}
