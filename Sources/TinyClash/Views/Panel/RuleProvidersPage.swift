import SwiftUI

struct RuleProvidersPage: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var back: () -> Void
    @State private var route = Route.list
    @State private var definitions: [RuleProviderDefinition] = []
    @State private var providers: [String: ProviderItem] = [:]
    @State private var loading = false
    @State private var error: String?
    @State private var runtimeError: String?
    @State private var requestID = UUID()

    private enum Route {
        case list, edit(RuleProviderDefinition)

        enum ID: Equatable { case list, edit(String) }
        var id: ID {
            switch self {
            case .list: return .list
            case .edit(let provider): return .edit(provider.name)
            }
        }
        var isList: Bool { if case .list = self { return true } else { return false } }
    }

    private struct LoadKey: Equatable {
        var profileID: UUID?
        var revision: Int
        var running: Bool
        var port: Int?
    }

    private var loadKey: LoadKey {
        LoadKey(profileID: state.selectedProfileID, revision: state.profileRevision,
                running: state.isRunning, port: state.api?.port)
    }

    private var canUpdate: Bool {
        state.canEditSelectedProfile && state.isRunning && !loading
    }

    var body: some View {
        SubpageOverlayContainer(routeID: route.id, isShowingSubpage: !route.isList) {
            providerList.task(id: loadKey) { await load() }
        } subpage: {
            if case .edit(let provider) = route, let id = state.selectedProfileID {
                RuleProviderEditorPage(original: provider, profileID: id, back: showList)
            }
        }
    }

    private var providerList: some View {
        let isUpdatingAny = !state.updatingRuleProviders.isEmpty
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        return VStack(spacing: 0) {
            SubpageHeader(title: "规则集", back: back)
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Text("\(definitions.count)").font(Theme.numeral(11.5, weight: .medium))
                    Text("个规则集").font(.system(size: 11.5))
                }
                .foregroundStyle(Theme.inkSecondary)
                Spacer(minLength: 4)
                Button { update() } label: {
                    ZStack {
                        if isUpdatingAny {
                            ProgressView().controlSize(.mini)
                                .transition(slotTransition)
                        } else {
                            Label("更新全部", systemImage: "arrow.down.circle")
                                .transition(slotTransition)
                        }
                    }
                    .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: isUpdatingAny)
                }
                .toolbarAction()
                .help("下载已加载的 HTTP 规则集，不改写 YAML 或重启内核")
                .disabled(!canUpdate || !providers.values.contains(where: \.isRemoteRuleProvider))
            }
            .font(Theme.toolbarFont)
            .buttonStyle(.toolbarButton)
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            if state.selectedProfile == nil {
                EmptyHint(text: "请先在「配置」页添加并选择配置")
            } else if loading && definitions.isEmpty {
                ProgressView("读取规则集中…").controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error {
                VStack(spacing: 10) {
                    Text("读取规则集失败").font(.callout.weight(.semibold)).foregroundStyle(Theme.inkPrimary)
                    Text(error).font(.caption).foregroundStyle(Theme.inkSecondary)
                        .multilineTextAlignment(.center).textSelection(.enabled)
                    Button("重试") { Task { await load() } }.buttonStyle(.settingsAction)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.Space.s) {
                        statusNotice
                        if definitions.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("当前配置没有规则集").font(.callout.weight(.semibold))
                                Text("可在「规则」页右上角的「添加」菜单中添加远程、本地或内联规则集。")
                                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, Theme.Space.m)
                        }
                        ForEach(definitions) { definition in
                            providerRow(definition)
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    @ViewBuilder private var statusNotice: some View {
        if !state.isRunning {
            notice("内核未运行；仍可管理配置，启动后可更新远程内容。")
        }
        if let runtimeError {
            VStack(alignment: .leading, spacing: 4) {
                notice("读取运行状态失败：\(runtimeError)", color: Theme.failure)
                Button("重试读取状态") { Task { await load() } }
                    .font(.caption)
                    .buttonStyle(.toolbarButton)
                    .toolbarAction(prominent: true)
            }
        }
    }

    private func notice(_ text: String, color: Color = Theme.inkSecondary) -> some View {
        Text(text).font(.caption2).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private func providerRow(_ definition: RuleProviderDefinition) -> some View {
        let runtime = providers[definition.name]
        return Button { route = .edit(definition) } label: {
            RuleProviderCard(definition: definition, runtime: runtime,
                             isUpdating: state.updatingRuleProviders.contains(definition.name))
                .hoverHighlight(cornerRadius: Theme.Radius.tile)
        }
        .buttonStyle(PressableStyle())
        .contextMenu {
            Button("编辑规则集") { route = .edit(definition) }
            Button("更新规则集") { update(definition.name) }
                .disabled(!canUpdate || runtime?.isRemoteRuleProvider != true)
            if !definition.url.isEmpty {
                Button("复制链接") {
                    state.copy(definition.url, message: "已复制链接")
                }
            }
            Divider()
            Button("删除规则集…", role: .destructive) { confirmDelete(definition) }
                .disabled(!state.canEditSelectedProfile)
        }
        .accessibilityAction(named: "编辑规则集") { route = .edit(definition) }
        .accessibilityAction(named: "删除规则集") {
            if state.canEditSelectedProfile { confirmDelete(definition) }
        }
    }

    private func confirmDelete(_ definition: RuleProviderDefinition) {
        guard let profileID = state.selectedProfileID else { return }
        state.confirm("删除规则集「\(definition.name)」？",
                      message: "只删除当前 YAML 中的规则集定义，不删除本地文件。若仍被 RULE-SET 引用，需先修改引用规则。") {
            Task {
                do {
                    try await state.deleteRuleProvider(named: definition.name, profileID: profileID)
                    showList()
                } catch {
                    state.errorMessage = "删除规则集失败：\(error.localizedDescription)"
                }
            }
        }
    }

    /// 从编辑页返回：先同步读好最新定义再显示列表，避免先闪出旧列表、再插入新卡片造成跳动
    private func showList() {
        if state.selectedProfile != nil, let latest = try? state.ruleProviderDefinitions() {
            definitions = latest
            error = nil
        }
        if !state.isRunning { providers = [:] }
        route = .list
    }

    private func update(_ name: String? = nil) {
        Task {
            await state.updateRuleProviders(named: name)
            await load()
        }
    }

    private func load() async {
        let id = UUID()
        let key = loadKey
        requestID = id
        loading = true
        error = nil
        runtimeError = nil
        defer { if requestID == id { loading = false } }
        guard state.selectedProfile != nil else {
            definitions = []
            return
        }
        do {
            definitions = try state.ruleProviderDefinitions()
        } catch {
            definitions = []
            self.error = error.localizedDescription
            return
        }
        // 停核时运行状态不可用；运行中保留旧状态直到新数据到达，避免卡片高度来回变化
        guard state.isRunning, let api = state.api else {
            providers = [:]
            return
        }
        do {
            let loaded = try await api.ruleProviders()
            guard requestID == id, loadKey == key, state.api === api, !Task.isCancelled else { return }
            providers = Dictionary(loaded.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        } catch {
            guard requestID == id, loadKey == key, !Task.isCancelled else { return }
            runtimeError = error.localizedDescription
        }
    }
}

struct RuleProviderCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var definition: RuleProviderDefinition
    var runtime: ProviderItem?
    var isUpdating: Bool

    var body: some View {
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.72).combined(with: .opacity)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(definition.name).font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1).truncationMode(.middle).help(definition.name)
                Spacer(minLength: 4)
                ZStack {
                    if isUpdating {
                        ProgressView().controlSize(.mini)
                            .transition(slotTransition)
                            .accessibilityLabel("正在更新规则集")
                    } else {
                        DrillChevron()
                            .transition(slotTransition)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: isUpdating)
            }
            HStack(spacing: 6) {
                Tag(text: RuleProviderEditorPage.typeTitle(definition.type), tint: Theme.ruleProviderSourceTint(definition.type))
                Text("\(definition.behavior) · \(definition.format)")
                    .font(.caption2).foregroundStyle(Theme.inkSecondary).lineLimit(1)
                Spacer(minLength: 2)
                if let count = runtime?.ruleCount {
                    Text("\(count) 条").font(Theme.numeral(10.5, weight: .regular)).foregroundStyle(Theme.inkSecondary)
                        .fixedSize()
                }
            }
            if definition.type == "http", let date = updatedDate {
                TimelineView(.periodic(from: date, by: 60)) { context in
                    Text("上次更新 \(Format.updateAge(date, now: context.date))")
                        .font(.caption2).foregroundStyle(Theme.inkSecondary)
                }
            }
        }
        .foregroundStyle(Theme.inkPrimary)
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .contentShape(Rectangle())
    }

    private var updatedDate: Date? {
        guard let raw = runtime?.updatedAt else { return nil }
        let date = ISO8601DateFormatter.mihomo.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        guard let date, date.timeIntervalSince1970 > 0 else { return nil }
        return date
    }
}

struct RuleProviderEditorPage: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var original: RuleProviderDefinition?
    let profileID: UUID
    var back: () -> Void
    @State private var provider: RuleProviderDefinition
    @State private var payload: String
    @State private var interval: String
    @State private var policy = "DIRECT"
    @State private var policyNames: [String] = AppState.builtinPolicies
    @State private var saving = false
    @State private var error: String?

    private struct OptionsKey: Equatable {
        var revision: Int
        var groups: [String]
        var nodeCount: Int
    }

    private func loadPolicyOptions() {
        policyNames = state.policyNames
    }

    init(original: RuleProviderDefinition? = nil, profileID: UUID, back: @escaping () -> Void) {
        self.original = original
        self.profileID = profileID
        self.back = back
        let provider = original ?? RuleProviderDefinition()
        _provider = State(initialValue: provider)
        _payload = State(initialValue: provider.payload.joined(separator: "\n"))
        _interval = State(initialValue: String(provider.interval))
    }

    static func typeTitle(_ type: String) -> String {
        switch type {
        case "http": return "远程"
        case "file": return "本地"
        case "inline": return "内联"
        default: return type
        }
    }

    private var definition: RuleProviderDefinition {
        var result = provider
        if original == nil { result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines) }
        result.url = result.url.trimmingCharacters(in: .whitespacesAndNewlines)
        result.path = result.type == "http" && original?.type != "http"
            ? "" : result.path.trimmingCharacters(in: .whitespacesAndNewlines)
        result.interval = Int(interval) ?? -1
        result.payload = payload.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return result
    }

    private var validationMessage: String? {
        if provider.type == "http", Int(interval) == nil { return "更新间隔须为非负整数（秒）" }
        return definition.validationMessage
    }

    private var policyOptions: [String] {
        policyNames.contains(policy) ? policyNames : policyNames + [policy]
    }

    private var canEdit: Bool {
        state.selectedProfileID == profileID && state.canEditSelectedProfile
    }

    var body: some View {
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        VStack(spacing: 0) {
            SubpageHeader(title: original == nil ? "添加规则集" : "编辑规则集", back: back) {
                ZStack {
                    if saving {
                        ProgressView().controlSize(.small)
                            .transition(slotTransition)
                    } else {
                        HStack(spacing: 10) {
                            if original != nil {
                                Button(role: .destructive) {
                                    state.confirm("删除规则集「\(provider.name)」？",
                                                  message: "只删除当前 YAML 中的规则集定义，不删除本地文件。若仍被 RULE-SET 引用，需先修改引用规则。",
                                                  action: delete)
                                } label: { Image(systemName: "trash") }
                                    .buttonStyle(IconActionStyle(hoverTint: Theme.failure))
                                    .help("删除规则集").accessibilityLabel("删除规则集")
                                    .disabled(!canEdit)
                            }
                            Button(original == nil ? "添加" : "保存", action: save)
                                .buttonStyle(.toolbarButton)
                                .toolbarAction(prominent: true)
                                .keyboardShortcut(.defaultAction)
                                .disabled(!canEdit || validationMessage != nil || definition == original)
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
                                TextField("例如 reject", text: $provider.name)
                                    .panelField().frame(width: PanelMetrics.fieldWidth)
                                    .accessibilityLabel("规则集名称")
                            } else {
                                Text(provider.name).foregroundStyle(Theme.inkSecondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                        }
                        PanelRow(title: "来源") {
                            Picker("来源", selection: $provider.type) {
                                ForEach(RuleProviderDefinition.types, id: \.self) { Text(Self.typeTitle($0)).tag($0) }
                            }
                            .panelPicker()
                        }
                        PanelRow(title: "匹配类型", divider: provider.type != "inline" || original == nil) {
                            Picker("匹配类型", selection: $provider.behavior) {
                                ForEach(RuleProviderDefinition.behaviors, id: \.self) { Text($0).tag($0) }
                            }
                            .panelPicker()
                        }
                        if provider.type != "inline" {
                            PanelRow(title: "文件格式", divider: original == nil) {
                                Picker("文件格式", selection: $provider.format) {
                                    ForEach(RuleProviderDefinition.formats, id: \.self) { Text($0).tag($0) }
                                }
                                .panelPicker()
                            }
                        }
                        if original == nil {
                            PanelRow(title: "策略", divider: false) {
                                Picker("目标策略", selection: $policy) {
                                    ForEach(policyOptions, id: \.self) { Text($0).tag($0) }
                                }
                                .panelPicker()
                            }
                        }
                    }
                    sourceFields
                    if let message = error ?? validationMessage {
                        Text(message).font(.caption).foregroundStyle(error != nil ? Theme.failure : Theme.inkSecondary)
                            .textSelection(.enabled).padding(.horizontal, 4)
                            .transition(.opacity)
                    }
                }
                .padding(14)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: provider.type)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: error)
            }
        }
        .disabled(saving)
        .onAppear(perform: loadPolicyOptions)
        .onChange(of: OptionsKey(revision: state.profileRevision, groups: state.groupNames, nodeCount: state.proxies.count)) {
            loadPolicyOptions()
        }
        .onChange(of: provider.type) {
            if provider.type == "inline" { provider.format = "yaml" }
        }
    }

    @ViewBuilder private var sourceFields: some View {
        if provider.type == "inline" {
            PanelSection(title: "规则内容", footer: "每行一条匹配内容，不带目标策略。classical 类型需包含规则类型，例如 DOMAIN-SUFFIX,example.com。") {
                TextEditor(text: $payload)
                    .font(.system(.caption, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 100)
                    .padding(8)
                    .accessibilityLabel("内联规则内容，每行一条")
            }
        } else {
            PanelSection(footer: provider.type == "http"
                         ? "更新间隔单位为秒，0 表示不自动更新。"
                         : "相对路径基于内核工作目录；不会复制或改写规则集文件。") {
                if provider.type == "http" {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("订阅链接").font(.callout)
                        TextField("https://example.com/rules.yaml", text: $provider.url)
                            .font(.caption).panelField(alignment: .leading)
                            .accessibilityLabel("规则集订阅链接")
                    }
                    .padding(12)
                    Rectangle().fill(Theme.panelBorder).frame(height: 0.5).padding(.leading, 12)
                }
                if provider.type == "file" {
                    PanelRow(title: "文件路径", divider: false) {
                        TextField("rules/local.yaml", text: $provider.path)
                            .panelField().frame(width: PanelMetrics.fieldWidth)
                            .accessibilityLabel("规则集文件路径")
                    }
                }
                if provider.type == "http" {
                    PanelRow(title: "更新间隔（秒）", divider: false) {
                        TextField("86400", text: $interval).panelField().frame(width: 90)
                            .accessibilityLabel("规则集更新间隔（秒）")
                    }
                }
            }
        }
    }

    private func save() {
        let definition = definition
        saving = true
        error = nil
        Task {
            do {
                try await state.saveRuleProvider(definition, replacing: original?.name, profileID: profileID,
                                                 policy: original == nil ? policy : nil)
                back()
            } catch {
                self.error = error.localizedDescription
            }
            saving = false
        }
    }

    private func delete() {
        guard let original else { return }
        saving = true
        error = nil
        Task {
            do {
                try await state.deleteRuleProvider(named: original.name, profileID: profileID)
                back()
            } catch {
                self.error = error.localizedDescription
            }
            saving = false
        }
    }
}
