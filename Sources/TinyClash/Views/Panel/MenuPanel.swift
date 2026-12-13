import SwiftUI

enum PanelTab: String, CaseIterable, Identifiable {
    case home, proxies, profiles, rules, settings
    var id: String { rawValue }

    var index: Int {
        switch self {
        case .home: return 0
        case .proxies: return 1
        case .profiles: return 2
        case .rules: return 3
        case .settings: return 4
        }
    }

    var title: String {
        switch self {
        case .home: return "首页"
        case .proxies: return "策略"
        case .profiles: return "配置"
        case .rules: return "规则"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .home: return "gauge.with.dots.needle.33percent"
        case .proxies: return "globe.asia.australia"
        case .profiles: return "doc.text"
        case .rules: return "list.bullet.rectangle"
        case .settings: return "gearshape"
        }
    }
}

enum PanelMetrics {
    static let width: CGFloat = 360
    static let height: CGFloat = 560
    /// 表单里下拉列表与整行输入框的统一宽度，同一卡片内左右边缘对齐
    static let fieldWidth: CGFloat = 160
}

/// 菜单栏面板：TinyClash 的全部界面
struct MenuPanel: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var tab: PanelTab
    /// 导航方向（+1 向右切页，-1 向左切页），用于首次挂载标签页时的轻微横向淡入
    @State private var tabDirection: Int = 1
    /// 访问过的标签页保持挂载以保持主列表滚动位置；切换标签时通过重置令牌回到各标签主内容
    @State private var visited: Set<PanelTab> = []
    @State private var tabResetTokens: [PanelTab: Int] = [:]
    @State private var pendingResetTasks: [PanelTab: Task<Void, Never>] = [:]
    /// 停止内核没有对应的 coreState，用本地标记让按钮在停止过程中也显示转圈
    @State private var stoppingCore = false
    @Namespace private var tabNamespace

    private let initialRules: [RuleItem]
    private let initialOpenGroup: String?
    private let suppressLifecycle: Bool
    private let onHeaderDragChanged: (() -> Void)?
    private let onHeaderDragEnded: (() -> Void)?

    init(initialTab: PanelTab? = nil,
         initialRules: [RuleItem] = [],
         initialOpenGroup: String? = nil,
         suppressLifecycle: Bool = false,
         onHeaderDragChanged: (() -> Void)? = nil,
         onHeaderDragEnded: (() -> Void)? = nil) {
        self.initialRules = initialRules
        self.initialOpenGroup = initialOpenGroup
        self.suppressLifecycle = suppressLifecycle
        self.onHeaderDragChanged = onHeaderDragChanged
        self.onHeaderDragEnded = onHeaderDragEnded
        if let initialTab {
            _tab = State(initialValue: initialTab)
        } else {
            #if TINYCLASH_PREVIEW
            _tab = State(initialValue: PanelTab(rawValue: UserDefaults.standard.string(forKey: "uiTab") ?? "") ?? .home)
            #else
            _tab = State(initialValue: .home)
            #endif
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 14)
                    .padding(.top, 11)
                    .padding(.bottom, 9)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 3)
                            .onChanged { _ in onHeaderDragChanged?() }
                            .onEnded { _ in onHeaderDragEnded?() },
                        including: state.isPanelPinned && onHeaderDragChanged != nil ? .all : .subviews
                    )
                Rectangle()
                    .fill(Theme.panelBorder)
                    .frame(height: 0.5)
                tabBar
            }
            .background(Theme.shell)

            Rectangle()
                .fill(Theme.strongBorder)
                .frame(height: 0.5)

            Group {
                if let message = state.errorMessage {
                    ErrorBanner(message: message)
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .offset(y: -8).combined(with: .opacity),
                                    removal: .opacity
                                )
                        )
                }
            }
            .clipped()
            .animation(
                reduceMotion
                    ? Theme.Motion.reduceFade
                    : (state.errorMessage != nil ? Theme.Motion.state : Theme.Motion.exit),
                value: state.errorMessage != nil
            )

            ZStack(alignment: .top) {
                ForEach(PanelTab.allCases) { t in
                    if t == tab || visited.contains(t) {
                        let isSelected = t == tab
                        let hiddenOffset: CGFloat = reduceMotion ? 0 : (t.index < tab.index ? -10 : 10)
                        tabContent(t)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .offset(x: isSelected ? 0 : hiddenOffset)
                            .opacity(isSelected ? 1 : 0)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .offset(x: CGFloat(tabDirection) * 10).combined(with: .opacity)
                            )
                            .zIndex(isSelected ? 1 : 0)
                            // 隐藏的标签页禁用交互，避免其中的 ⎋ / ↩ 快捷键被触发
                            .disabled(!isSelected)
                            .allowsHitTesting(isSelected)
                            .accessibilityHidden(!isSelected)
                    }
                }
            }
            .clipped()
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.tabSwitch, value: tab)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        // 确认框显示时禁用下层内容，避免其中的 ⎋ 返回等快捷键抢先响应
        .disabled(state.confirmation != nil)
        .overlay(alignment: .bottom) {
            ZStack {
                if let toast = state.toast {
                    ToastView(text: toast)
                        .padding(.bottom, 14)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .offset(y: 10).combined(with: .opacity),
                                    removal: .offset(y: 4).combined(with: .opacity)
                                )
                        )
                }
            }
            .animation(
                reduceMotion
                    ? Theme.Motion.reduceFade
                    : (state.toast != nil ? Theme.Motion.overlayIn : Theme.Motion.exit),
                value: state.toast
            )
        }
        .overlay {
            ConfirmationOverlay(confirmation: state.confirmation)
        }
        .frame(width: PanelMetrics.width, height: PanelMetrics.height)
        .foregroundStyle(Theme.inkPrimary)
        .background(Theme.canvas.ignoresSafeArea())
        .accentColor(Theme.accent)
        .tint(Theme.accent)
        .environment(\.controlActiveState, .key)
        .onAppear {
            clearFocus()
            visited.insert(tab)
            state.activeTab = tab
            if state.addSubscriptionRequest != nil { selectTab(.profiles, resetSubpages: false) }
            guard !suppressLifecycle else { return }
            state.isPanelOpen = true
            Task { await state.panelDidOpen() }
        }
        .onDisappear {
            pendingResetTasks.values.forEach { $0.cancel() }
            pendingResetTasks.removeAll()
            guard !suppressLifecycle else { return }
            state.isPanelOpen = false
        }
        .onChange(of: state.isPanelOpen) {
            if state.isPanelOpen { clearFocus() }
        }
        .onChange(of: tab) {
            visited.insert(tab)
            state.activeTab = tab
            clearFocus()
            state.confirmation = nil
        }
        .onChange(of: state.addSubscriptionRequest) {
            if state.addSubscriptionRequest != nil { selectTab(.profiles, resetSubpages: false) }
        }
        .onChange(of: state.openGroupRequest) {
            if state.openGroupRequest != nil { selectTab(.proxies, resetSubpages: false) }
        }
        #if TINYCLASH_PREVIEW
        .task {
            guard UserDefaults.standard.bool(forKey: "uiConfirmDemo") else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            state.confirm("删除这条规则？", message: "RULE-SET,telegram,美国\n会从当前配置的 YAML 中删除。") {}
        }
        .task {
            guard UserDefaults.standard.bool(forKey: "uiCycleTabs") else { return }
            while !Task.isCancelled && (!state.isRunning || state.visibleGroups.isEmpty) {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            guard !Task.isCancelled else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            await state.testGroups(state.visibleGroups.map(\.name))
            NSLog("TinyClash uiCycleTabs: start")
            for t in PanelTab.allCases {
                selectTab(t)
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
        #endif
    }

    private func bumpResetToken(for target: PanelTab) {
        tabResetTokens[target, default: 0] &+= 1
    }

    private func selectTab(_ target: PanelTab, resetSubpages: Bool? = nil) {
        let shouldResetOnSwitch = resetSubpages ?? state.resetSubpageOnTabSwitch
        pendingResetTasks[target]?.cancel()
        pendingResetTasks[target] = nil

        if target == tab {
            if resetSubpages ?? true {
                bumpResetToken(for: target)
                clearFocus()
                state.confirmation = nil
            }
            return
        }

        let previous = tab
        if shouldResetOnSwitch {
            bumpResetToken(for: target)
        }
        tabDirection = target.index >= tab.index ? 1 : -1
        tab = target

        pendingResetTasks[previous]?.cancel()
        guard shouldResetOnSwitch else {
            pendingResetTasks[previous] = nil
            return
        }
        pendingResetTasks[previous] = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 260_000_000)
            guard !Task.isCancelled, tab != previous, state.resetSubpageOnTabSwitch else { return }
            bumpResetToken(for: previous)
            pendingResetTasks[previous] = nil
        }
    }

    @ViewBuilder private func tabContent(_ t: PanelTab) -> some View {
        let resetToken = tabResetTokens[t, default: 0]
        switch t {
        case .home: HomeTab()
        case .proxies: ProxiesTab(initialOpenGroup: initialOpenGroup, resetToken: resetToken)
        case .profiles: ProfilesTab(resetToken: resetToken)
        case .rules: RulesTab(initialRules: initialRules, resetToken: resetToken)
        case .settings: SettingsTab(resetToken: resetToken)
        }
    }

    private func clearFocus() {
        DispatchQueue.main.async {
            for w in NSApp.windows where w.firstResponder is NSText { w.makeFirstResponder(nil) }
        }
    }

    private var header: some View {
        let running = state.isRunning
        let toggling = !state.restarting && (state.coreState == .starting || stoppingCore)
        let coreBusy = toggling || state.restarting || state.quitting
        let canCopyProxy = running && (state.runtime?.httpPort ?? 0) > 0
        return HStack(alignment: .center, spacing: 9) {
            TinyClashBadge(active: state.isProxying)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("TinyClash")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.inkPrimary)
                        .lineLimit(1)
                    StatusBadge()
                }
                .frame(height: 17)
                HeaderProxyCopyButton(address: state.localProxyAddress) {
                    state.copyTerminalCommand()
                }
                .frame(height: 13)
                .disabled(!canCopyProxy)
                .help(canCopyProxy ? "复制终端代理命令：\n\(state.terminalProxyCommand)" : "内核未运行")
                .accessibilityLabel("复制代理命令，\(state.localProxyAddress)")
            }
            .frame(height: 30)
            Spacer(minLength: Theme.Space.s)
            HStack(spacing: 5) {
                HeaderAction(
                    icon: state.isPanelPinned ? "pin.fill" : "pin",
                    tint: Theme.accentForeground,
                    active: state.isPanelPinned
                ) {
                    state.isPanelPinned.toggle()
                }
                .keyboardShortcut("p", modifiers: .command)
                .help(state.isPanelPinned ? "取消固定窗口（⌘P）" : "固定窗口（⌘P）\n失焦后不消失，可拖动顶栏移动")
                .accessibilityLabel(state.isPanelPinned ? "取消固定窗口" : "固定窗口")
                .accessibilityAddTraits(state.isPanelPinned ? .isSelected : [])

                HeaderAction(icon: "arrow.clockwise", tint: Theme.accentForeground, busy: state.restarting) {
                    Task { await state.restartCore() }
                }
                .disabled(!running || coreBusy)
                .help("重启")
                .accessibilityLabel(state.restarting ? "正在重启" : "重启")

                HeaderAction(icon: running ? "stop.fill" : "play.fill", size: running ? 11.5 : 11,
                             tint: running ? Theme.warningText : Theme.active, busy: toggling) {
                    Task {
                        if state.isRunning {
                            stoppingCore = true
                            await state.stopCore()
                            stoppingCore = false
                        } else {
                            await state.startCore()
                        }
                    }
                }
                .disabled(coreBusy)
                .help(running ? "停止" : "启动")
                .accessibilityLabel(running ? "停止" : "启动")

                HeaderAction(icon: "power", tint: Theme.failure, pulsing: state.quitting) {
                    NSApp.terminate(nil)
                }
                .disabled(state.quitting)
                .keyboardShortcut("q")
                .help("退出 TinyClash（⌘Q）")
                .accessibilityLabel("退出 TinyClash")
            }
        }
    }

    /// 精密五联导航栏：选中面与底部 589 nm 双钠金校准标尺线置于底层轨道，随选中项平滑滑动且不遮挡文字
    private var tabBar: some View {
        let activeWash = colorScheme == .dark ? Theme.accent.opacity(0.08) : Theme.selectedSurface.opacity(0.86)
        return HStack(spacing: 0) {
            ForEach(Array(PanelTab.allCases.enumerated()), id: \.element) { i, t in
                let isSelected = tab == t
                Button { selectTab(t) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Theme.accentForeground : Theme.inkSecondary)
                            .frame(height: 15)
                        Text(t.title)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Theme.inkPrimary : Theme.inkSecondary)
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.97, pressedOpacity: 0.86))
                .matchedGeometryEffect(id: t, in: tabNamespace)
                .hoverHighlight(cornerRadius: 0, enabled: !isSelected)
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                .help("\(t.title)（⌘\(i + 1)）")
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background {
            Rectangle()
                .fill(activeWash)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 1) {
                        Rectangle()
                            .fill(Theme.accent.opacity(0.45))
                            .frame(height: 0.5)
                        Rectangle()
                            .fill(Theme.accent)
                            .frame(height: 1.5)
                    }
                    .padding(.horizontal, 10)
                }
                .matchedGeometryEffect(id: tab, in: tabNamespace, isSource: false)
                .allowsHitTesting(false)
        }
        .fixedSize(horizontal: false, vertical: true)
        .animation(reduceMotion ? nil : Theme.Motion.springRail, value: tab)
    }
}

private struct HeaderAction: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    let icon: String
    var size: CGFloat = 11.5
    let tint: Color
    var active = false
    var busy = false
    var pulsing = false
    let action: () -> Void

    var body: some View {
        let isHovered = enabled && hovering
        let isActive = enabled && active
        let highlighted = isHovered || isActive
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        let iconTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.80).combined(with: .opacity)
        let hoverFillOpacity: Double = isHovered ? (isActive ? 0.10 : 0.14) : 0
        Button(action: action) {
            ZStack {
                if busy {
                    ProgressView().controlSize(.mini)
                        .transition(iconTransition)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: size, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(highlighted ? tint : Theme.inkSecondary)
                        .symbolEffect(.pulse, options: .repeating, isActive: pulsing && !reduceMotion)
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .transition(iconTransition)
                }
            }
            .frame(width: 24, height: 24)
            .background {
                // 固定底色 + 独立透明度叠层，避免两个动态 NSColor 之间插值导致悬停闪烁
                ZStack {
                    shape.fill(Theme.panel)
                    shape.fill(Theme.controlFill)
                        .opacity(isActive ? 1 : 0)
                    shape.fill(tint)
                        .opacity(hoverFillOpacity)
                }
            }
            .overlay {
                ZStack {
                    shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5)
                        .opacity(highlighted ? 0 : 1)
                    shape.strokeBorder(tint, lineWidth: 0.5)
                        .opacity(!isActive && isHovered ? 0.42 : 0)
                    shape.strokeBorder(Theme.accent, lineWidth: 0.75)
                        .opacity(isActive ? (isHovered ? 0.62 : 0.48) : 0)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle(scale: 0.94, pressedOpacity: 0.82))
        .opacity(enabled || busy ? 1 : 0.45)
        .onHover { hovering = $0 }
        .onDisappear { hovering = false }
        .onChange(of: enabled) { if !enabled { hovering = false } }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovering)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: active)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: busy)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.exit, value: enabled)
    }
}

private struct HeaderProxyCopyButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    @State private var copied = false
    @State private var copiedResetTask: Task<Void, Never>?
    let address: String
    let action: () -> Void

    var body: some View {
        let highlighted = enabled && hovering
        HStack(spacing: 4) {
            Text(address)
                .font(Theme.numeral(10, weight: .regular))
                .foregroundStyle(copied ? Theme.active : (enabled ? Theme.inkSecondary : Theme.inkTertiary))
                .lineLimit(1)
            Button {
                action()
                copied = true
                copiedResetTask?.cancel()
                copiedResetTask = Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    guard !Task.isCancelled else { return }
                    copied = false
                }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(copied ? Theme.active
                                            : highlighted ? Theme.accentForeground
                                                          : Theme.inkTertiary)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .frame(width: 15, height: 13)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.92, pressedOpacity: 0.78))
            .onHover { hovering = $0 }
        }
        .onDisappear {
            hovering = false
            copiedResetTask?.cancel()
            copied = false
        }
        .onChange(of: enabled) { if !enabled { hovering = false } }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovering)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: copied)
    }
}

/// 面板内的错误提示：656 nm 光谱深红标尺 + 精密边框 + 展开与复制反馈
private struct ErrorBanner: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let message: String
    @State private var expanded = false
    @State private var copied = false
    @State private var copiedResetTask: Task<Void, Never>?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        HStack(alignment: .top, spacing: Theme.Space.s) {
            EmissionBar(color: Theme.failure, height: 14)
                .padding(.top, 1)
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.failure)
                .font(.system(size: 11))
                .padding(.top, 1.5)
            Text(message)
                .font(.caption)
                .foregroundStyle(Theme.inkPrimary)
                .lineLimit(expanded ? 12 : 2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onTapGesture {
                    withAnimation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state) {
                        expanded.toggle()
                    }
                }
            VStack(spacing: 6) {
                Button {
                    state.errorMessage = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.iconAction)
                .help("关闭")
                .accessibilityLabel("关闭错误提示")
                Button {
                    state.copy(message, message: "已复制错误信息")
                    copied = true
                    copiedResetTask?.cancel()
                    copiedResetTask = Task {
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        guard !Task.isCancelled else { return }
                        copied = false
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: copied ? .semibold : .regular))
                        .foregroundStyle(copied ? Theme.active : Theme.inkSecondary)
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.iconAction)
                .help("复制错误信息")
                .accessibilityLabel("复制错误信息")
            }
        }
        .padding(9)
        .background(Theme.failure.opacity(0.11), in: shape)
        .overlay(shape.strokeBorder(Theme.failure.opacity(0.32), lineWidth: 0.5))
        .onDisappear { copiedResetTask?.cancel() }
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: copied)
    }
}

/// 面板底部的短暂成功提示，不抢焦点
private struct ToastView: View {
    let text: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        HStack(spacing: 7) {
            EmissionBar(color: Theme.active, height: 12)
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.active)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.inkPrimary)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            shape
                .fill(Theme.panel)
                .shadow(color: Color(nsColor: .shadowColor).opacity(0.18), radius: 10, y: 3)
        )
        .overlay(shape.strokeBorder(Theme.strongBorder, lineWidth: 0.75))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 子页面标题栏：返回 + 居中标题 + 右侧操作
struct SubpageHeader<Trailing: View>: View {
    var title: String
    var back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        CenteredBarLayout(spacing: Theme.Space.s) {
            Button(action: back) {
                HStack(spacing: 3) {
                    DrillChevron(leading: true, size: 10, inheritForeground: true)
                    Text("返回")
                }
            }
            .buttonStyle(.toolbarButton)
            .toolbarAction(prominent: true)
            .keyboardShortcut(.cancelAction)

            Text(title)
                .font(Theme.toolbarFont.weight(.semibold))
                .foregroundStyle(Theme.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: 0) { trailing }
        }
        .font(Theme.toolbarFont)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

extension SubpageHeader where Trailing == EmptyView {
    init(title: String, back: @escaping () -> Void) {
        self.init(title: title, back: back) { EmptyView() }
    }
}

/// 三段式标题栏布局：两侧预留相同空间，长标题截断也不偏离整栏中心
private struct CenteredBarLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let leading = subviews[0].sizeThatFits(.unspecified)
        let trailing = subviews[2].sizeThatFits(.unspecified)
        let titleNatural = subviews[1].sizeThatFits(.unspecified)

        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)

        let sideWidth = max(leading.width, trailing.width)
        let margin = sideWidth > 0 ? sideWidth + spacing : 0
        subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.midY),
                          anchor: .center,
                          proposal: ProposedViewSize(width: max(0, bounds.width - 2 * margin), height: titleNatural.height))
    }
}

/// 面板内一组设置行的容器
struct PanelSection<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.leading, 2)
            }
            VStack(spacing: 0) { content }
                .background(Theme.panel, in: shape)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
            if let footer {
                Text(footer)
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.horizontal, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 设置行：标签在左，控件或数值在右
struct PanelRow<Trailing: View>: View {
    var title: String
    var icon: String?
    var divider = true
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.inkSecondary)
                        .frame(width: 16)
                }
                Text(title)
                    .font(.callout)
                    .foregroundStyle(Theme.inkPrimary)
                Spacer(minLength: Theme.Space.s)
                trailing
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 35)
            if divider {
                Rectangle()
                    .fill(Theme.panelBorder)
                    .frame(height: 0.5)
                    .padding(.leading, icon == nil ? 12 : 37)
            }
        }
    }
}

extension View {
    /// 设置行内下拉列表：统一固定宽度并靠右对齐
    func panelPicker(width: CGFloat = PanelMetrics.fieldWidth) -> some View {
        modifier(PanelPickerModifier(width: width))
    }
}

private struct PanelPickerModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var width: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        let picker = content.labelsHidden()
        Group {
            if #available(macOS 26, *) {
                picker.buttonSizing(.flexible).frame(width: width, alignment: .trailing)
            } else {
                picker.frame(width: width, alignment: .trailing)
            }
        }
        .id(colorScheme)
    }
}

/// 可点击进入子页面的设置行
struct NavRow: View {
    var title: String
    var icon: String?
    var value: String?
    var divider = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            PanelRow(title: title, icon: icon, divider: divider) {
                if let value { Text(value).font(.callout).foregroundStyle(Theme.inkSecondary) }
                DrillChevron()
            }
            .contentShape(Rectangle())
            .hoverHighlight(cornerRadius: 0)
        }
        .buttonStyle(PressableStyle(scale: 0.992, pressedOpacity: 0.88))
    }
}
