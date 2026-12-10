import AppKit
import SwiftUI

/// TinyClash 视觉系统：光谱发射线连续体（Spectral Emission Continuum）
/// 92% 界面沉入炭灰/矿骨连续体，色彩仅作为 405–656 nm 精密校准光谱线承载真实状态与数据。
enum Theme {
    enum Radius {
        static let panel: CGFloat = 6
        static let tile: CGFloat = 4
        /// 设置分组（PanelSection）与规则列表容器
        static let section: CGFloat = 5
        static let chip: CGFloat = 3
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
    }

    private static func adaptive(dark dr: CGFloat, _ dg: CGFloat, _ db: CGFloat,
                                 light lr: CGFloat, _ lg: CGFloat, _ lb: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.isDark ? NSColor(srgbRed: dr / 255, green: dg / 255, blue: db / 255, alpha: 1)
                     : NSColor(srgbRed: lr / 255, green: lg / 255, blue: lb / 255, alpha: 1)
        })
    }

    // MARK: - 连续体表面层（100% 不透明）

    /// 主画布：深色为深炭连续体 #121312，浅色为温润矿骨灰 #ECEAE3
    static let canvas = adaptive(dark: 18, 19, 18, light: 236, 234, 227)

    /// 顶部外壳带（Header + 导航栏）：与画布形成一阶沉稳色阶，锚定全局导航
    static let shell = adaptive(dark: 23, 25, 23, light: 227, 224, 215)

    /// 工作板 / 卡片底面：深色哑光石墨灰 #1A1C1A，浅色未漂白矿白 #F7F6F1
    static let panel = adaptive(dark: 26, 28, 26, light: 247, 246, 241)

    /// 凸起校准选中面（激活标签、当前模式段、路由终点、外观滑块）
    static let selectedSurface = adaptive(dark: 37, 39, 35, light: 253, 252, 249)

    /// 589 nm 钠金微洗底面（开启态系统代理、选中节点卡、设置行内按钮）
    static let controlFill = adaptive(dark: 36, 33, 25, light: 246, 240, 223)

    /// 546 nm 翠绿微洗底面（开启态 TUN 接管板）
    static let controlFillSecondary = adaptive(dark: 24, 35, 29, light: 231, 242, 236)

    /// 凹槽井底（模式轨道、可编辑输入框、未激活徽标、用量轨底）
    static let inset = Color(nsColor: NSColor(name: nil) { a in
        a.isDark ? NSColor(srgbRed: 224 / 255, green: 220 / 255, blue: 210 / 255, alpha: 0.065)
                 : NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 27 / 255, alpha: 0.055)
    })

    /// 精密 0.5pt 矿灰细框线
    static let panelBorder = Color(nsColor: NSColor(name: nil) { a in
        a.isDark ? NSColor(srgbRed: 224 / 255, green: 220 / 255, blue: 210 / 255, alpha: 0.11)
                 : NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 27 / 255, alpha: 0.11)
    })

    /// 结构级分割细线（顶栏底线、工具栏底线、弹窗描边）
    static let strongBorder = Color(nsColor: NSColor(name: nil) { a in
        a.isDark ? NSColor(srgbRed: 224 / 255, green: 220 / 255, blue: 210 / 255, alpha: 0.20)
                 : NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 27 / 255, alpha: 0.18)
    })

    /// 暖骨白 / 炭墨主次字色（与连续体底面同色温呼应）
    static let inkPrimary = adaptive(dark: 234, 230, 220, light: 27, 28, 26)
    static let inkSecondary = adaptive(dark: 154, 151, 142, light: 89, 88, 82)
    static let inkTertiary = adaptive(dark: 108, 105, 98, light: 132, 130, 122)

    static let chartLabel = adaptive(dark: 148, 145, 136, light: 89, 88, 82)
    static let chartGridLine = Color(nsColor: NSColor(name: nil) { a in
        a.isDark ? NSColor(srgbRed: 224 / 255, green: 220 / 255, blue: 210 / 255, alpha: 0.09)
                 : NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 27 / 255, alpha: 0.09)
    })

    // MARK: - 七条校准光谱发射线（405 nm – 656 nm，双外观均 ≥ 4.5:1 对比度）

    /// 589 nm 钠金主校准色（图形轨道、发射线、开关、用量条、选中边框）
    static let accent = adaptive(dark: 226, 188, 82, light: 176, 133, 24)
    /// 589 nm 钠金高光 / 底部渐变端（用于品牌徽章脉冲点）
    static let accentHighlight = Color(.sRGB, red: 240 / 255, green: 211 / 255, blue: 121 / 255, opacity: 1)
    static let brandPulseBottom = Color(.sRGB, red: 201 / 255, green: 157 / 255, blue: 44 / 255, opacity: 1)
    /// 589 nm 钠金文字与小图标色（深浅所有底面与标签均 ≥ 4.5:1）
    static let accentForeground = adaptive(dark: 232, 198, 99, light: 125, 91, 8)
    static let toolbarHoverForeground = adaptive(dark: 243, 216, 130, light: 94, 67, 4)

    /// 设置页开关与行内操作统一沿用 589 nm 钠金体系
    static let settingsControlTint = accent
    static let settingsActionForeground = accentForeground
    static let settingsSwitchOffTrack = Color(nsColor: NSColor(name: nil) { a in
        a.isDark ? NSColor(srgbRed: 224 / 255, green: 220 / 255, blue: 210 / 255, alpha: 0.16)
                 : NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 27 / 255, alpha: 0.16)
    })
    static let switchKnobOn = adaptive(dark: 20, 21, 20, light: 252, 250, 245)
    static let switchKnobOff = adaptive(dark: 196, 192, 181, light: 252, 250, 245)

    /// 546 nm 光谱翠绿：接管状态、TUN 发射线、DIRECT、延迟 < 500 ms
    static let active = adaptive(dark: 92, 196, 134, light: 27, 114, 71)
    static let statusActive = adaptive(dark: 127, 214, 160, light: 20, 91, 55)
    static let statusActiveFill = adaptive(dark: 24, 44, 33, light: 223, 239, 230)

    /// 486 nm 光谱钢青：下载速率曲线、TCP、域名/GEOSITE 规则、自动测速组
    static let download = adaptive(dark: 98, 180, 209, light: 26, 100, 130)

    /// 405 nm 光谱紫罗兰：上传速率曲线、UDP、RULE-SET、故障转移组
    static let upload = adaptive(dark: 167, 146, 220, light: 93, 70, 150)

    /// 436 nm 光谱靛青：IP/GEOIP 规则、负载均衡组、本地规则集
    private static let spectralIndigo = adaptive(dark: 124, 150, 232, light: 56, 81, 163)

    /// 615 nm 光谱琥珀赭：警告（配图标）、重启/启动中、即将到期、500–999 ms 延迟
    static let warning = adaptive(dark: 223, 154, 76, light: 148, 82, 10)
    static let warningText = warning

    /// 656 nm 光谱深红：异常、已停止、超时、≥ 1000 ms 延迟、REJECT、MATCH、内联规则集
    static let failure = adaptive(dark: 230, 115, 110, light: 168, 48, 44)

    /// 细发射线刻度专用色（浅色微提明度以保持 2pt 细线的光学清晰度）
    private static let activeDot = adaptive(dark: 92, 196, 134, light: 34, 148, 91)
    private static let warningDot = adaptive(dark: 223, 154, 76, light: 201, 120, 20)
    private static let failureDot = adaptive(dark: 230, 115, 110, light: 201, 59, 54)

    // MARK: - 语义映射

    static func policyTint(_ policy: String) -> Color {
        switch policy.uppercased() {
        case "DIRECT": return active
        case "REJECT", "REJECT-DROP": return failure
        case "未知策略": return inkSecondary
        default: return inkPrimary
        }
    }

    static func outboundNodeTint(_ node: String) -> Color {
        switch node.uppercased() {
        case "DIRECT": return active
        case "REJECT", "REJECT-DROP": return failure
        case "COMPATIBLE", "PASS", "未知策略": return inkSecondary
        default: return accentForeground
        }
    }

    static func networkTint(_ network: String) -> Color {
        switch network.lowercased() {
        case "tcp": return download
        case "udp": return upload
        default: return inkSecondary
        }
    }

    /// 规则类型按波长映射：域名 486nm 青、IP 436nm 靛、规则集 405nm 紫、兜底 MATCH 656nm 红
    static func ruleTypeTint(_ yamlType: String) -> Color {
        if yamlType.hasPrefix("DOMAIN") || yamlType == "GEOSITE" { return download }
        if yamlType.hasPrefix("IP") || yamlType.hasPrefix("SRC-IP") || yamlType == "GEOIP" { return spectralIndigo }
        if yamlType == "RULE-SET" { return upload }
        if yamlType == "MATCH" { return failure }
        return inkSecondary
    }

    /// 策略组类型：手动为中性默认；自动类按波长分色
    static func groupTypeTint(_ apiType: String) -> Color {
        switch apiType {
        case "Selector": return inkSecondary
        case "URLTest": return download
        case "Fallback": return upload
        case "LoadBalance": return spectralIndigo
        default: return inkSecondary
        }
    }

    /// 规则集来源：远程 486nm 青、本地 436nm 靛、内联 405nm 紫
    static func ruleProviderSourceTint(_ type: String) -> Color {
        switch type {
        case "http": return download
        case "file": return spectralIndigo
        case "inline": return upload
        default: return inkSecondary
        }
    }

    /// 测速阈值：< 500 ms 绿、500–999 ms 琥珀、≥ 1000 ms 或 0（超时）深红
    static func latency(_ ms: Int?) -> Color {
        guard let ms else { return inkSecondary }
        switch ms {
        case 0: return failure
        case ..<500: return active
        case ..<1000: return warning
        default: return failure
        }
    }

    static func latencyDot(_ ms: Int?) -> Color {
        guard let ms else { return inkTertiary }
        switch ms {
        case 0: return failureDot
        case ..<500: return activeDot
        case ..<1000: return warningDot
        default: return failureDot
        }
    }

    static func latencyText(_ ms: Int?) -> String {
        guard let ms else { return "—" }
        return ms > 0 ? "\(ms) ms" : "超时"
    }

    /// 工具栏与子页面顶栏统一字号
    static let toolbarFont: Font = .system(size: 12, weight: .medium)

    /// 实时数据、速度、延迟、端口与规则序号：等宽制表数字
    static func numeral(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced).monospacedDigit()
    }
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}

/// 光谱发射线原子记号：单线或 589 nm 双钠线（不贴外边框，内嵌于校准基线）
struct EmissionBar: View {
    var color: Color
    var doubled: Bool = false
    var height: CGFloat = 14
    var active: Bool = true

    var body: some View {
        HStack(spacing: 1.5) {
            RoundedRectangle(cornerRadius: 0.75, style: .continuous)
                .fill(active ? color : Theme.inkTertiary.opacity(0.32))
                .frame(width: 1.5, height: active ? height : max(6, height * 0.48))
            if doubled {
                RoundedRectangle(cornerRadius: 0.75, style: .continuous)
                    .fill(active ? color.opacity(0.82) : Theme.inkTertiary.opacity(0.20))
                    .frame(width: 1.5, height: active ? height : max(6, height * 0.48))
            }
        }
        .frame(height: height, alignment: .center)
        .accessibilityHidden(true)
    }
}

/// 哑光连续体工作板，0.5pt 精密矿灰描边，零装饰阴影
struct PanelBackground: ViewModifier {
    var padding: CGFloat = Theme.Space.l

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                    .strokeBorder(Theme.panelBorder, lineWidth: 0.5)
            )
    }
}

extension View {
    func panel(padding: CGFloat = Theme.Space.l) -> some View { modifier(PanelBackground(padding: padding)) }

    func toolbarAction(prominent: Bool = false) -> some View {
        modifier(ToolbarActionStyle(prominent: prominent))
    }

    func card(cornerRadius: CGFloat = Theme.Radius.tile) -> some View {
        background(Theme.panel, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.panelBorder, lineWidth: 0.5)
            )
    }

    /// 精密内嵌输入框：凹槽底 + 0.5pt 矿灰框线，与只读数值清晰区分
    func panelField(alignment: TextAlignment = .trailing) -> some View {
        textFieldStyle(.plain)
            .multilineTextAlignment(alignment)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Theme.inset, in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .strokeBorder(Theme.panelBorder, lineWidth: 0.5)
            )
    }

    /// 精密连续体悬停反馈
    func hoverHighlight(cornerRadius: CGFloat = Theme.Radius.panel, enabled: Bool = true) -> some View {
        modifier(HoverHighlight(cornerRadius: cornerRadius, enabled: enabled))
    }
}

struct HoverHighlight: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    var cornerRadius: CGFloat
    var enabled: Bool = true
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.inkPrimary.opacity(hovering && isEnabled && enabled ? 0.045 : 0))
                    .allowsHitTesting(false)
            )
            .onHover { hovering = $0 }
            .onDisappear { hovering = false }
            .onChange(of: isEnabled) { if !isEnabled { hovering = false } }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
    }
}

/// 精密阻尼按压反馈（零弹性晃动，忠于光学仪器阻尼手感）
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.84 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: configuration.isPressed)
    }
}

/// 设置页精密开关：589 nm 钠金轨道 + 高对比机械滑块，不随非激活窗口变灰
struct SettingsSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let trackShape = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
        let knobShape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        trackShape
            .fill(on ? Theme.settingsControlTint : Theme.settingsSwitchOffTrack)
            .overlay(trackShape.strokeBorder(on ? Theme.accent.opacity(0.35) : Theme.panelBorder, lineWidth: 0.5))
            .frame(width: 32, height: 18)
            .overlay(alignment: on ? .trailing : .leading) {
                knobShape
                    .fill(on ? Theme.switchKnobOn : Theme.switchKnobOff)
                    .frame(width: 12, height: 12)
                    .padding(3)
            }
            .contentShape(trackShape)
            .opacity(isEnabled ? 1 : 0.42)
            .onTapGesture { if isEnabled { configuration.isOn.toggle() } }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: on)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
    }
}

extension ToggleStyle where Self == SettingsSwitchStyle {
    static var settingsSwitch: SettingsSwitchStyle { SettingsSwitchStyle() }
}

/// 设置页行内操作按钮：钠金微洗底 + 0.75pt 校准框线 + 高对比钠金字
struct SettingsActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isEnabled ? AnyShapeStyle(Theme.settingsActionForeground) : AnyShapeStyle(Theme.inkTertiary))
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(
                shape.fill(isEnabled ? AnyShapeStyle(Theme.controlFill) : AnyShapeStyle(Theme.inset))
                    .overlay(
                        shape.fill(Theme.accent.opacity(isEnabled && configuration.isPressed ? 0.14 : 0))
                    )
                    .overlay(
                        shape.strokeBorder(isEnabled ? Theme.accent.opacity(0.42) : Theme.panelBorder, lineWidth: 0.75)
                    )
            )
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == SettingsActionStyle {
    static var settingsAction: SettingsActionStyle { SettingsActionStyle() }
}

struct ToolbarActionStyle: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    var prominent: Bool

    func body(content: Content) -> some View {
        content
            .labelStyle(.titleAndIcon)
            .foregroundStyle(!isEnabled ? AnyShapeStyle(Theme.inkTertiary)
                             : hovering ? AnyShapeStyle(Theme.toolbarHoverForeground)
                             : prominent ? AnyShapeStyle(Theme.accentForeground) : AnyShapeStyle(Theme.inkPrimary))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onDisappear { hovering = false }
            .onChange(of: isEnabled) { if !isEnabled { hovering = false } }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isEnabled)
    }
}

/// 列表区域加载占位
struct LoadingHint: View {
    var text: String
    var body: some View {
        VStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).font(.caption).foregroundStyle(Theme.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 精密标签：3pt 切角微板 + 细框线（警示标签配图标）
struct Tag: View {
    @Environment(\.colorScheme) private var colorScheme
    var text: String
    var tint: Color = Theme.inkSecondary
    var icon: String? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        HStack(spacing: 3.5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 8.5, weight: .semibold))
            }
            Text(text)
        }
        .font(.system(size: 10, weight: .medium))
        .lineLimit(1)
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(tint.opacity(colorScheme == .dark ? 0.12 : 0.10), in: shape)
        .overlay(shape.strokeBorder(tint.opacity(colorScheme == .dark ? 0.24 : 0.22), lineWidth: 0.5))
        .fixedSize()
    }
}

/// 延迟读数：精密方形光谱记号 + 紧凑等宽数字与单位
struct LatencyLabel: View {
    var ms: Int?
    var size: CGFloat = 10.5
    var weight: Font.Weight = .medium
    var placeholder: String? = nil

    var body: some View {
        if let ms {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(Theme.latencyDot(ms))
                    .frame(width: 4.5, height: 4.5)
                if ms > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                        Text("\(ms)")
                            .font(Theme.numeral(size, weight: weight))
                        Text("ms")
                            .font(.system(size: max(9, size - 1), weight: weight))
                    }
                    .foregroundStyle(Theme.latency(ms))
                } else {
                    Text("超时")
                        .font(.system(size: size, weight: weight))
                        .foregroundStyle(Theme.latency(ms))
                }
            }
            .fixedSize()
        } else if let placeholder {
            Text(placeholder)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(Theme.inkTertiary)
        }
    }
}
