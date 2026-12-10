import SwiftUI

enum PanelTab: String, CaseIterable, Identifiable {
    case home, proxies, profiles, rules, settings
    var id: String { rawValue }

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

struct MenuBarLabel: View {
    @Environment(AppState.self) private var state
    #if TINYCLASH_PREVIEW
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Group {
            if state.showSpeedInMenuBar && state.isRunning {
                Image(nsImage: MenuBarSpeedImage.image(upload: state.upSpeed, download: state.downSpeed,
                                                      active: state.isProxying))
                    .accessibilityLabel("TinyClash，上传 \(Format.speed(state.upSpeed))，下载 \(Format.speed(state.downSpeed))")
                    .help("上传 \(Format.speed(state.upSpeed)) · 下载 \(Format.speed(state.downSpeed))")
            } else {
                Image(state.isProxying ? "MenuBarIcon" : "MenuBarIconIdle")
                    .accessibilityLabel("TinyClash")
            }
        }
        #if TINYCLASH_PREVIEW
        .onAppear {
            if UserDefaults.standard.bool(forKey: "uiPanelPreview") { openWindow(id: "panel-preview") }
        }
        #endif
    }
}

/// 菜单栏面板：TinyClash 的全部界面
struct MenuPanel: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var tab: PanelTab
    /// 访问过的标签页保持挂载，切换标签时不丢失正在编辑的表单和滚动位置
    @State private var visited: Set<PanelTab> = []
    /// 停止内核没有对应的 coreState，用本地标记让按钮在停止过程中也显示转圈
    @State private var stoppingCore = false
    @Namespace private var tabNamespace

    private let initialRules: [RuleItem]
    private let initialOpenGroup: String?
    private let suppressLifecycle: Bool

    init(initialTab: PanelTab? = nil,
         initialRules: [RuleItem] = [],
         initialOpenGroup: String? = nil,
         suppressLifecycle: Bool = false) {
        self.initialRules = initialRules
        self.initialOpenGroup = initialOpenGroup
        self.suppressLifecycle = suppressLifecycle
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
                Rectangle()
                    .fill(Theme.panelBorder)
                    .frame(height: 0.5)
                tabBar
            }
            .background(Theme.shell)

            Rectangle()
                .fill(Theme.strongBorder)
                .frame(height: 0.5)

            if let message = state.errorMessage {
                ErrorBanner(message: message)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }

            ZStack(alignment: .top) {
                ForEach(PanelTab.allCases) { t in
                    if t == tab || visited.contains(t) {
                        tabContent(t)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .opacity(t == tab ? 1 : 0)
                            .animation(
                                reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.18),
                                value: tab
                            )
                            // 隐藏的标签页禁用交互，避免其中的 ⎋ / ↩ 快捷键被触发
                            .disabled(t != tab)
                            .allowsHitTesting(t == tab)
                            .accessibilityHidden(t != tab)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        // 确认框显示时禁用下层内容，避免其中的 ⎋ 返回等快捷键抢先响应
        .disabled(state.confirmation != nil)
        .overlay(alignment: .bottom) {
            ZStack {
                if let toast = state.toast {
                    ToastView(text: toast)
                        .padding(.bottom, 14)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.18), value: state.toast)
        }
        .overlay {
            if let confirmation = state.confirmation {
                ConfirmationOverlay(confirmation: confirmation)
            }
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
            guard !suppressLifecycle else { return }
            state.isPanelOpen = true
            Task { await state.panelDidOpen() }
        }
        .onDisappear {
            guard !suppressLifecycle else { return }
            state.isPanelOpen = false
        }
        .onChange(of: tab) {
            visited.insert(tab)
            state.activeTab = tab
            clearFocus()
            state.confirmation = nil
        }
        .onChange(of: state.addSubscriptionRequest) {
            if state.addSubscriptionRequest != nil { tab = .profiles }
        }
        .onChange(of: state.openGroupRequest) {
            if state.openGroupRequest != nil { tab = .proxies }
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
                tab = t
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
        #endif
    }

    @ViewBuilder private func tabContent(_ t: PanelTab) -> some View {
        switch t {
        case .home: HomeTab()
        case .proxies: ProxiesTab(initialOpenGroup: initialOpenGroup)
        case .profiles: ProfilesTab()
        case .rules: RulesTab(initialRules: initialRules)
        case .settings: SettingsTab()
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

    /// 精密五联导航栏：底部 589 nm 双钠金校准标尺线随选中项平滑滑动
    private var tabBar: some View {
        let activeWash = colorScheme == .dark ? Theme.accent.opacity(0.08) : Theme.selectedSurface.opacity(0.86)
        return HStack(spacing: 0) {
            ForEach(Array(PanelTab.allCases.enumerated()), id: \.element) { i, t in
                let isSelected = tab == t
                Button { tab = t } label: {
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
                    .background(isSelected ? activeWash : .clear)
                    .overlay(alignment: .bottom) {
                        if isSelected {
                            VStack(spacing: 1) {
                                Rectangle()
                                    .fill(Theme.accent.opacity(0.45))
                                    .frame(height: 0.5)
                                Rectangle()
                                    .fill(Theme.accent)
                                    .frame(height: 1.5)
                            }
                            .padding(.horizontal, 10)
                            .matchedGeometryEffect(id: "activeTabRail", in: tabNamespace)
                        }
                    }
                    .contentShape(Rectangle())
                    .hoverHighlight(cornerRadius: 0, enabled: !isSelected)
                }
                .buttonStyle(PressableStyle())
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                .help("\(t.title)（⌘\(i + 1)）")
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86), value: tab)
    }
}

private struct HeaderAction: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    let icon: String
    var size: CGFloat = 11.5
    let tint: Color
    var busy = false
    var pulsing = false
    let action: () -> Void

    var body: some View {
        let highlighted = enabled && hovering
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        Button(action: action) {
            ZStack {
                if busy {
                    ProgressView().controlSize(.mini)
                        .transition(.opacity)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: size, weight: .medium))
                        .foregroundStyle(highlighted ? tint : Theme.inkSecondary)
                        .symbolEffect(.pulse, options: .repeating, isActive: pulsing && !reduceMotion)
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .transition(.opacity)
                }
            }
            .frame(width: 24, height: 24)
            .background(highlighted ? tint.opacity(0.14) : Theme.panel, in: shape)
            .overlay(shape.strokeBorder(highlighted ? tint.opacity(0.42) : Theme.panelBorder, lineWidth: 0.5))
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .opacity(enabled || busy ? 1 : 0.45)
        .onHover { hovering = $0 }
        .onDisappear { hovering = false }
        .onChange(of: enabled) { if !enabled { hovering = false } }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.14), value: busy)
        .animation(.easeOut(duration: 0.14), value: enabled)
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
                .foregroundStyle(enabled ? Theme.inkSecondary : Theme.inkTertiary)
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
            .buttonStyle(PressableStyle())
            .onHover { hovering = $0 }
        }
        .onDisappear {
            hovering = false
            copiedResetTask?.cancel()
            copied = false
        }
        .onChange(of: enabled) { if !enabled { hovering = false } }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: copied)
    }
}

/// 面板内的错误提示：656 nm 光谱深红标尺 + 精密边框
private struct ErrorBanner: View {
    @Environment(AppState.self) private var state
    let message: String
    @State private var expanded = false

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
                .onTapGesture { expanded.toggle() }
            VStack(spacing: 6) {
                Button {
                    state.errorMessage = nil
                } label: { Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold)) }
                    .buttonStyle(.borderless)
                    .help("关闭")
                    .accessibilityLabel("关闭错误提示")
                Button {
                    state.copy(message, message: "已复制错误信息")
                } label: { Image(systemName: "doc.on.doc").font(.system(size: 9.5)) }
                    .buttonStyle(.borderless)
                    .help("复制错误信息")
                    .accessibilityLabel("复制错误信息")
            }
            .foregroundStyle(Theme.inkSecondary)
        }
        .padding(9)
        .background(Theme.failure.opacity(0.11), in: shape)
        .overlay(shape.strokeBorder(Theme.failure.opacity(0.32), lineWidth: 0.5))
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
        .background(Theme.panel, in: shape)
        .overlay(shape.strokeBorder(Theme.strongBorder, lineWidth: 0.75))
        .shadow(color: Color(nsColor: .shadowColor).opacity(0.18), radius: 10, y: 3)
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
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                    Text("返回")
                }
            }
            .buttonStyle(.borderless)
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
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.inkTertiary)
            }
            .contentShape(Rectangle())
            .hoverHighlight(cornerRadius: 0)
        }
        .buttonStyle(.plain)
    }
}
