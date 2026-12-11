import Charts
import SwiftUI

struct HomeTab: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 面板高度固定：放得下时不套滚动视图，流量图吸收剩余空间，正好撑满且没有滚动条；
        // 出现错误横幅等内容放不下时才退回可滚动的版本
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
                .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 9) {
            if state.profiles.isEmpty {
                emptyState
            } else {
                controls
                // 停止后流量面板保留，读数归零、端口显示「—」，避免主页布局随内核启停跳动
                TrafficPanel()
                TopProcessesPanel()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: state.profiles.isEmpty)
    }

    // MARK: - 主开关与路由走廊

    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            // 系统代理采用 589 nm 双钠金发射线，TUN 采用 546 nm 翠绿发射线
            HStack(spacing: Theme.Space.s) {
                ToggleTile(
                    title: "系统代理",
                    icon: "network",
                    isOn: state.isRunning && state.systemProxyEnabled,
                    enabled: state.isRunning,
                    wavelength: Theme.accent,
                    statusTint: Theme.accentForeground,
                    activeFill: Theme.controlFill,
                    doubled: true
                ) {
                    await state.setSystemProxy($0)
                }
                ToggleTile(
                    title: "TUN",
                    icon: "shield.lefthalf.filled",
                    isOn: state.isRunning && state.tunActive,
                    enabled: state.isRunning,
                    wavelength: Theme.active,
                    statusTint: Theme.active,
                    activeFill: Theme.controlFillSecondary,
                    doubled: false
                ) {
                    await state.setTun($0)
                }
            }

            ModePicker(selection: state.currentMode, enabled: state.isRunning) { mode in
                await state.setMode(mode)
            }

            Group {
                switch state.coreState {
                case .running:
                    route
                        .transition(.opacity)
                case .starting, .stopped:
                    if state.displayedRoute != nil {
                        routeCorridorPlate(clickable: false)
                            .transition(.opacity)
                    }
                case .failed(let msg):
                    notice(msg, action: ("重启内核", { Task { await state.restartCore() } }), isError: true)
                        .transition(reduceMotion ? .opacity : .offset(y: -4).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: state.coreState)
        }
    }

    /// 校准出站路由走廊：点击直达主策略组切换节点
    @ViewBuilder private var route: some View {
        if let group = state.primaryGroup {
            Button { state.openGroupRequest = group.name } label: {
                routeCorridorPlate(clickable: true)
                    .hoverHighlight(cornerRadius: Theme.Radius.tile)
            }
            .buttonStyle(PressableStyle())
            .help("在「策略」中打开「\(group.name)」切换节点")
            .accessibilityLabel("当前出站路径：\(state.routeChain.joined(separator: "、"))")
            .accessibilityHint("打开策略组切换节点")
        } else {
            routeCorridorPlate(clickable: false)
        }
    }

    private func routeCorridorPlate(clickable: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        return HStack(spacing: Theme.Space.s) {
            RouteRibbon(compact: true)
            if clickable {
                DrillChevron()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: shape)
        .overlay(shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
        .contentShape(shape)
    }

    private func notice(_ text: String, action: (String, () -> Void)?, isError: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        return HStack(alignment: .top, spacing: Theme.Space.s) {
            if isError {
                EmissionBar(color: Theme.failure, height: 14)
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.failure)
                    .font(.system(size: 11))
                    .padding(.top, 1)
            }
            Text(text)
                .font(.caption)
                .foregroundStyle(isError ? Theme.inkPrimary : Theme.inkSecondary)
                .lineLimit(3)
            Spacer(minLength: Theme.Space.s)
            if let action {
                Button(action.0, action: action.1)
                    .buttonStyle(.settingsAction)
            }
        }
        .padding(9)
        .background(isError ? AnyShapeStyle(Theme.failure.opacity(0.11)) : AnyShapeStyle(Theme.inset), in: shape)
        .overlay(shape.strokeBorder(isError ? Theme.failure.opacity(0.32) : Theme.panelBorder, lineWidth: 0.5))
    }

    private var emptyState: some View {
        VStack(spacing: Theme.Space.m) {
            TinyClashMark()
                .frame(width: 34, height: 34)
                .foregroundStyle(Theme.inkSecondary)
            Text("添加一个配置开始使用")
                .font(.headline)
                .foregroundStyle(Theme.inkPrimary)
            Text("添加订阅链接，或导入 mihomo 官方格式的 YAML 文件")
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
                .multilineTextAlignment(.center)
            HStack(spacing: Theme.Space.s) {
                Button("添加订阅…") { state.addSubscriptionRequest = "" }
                    .buttonStyle(.settingsAction)
                Button("导入配置文件…") { Task { await state.importProfileFromFile() } }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }
}

/// 流量面板单独成视图：每秒更新的速度、连接数和内存只让这一块重算
private struct TrafficPanel: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                SpeedReadout(label: "下载", icon: "arrow.down", value: state.downSpeed, tint: Theme.download, size: 18)
                Spacer()
                SpeedReadout(label: "上传", icon: "arrow.up", value: state.upSpeed, tint: Theme.upload, size: 18)
                    .frame(width: 132, alignment: .leading)
            }
            TrafficChart(points: state.trafficHistory)
                .frame(minHeight: 40, idealHeight: 54, maxHeight: .infinity)
            Rectangle()
                .fill(Theme.panelBorder)
                .frame(height: 0.5)
            HStack(spacing: 0) {
                fact("连接", "\(state.connections.count)")
                fact("内存", Format.bytes(state.memory))
                fact("累计", Format.bytes(state.downloadTotal + state.uploadTotal))
                fact("端口", state.isRunning ? (state.runtime.map { $0.httpPort > 0 ? "\($0.httpPort)" : "—" } ?? "—") : "—")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: shape)
        .overlay(shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.inkSecondary)
            Text(value)
                .font(Theme.numeral(11.5, weight: .medium))
                .foregroundStyle(Theme.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .contentTransition(reduceMotion ? .identity : .numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 当前占用网速最大的四个进程：固定四行高度，避免流量在 0~4 个进程间波动时导致上方图表跳动
private struct TopProcessesPanel: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let maxVisibleCount = 4
    private let speedColumnWidth: CGFloat = 68
    private let rowHeight: CGFloat = 21
    private let rowSpacing: CGFloat = 2

    private var listHeight: CGFloat {
        rowHeight * CGFloat(maxVisibleCount) + rowSpacing * CGFloat(maxVisibleCount - 1)
    }

    var body: some View {
        let items = Array(state.topProcesses.prefix(maxVisibleCount))
        let maxSpeed = max(items.first?.totalSpeed ?? 1, 1)
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("进程网速")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.inkSecondary)
                Spacer(minLength: 4)
                HStack(spacing: 2.5) {
                    Image(systemName: "arrow.down").font(.system(size: 8, weight: .semibold))
                    Text("下载").font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(Theme.download)
                .frame(width: speedColumnWidth, alignment: .trailing)
                HStack(spacing: 2.5) {
                    Image(systemName: "arrow.up").font(.system(size: 8, weight: .semibold))
                    Text("上传").font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(Theme.upload)
                .frame(width: speedColumnWidth, alignment: .trailing)
            }
            .padding(.horizontal, 1)

            Rectangle()
                .fill(Theme.panelBorder)
                .frame(height: 0.5)

            ZStack(alignment: .top) {
                if !state.isRunning {
                    emptyPlaceholder("内核未运行", icon: "pause.circle")
                        .transition(.opacity)
                } else if items.isEmpty {
                    emptyPlaceholder("暂无活跃流量", icon: "arrow.up.arrow.down")
                        .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: rowSpacing) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            row(item: item, rank: index, share: CGFloat(item.totalSpeed) / CGFloat(maxSpeed))
                        }
                    }
                    .frame(height: listHeight, alignment: .top)
                    .transition(.opacity)
                }
            }
            .frame(height: listHeight, alignment: .top)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: !state.isRunning || items.isEmpty)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: shape)
        .overlay(shape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
    }

    private func emptyPlaceholder(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .medium))
            Text(text).font(.caption)
        }
        .foregroundStyle(Theme.inkSecondary)
        .frame(maxWidth: .infinity, minHeight: listHeight, maxHeight: listHeight)
    }

    private func row(item: ProcessTrafficItem, rank: Int, share: CGFloat) -> some View {
        let clampedShare = max(0.06, min(1, share))
        let tickTint: Color = switch rank {
        case 0: Theme.accent
        case 1: Theme.download
        case 2: Theme.active
        default: Theme.inkTertiary
        }
        let gaugeTint: Color = rank == 0 ? Theme.accent : (item.downloadSpeed >= item.uploadSpeed ? Theme.download : Theme.upload)
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)

        return HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 0.5)
                .fill(tickTint)
                .frame(width: 2, height: 10)
            ProcessRowIcon(name: item.name, path: item.processPath)
            Text(item.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            speedText(item.downloadSpeed)
            speedText(item.uploadSpeed)
        }
        .padding(.horizontal, 5)
        .frame(height: rowHeight)
        .overlay(alignment: .bottomLeading) {
            GeometryReader { geo in
                Rectangle()
                    .fill(gaugeTint.opacity(colorScheme == .dark ? 0.58 : 0.48))
                    .frame(width: geo.size.width * clampedShare, height: 1.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .animation(reduceMotion ? nil : Theme.Motion.state, value: clampedShare)
            }
            .allowsHitTesting(false)
        }
        .clipShape(shape)
        .contentShape(shape)
        .hoverHighlight(cornerRadius: Theme.Radius.chip)
        .padding(.horizontal, -4)
        .help(tooltip(for: item))
        .contextMenu {
            Button("复制进程名") { state.copy(item.name, message: "已复制进程名") }
            if let path = item.processPath {
                Button("复制进程路径") { state.copy(path, message: "已复制进程路径") }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.name)，下载 \(Format.speed(item.downloadSpeed))，上传 \(Format.speed(item.uploadSpeed))")
    }

    private func speedText(_ value: Int64) -> some View {
        Text(value > 0 ? Format.speed(value) : "—")
            .font(Theme.numeral(10, weight: value > 0 ? .medium : .regular))
            .foregroundStyle(value > 0 ? Theme.inkPrimary : Theme.inkTertiary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .contentTransition(reduceMotion ? .identity : .numericText())
            .frame(width: speedColumnWidth, alignment: .trailing)
    }

    private func tooltip(for item: ProcessTrafficItem) -> String {
        var lines = [item.name]
        if let path = item.processPath { lines.append(path) }
        lines.append("下载 \(Format.speed(item.downloadSpeed)) · 上传 \(Format.speed(item.uploadSpeed)) · \(item.connectionCount) 个连接")
        return lines.joined(separator: "\n")
    }
}

private struct ProcessRowIcon: View {
    let name: String
    let path: String?

    var body: some View {
        if let image = ProcessIconCache.shared.icon(forName: name, path: path) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: 14, height: 14)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Theme.inset)
                Image(systemName: ProcessIconCache.fallbackSymbol(forName: name, path: path))
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .frame(width: 14, height: 14)
        }
    }
}

/// 三段模式滑轨：凹槽底 + 精密 589 nm 钠金描边选中块，点击即时乐观阻尼滑动并在异步失败时平滑回退
private struct ModePicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace
    var selection: ProxyMode
    var enabled: Bool
    var onSelect: (ProxyMode) async -> Void
    @State private var pending: (token: UUID, mode: ProxyMode)?

    private var displayedSelection: ProxyMode {
        pending?.mode ?? selection
    }

    var body: some View {
        let active = displayedSelection
        let outerShape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        HStack(spacing: 2.5) {
            ForEach(ProxyMode.allCases) { mode in
                let selected = mode == active
                Button {
                    guard mode != active else { return }
                    let token = UUID()
                    pending = (token, mode)
                    Task {
                        await onSelect(mode)
                        if pending?.token == token {
                            pending = nil
                        }
                    }
                } label: {
                    Text(mode.title)
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(
                            !enabled ? (selected ? Theme.inkSecondary : Theme.inkTertiary)
                            : selected ? Theme.accentForeground : Theme.inkSecondary
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .contentShape(innerShape)
                }
                .buttonStyle(PressableStyle(scale: 0.97, pressedOpacity: 0.88))
                .matchedGeometryEffect(id: mode, in: namespace)
                .hoverHighlight(cornerRadius: Theme.Radius.chip, enabled: enabled && !selected)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .background {
            innerShape
                .fill(enabled ? Theme.selectedSurface : Theme.panel)
                .overlay(innerShape.strokeBorder(enabled ? Theme.accent.opacity(0.45) : Theme.panelBorder, lineWidth: enabled ? 0.75 : 0.5))
                .matchedGeometryEffect(id: active, in: namespace, isSource: false)
                .allowsHitTesting(false)
        }
        .padding(2.5)
        .background(Theme.inset, in: outerShape)
        .overlay(outerShape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
        .animation(reduceMotion ? nil : Theme.Motion.springRail, value: active)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: enabled)
        .disabled(!enabled)
        .onChange(of: enabled) { if !enabled { pending = nil } }
    }
}

/// 实时速率光谱图：486 nm 青色下载 + 405 nm 紫罗兰上传 + 589 nm 钠金峰值校准竖标
struct TrafficChart: View {
    var points: [TrafficPoint]

    private var peakPoint: TrafficPoint? {
        guard let best = points.max(by: { $0.down < $1.down }), best.down > 0 else { return nil }
        return best
    }

    var body: some View {
        Chart {
            ForEach(points) { p in
                AreaMark(x: .value("t", p.id), y: .value("速度", p.down), series: .value("方向", "下载"))
                    .foregroundStyle(LinearGradient(colors: [Theme.download.opacity(0.18), Theme.download.opacity(0.01)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("t", p.id), y: .value("速度", p.down), series: .value("方向", "下载"))
                    .foregroundStyle(Theme.download)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("t", p.id), y: .value("速度", p.up), series: .value("方向", "上传"))
                    .foregroundStyle(Theme.upload)
                    .lineStyle(StrokeStyle(lineWidth: 1.3))
                    .interpolationMethod(.monotone)
            }
            if let peak = peakPoint {
                RuleMark(x: .value("t", peak.id))
                    .foregroundStyle(Theme.accent.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
                PointMark(x: .value("t", peak.id), y: .value("速度", peak.down))
                    .symbolSize(24)
                    .foregroundStyle(Theme.panel)
                    .symbol {
                        Circle()
                            .fill(Theme.panel)
                            .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 1.5))
                            .frame(width: 6, height: 6)
                    }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    .foregroundStyle(Theme.chartGridLine)
                AxisValueLabel {
                    if let n = v.as(Int64.self) {
                        Text(Format.compactSpeed(n))
                            .font(Theme.numeral(9.5, weight: .regular))
                            .foregroundStyle(Theme.chartLabel)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .animation(nil, value: points.count)
    }
}
