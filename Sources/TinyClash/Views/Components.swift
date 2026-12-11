import SwiftUI

/// TinyClash 品牌几何标志：阶跃流柱（三枚斜切胶囊 + 脉冲节点）
struct TinyClashMark: Shape {
    private static func transform(in rect: CGRect) -> CGAffineTransform {
        let s = min(rect.width, rect.height)
        let scale = s / 1024.0 * 1.34
        let rad = -24.0 * CGFloat.pi / 180.0
        return CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .rotated(by: rad)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -512, y: -512)
    }

    static func secondaryPath(in rect: CGRect) -> Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 266, y: 346, width: 124, height: 360),
                         cornerSize: CGSize(width: 62, height: 62),
                         transform: transform(in: rect))
        return p
    }

    static func primaryPath(in rect: CGRect) -> Path {
        let t = transform(in: rect)
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 450, y: 226, width: 124, height: 386), cornerSize: CGSize(width: 62, height: 62), transform: t)
        p.addRoundedRect(in: CGRect(x: 634, y: 308, width: 124, height: 332), cornerSize: CGSize(width: 62, height: 62), transform: t)
        return p
    }

    static func pulsePath(in rect: CGRect) -> Path {
        var p = Path()
        p.addEllipse(in: CGRect(x: 450, y: 692, width: 124, height: 124), transform: transform(in: rect))
        return p
    }

    func path(in rect: CGRect) -> Path {
        var p = Self.secondaryPath(in: rect)
        p.addPath(Self.primaryPath(in: rect))
        p.addPath(Self.pulsePath(in: rect))
        return p
    }
}

/// 钻入/返回方向箭头：父级悬停时沿方向轻探 2pt 并提亮，不移动点击热区本身
struct DrillChevron: View {
    @Environment(\.isControlHovered) private var hovered
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var leading: Bool = false
    var size: CGFloat = 9.5
    var inheritForeground: Bool = false

    var body: some View {
        Image(systemName: leading ? "chevron.left" : "chevron.right")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(
                inheritForeground ? AnyShapeStyle(.primary)
                : hovered ? AnyShapeStyle(Theme.inkSecondary) : AnyShapeStyle(Theme.inkTertiary)
            )
            .offset(x: hovered && !reduceMotion ? (leading ? -2 : 2) : 0)
            .animation(reduceMotion ? nil : Theme.Motion.chevronHover, value: hovered)
    }
}

/// 更多操作图标（用于 borderless Menu 的 label）：干净悬停微板与提亮，不放大抖动
struct HoverMenuIcon: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    var systemName: String = "ellipsis.circle"

    var body: some View {
        let active = hovering && isEnabled
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        Image(systemName: systemName)
            .foregroundStyle(
                !isEnabled ? Theme.inkTertiary.opacity(0.55)
                : active ? Theme.inkPrimary : Theme.inkSecondary
            )
            .background {
                shape
                    .fill(Theme.inkPrimary.opacity(active ? 0.09 : 0))
                    .padding(-3)
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
            .onDisappear { hovering = false }
            .onChange(of: isEnabled) { if !isEnabled { hovering = false } }
            .animation(reduceMotion ? nil : Theme.Motion.hover, value: active)
    }
}

/// 子页面呈现语义：列表项钻入用水平推入，工具栏表单/工具页用自下轻浮，避免全应用千篇一律
enum SubpagePresentationStyle: Equatable {
    /// 列表项钻入详情（策略组详情、请求详情、绕过地址、编辑单条规则/规则集）
    case push
    /// 工具栏打开的编辑表单或工具页（添加页、排序、请求日志、节点列表、规则集列表）
    case sheet
}

/// 轻快子页面容器：按语义区分「水平推入」与「轻浮上拉」，底层保留滚动与表单状态并禁用隐藏层快捷键
struct SubpageOverlayContainer<Base: View, Subpage: View, RouteID: Equatable>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var routeID: RouteID
    var isShowingSubpage: Bool
    var style: SubpagePresentationStyle = .push
    @ViewBuilder var base: () -> Base
    @ViewBuilder var subpage: () -> Subpage

    @State private var activeStyle: SubpagePresentationStyle

    init(
        routeID: RouteID,
        isShowingSubpage: Bool,
        style: SubpagePresentationStyle = .push,
        @ViewBuilder base: @escaping () -> Base,
        @ViewBuilder subpage: @escaping () -> Subpage
    ) {
        self.routeID = routeID
        self.isShowingSubpage = isShowingSubpage
        self.style = style
        self.base = base
        self.subpage = subpage
        _activeStyle = State(initialValue: style)
    }

    var body: some View {
        let currentStyle = isShowingSubpage ? style : activeStyle
        ZStack(alignment: .top) {
            base()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .offset(x: (isShowingSubpage && currentStyle == .push && !reduceMotion) ? -18 : 0)
                .opacity(isShowingSubpage ? 0 : 1)
                .disabled(isShowingSubpage)
                .allowsHitTesting(!isShowingSubpage)
                .accessibilityHidden(isShowingSubpage)
                .zIndex(0)

            if isShowingSubpage {
                subpage()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(Theme.canvas)
                    .transition(subpageTransition(for: currentStyle))
                    .zIndex(1)
            }
        }
        .clipped()
        .onChange(of: routeID) {
            if isShowingSubpage { activeStyle = style }
        }
        .animation(containerAnimation(for: currentStyle), value: routeID)
    }

    private func containerAnimation(for resolvedStyle: SubpagePresentationStyle) -> Animation {
        if reduceMotion { return Theme.Motion.reduceFade }
        switch resolvedStyle {
        case .push:
            return isShowingSubpage ? Theme.Motion.push : Theme.Motion.popBack
        case .sheet:
            return isShowingSubpage ? Theme.Motion.sheetIn : Theme.Motion.sheetOut
        }
    }

    private func subpageTransition(for resolvedStyle: SubpagePresentationStyle) -> AnyTransition {
        if reduceMotion { return .opacity }
        switch resolvedStyle {
        case .push:
            return .asymmetric(
                insertion: .offset(x: 36).combined(with: .opacity),
                removal: .offset(x: 28).combined(with: .opacity)
            )
        case .sheet:
            return .asymmetric(
                insertion: .offset(y: 18).combined(with: .opacity),
                removal: .offset(y: 14).combined(with: .opacity)
            )
        }
    }
}

/// 面板左上角精密徽章：哑光炭黑连续体 + 骨白流柱 + 589 nm 钠金脉冲点
struct TinyClashBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var active: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        ZStack {
            shape.fill(
                active
                ? AnyShapeStyle(Color(.sRGB, red: 18 / 255, green: 19 / 255, blue: 18 / 255, opacity: 1))
                : AnyShapeStyle(Theme.inset)
            )
            shape.strokeBorder(
                active ? Color(.sRGB, red: 226 / 255, green: 222 / 255, blue: 211 / 255, opacity: 0.22) : Theme.panelBorder,
                lineWidth: 0.5
            )
            ZStack {
                TinyClashLayerShape(kind: .secondary)
                    .fill(active ? AnyShapeStyle(Color(.sRGB, red: 158 / 255, green: 155 / 255, blue: 146 / 255, opacity: 1))
                                 : AnyShapeStyle(Theme.inkTertiary))
                TinyClashLayerShape(kind: .primary)
                    .fill(active ? AnyShapeStyle(Color(.sRGB, red: 238 / 255, green: 234 / 255, blue: 224 / 255, opacity: 1))
                                 : AnyShapeStyle(Theme.inkSecondary))
                TinyClashLayerShape(kind: .pulse)
                    .fill(active
                          ? AnyShapeStyle(LinearGradient(
                              colors: [Theme.accentHighlight, Theme.brandPulseBottom],
                              startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Theme.inkTertiary))
            }
            .frame(width: 19, height: 19)
        }
        .frame(width: 30, height: 30)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: active)
    }
}

private struct TinyClashLayerShape: Shape {
    enum Kind { case secondary, primary, pulse }
    var kind: Kind

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .secondary: return TinyClashMark.secondaryPath(in: rect)
        case .primary: return TinyClashMark.primaryPath(in: rect)
        case .pulse: return TinyClashMark.pulsePath(in: rect)
        }
    }
}

/// 精密开关板（系统代理 / TUN）：内嵌发射线记号 + 沿发射缝向右展开的光学漫射底 + 完整校准描边
struct ToggleTile: View {
    var title: String
    var icon: String
    var isOn: Bool
    var enabled: Bool = true
    var wavelength: Color = Theme.accent
    var statusTint: Color = Theme.accentForeground
    var activeFill: Color = Theme.controlFill
    var doubled: Bool = true
    var action: (Bool) async -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var working = false

    var body: some View {
        let isActive = isOn && enabled
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        let borderOpacity: Double = colorScheme == .dark ? 0.44 : 0.50
        let washStrength: Double = colorScheme == .dark ? 0.18 : 0.15
        let iconTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.80).combined(with: .opacity)
        Button {
            working = true
            Task {
                await action(!isOn)
                working = false
            }
        } label: {
            HStack(spacing: 9) {
                EmissionBar(color: wavelength, doubled: doubled, height: 26, active: isActive)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(enabled ? Theme.inkPrimary : Theme.inkSecondary)
                        .lineLimit(1)
                    Text(isActive ? "已开启" : "已关闭")
                        .font(.system(size: 10.5, weight: isActive ? .medium : .regular))
                        .foregroundStyle(isActive ? statusTint : (enabled ? Theme.inkSecondary : Theme.inkTertiary))
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 4)
                ZStack {
                    if working {
                        ProgressView().controlSize(.mini)
                            .transition(iconTransition)
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(isActive ? statusTint : Theme.inkTertiary)
                            .transition(iconTransition)
                    }
                }
                .frame(width: 22, height: 22)
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: working)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    shape.fill(Theme.panel)
                    shape.fill(
                        LinearGradient(
                            colors: [wavelength.opacity(washStrength), wavelength.opacity(0.015)],
                            startPoint: .leading,
                            endPoint: UnitPoint(x: 0.72, y: 0.5)
                        )
                    )
                    .opacity(isActive ? 1 : 0)
                }
                .overlay(
                    shape.strokeBorder(
                        isActive ? wavelength.opacity(borderOpacity) : Theme.panelBorder,
                        lineWidth: isActive ? 0.85 : 0.5
                    )
                )
            }
            .contentShape(shape)
            .hoverHighlight(cornerRadius: Theme.Radius.tile, enabled: enabled)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: isActive)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: enabled)
        }
        .buttonStyle(PressableStyle(scale: 0.98, pressedOpacity: 0.88))
        .disabled(!enabled || working)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "已开启" : "已关闭")
    }
}

/// 校准路由走廊：发射基准竖标 → 分组 → 终点节点 · 延迟
struct RouteRibbon: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var compact = false

    private struct RouteSnapshot: Equatable {
        var mode: ProxyMode
        var chain: [String]
        var running: Bool
        var delay: Int?
    }

    var body: some View {
        let route = state.displayedRoute
        let chain = route?.chain ?? []
        let running = state.isRunning
        let hasLiveRoute = running && (state.currentMode == .direct || !chain.isEmpty)
        let snapshot = RouteSnapshot(mode: state.currentMode, chain: chain, running: running, delay: route?.delay)
        HStack(spacing: compact ? 6 : 7) {
            EmissionBar(
                color: state.currentMode == .direct ? Theme.active : Theme.accent,
                doubled: false,
                height: compact ? 11 : 13,
                active: hasLiveRoute
            )
            if !compact { segment(state.currentMode.title + "模式", systemImage: modeIcon, emphasis: false, active: running) }
            if state.currentMode == .direct {
                if !compact { arrow }
                segment("所有流量直连", systemImage: nil, emphasis: true, direct: running, active: running)
            } else if chain.isEmpty {
                if !compact { arrow }
                Text(state.proxies.isEmpty ? "加载策略组…" : "暂无策略组")
                    .font(font)
                    .foregroundStyle(Theme.inkSecondary)
            } else {
                ForEach(Array(chain.enumerated()), id: \.offset) { i, name in
                    if i > 0 || !compact { arrow }
                    segment(name, systemImage: nil, emphasis: i == chain.count - 1, active: running)
                }
                Spacer(minLength: 4)
                if running {
                    LatencyLabel(ms: route?.delay, size: compact ? 10.5 : 11.5, weight: .medium)
                } else {
                    Text("未生效")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.inkTertiary)
                }
            }
            if state.currentMode == .direct || chain.isEmpty {
                Spacer(minLength: 0)
            }
        }
        .lineLimit(1)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: snapshot)
        .help(compact ? "" : "当前出站路径：从主策略组（\(state.primaryGroup?.name ?? "—")）解析到最终节点")
    }

    private var font: Font { compact ? .system(size: 11.5) : .callout }

    private var modeIcon: String {
        switch state.currentMode {
        case .rule: return "arrow.triangle.branch"
        case .global: return "globe"
        case .direct: return "arrow.right"
        }
    }

    private var arrow: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: compact ? 8 : 9, weight: .semibold))
            .foregroundStyle(Theme.inkTertiary)
    }

    @ViewBuilder
    private func segment(_ text: String, systemImage: String?, emphasis: Bool, direct: Bool = false, active: Bool = true) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
            }
            Text(text)
                .font(emphasis ? font.weight(.semibold) : font)
                .layoutPriority(emphasis ? 1 : 0)
        }
        .foregroundStyle(!active ? Theme.inkSecondary : direct ? Theme.active : emphasis ? Theme.inkPrimary : Theme.inkSecondary)
        .padding(.horizontal, emphasis ? (compact ? 6 : 8) : (compact ? 2 : 6))
        .padding(.vertical, emphasis ? (compact ? 2.5 : 3.5) : (compact ? 1 : 3))
        .background {
            if emphasis {
                shape.fill(active ? Theme.selectedSurface : Theme.inset)
                    .overlay(shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
            } else if !compact {
                shape.fill(Theme.inset)
            }
        }
        .truncationMode(.middle)
        .layoutPriority(emphasis ? 1 : 0)
    }
}

struct PanelConfirmation: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var confirmTitle: String
    var destructive: Bool = true
    var action: @MainActor () -> Void
}

/// 面板内确认框：哑光连续体板 + 精密描边 + 阻尼进退场；破坏性操作无回车快捷键
struct ConfirmationOverlay: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let confirmation: PanelConfirmation?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
        let btnShape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        ZStack {
            if confirmation != nil {
                Theme.canvas.opacity(0.78)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { state.confirmation = nil }
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            if let confirmation {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    HStack(spacing: 8) {
                        EmissionBar(color: confirmation.destructive ? Theme.failure : Theme.accent,
                                    doubled: !confirmation.destructive, height: 15)
                        Text(confirmation.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Theme.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(confirmation.message)
                        .font(.callout)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    HStack(spacing: Theme.Space.s) {
                        Button { state.confirmation = nil } label: {
                            Text("取消")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Theme.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6.5)
                                .background(Theme.inset, in: btnShape)
                                .overlay(btnShape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
                                .contentShape(btnShape)
                                .hoverHighlight(cornerRadius: Theme.Radius.tile)
                        }
                        .buttonStyle(PressableStyle())
                        .keyboardShortcut(.cancelAction)

                        Button(role: confirmation.destructive ? .destructive : nil) {
                            state.confirmation = nil
                            confirmation.action()
                        } label: {
                            let tint = confirmation.destructive ? Theme.failure : Theme.accentForeground
                            Text(confirmation.confirmTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(tint)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6.5)
                                .background(tint.opacity(0.12), in: btnShape)
                                .overlay(btnShape.strokeBorder(tint.opacity(0.45), lineWidth: 0.75))
                                .contentShape(btnShape)
                                .hoverHighlight(cornerRadius: Theme.Radius.tile)
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(.top, 4)
                }
                .padding(Theme.Space.l)
                .frame(width: 294)
                .background(
                    shape
                        .fill(Theme.panel)
                        .shadow(color: Color(nsColor: .shadowColor).opacity(0.22), radius: 16, y: 6)
                )
                .overlay(shape.strokeBorder(Theme.strongBorder, lineWidth: 0.75))
                .id(confirmation.id)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .scale(scale: 0.96).combined(with: .opacity),
                            removal: .scale(scale: 0.97).combined(with: .opacity)
                        )
                )
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
            }
        }
        .animation(
            reduceMotion
                ? Theme.Motion.reduceFade
                : (confirmation != nil ? Theme.Motion.overlayIn : Theme.Motion.exit),
            value: confirmation?.id
        )
    }
}

/// 状态指示徽章：精密方形光谱记号 + 清晰状态文本
struct StatusBadge: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        let isLive = state.isProxying && !state.restarting && !state.quitting
        let badgeKey = "\(text)-\(isLive)"
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(color)
                .frame(width: 4.5, height: 4.5)
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .contentTransition(.opacity)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6.5)
        .frame(height: 17)
        .background(isLive ? Theme.statusActiveFill : color.opacity(0.11), in: shape)
        .overlay(shape.strokeBorder(color.opacity(isLive ? 0.28 : 0.24), lineWidth: 0.5))
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: badgeKey)
    }

    private var text: String {
        if state.quitting { return "关闭中" }
        if state.restarting { return "重启中" }
        switch state.coreState {
        case .running: return state.isProxying ? "运行中" : "未接管流量"
        case .starting: return "启动中"
        case .stopped: return "已停止"
        case .failed: return "内核异常"
        }
    }

    private var color: Color {
        if state.quitting { return Theme.inkSecondary }
        if state.restarting { return Theme.warningText }
        switch state.coreState {
        case .running: return state.isProxying ? Theme.statusActive : Theme.inkSecondary
        case .starting: return Theme.warningText
        case .stopped: return Theme.failure
        case .failed: return Theme.failure
        }
    }
}

/// 上下行速度读数：左侧 26pt 光谱结构竖标框定标签与大号等宽制表数字
struct SpeedReadout: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var label: String
    var icon: String
    var value: Int64
    var tint: Color
    var size: CGFloat = 19

    var body: some View {
        HStack(alignment: .center, spacing: 7) {
            EmissionBar(color: tint, doubled: false, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3.5) {
                    Image(systemName: icon)
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(label)
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(tint)
                Text(Format.speed(value))
                    .font(Theme.numeral(size, weight: .semibold))
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .contentTransition(reduceMotion ? .identity : .numericText())
            }
        }
    }
}

/// 精密搜索框：凹槽井底 + 0.5pt 矿灰框线 + 聚焦钠金微亮 + 内联清除按钮
struct PanelSearchField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    var placeholder: String
    @Binding var text: String
    var accessibilityLabel: String? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        let hasText = !text.isEmpty
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isFocused ? Theme.accentForeground : Theme.inkTertiary)
            TextField(text: $text, prompt: Text(placeholder).foregroundStyle(Theme.inkTertiary)) {
                Text(accessibilityLabel ?? placeholder)
            }
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Theme.inkPrimary)
            .focused($isFocused)
            .accessibilityLabel(accessibilityLabel ?? placeholder)
            if hasText {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                }
                .buttonStyle(.iconAction)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.75).combined(with: .opacity))
                .help("清空搜索")
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(Theme.inset, in: shape)
        .overlay(
            shape.strokeBorder(
                isFocused ? Theme.accent.opacity(0.45) : Theme.panelBorder,
                lineWidth: isFocused ? 0.75 : 0.5
            )
        )
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.hover, value: isFocused)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: hasText)
    }
}
