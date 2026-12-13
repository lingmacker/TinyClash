import SwiftUI

struct RulesTab: View {
    @Environment(AppState.self) private var state
    private let resetToken: Int
    @State private var route: Route
    @State private var rules: [RuleItem]
    private let seededRules: Bool

    init(initialRules: [RuleItem] = [], initialReorder: [ConfigOverlay.EditableRule]? = nil, resetToken: Int = 0) {
        self.resetToken = resetToken
        _rules = State(initialValue: initialRules)
        _route = State(initialValue: initialReorder.map(Route.reorder) ?? .list)
        self.seededRules = !initialRules.isEmpty || initialReorder != nil
    }
    @State private var search = ""
    @State private var loading = false
    @State private var error: String?
    @State private var requestID = UUID()

    private enum Route {
        case list, add, addProvider, edit(RuleEditorPage.Editing), reorder([ConfigOverlay.EditableRule]), providers

        enum ID: Equatable { case list, add, addProvider, edit(String), reorder, providers }

        var id: ID {
            switch self {
            case .list: return .list
            case .add: return .add
            case .addProvider: return .addProvider
            case .edit(let editing): return .edit(editing.original)
            case .reorder: return .reorder
            case .providers: return .providers
            }
        }

        var isList: Bool { if case .list = self { return true } else { return false } }
        var presentationStyle: SubpagePresentationStyle {
            if case .edit = self { return .push }
            return .sheet
        }
    }

    private var canEditRules: Bool { state.canEditSelectedProfile }

    private struct IndexedRule: Identifiable {
        var index: Int
        var rule: RuleItem
        var id: Int { index }
    }

    private func filteredRules() -> [IndexedRule] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = rules.enumerated().map { IndexedRule(index: $0.offset, rule: $0.element) }
        guard !query.isEmpty else { return all }
        return all.filter { item in
            let typeText = ConfigOverlay.yamlRuleType(item.rule.type)
            let payloadText = item.rule.payload.isEmpty && typeText == "MATCH" ? "Default" : item.rule.payload
            return payloadText.localizedCaseInsensitiveContains(query)
                || typeText.localizedCaseInsensitiveContains(query)
                || item.rule.proxy.localizedCaseInsensitiveContains(query)
        }
    }

    private struct LoadKey: Equatable {
        var running: Bool
        var profileID: UUID?
        var port: Int?
        var profileRevision: Int
    }

    private var loadKey: LoadKey {
        LoadKey(running: state.isRunning,
                profileID: state.selectedProfileID,
                port: state.api?.port,
                profileRevision: state.profileRevision)
    }

    var body: some View {
        SubpageOverlayContainer(routeID: route.id, isShowingSubpage: !route.isList, style: route.presentationStyle) {
            ruleList
                .task(id: loadKey) { await loadRules() }
        } subpage: {
            switch route {
            case .list:
                EmptyView()
            case .add:
                RuleEditorPage { route = .list }
            case .addProvider:
                if let id = state.selectedProfileID {
                    RuleProviderEditorPage(profileID: id) { route = .list }
                }
            case .edit(let editing):
                RuleEditorPage(editing: editing, canEdit: canEditRules) { route = .list }
            case .reorder(let editable):
                RuleReorderPage(initial: editable, canEdit: canEditRules) { route = .list }
                    .id(state.selectedProfileID)
            case .providers:
                RuleProvidersPage { route = .list }
                    .id(state.selectedProfileID)
            }
        }
        .onChange(of: state.isPanelOpen) {
            if state.isPanelOpen && state.activeTab == .rules && route.isList {
                Task { await loadRules() }
            }
        }
        .onChange(of: state.activeTab) {
            if state.activeTab == .rules && state.isPanelOpen && route.isList {
                Task { await loadRules() }
            }
        }
        .onChange(of: state.selectedProfileID) {
            route = .list
            search = ""
        }
        .onChange(of: state.profileRevision) {
            if state.selectedProfile != nil {
                rules = state.yamlRuleItems()
            }
            if !state.isEditingSelectedProfile {
                switch route {
                case .edit, .reorder:
                    route = .list
                case .list, .add, .addProvider, .providers:
                    break
                }
            }
        }
        .onChange(of: resetToken) {
            let wasSubpage = !route.isList
            route = .list
            if wasSubpage && state.activeTab == .rules && state.isPanelOpen {
                Task { await loadRules() }
            }
        }
    }

    private func confirmDelete(_ rule: RuleItem, at index: Int) {
        let text = [ConfigOverlay.yamlRuleType(rule.type), rule.payload, rule.proxy].filter { !$0.isEmpty }.joined(separator: ",")
        state.confirm("删除这条规则？", message: "\(text)\n会从当前配置的 YAML 中删除。") {
            Task { await state.deleteRule(rule, at: index) }
        }
    }

    private var ruleList: some View {
        let filtered = filteredRules()
        let hasQuery = !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Text(hasQuery ? "\(filtered.count) / \(rules.count)" : "\(rules.count)")
                        .font(Theme.numeral(11.5, weight: .medium))
                    Text("条规则").font(.system(size: 11.5))
                }
                .foregroundStyle(Theme.inkSecondary)
                    .help(!state.isRunning
                          ? "按当前配置文件中的规则顺序显示"
                          : "按内核匹配顺序显示；点击 RuleSet 规则可在编辑页下方查看规则集包含的条目")
                Spacer(minLength: 4)
                Button(action: openReorder) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 18, height: 16)
                        .contentShape(Rectangle())
                }
                .toolbarAction()
                .disabled(!canEditRules || rules.count < 2)
                .help(rules.count < 2 ? "至少需要 2 条规则才能调整排序" : "自定义规则排序")
                .accessibilityLabel("自定义规则排序")
                Button { route = .providers } label: {
                    Label("规则集", systemImage: "square.grid.2x2")
                }
                .toolbarAction()
                .help("管理当前配置的 rule-providers")
                Menu {
                    Button("添加规则…") { route = .add }
                    Button("添加规则集…") { route = .addProvider }
                } label: {
                    Label("添加", systemImage: "plus")
                        .labelStyle(.compact)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .toolbarAction(prominent: true)
                .disabled(!canEditRules)
                .help("添加规则或规则集")
                if state.isEditingSelectedProfile {
                    ProgressView().controlSize(.mini)
                }
            }
            .font(Theme.toolbarFont)
            .buttonStyle(.toolbarButton)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            if rules.count > 10 || !search.isEmpty {
                PanelSearchField(placeholder: "搜索规则内容、类型或策略", text: $search, accessibilityLabel: "搜索规则")
                    .padding(.horizontal, 14)
                    .padding(.bottom, 9)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            if state.coreState == .starting && rules.isEmpty {
                LoadingHint(text: "内核启动中…")
            } else if state.selectedProfile == nil {
                EmptyHint(text: "请先在「配置」页添加并选择配置")
                    .multilineTextAlignment(.center)
            } else if loading && rules.isEmpty {
                LoadingHint(text: "读取规则中…")
            } else if let error {
                VStack(spacing: 10) {
                    Text("读取规则失败").font(.callout.weight(.semibold)).foregroundStyle(Theme.inkPrimary)
                    Text(error).font(.caption).foregroundStyle(Theme.inkSecondary)
                        .multilineTextAlignment(.center).lineLimit(4).textSelection(.enabled)
                    Button("重试") { Task { await loadRules() } }.buttonStyle(.settingsAction)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if rules.isEmpty {
                EmptyHint(text: state.isRunning ? "当前内核没有加载规则\n点击「添加」创建一个" : "当前配置没有规则\n点击「添加」创建一个")
                    .multilineTextAlignment(.center)
            } else if filtered.isEmpty {
                EmptyHint(text: "没有匹配的规则")
                    .multilineTextAlignment(.center)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        if state.isRunning && state.currentMode != .rule {
                            Text("当前为\(state.currentMode.title)模式；切换到规则模式后，以下规则才参与匹配。")
                                .font(.caption2).foregroundStyle(Theme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 2)
                        }
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(filtered.enumerated()), id: \.element.id) { offset, item in
                                let index = item.index
                                let rule = item.rule
                                Button { open(rule, at: index) } label: {
                                    RuleRow(rule: rule, ordinal: index + 1, digits: String(rules.count).count,
                                            divider: offset < filtered.count - 1)
                                }
                                .buttonStyle(PressableStyle())
                                .contextMenu {
                                    Button("编辑规则") { open(rule, at: index) }
                                    Button("复制匹配内容") { copy(rule.payload) }.disabled(rule.payload.isEmpty)
                                    Button("复制目标策略") { copy(rule.proxy) }
                                    Divider()
                                    Button("删除规则…", role: .destructive) { confirmDelete(rule, at: index) }
                                        .disabled(!canEditRules)
                                }
                                .accessibilityAction(named: "编辑规则") {
                                    open(rule, at: index)
                                }
                                .accessibilityAction(named: "删除规则") {
                                    if canEditRules { confirmDelete(rule, at: index) }
                                }
                            }
                        }
                        .card(cornerRadius: Theme.Radius.section)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous))
                    }
                    .padding(14)
                }
            }
        }
    }

    private func copy(_ text: String) {
        state.copy(text)
    }

    private func open(_ rule: RuleItem, at index: Int) {
        let target = state.ruleTarget(rule, at: index)
        guard let original = state.ruleText(target) else {
            state.errorMessage = "未在当前配置文件中找到该规则（可能来自规则集或文件已在外部修改），请刷新后重试"
            return
        }
        route = .edit(.init(target: target, original: original))
    }

    private func openReorder() {
        guard canEditRules else { return }
        do {
            let editable = try state.editableRules()
            guard editable.count >= 2 else {
                state.errorMessage = "当前配置文件中不足 2 条可排序规则"
                return
            }
            route = .reorder(editable)
        } catch {
            state.errorMessage = error.localizedDescription
        }
    }

    private func loadRules() async {
        if seededRules { return }
        let id = UUID()
        requestID = id
        guard state.selectedProfile != nil else {
            rules = []
            error = nil
            loading = false
            return
        }
        if !state.isRunning {
            rules = state.yamlRuleItems()
            error = nil
            loading = false
            return
        }
        error = nil
        loading = true
        defer { if requestID == id { loading = false } }
        guard let api = state.api else {
            error = "内核控制接口尚未就绪，请稍后重试。"
            return
        }
        do {
            let loaded = try await api.rules()
            guard requestID == id, !Task.isCancelled, state.isRunning, state.api === api else { return }
            rules = loaded
        } catch {
            guard requestID == id, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

/// 规则行：等宽序号列 + 匹配内容在上；波长竖标类型与语义目标策略在下
private struct RuleRow: View {
    var rule: RuleItem
    var ordinal: Int
    var digits: Int
    var divider: Bool

    private var typeText: String { ConfigOverlay.yamlRuleType(rule.type) }

    private var payloadText: String {
        if !rule.payload.isEmpty { return typeText == "GEOIP" ? rule.payload.uppercased() : rule.payload }
        return typeText == "MATCH" ? "Default" : "—"
    }

    private var ordinalWidth: CGFloat { CGFloat(max(digits, 2)) * 7 + 4 }

    var body: some View {
        let typeTint = Theme.ruleTypeTint(typeText)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(ordinal)")
                .font(Theme.numeral(10, weight: .regular))
                .foregroundStyle(Theme.inkTertiary)
                .frame(width: ordinalWidth, alignment: .trailing)
            VStack(alignment: .leading, spacing: 3) {
                Text(payloadText)
                    .font(.callout)
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(rule.payload)
                HStack(spacing: 8) {
                    Text(typeText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(typeTint)
                        .fixedSize()
                    Spacer(minLength: 8)
                    Text(rule.proxy)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.policyTint(rule.proxy))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(rule.proxy)
                }
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .hoverHighlight(cornerRadius: 0)
        .overlay(alignment: .bottom) {
            if divider {
                Rectangle()
                    .fill(Theme.panelBorder)
                    .frame(height: 0.5)
                    .padding(.leading, ordinalWidth + 14)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("第 \(ordinal) 条，\(typeText) \(payloadText)，\(rule.proxy)")
    }
}

/// 规则自定义排序页：支持原生拖拽与逐行微调，保存前经 mihomo -t 校验并原子写回 YAML
struct RuleReorderPage: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let original: [ConfigOverlay.EditableRule]
    var canEdit: Bool
    var back: () -> Void

    @State private var items: [ConfigOverlay.EditableRule]
    /// 仅高亮用户主动移动过、且当前仍不在原位的规则，避免拖动 1 条导致整屏变黄
    @State private var movedIDs: Set<Int>
    @State private var hoveredID: Int?
    @State private var saving = false
    @State private var error: String?

    init(initial: [ConfigOverlay.EditableRule],
         highlightedIDs: Set<Int> = [],
         canEdit: Bool = true,
         back: @escaping () -> Void) {
        self.original = initial.sorted { $0.originalIndex < $1.originalIndex }
        self.canEdit = canEdit
        self.back = back
        _items = State(initialValue: initial)
        _movedIDs = State(initialValue: highlightedIDs)
    }

    private var hasChanges: Bool {
        items.enumerated().contains { $0.offset != $0.element.originalIndex }
    }

    private var firstMatchIndex: Int? {
        items.firstIndex(where: Self.isMatchRule)
    }

    private static func isMatchRule(_ item: ConfigOverlay.EditableRule) -> Bool {
        let type = ConfigOverlay.yamlRuleType(item.rule.type)
        return type == "MATCH" || type == "FINAL"
    }

    var body: some View {
        let digits = String(max(items.count, 1)).count
        let indexByID = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($0.element.id, $0.offset) })
        let matchIndex = firstMatchIndex
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        return VStack(spacing: 0) {
            SubpageHeader(title: "规则排序", back: back) {
                ZStack {
                    if saving {
                        ProgressView().controlSize(.small)
                            .transition(slotTransition)
                    } else {
                        Button("保存", action: save)
                            .buttonStyle(.toolbarButton)
                            .toolbarAction(prominent: true)
                            .keyboardShortcut(.defaultAction)
                            .disabled(!hasChanges || !canEdit)
                            .transition(slotTransition)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: saving)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)

            HStack(spacing: 6) {
                if hasChanges {
                    EmissionBar(color: Theme.accent, doubled: false, height: 11)
                        .transition(slotTransition)
                    Text("已调整顺序 · 尚未保存")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accentForeground)
                        .lineLimit(1)
                        .transition(.opacity)
                    Spacer(minLength: 4)
                    Button("还原", action: resetOrder)
                        .buttonStyle(.toolbarButton)
                        .font(.system(size: 11, weight: .medium))
                        .toolbarAction()
                        .transition(.opacity)
                        .help("恢复到当前配置文件中的原始顺序")
                } else {
                    Text("拖拽行或点箭头调整顺序，靠前优先匹配")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.inkSecondary)
                        .lineLimit(1)
                        .transition(.opacity)
                    Spacer(minLength: 4)
                    Text("\(items.count) 条")
                        .font(Theme.numeral(10.5, weight: .regular))
                        .foregroundStyle(Theme.inkTertiary)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: 16)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: hasChanges)

            if let error {
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.failure)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Theme.failure.opacity(0.11), in: shape)
                    .overlay(shape.strokeBorder(Theme.failure.opacity(0.32), lineWidth: 0.5))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
                    .transition(reduceMotion ? .opacity : .offset(y: -4).combined(with: .opacity))
            }

            List {
                let ordinalWidth = CGFloat(max(digits, 2)) * 7 + 2
                ForEach(items) { item in
                    let offset = indexByID[item.id] ?? 0
                    let isMatch = Self.isMatchRule(item)
                    let isMoved = movedIDs.contains(item.id) && offset != item.originalIndex
                    let isHovered = hoveredID == item.id
                    ReorderRuleRow(
                        item: item,
                        ordinal: offset + 1,
                        ordinalWidth: ordinalWidth,
                        isMoved: isMoved,
                        canMoveUp: offset > 0,
                        canMoveDown: offset < items.count - 1,
                        moveUp: { stepMove(from: offset, delta: -1) },
                        moveDown: { stepMove(from: offset, delta: 1) }
                    )
                    .onHover { hovering in
                        if hovering {
                            hoveredID = item.id
                        } else if hoveredID == item.id {
                            hoveredID = nil
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(
                        ZStack(alignment: .bottom) {
                            isMoved ? Theme.controlFill : Color.clear
                            Theme.inkPrimary.opacity(isHovered ? 0.045 : 0)
                            if offset < items.count - 1 {
                                Rectangle()
                                    .fill(Theme.panelBorder)
                                    .frame(height: 0.5)
                                    .padding(.leading, ordinalWidth + 42)
                            }
                        }
                        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: isMoved)
                        .animation(reduceMotion ? nil : Theme.Motion.hover, value: isHovered)
                    )
                    .contextMenu {
                        Button("移至最前面") { moveTo(from: offset, to: 0) }
                            .disabled(offset == 0)
                        if let matchIndex, !isMatch {
                            Button("移至 MATCH 之前") { moveTo(from: offset, to: matchIndex) }
                                .disabled(offset == matchIndex - 1)
                        }
                        Button("移至末尾") { moveTo(from: offset, to: items.count) }
                            .disabled(offset == items.count - 1)
                        Divider()
                        Button("上移一位") { stepMove(from: offset, delta: -1) }
                            .disabled(offset == 0)
                        Button("下移一位") { stepMove(from: offset, delta: 1) }
                            .disabled(offset == items.count - 1)
                    }
                }
                .onMove(perform: moveItems)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(0, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 1)
            .card(cornerRadius: Theme.Radius.section)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous))
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: error != nil)
        .onDisappear { hoveredID = nil }
        .disabled(saving)
    }

    private func moveItems(from source: IndexSet, to destination: Int) {
        let dragged = source.map { items[$0].id }
        items.move(fromOffsets: source, toOffset: destination)
        movedIDs.formUnion(dragged)
        pruneReturnedHighlights()
        error = nil
    }

    private func stepMove(from index: Int, delta: Int) {
        let target = index + delta
        guard items.indices.contains(index), items.indices.contains(target) else { return }
        let id = items[index].id
        withAnimation(reduceMotion ? nil : Theme.Motion.reorder) {
            items.swapAt(index, target)
            movedIDs.insert(id)
            pruneReturnedHighlights()
        }
        error = nil
    }

    private func moveTo(from index: Int, to destination: Int) {
        guard items.indices.contains(index) else { return }
        let id = items[index].id
        withAnimation(reduceMotion ? nil : Theme.Motion.reorder) {
            items.move(fromOffsets: IndexSet(integer: index), toOffset: destination)
            movedIDs.insert(id)
            pruneReturnedHighlights()
        }
        error = nil
    }

    private func pruneReturnedHighlights() {
        for (offset, item) in items.enumerated() where offset == item.originalIndex {
            movedIDs.remove(item.id)
        }
    }

    private func resetOrder() {
        withAnimation(reduceMotion ? nil : Theme.Motion.reorder) {
            items = original
            movedIDs.removeAll()
        }
        error = nil
    }

    private func save() {
        let order = items.map(\.originalIndex)
        saving = true
        error = nil
        Task {
            do {
                try await state.reorderRules(order)
                back()
            } catch let e {
                error = e.localizedDescription
            }
            saving = false
        }
    }
}

private struct ReorderRuleRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var item: ConfigOverlay.EditableRule
    var ordinal: Int
    var ordinalWidth: CGFloat
    var isMoved: Bool
    var canMoveUp: Bool
    var canMoveDown: Bool
    var moveUp: () -> Void
    var moveDown: () -> Void

    private var rule: RuleItem { item.rule }
    private var typeText: String { ConfigOverlay.yamlRuleType(rule.type) }

    private var payloadText: String {
        if !rule.payload.isEmpty { return typeText == "GEOIP" ? rule.payload.uppercased() : rule.payload }
        return typeText == "MATCH" ? "Default" : "—"
    }

    var body: some View {
        let typeTint = Theme.ruleTypeTint(typeText)
        HStack(alignment: .center, spacing: 6) {
            RoundedRectangle(cornerRadius: 0.75, style: .continuous)
                .fill(isMoved ? Theme.accent : .clear)
                .frame(width: 2, height: 22)
                .accessibilityHidden(true)

            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(isMoved ? Theme.accentForeground : Theme.inkTertiary)
                .frame(width: 12)
                .accessibilityHidden(true)

            Text("\(ordinal)")
                .font(Theme.numeral(10, weight: isMoved ? .semibold : .regular))
                .foregroundStyle(isMoved ? Theme.accentForeground : Theme.inkTertiary)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .frame(width: ordinalWidth, alignment: .trailing)

            VStack(alignment: .leading, spacing: 3) {
                Text(payloadText)
                    .font(.callout)
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.rawText)
                HStack(spacing: 6) {
                    Text(typeText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(typeTint)
                        .fixedSize()
                    Spacer(minLength: 4)
                    if !rule.proxy.isEmpty {
                        Text(rule.proxy)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.policyTint(rule.proxy))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(rule.proxy)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 2) {
                ReorderStepButton(icon: "chevron.up", enabled: canMoveUp, help: "上移一位", action: moveUp)
                ReorderStepButton(icon: "chevron.down", enabled: canMoveDown, help: "下移一位", action: moveDown)
            }
        }
        .padding(.leading, 2)
        .padding(.trailing, 2)
        .padding(.vertical, 6.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: isMoved)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("第 \(ordinal) 条，\(typeText) \(payloadText)，\(rule.proxy)\(isMoved ? "，已移动" : "")")
    }
}

private struct ReorderStepButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var icon: String
    var enabled: Bool
    var help: String
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(!enabled ? Theme.inkTertiary.opacity(0.35)
                                 : hovering ? Theme.accentForeground : Theme.inkSecondary)
                .frame(width: 20, height: 22)
                .background(hovering && enabled ? Theme.inkPrimary.opacity(0.07) : Color.clear, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(PressableStyle(scale: 0.92, pressedOpacity: 0.78))
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .onDisappear { hovering = false }
        .onChange(of: enabled) { if !enabled { hovering = false } }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovering)
        .help(help)
        .accessibilityLabel(help)
    }
}
