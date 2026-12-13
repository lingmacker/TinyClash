import ServiceManagement
import SwiftUI

struct SettingsTab: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var resetToken: Int = 0
    @State private var editingBypass = false
    @State private var runningAction: String?
    @FocusState private var dnsFieldFocused: Bool
    @State private var appliedTunDNSServer = ""
    @FocusState private var portFieldFocused: Bool
    @State private var portText = ""

    var body: some View {
        SubpageOverlayContainer(routeID: editingBypass, isShowingSubpage: editingBypass) {
            root
        } subpage: {
            BypassPage(back: { editingBypass = false })
        }
        .onChange(of: resetToken) {
            editingBypass = false
        }
    }

    private func applyDNSIfNeeded() {
        guard state.tunDNSServer != appliedTunDNSServer else { return }
        appliedTunDNSServer = state.tunDNSServer
        Task { await state.tunSettingsChanged() }
    }

    private func syncPortText() {
        portText = "\(state.activeMixedPort)"
    }

    private func applyPortIfNeeded() {
        let trimmed = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = Int(trimmed) else {
            syncPortText()
            return
        }
        let clamped = AppState.clampedPort(parsed)
        portText = "\(clamped)"
        guard clamped != state.activeMixedPort || state.mixedPortOverride != clamped else { return }
        Task {
            await state.setMixedPort(clamped)
            syncPortText()
        }
    }

    private var root: some View {
        @Bindable var state = state
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                PanelSection(title: "通用") {
                    PanelRow(title: "颜色模式") {
                        AppearancePicker(selection: $state.appearanceMode)
                    }
                    PanelRow(title: "登录时启动") {
                        if state.launchAtLoginNeedsApproval {
                            Button("去允许…") { SMAppService.openSystemSettingsLoginItems() }
                                .buttonStyle(.settingsAction)
                                .help("已注册登录项，需在「系统设置 → 通用 → 登录项」中允许")
                        }
                        Toggle("登录时启动", isOn: Binding(get: { state.launchAtLogin }, set: { state.launchAtLogin = $0 }))
                            .labelsHidden().toggleStyle(.settingsSwitch)
                    }
                    PanelRow(title: "菜单栏显示网速") {
                        Toggle("菜单栏显示网速", isOn: $state.showSpeedInMenuBar).labelsHidden().toggleStyle(.settingsSwitch)
                    }
                    PanelRow(title: "切换标签时返回主页面") {
                        Toggle("切换标签时返回主页面", isOn: $state.resetSubpageOnTabSwitch).labelsHidden().toggleStyle(.settingsSwitch)
                            .help("开启后，切换标签页时自动退出之前进入的二级页面；关闭则保留各标签页的停留位置")
                    }
                    PanelRow(title: "切换节点时断开旧连接") {
                        Toggle("切换节点时断开旧连接", isOn: $state.closeConnectionsOnSwitch).labelsHidden().toggleStyle(.settingsSwitch)
                    }
                    PanelRow(title: "全局快捷键") {
                        Toggle("全局快捷键", isOn: $state.globalHotKeysEnabled).labelsHidden().toggleStyle(.settingsSwitch)
                            .help("⌃⌥⌘S 切换系统代理，⌃⌥⌘T 切换 TUN，⌃⌥⌘M 切换代理模式")
                    }
                    PanelRow(title: "允许局域网连接") {
                        Toggle("允许局域网连接", isOn: Binding(get: { state.runtime?.allowLan ?? false },
                                                 set: { v in Task { await state.setAllowLan(v) } }))
                            .labelsHidden().toggleStyle(.settingsSwitch)
                            .disabled(!state.isRunning)
                    }
                    PanelRow(title: "通过代理更新订阅") {
                        Toggle("通过代理更新订阅", isOn: $state.subscriptionViaProxy).labelsHidden().toggleStyle(.settingsSwitch)
                    }
                    PanelRow(title: "版本更新", divider: false) {
                        HStack(spacing: Theme.Space.s) {
                            Text(state.appVersionText)
                                .font(Theme.numeral(11.5, weight: .regular)).foregroundStyle(Theme.inkSecondary)
                            if let update = state.availableUpdate {
                                Button("下载 v\(update.version)") { NSWorkspace.shared.open(update.htmlURL) }
                                    .buttonStyle(.settingsAction)
                                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
                                    .help("在 GitHub 打开 v\(update.version) 的发布页")
                            }
                            dataAction("检查更新", id: "update", disabled: false) {
                                await state.checkForUpdates()
                            }
                        }
                        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: state.availableUpdate?.version)
                    }
                }

                PanelSection(title: "TUN") {
                    PanelRow(title: "内核授权") {
                        HStack(spacing: Theme.Space.s) {
                            if state.isPrivileged {
                                HStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: 1, style: .continuous).fill(Theme.active).frame(width: 4.5, height: 4.5)
                                    Text("已授权").font(.callout.weight(.medium)).foregroundStyle(Theme.active)
                                }
                                .transition(.opacity)
                                Button("撤销") { Task { await state.revokePrivilege() } }
                                    .buttonStyle(.settingsAction)
                                    .transition(.opacity)
                            } else {
                                Button("授权…") {
                                    Task { if await state.grantPrivilege(), state.isRunning { await state.restartCore() } }
                                }
                                .buttonStyle(.settingsAction)
                                .transition(.opacity)
                            }
                        }
                        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: state.isPrivileged)
                    }
                    PanelRow(title: "协议栈") {
                        Menu {
                            ForEach([("", "跟随配置"), ("mixed", "Mixed"), ("gvisor", "gVisor"), ("system", "System")], id: \.0) { tag, title in
                                Button {
                                    state.tunStack = tag
                                } label: {
                                    if state.tunStack == tag {
                                        Label(title, systemImage: "checkmark")
                                    } else {
                                        Text(title)
                                    }
                                }
                            }
                        } label: {
                            TunStackMenuLabel(title: tunStackTitle(state.tunStack))
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .accessibilityLabel("协议栈，当前 \(tunStackTitle(state.tunStack))")
                    }
                    PanelRow(title: "接管系统 DNS", divider: state.tunSetDNS) {
                        Toggle("接管系统 DNS", isOn: $state.tunSetDNS).labelsHidden().toggleStyle(.settingsSwitch)
                    }
                    if state.tunSetDNS {
                        PanelRow(title: "DNS 服务器", divider: false) {
                            TextField("223.5.5.5", text: $state.tunDNSServer)
                                .panelField()
                                .frame(width: 120)
                                .focused($dnsFieldFocused)
                                .onSubmit { applyDNSIfNeeded() }
                        }
                        .transition(reduceMotion ? .opacity : .offset(y: -4).combined(with: .opacity))
                    }
                }
                .onAppear { appliedTunDNSServer = state.tunDNSServer }
                .onDisappear { applyDNSIfNeeded() }
                .onChange(of: state.isPanelOpen) { if !state.isPanelOpen { applyDNSIfNeeded() } }
                .onChange(of: dnsFieldFocused) { if !dnsFieldFocused { applyDNSIfNeeded() } }
                .onChange(of: state.tunStack) { Task { await state.tunSettingsChanged() } }
                .onChange(of: state.tunSetDNS) { Task { await state.tunSettingsChanged() } }

                PanelSection(title: "系统代理与测速", footer: "修改混合端口后按回车或失焦立即生效，并自动同步系统代理。") {
                    NavRow(title: "绕过代理的地址", icon: "arrow.uturn.right", value: "\(state.bypassList.count) 项") {
                        applyDNSIfNeeded()
                        applyPortIfNeeded()
                        editingBypass = true
                    }
                    PanelRow(title: "混合端口", icon: "number") {
                        TextField("7890", text: $portText)
                            .font(Theme.numeral(12, weight: .regular))
                            .panelField()
                            .frame(width: 72)
                            .focused($portFieldFocused)
                            .onSubmit { applyPortIfNeeded() }
                    }
                    PanelRow(title: "测速地址", icon: "bolt") {
                        TextField("URL", text: $state.delayTestURL).panelField()
                    }
                    PanelRow(title: "测速超时（毫秒）", icon: "timer", divider: false) {
                        TextField("5000", value: $state.delayTimeout, format: .number.grouping(.never))
                            .font(Theme.numeral(12, weight: .regular))
                            .panelField().frame(width: 72)
                    }
                }
                .onAppear { syncPortText() }
                .onDisappear { applyPortIfNeeded() }
                .onChange(of: state.isPanelOpen) { if !state.isPanelOpen { applyPortIfNeeded() } }
                .onChange(of: portFieldFocused) { if !portFieldFocused { applyPortIfNeeded() } }
                .onChange(of: state.runtime?.httpPort) { if !portFieldFocused { syncPortText() } }

                PanelSection(title: "内核与数据") {
                    PanelRow(title: "mihomo", icon: "cpu") {
                        Text(state.coreVersion.isEmpty ? "未安装" : state.coreVersion)
                            .font(Theme.numeral(11.5, weight: .regular)).foregroundStyle(Theme.inkSecondary)
                        Menu {
                            Button("重启内核") { Task { await state.restartCore() } }
                            Button("选择内核文件…") { Task { await state.installCoreFromFile() } }
                            Divider()
                            Button("打开工作目录") {
                                AppPaths.ensure()
                                NSWorkspace.shared.open(AppPaths.base)
                            }
                            Button("打开内核日志") { NSWorkspace.shared.open(AppPaths.coreLog) }
                            Button("mihomo 配置文档") { NSWorkspace.shared.open(URL(string: "https://wiki.metacubex.one/config/")!) }
                        } label: { HoverMenuIcon() }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("内核操作").accessibilityLabel("内核操作")
                    }
                    PanelRow(title: "远程规则集与代理集合", icon: "shippingbox") {
                        dataAction("全部更新", id: "providers", disabled: !state.isRunning || state.busy) {
                            await state.updateAllProviders()
                        }
                    }
                    PanelRow(title: "Geo 数据库", icon: "map") {
                        dataAction("更新", id: "geo", disabled: !state.isRunning || state.busy) {
                            await state.updateGeo()
                        }
                    }
                    PanelRow(title: "DNS 缓存", icon: "arrow.counterclockwise", divider: false) {
                        dataAction("清空", id: "dns", disabled: !state.isRunning) {
                            await state.flushDNSCache()
                        }
                    }
                }
            }
            .padding(14)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: state.tunSetDNS)
        }
    }
}

extension SettingsTab {
    private func tunStackTitle(_ value: String) -> String {
        switch value {
        case "mixed": return "Mixed"
        case "gvisor": return "gVisor"
        case "system": return "System"
        default: return "跟随配置"
        }
    }

    private func dataAction(_ title: String, id: String, disabled: Bool,
                            perform: @escaping () async -> Void) -> some View {
        let running = runningAction == id
        let spinnerTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.80).combined(with: .opacity)
        return Button {
            runningAction = id
            Task {
                await perform()
                if runningAction == id { runningAction = nil }
            }
        } label: {
            Text(title)
                .opacity(running ? 0 : 1)
                .overlay {
                    if running {
                        ProgressView().controlSize(.mini)
                            .transition(spinnerTransition)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: running)
        }
        .buttonStyle(.settingsAction)
        .disabled(disabled || runningAction != nil)
        .accessibilityLabel(running ? "\(title)，进行中" : title)
    }
}

/// 协议栈下拉菜单触发板：与行内设置按钮统一的悬停提亮与简洁切换
private struct TunStackMenuLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    var title: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hovering ? Theme.toolbarHoverForeground : Theme.settingsActionForeground)
                .contentTransition(.opacity)
                .lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle((hovering ? Theme.toolbarHoverForeground : Theme.settingsActionForeground).opacity(0.85))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .frame(width: 120)
        .background(
            shape.fill(Theme.controlFill)
                .overlay(shape.fill(Theme.accent.opacity(hovering ? 0.07 : 0)))
        )
        .overlay(shape.strokeBorder(Theme.accent.opacity(hovering ? 0.65 : 0.42), lineWidth: 0.75))
        .contentShape(shape)
        .onHover { hovering = $0 }
        .onDisappear { hovering = false }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovering)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: title)
    }
}

/// 颜色模式切换：与首页模式轨统一的精密钠金框选块（底层利落滑动，图标稳重不晃动）
private struct AppearancePicker: View {
    @Binding var selection: AppearanceMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        HStack(spacing: 2) {
            ForEach(AppearanceMode.allCases) { mode in
                let selected = mode == selection
                Button { selection = mode } label: {
                    Image(systemName: mode.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? Theme.accentForeground : Theme.inkSecondary)
                        .frame(width: 28, height: 20)
                        .contentShape(innerShape)
                }
                .buttonStyle(PressableStyle(scale: 0.94, pressedOpacity: 0.84))
                .matchedGeometryEffect(id: mode, in: namespace)
                .hoverHighlight(cornerRadius: Theme.Radius.chip, enabled: !selected)
                .help(mode.title)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .background {
            innerShape
                .fill(Theme.selectedSurface)
                .overlay(innerShape.strokeBorder(Theme.accent.opacity(0.45), lineWidth: 0.75))
                .matchedGeometryEffect(id: selection, in: namespace, isSource: false)
                .allowsHitTesting(false)
        }
        .padding(2)
        .background(Theme.inset, in: outerShape)
        .overlay(outerShape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
        .animation(reduceMotion ? nil : Theme.Motion.springRail, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("颜色模式")
    }
}

// MARK: - 绕过地址

private struct BypassPage: View {
    @Environment(AppState.self) private var state
    var back: () -> Void
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            SubpageHeader(title: "绕过代理的地址", back: back) {
                Button("应用") {
                    state.bypassText = draft
                    Task {
                        if state.systemProxyEnabled { await state.setSystemProxy(true) }
                        back()
                    }
                }
                .buttonStyle(.toolbarButton)
                .toolbarAction(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(draft == state.bypassText)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                TextEditor(text: $draft)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(Theme.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .card()
                HStack {
                    Text("每行一个，支持通配符与 CIDR").font(.caption).foregroundStyle(Theme.inkSecondary)
                    Spacer()
                    Button("恢复默认") { draft = SystemProxy.defaultBypass.joined(separator: "\n") }
                        .buttonStyle(.settingsAction)
                }
            }
            .padding(14)
        }
        .onAppear { draft = state.bypassText }
    }
}
