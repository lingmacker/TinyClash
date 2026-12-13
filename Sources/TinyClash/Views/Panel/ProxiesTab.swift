import SwiftUI

struct ProxiesTab: View {
    @Environment(AppState.self) private var state
    private let resetToken: Int
    @State private var openGroup: String?

    init(initialOpenGroup: String? = nil, resetToken: Int = 0) {
        self.resetToken = resetToken
        if let initialOpenGroup {
            _openGroup = State(initialValue: initialOpenGroup)
        } else {
            #if TINYCLASH_PREVIEW
            _openGroup = State(initialValue: UserDefaults.standard.string(forKey: "uiOpenGroup"))
            #else
            _openGroup = State(initialValue: nil)
            #endif
        }
    }

    @State private var route = Route.list
    @State private var offlineGroups: [ProxyItem] = []

    private enum Route {
        case list, add, edit(CustomGroup), requests

        enum ID: Equatable { case list, add, edit(String), requests }
        var id: ID {
            switch self {
            case .list: return .list
            case .add: return .add
            case .edit(let group): return .edit(group.name)
            case .requests: return .requests
            }
        }
        var isList: Bool { if case .list = self { return true } else { return false } }
    }

    private struct OfflineKey: Equatable {
        var running: Bool
        var profileID: UUID?
        var revision: Int
    }

    private var offlineKey: OfflineKey {
        OfflineKey(running: state.isRunning, profileID: state.selectedProfileID, revision: state.profileRevision)
    }

    private var canEditGroups: Bool { state.canEditSelectedProfile }

    private var displayedGroups: [ProxyItem] {
        state.isRunning ? state.visibleGroups : offlineGroups
    }

    private func resolvedGroup(_ name: String) -> ProxyItem? {
        state.isRunning ? state.proxies[name] : offlineGroups.first { $0.name == name }
    }

    private func syncOfflineGroups() {
        offlineGroups = state.isRunning ? [] : state.yamlGroupItems()
        if let name = openGroup, resolvedGroup(name) == nil {
            openGroup = nil
        }
    }

    var body: some View {
        content
            .onAppear {
                syncOfflineGroups()
                takeOpenGroupRequest()
            }
            .onChange(of: offlineKey) { syncOfflineGroups() }
            .onChange(of: state.openGroupRequest) { takeOpenGroupRequest() }
            .onChange(of: state.selectedProfileID) {
                if state.openGroupRequest == nil {
                    openGroup = nil
                    route = .list
                }
            }
            .onChange(of: state.profileRevision) {
                if case .edit = route, !state.isEditingSelectedProfile {
                    route = .list
                }
            }
            .onChange(of: resetToken) {
                route = .list
                openGroup = nil
            }
    }

    @ViewBuilder private var content: some View {
        let activeGroup = openGroup.flatMap(resolvedGroup)
        SubpageOverlayContainer(routeID: route.id, isShowingSubpage: !route.isList, style: .sheet) {
            SubpageOverlayContainer(routeID: activeGroup?.name, isShowingSubpage: activeGroup != nil, style: .push) {
                overview
            } subpage: {
                if let group = activeGroup {
                    GroupDetail(group: group, canEdit: canEditGroups, edit: { edit(group.name) }) { openGroup = nil }
                }
            }
            .onChange(of: state.groupNames) {
                if let name = openGroup, resolvedGroup(name) == nil {
                    openGroup = nil
                }
            }
        } subpage: {
            switch route {
            case .list:
                EmptyView()
            case .requests:
                RequestLogsPage { route = .list }
            case .add:
                GroupEditorPage { route = .list }
            case .edit(let group):
                GroupEditorPage(original: group, canEdit: canEditGroups, onDeleted: { openGroup = nil }) {
                    route = .list
                }
            }
        }
    }

    /// 首页点击出站路径后直接进入对应分组
    private func takeOpenGroupRequest() {
        guard let name = state.openGroupRequest else { return }
        state.openGroupRequest = nil
        route = .list
        openGroup = name
    }

    private var overview: some View {
        let groups = displayedGroups
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Text("\(groups.count)").font(Theme.numeral(11.5, weight: .medium))
                    Text("个策略组").font(.system(size: 11.5))
                }
                .foregroundStyle(Theme.inkSecondary)
                Spacer(minLength: 4)
                Button {
                    Task { await state.testGroups(state.visibleGroups.map(\.name)) }
                } label: { TestingLabel(testing: !state.testingGroups.isEmpty) }
                    .toolbarAction()
                    .help("测试全部策略组的延迟")
                    .disabled(!state.isRunning || state.visibleGroups.isEmpty || !state.testingGroups.isEmpty)
                Button { route = .requests } label: {
                    Label("请求日志", systemImage: "list.bullet.rectangle")
                }
                .toolbarAction()
                Button { route = .add } label: {
                    Label("添加", systemImage: "plus")
                }
                .toolbarAction(prominent: true)
                .help("添加策略组")
                .disabled(!canEditGroups)
                if state.isEditingSelectedProfile || state.coreState == .starting {
                    ProgressView().controlSize(.mini)
                }
            }
            .font(Theme.toolbarFont)
            .buttonStyle(.toolbarButton)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            if state.coreState == .starting {
                if state.currentMode != .direct && !groups.isEmpty {
                    groupList(groups)
                } else {
                    LoadingHint(text: "内核启动中…")
                }
            } else if state.selectedProfile == nil {
                EmptyHint(text: "请先在「配置」页添加并选择配置")
                    .multilineTextAlignment(.center)
            } else if state.isRunning && state.currentMode == .direct {
                EmptyHint(text: "直连模式下所有流量不经过代理\n仍可添加策略组并写入当前配置")
                    .multilineTextAlignment(.center)
            } else if groups.isEmpty {
                EmptyHint(text: "当前没有策略组\n点击「添加」创建一个")
                    .multilineTextAlignment(.center)
            } else {
                groupList(groups)
            }
        }
    }

    private func groupList(_ groups: [ProxyItem]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ForEach(groups) { group in
                    Button { openGroup = group.name } label: {
                        GroupCard(group: group).hoverHighlight(cornerRadius: Theme.Radius.panel)
                    }
                    .buttonStyle(PressableStyle())
                    .contextMenu {
                        if group.name != "GLOBAL" {
                            Button("编辑策略组") { edit(group.name) }
                                .disabled(!canEditGroups)
                            Button("删除策略组…", role: .destructive) { state.confirmDeleteGroup(group.name) }
                                .disabled(!canEditGroups)
                        }
                    }
                    .accessibilityAction(named: "编辑策略组") {
                        if group.name != "GLOBAL" && canEditGroups { edit(group.name) }
                    }
                    .accessibilityAction(named: "删除策略组") {
                        if group.name != "GLOBAL" && canEditGroups { state.confirmDeleteGroup(group.name) }
                    }
                }
            }
            .padding(14)
        }
    }
}

extension ProxiesTab {
    private func edit(_ name: String) {
        guard let definition = state.groupDefinition(named: name) else {
            state.errorMessage = "无法在当前配置文件中解析策略组「\(name)」（可能来自外部修改或使用了暂不支持的写法），请在编辑器中修改 YAML"
            return
        }
        route = .edit(definition)
    }
}

private struct GroupCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let group: ProxyItem

    var body: some View {
        let isTesting = state.testingGroups.contains(group.name)
        let isOffline = !state.isRunning
        let chain = Array(state.resolvedChain(from: group).dropFirst())
        let routeText = isOffline ? "内核未运行" : (chain.isEmpty ? "—" : chain.joined(separator: " › "))
        let spinnerTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.72).combined(with: .opacity)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(group.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Tag(text: typeTitle(group.type), tint: Theme.groupTypeTint(group.type))
                Spacer(minLength: 4)
                if isTesting {
                    ProgressView().controlSize(.mini)
                        .transition(spinnerTransition)
                }
                DrillChevron()
            }
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: isTesting)
            HStack(spacing: 6) {
                Text(routeText)
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .contentTransition(.opacity)
                    .help(chain.joined(separator: " › "))
                Spacer(minLength: 4)
                if !isOffline, let last = chain.last { LatencyLabel(ms: state.delay(of: last)) }
            }
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: routeText)
            HealthStrip(members: group.all ?? [])
        }
        .panel(padding: 11)
        .contentShape(Rectangle())
    }
}

/// 光谱发射刻度带：通栏底缘微刻度标尺 + 成员光谱竖线 + 右对齐成员计数
private struct HealthStrip: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let members: [String]
    private let limit = 28

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        ZStack(alignment: .leading) {
            Canvas { ctx, size in
                let step: CGFloat = 6
                var x: CGFloat = 6
                while x < size.width - 30 {
                    let isMajor = Int(x / step) % 5 == 0
                    let h: CGFloat = isMajor ? 4 : 2.5
                    let rect = CGRect(x: x, y: size.height - h - 1, width: 0.5, height: h)
                    ctx.fill(Path(rect), with: .color(Theme.panelBorder))
                    x += step
                }
            }
            .allowsHitTesting(false)

            HStack(spacing: 3) {
                ForEach(Array(members.prefix(limit).enumerated()), id: \.element) { index, name in
                    let d = state.delay(of: name)
                    RoundedRectangle(cornerRadius: 0.75, style: .continuous)
                        .fill(d == nil ? Theme.inkTertiary.opacity(0.32) : Theme.latencyDot(d))
                        .frame(width: 2.2, height: d == nil ? 5 : 8.5)
                        .animation(
                            reduceMotion
                                ? Theme.Motion.reduceFade
                                : Theme.Motion.pop.delay(min(Double(index) * 0.008, 0.12)),
                            value: d
                        )
                }
                Spacer(minLength: 4)
                Text(members.count > limit ? "+\(members.count - limit)" : "\(members.count)")
                    .font(Theme.numeral(9.5, weight: .regular))
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize()
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.inset, in: shape)
        .overlay(shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

func typeTitle(_ type: String) -> String {
    switch type {
    case "Selector": return "手动"
    case "URLTest": return "自动"
    case "Fallback": return "故障转移"
    case "LoadBalance": return "负载均衡"
    default: return type
    }
}

private struct GroupDetail: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let group: ProxyItem
    var canEdit: Bool
    var edit: () -> Void
    var back: () -> Void
    @State private var search = ""
    @State private var pendingSelection: (token: UUID, node: String)?
    @AppStorage("sortNodesByDelay") private var sortByDelay = false

    private var activeNodeName: String? {
        pendingSelection?.node ?? group.now
    }

    private var showsProtocol: Bool {
        let builtin = ProfileNodes.builtinProxyTypes
        return Set((group.all ?? []).compactMap { state.proxies[$0] }
            .filter { !$0.isGroup && !builtin.contains($0.type) }.map(\.type)).count > 1
    }

    private var members: [String] {
        let all = group.all ?? []
        let filtered = search.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(search) }
        guard sortByDelay else { return filtered }
        func key(_ name: String) -> Int {
            guard let d = state.delay(of: name), d > 0 else { return .max }
            return d
        }
        return filtered.enumerated().sorted { (key($0.element), $0.offset) < (key($1.element), $1.offset) }.map(\.element)
    }

    private func nodeDetail(_ item: ProxyItem?, showsProtocol: Bool) -> String? {
        guard let item else { return nil }
        if item.isGroup { return "分组 › \(item.now ?? "—")" }
        return showsProtocol ? (item.udp == true ? "\(item.type) · UDP" : item.type) : nil
    }

    var body: some View {
        let isOffline = !state.isRunning
        let canSelect = state.isRunning && group.isSelectable
        let showProto = showsProtocol
        let currentSelection = activeNodeName
        return VStack(spacing: 0) {
            SubpageHeader(title: group.name, back: back) {
                HStack(spacing: 10) {
                    let testing = state.testingGroups.contains(group.name)
                    Button { Task { await state.testGroup(group.name) } } label: { TestingLabel(testing: testing) }
                        .buttonStyle(.toolbarButton)
                        .toolbarAction(prominent: true)
                        .help("测试本组全部节点的延迟")
                        .disabled(!state.isRunning || testing)
                    Menu {
                        Toggle("按延迟排序", isOn: $sortByDelay)
                        if group.name != "GLOBAL" {
                            Divider()
                            Button("编辑策略组…", action: edit).disabled(!canEdit)
                            Button("删除策略组…", role: .destructive) { state.confirmDeleteGroup(group.name, onDeleted: back) }
                                .disabled(!canEdit)
                        }
                    } label: {
                        if state.isEditingSelectedProfile {
                            ProgressView().controlSize(.small)
                        } else {
                            HoverMenuIcon()
                        }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("排序与编辑")
                    .accessibilityLabel("「\(group.name)」的更多操作")
                }
            }
            if (group.all?.count ?? 0) > 10 {
                PanelSearchField(placeholder: "搜索节点", text: $search)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
            if isOffline {
                Text("内核未运行，启动后可切换节点与测速；仍可编辑或删除此策略组")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 7)
            } else if !group.isSelectable {
                Text("\(typeTitle(group.type))分组由内核自动选择节点，无法手动切换")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 7)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s),
                                    GridItem(.flexible(), spacing: Theme.Space.s)],
                          spacing: Theme.Space.s) {
                    ForEach(members, id: \.self) { name in
                        NodeCell(
                            name: name,
                            groupName: group.name,
                            selected: !isOffline && currentSelection == name,
                            canSelect: canSelect,
                            canTest: state.isRunning,
                            detail: nodeDetail(state.proxies[name], showsProtocol: showProto),
                            delay: state.delay(of: name),
                            isTesting: state.isTestingItem(name),
                            onSelect: {
                                guard canSelect, currentSelection != name else { return }
                                let token = UUID()
                                pendingSelection = (token, name)
                                Task {
                                    await state.select(group: group.name, proxy: name)
                                    if pendingSelection?.token == token {
                                        pendingSelection = nil
                                    }
                                }
                            },
                            onTest: {
                                guard state.isRunning else { return }
                                Task { await state.testProxy(name, inGroup: group.name) }
                            },
                            onCopy: { state.copy(name) }
                        )
                        .equatable()
                    }
                }
                .animation(reduceMotion ? nil : Theme.Motion.reorder, value: sortByDelay)
                .padding(14)
            }
        }
        .onChange(of: group.name) { pendingSelection = nil }
        .onChange(of: state.isRunning) { if !state.isRunning { pendingSelection = nil } }
    }
}

/// 节点卡片：哑光工作板 + 选中态 589 nm 双钠金发射线与描边；右下角独立延迟测速按钮
struct NodeCell: View, Equatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    var groupName: String = ""
    var selected: Bool = false
    var canSelect: Bool = false
    let canTest: Bool
    var showLatency: Bool = true
    let detail: String?
    let delay: Int?
    let isTesting: Bool
    var onSelect: () -> Void = {}
    var onTest: () -> Void = {}
    var onCopy: () -> Void

    static func == (lhs: NodeCell, rhs: NodeCell) -> Bool {
        lhs.name == rhs.name
            && lhs.groupName == rhs.groupName
            && lhs.selected == rhs.selected
            && lhs.canSelect == rhs.canSelect
            && lhs.canTest == rhs.canTest
            && lhs.showLatency == rhs.showLatency
            && lhs.detail == rhs.detail
            && lhs.delay == rhs.delay
            && lhs.isTesting == rhs.isTesting
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Button(action: onSelect) {
                card(selected: selected, detail: detail)
            }
            .buttonStyle(PressableStyle())
            .disabled(!canSelect)
            .accessibilityLabel(name)
            .accessibilityValue(showLatency ? Theme.latencyText(delay) : (detail ?? ""))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityAction(named: "测试延迟", onTest)
            if showLatency {
                latency
                    .padding(.trailing, 8)
                    .padding(.bottom, 7)
            }
        }
        .help(name)
        .contextMenu {
            if showLatency {
                Button("测试延迟", action: onTest).disabled(!canTest)
            }
            Button("复制节点名", action: onCopy)
        }
    }

    private func card(selected: Bool, detail: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        let markTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.70).combined(with: .opacity)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                if selected {
                    EmissionBar(color: Theme.accent, doubled: true, height: 12)
                        .transition(markTransition)
                }
                Text(name)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Theme.accentForeground : Theme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Theme.accentForeground)
                        .transition(markTransition)
                }
            }
            Text(detail ?? " ")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
                .padding(.trailing, 46)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Theme.controlFill : Theme.panel, in: shape)
        .overlay(shape.strokeBorder(selected ? Theme.accent.opacity(0.48) : Theme.panelBorder, lineWidth: selected ? 0.85 : 0.5))
        .contentShape(shape)
        .hoverHighlight(cornerRadius: Theme.Radius.tile)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: selected)
    }

    @ViewBuilder private var latency: some View {
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        ZStack {
            if isTesting {
                ProgressView().controlSize(.mini)
                    .transition(slotTransition)
            } else {
                Button(action: onTest) {
                    LatencyLabel(ms: delay, placeholder: "测速")
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .contentShape(Rectangle())
                        .hoverHighlight(cornerRadius: Theme.Radius.chip, enabled: canTest)
                }
                .buttonStyle(PressableStyle(scale: 0.94, pressedOpacity: 0.78))
                .padding(.horizontal, -3)
                .padding(.vertical, -1)
                .disabled(!canTest)
                .transition(slotTransition)
                .help("测试延迟")
                .accessibilityLabel("测试「\(name)」的延迟")
            }
        }
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: isTesting)
    }
}

/// 测速按钮：测速中按钮置灰，进度显示在各策略组和节点上
struct TestingLabel: View {
    var testing: Bool

    var body: some View {
        Label("测速", systemImage: "bolt.fill")
            .accessibilityLabel(testing ? "正在测速" : "测速")
    }
}

struct EmptyHint: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Theme.inkSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
