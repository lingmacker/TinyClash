import AppKit
import Foundation
import Network
import Observation
import ServiceManagement
import UserNotifications

enum CoreState: Equatable {
    case stopped, starting, running, failed(String)

    var label: String {
        switch self {
        case .stopped: return "已停止"
        case .starting: return "启动中…"
        case .running: return "运行中"
        case .failed: return "启动失败"
        }
    }
}

struct TrafficPoint: Identifiable {
    var id: Int
    var up: Int64
    var down: Int64
}

enum ProxyMode: String, CaseIterable, Identifiable {
    case rule, global, direct
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rule: return "规则"
        case .global: return "全局"
        case .direct: return "直连"
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, dark, light
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "黑暗"
        case .light: return "明亮"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        }
    }
}

@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    // MARK: Runtime state

    var coreState: CoreState = .stopped
    /// 停止内核前的出站路径和末端节点延迟，停止及再次启动期间首页继续显示；启动完成后清空
    var stoppedRoute: (chain: [String], delay: Int?)?

    /// 首页显示的出站路径：运行中或重启时用实时数据，停止后到再次启动完成前用停止前的记录
    var displayedRoute: (chain: [String], delay: Int?)? {
        if !isRunning, let stoppedRoute { return stoppedRoute }
        let chain = routeChain
        return chain.isEmpty ? nil : (chain, chain.last.flatMap(delay(of:)))
    }
    var coreVersion = ""
    var runtime: RuntimeConfig?
    var isPrivileged = false
    var errorMessage: String?
    var busy = false

    var upSpeed: Int64 = 0
    var downSpeed: Int64 = 0
    var trafficHistory: [TrafficPoint] = []
    var uploadTotal: Int64 = 0
    var downloadTotal: Int64 = 0
    var memory: Int64 = 0
    var connections: [Connection] = []
    var topProcesses: [ProcessTrafficItem] = []
    var requestLog = RequestLog()
    var hasConnectionSnapshot = false
    var connectionStreamError: String?

    var proxies: [String: ProxyItem] = [:]
    var groupNames: [String] = []
    var testingGroups: Set<String> = []
    var testingProxies: Set<String> = []
    /// 最近一次从内核拉取的 proxy-providers 缓存，供「节点列表」首帧零延迟展示
    @ObservationIgnored private(set) var cachedProxyProviders: [ProviderItem] = []
    /// 「节点列表」完整分组缓存（含离线配置），避免重复读盘和切页卡顿
    @ObservationIgnored private var allNodesCache: (key: AllNodesCacheKey, sections: [NodeSection])?

    struct AllNodesCacheKey: Equatable {
        var running: Bool
        var profileID: UUID?
        var port: Int?
        var revision: Int
        var profileIDs: [UUID]
        var profileUpdatedAts: [Date]
    }

    var profiles: [Profile] = []
    var updatingProfiles: Set<UUID> = []
    var updatingProfileNodes: Set<UUID> = []
    var updatingRuleProviders: Set<String> = []
    /// 后台自动更新失败的原因，显示在配置卡片上，不占用全局错误横幅
    var profileUpdateErrors: [UUID: String] = [:]
    /// 从运行中内核获取到的各配置 proxy-provider 订阅流量与到期信息（按配置 ID 缓存）
    private(set) var providerSubscriptions: [UUID: [ProviderSubscription]] = [:]
    /// 订阅文件与最近一次下载内容不同（在 App 内或外部编辑过），暂停自动更新
    private(set) var locallyModifiedProfiles: Set<UUID> = []
    private(set) var launchAtLoginStatus = SMAppService.mainApp.status
    private var editingProfiles: Set<UUID> = []
    private(set) var profileRevision = 0
    /// 正在重新加载配置或重启内核，顶部状态显示「重启中」
    private(set) var restarting = false
    /// 正在退出（清理系统代理、DNS 并停止内核），顶部状态显示「关闭中」
    private(set) var quitting = false
    /// 面板内的确认框（系统 alert 会让菜单栏面板失去焦点并收起，操作随之丢失）
    var confirmation: PanelConfirmation?
    /// 请求打开「添加订阅」页（来自首页空状态或 clash:// 链接），值为预填的订阅链接
    var addSubscriptionRequest: String?
    /// 请求在「策略」页打开某个策略组（来自首页出站路径），值为分组名
    var openGroupRequest: String?
    /// 面板底部的短暂成功提示（复制、清空缓存、更新完成等），约 2 秒后自动消失
    private(set) var toast: String?
    private var toastToken = UUID()
    var isEditingSelectedProfile: Bool { selectedProfileID.map { editingProfiles.contains($0) } ?? false }
    var canEditSelectedProfile: Bool {
        guard let profile = selectedProfile else { return false }
        return !busy && coreState != .starting && !restarting && !isEditingSelectedProfile && !updatingProfiles.contains(profile.id)
    }

    // MARK: Persisted settings

    private let defaults = UserDefaults.standard

    var selectedProfileID: UUID? {
        didSet {
            defaults.set(selectedProfileID?.uuidString, forKey: "selectedProfileID")
            if oldValue != selectedProfileID {
                requestLog.reset()
                processTrafficTracker.reset()
                topProcesses = []
                connections = []
                hasConnectionSnapshot = false
                connectionStreamError = nil
                connectionStreamID = UUID()
                updateWatchedProfile()
            }
        }
    }
    var systemProxyEnabled: Bool { didSet { defaults.set(systemProxyEnabled, forKey: "systemProxy") } }
    var tunEnabled: Bool { didSet { defaults.set(tunEnabled, forKey: "tun") } }
    /// 用户在 App 中切换过的模式，nil 表示沿用配置文件
    var modeOverride: String? { didSet { defaults.set(modeOverride, forKey: "modeOverride") } }
    var allowLanOverride: Bool? { didSet { defaults.set(allowLanOverride, forKey: "allowLanOverride") } }
    /// 用户在设置中指定的混合端口覆盖，nil 表示沿用配置文件（未配置时回退 fallbackPort）
    var mixedPortOverride: Int? {
        didSet {
            if let port = mixedPortOverride {
                let clamped = Self.clampedPort(port)
                if mixedPortOverride != clamped { mixedPortOverride = clamped }
                defaults.set(clamped, forKey: "mixedPortOverride")
            } else {
                defaults.removeObject(forKey: "mixedPortOverride")
            }
        }
    }
    /// 空字符串表示沿用配置文件中的 tun.stack
    var tunStack: String { didSet { defaults.set(tunStack, forKey: "tunStack") } }
    var tunSetDNS: Bool { didSet { defaults.set(tunSetDNS, forKey: "tunSetDNS") } }
    var tunDNSServer: String { didSet { defaults.set(tunDNSServer, forKey: "tunDNSServer") } }
    var bypassText: String { didSet { defaults.set(bypassText, forKey: "bypass") } }
    var fallbackPort: Int {
        didSet {
            let clamped = Self.clampedPort(fallbackPort)
            if fallbackPort != clamped { fallbackPort = clamped }
            defaults.set(clamped, forKey: "fallbackPort")
        }
    }
    var delayTestURL: String { didSet { defaults.set(delayTestURL, forKey: "delayTestURL") } }
    var delayTimeout: Int {
        didSet {
            let clamped = Self.clampedDelayTimeout(delayTimeout)
            if delayTimeout != clamped { delayTimeout = clamped }
            defaults.set(clamped, forKey: "delayTimeout")
        }
    }
    var showSpeedInMenuBar: Bool {
        didSet {
            defaults.set(showSpeedInMenuBar, forKey: "showSpeed")
            if showSpeedInMenuBar {
                if upSpeed != latestUpSpeed { upSpeed = latestUpSpeed }
                if downSpeed != latestDownSpeed { downSpeed = latestDownSpeed }
            }
        }
    }
    var closeConnectionsOnSwitch: Bool { didSet { defaults.set(closeConnectionsOnSwitch, forKey: "closeConnOnSwitch") } }
    var subscriptionViaProxy: Bool { didSet { defaults.set(subscriptionViaProxy, forKey: "subViaProxy") } }
    var globalHotKeysEnabled: Bool {
        didSet {
            defaults.set(globalHotKeysEnabled, forKey: "globalHotKeys")
            updateGlobalHotKeys()
        }
    }
    var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: "appearanceMode")
            applyAppearance()
        }
    }
    /// 最近一次检查到的新版本（高于当前版本时保留，方便在设置页直接查看或下载）
    private(set) var availableUpdate: ReleaseInfo?

    /// 打包时由 build-app.sh 按 git tag 写入 Info.plist；swift run 未打包或无 tag（0.0.0）时为 nil（开发版）
    var appVersion: String? {
        guard let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return nil }
        let normalized = UpdateChecker.normalizedVersion(v)
        return normalized.isEmpty || normalized == "0.0.0" ? nil : normalized
    }
    var appVersionText: String { appVersion.map { "v\($0)" } ?? "开发版" }

    static func clampedPort(_ port: Int) -> Int {
        min(max(port, 1), 65535)
    }

    static func clampedDelayTimeout(_ timeout: Int) -> Int {
        min(max(timeout, 100), 60000)
    }

    /// 面板当前是否打开可见；默认 true 以兼容预览与首次渲染，关闭面板时置为 false
    var isPanelOpen = true {
        didSet {
            if isPanelOpen && !oldValue {
                syncBufferedMetrics()
            }
        }
    }
    /// 当前选中的标签页；不在首页或面板收起时跳过每秒的图表与内存重绘
    var activeTab: PanelTab = .home {
        didSet {
            if activeTab == .home && oldValue != .home {
                syncBufferedMetrics()
            }
        }
    }

    // MARK: Internals

    let core = CoreManager()
    private let store = ProfileStore()
    private var streams: [StreamClient] = []
    private var connectionStreamID = UUID()
    private var processTrafficTracker = ProcessTrafficTracker()
    private var trafficCounter = 0
    private var rawTrafficHistory: [TrafficPoint] = []
    private var latestUpSpeed: Int64 = 0
    private var latestDownSpeed: Int64 = 0
    private var latestMemory: Int64 = 0
    private var autoUpdateTimer: Timer?
    private var proxyRefreshTask: Task<Void, Never>?
    private var autoUpdateFailures: [UUID: (count: Int, at: Date)] = [:]
    private var crashRestarts = 0
    private var coreStartedAt: Date?
    private var crashRestartTask: Task<Void, Never>?
    private var pathMonitor: NWPathMonitor?
    private var networkChangeTask: Task<Void, Never>?
    private var profileWatcher: ProfileFileWatcher?
    private var profileWatcherRetryTask: Task<Void, Never>?
    private var loadedProfileID: UUID?
    private var loadedProfileHash: String?
    private var attemptedProviderSubFetches: Set<String> = []
    private var providerSubFetchTask: Task<Void, Never>?

    var testAPIOverride: MihomoAPI?
    var api: MihomoAPI? { testAPIOverride ?? core.api }
    var isRunning: Bool { coreState == .running }
    var selectedProfile: Profile? { profiles.first { $0.id == selectedProfileID } }
    /// TUN 开关显示内核的实际状态：配置文件自身开启 TUN 时也如实显示
    var tunActive: Bool { isRunning ? (runtime?.tun?.enable ?? tunEnabled) : tunEnabled }
    var currentMode: ProxyMode { ProxyMode(rawValue: runtime?.mode.lowercased() ?? "rule") ?? .rule }
    var bypassList: [String] {
        bypassText.split(whereSeparator: { $0 == "\n" || $0 == "," }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private init() {
        let d = UserDefaults.standard
        selectedProfileID = d.string(forKey: "selectedProfileID").flatMap(UUID.init)
        systemProxyEnabled = d.bool(forKey: "systemProxy")
        tunEnabled = d.bool(forKey: "tun")
        modeOverride = d.string(forKey: "modeOverride")
        allowLanOverride = d.object(forKey: "allowLanOverride") as? Bool
        mixedPortOverride = (d.object(forKey: "mixedPortOverride") as? Int).map(Self.clampedPort)
        tunStack = d.string(forKey: "tunStack") ?? ""
        tunSetDNS = d.object(forKey: "tunSetDNS") as? Bool ?? true
        tunDNSServer = d.string(forKey: "tunDNSServer") ?? "223.5.5.5"
        bypassText = d.string(forKey: "bypass") ?? SystemProxy.defaultBypass.joined(separator: "\n")
        fallbackPort = Self.clampedPort(d.object(forKey: "fallbackPort") as? Int ?? 7890)
        delayTestURL = d.string(forKey: "delayTestURL") ?? "https://www.gstatic.com/generate_204"
        delayTimeout = Self.clampedDelayTimeout(d.object(forKey: "delayTimeout") as? Int ?? 5000)
        showSpeedInMenuBar = d.object(forKey: "showSpeed") as? Bool ?? true
        closeConnectionsOnSwitch = d.object(forKey: "closeConnOnSwitch") as? Bool ?? true
        subscriptionViaProxy = d.bool(forKey: "subViaProxy")
        globalHotKeysEnabled = d.bool(forKey: "globalHotKeys")
        appearanceMode = AppearanceMode(rawValue: d.string(forKey: "appearanceMode") ?? "") ?? .system
        #if TINYCLASH_PREVIEW
        // 预览截图用 uiAppearance 临时指定外观；init 中赋值不触发 didSet，不会写回用户设置
        if let ui = d.string(forKey: "uiAppearance"), let mode = AppearanceMode(rawValue: ui) { appearanceMode = mode }
        #endif

        core.onUnexpectedExit = { [weak self] status, tail in
            Task { @MainActor in await self?.handleCoreCrash(status: status, log: tail) }
        }
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        applyAppearance()
        AppPaths.ensure()
        // 复制内核、读取版本都会启动子进程，放到后台避免启动时卡住菜单栏
        let core = core
        let (installError, version) = await Task.detached { () -> (String?, String) in
            var installError: String?
            do { try core.installBundledCoreIfNeeded() } catch { installError = error.localizedDescription }
            core.installBundledGeoIfNeeded()
            return (installError, CoreManager.version(of: AppPaths.coreBinary) ?? "")
        }.value
        if let installError { errorMessage = "安装内核失败：\(installError)" }
        isPrivileged = core.isPrivileged
        coreVersion = version
        await recoverFromPreviousCrash()

        profiles = store.reconcileFileNames(store.load())
        loadProviderSubscriptions()
        refreshLocalModifications()
        if selectedProfile == nil { selectedProfileID = profiles.first?.id }
        if selectedProfile != nil { await startCore() }
        startProfileWatcher()

        autoUpdateTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.autoUpdateProfiles() }
        }
        observeSystemEvents()
        updateGlobalHotKeys()
        Task { await autoUpdateProfiles() }
    }

    private func updateGlobalHotKeys() {
        guard globalHotKeysEnabled else { return GlobalHotKeys.unregister() }
        GlobalHotKeys.register { action in
            Task { @MainActor in await AppState.shared.perform(action) }
        }
    }

    private func perform(_ action: GlobalHotKeys.Action) async {
        guard isRunning else { return }
        switch action {
        case .toggleSystemProxy: await setSystemProxy(!systemProxyEnabled)
        case .toggleTun: await setTun(!tunActive)
        case .cycleMode:
            let all = ProxyMode.allCases
            await setMode(all[(all.firstIndex(of: currentMode)! + 1) % all.count])
        }
    }

    /// 处理 `clash://install-config?url=...`（及 `mihomo://`）：预填「添加订阅」页，由用户确认后再下载
    func handleOpenURL(_ url: URL) {
        guard ["clash", "mihomo", "clash-meta"].contains(url.scheme?.lowercased() ?? ""),
              url.host?.lowercased() == "install-config",
              let target = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "url" })?.value,
              let parsed = URL(string: target), ["http", "https"].contains(parsed.scheme?.lowercased() ?? "") else {
            errorMessage = "无法识别的导入链接：\(url.absoluteString)"
            return
        }
        addSubscriptionRequest = target
        notify(title: "TinyClash 收到订阅链接", body: "点击菜单栏图标，确认后添加订阅。")
    }

    /// 睡眠唤醒、网络变化后重新应用系统代理与 DNS，并刷新节点
    private func observeSystemEvents() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AppState.shared.scheduleNetworkResync(after: 3) }
        }
        let monitor = NWPathMonitor()
        var first = true
        monitor.pathUpdateHandler = { _ in
            Task { @MainActor in
                // 启动时的首次回调不是网络变化
                if first { first = false; return }
                AppState.shared.scheduleNetworkResync(after: 2)
            }
        }
        monitor.start(queue: DispatchQueue(label: "TinyClash.network"))
        pathMonitor = monitor
    }

    /// 网络切换时会连续触发多次回调，合并成一次
    private func scheduleNetworkResync(after seconds: Double) {
        networkChangeTask?.cancel()
        networkChangeTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await resyncNetwork()
        }
    }

    private func resyncNetwork() async {
        guard isRunning else { return }
        if systemProxyEnabled, let port = runtime?.httpPort, port > 0 {
            // 新接入的网卡（USB 网卡、热点）还没有代理设置，补上
            let status = await SystemProxy.pointingStatus(toPort: port)
            if !status.other.isEmpty && !status.pointing.isEmpty { await applySystemProxy() }
        }
        if tunActive && tunSetDNS { await overrideDNS() }
        await refreshProxies()
    }

    /// 面板打开时刷新依赖外部状态的显示：系统代理、本地修改、登录项、节点与 Provider 订阅信息
    func panelDidOpen() async {
        refreshLocalModifications()
        refreshLaunchAtLoginStatus()
        await verifySystemProxy()
        if isRunning { await refreshProxies() }
    }

    /// 打开面板时核对系统代理：被其他程序或系统设置改掉时如实显示
    func verifySystemProxy() async {
        guard isRunning, systemProxyEnabled, let port = runtime?.httpPort, port > 0 else { return }
        let status = await SystemProxy.pointingStatus(toPort: port)
        guard isRunning, systemProxyEnabled else { return }
        if status.pointing.isEmpty {
            systemProxyEnabled = false
            defaults.removeObject(forKey: "appliedProxyPort")
            errorMessage = "系统代理已被系统设置或其他程序修改，已关闭「系统代理」开关"
        } else if !status.other.isEmpty {
            await applySystemProxy()
        }
    }

    /// 上次异常退出时可能遗留了系统代理 / DNS 设置
    private func recoverFromPreviousCrash() async {
        let port = defaults.integer(forKey: "appliedProxyPort")
        if port > 0, await SystemProxy.isPointing(toPort: port) {
            try? await SystemProxy.disable()
        }
        defaults.removeObject(forKey: "appliedProxyPort")
        await restoreDNS()
    }

    func shutdown() async {
        quitting = true
        crashRestartTask?.cancel()
        profileWatcherRetryTask?.cancel()
        providerSubFetchTask?.cancel()
        profileWatcher?.stop()
        stopStreams()
        await clearSystemProxy()
        await restoreDNS()
        await core.stop()
        coreState = .stopped
    }

    // MARK: - Core

    func startCore() async {
        guard let profile = selectedProfile else {
            coreState = .stopped
            errorMessage = "请先添加配置"
            return
        }
        guard core.coreInstalled else {
            coreState = .failed("未找到 mihomo 内核")
            errorMessage = "未找到 mihomo 内核，请在设置中选择内核文件"
            return
        }
        stopStreams()
        requestLog.reset()
        coreState = .starting
        isPrivileged = core.isPrivileged
        recordLoadedProfileHash(profile)
        do {
            _ = try await core.start(configPath: try effectiveConfigPath(for: profile))
            coreVersion = (try? await api?.version()) ?? coreVersion
            await applyRuntimeOverrides()
            await refreshProxies()
            coreState = .running
            stoppedRoute = nil
            coreStartedAt = Date()
            startStreams()
            if systemProxyEnabled { await applySystemProxy() }
        } catch {
            coreState = .failed(error.localizedDescription)
            stoppedRoute = nil
            errorMessage = error.localizedDescription
            await clearSystemProxy()
            await restoreDNS()
        }
    }

    func restartCore() async {
        guard !restarting else { return }
        restarting = true
        defer { restarting = false }
        await performRestart()
    }

    /// 实际的重启流程；调用方负责 restarting 标记，热重载失败时可在已置位的情况下直接回退到整进程重启
    private func performRestart() async {
        crashRestartTask?.cancel()
        await clearSystemProxy()
        await restoreDNS()
        await core.stop()
        await startCore()
    }

    /// 重新加载当前配置：优先热重载配置，保留连接与系统代理；失败时再整进程重启
    func applyPendingChanges() async {
        guard !restarting else { return }
        guard isRunning, let api, let profile = selectedProfile else { return await restartCore() }
        restarting = true
        defer { restarting = false }
        recordLoadedProfileHash(profile)
        let oldPort = runtime?.httpPort
        do {
            try await api.reloadConfig(path: try effectiveConfigPath(for: profile))
        } catch {
            return await performRestart()
        }
        guard self.api === api, isRunning else { return }
        await applyRuntimeOverrides()
        await refreshProxies()
        if systemProxyEnabled, runtime?.httpPort != oldPort { await applySystemProxy() }
    }

    func stopCore() async {
        stoppedRoute = displayedRoute
        crashRestartTask?.cancel()
        stopStreams()
        await clearSystemProxy()
        await restoreDNS()
        await core.stop()
        coreState = .stopped
        runtime = nil
        proxies = [:]
        groupNames = []
        cachedProxyProviders = []
        allNodesCache = nil
        connections = []
        upSpeed = 0
        downSpeed = 0
        memory = 0
        latestUpSpeed = 0
        latestDownSpeed = 0
        latestMemory = 0
    }

    private static let crashRestartDelays: [UInt64] = [1, 5, 30]

    private func handleCoreCrash(status: Int32, log: String) async {
        guard coreState == .running || coreState == .starting else { return }
        let wasRunning = coreState == .running
        stopStreams()
        // 内核退出后若保留系统代理会导致断网
        await clearSystemProxy()
        await restoreDNS()
        coreState = .failed("内核意外退出（\(status)）")
        errorMessage = "内核意外退出（状态码 \(status)）\n\(log)"

        // 启动阶段就退出多半是配置问题，重试无意义；稳定运行一分钟以上再崩溃，重新计数
        guard wasRunning else { return }
        if let started = coreStartedAt, Date().timeIntervalSince(started) > 60 { crashRestarts = 0 }
        guard crashRestarts < Self.crashRestartDelays.count else {
            notify(title: "TinyClash 内核已停止", body: "内核多次意外退出，已停止自动重启，流量当前不经过代理。")
            return
        }
        let delay = Self.crashRestartDelays[crashRestarts]
        crashRestarts += 1
        notify(title: "TinyClash 内核意外退出", body: "已暂时关闭系统代理，\(delay) 秒后自动重启内核。")
        crashRestartTask = Task {
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            guard !Task.isCancelled, case .failed = coreState else { return }
            await startCore()
            if isRunning { errorMessage = nil }
        }
    }

    /// 系统通知；未打包运行（swift run）时没有 bundle id，直接跳过
    private func notify(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    /// 应用 App 层面的覆盖项：端口兜底、模式、局域网、TUN、系统代理
    private func applyRuntimeOverrides() async {
        guard let api else { return }
        runtime = try? await api.configs()
        var patch: [String: Any] = [:]
        if let port = Self.effectivePatchMixedPort(runtimePort: runtime?.httpPort ?? 0,
                                                   override: mixedPortOverride,
                                                   fallback: fallbackPort) {
            patch["mixed-port"] = port
        }
        let profileYAML = selectedProfile.flatMap { try? String(contentsOf: $0.fileURL, encoding: .utf8) }
        if let findProcessMode = Self.defaultFindProcessMode(forYAML: profileYAML) {
            patch["find-process-mode"] = findProcessMode
        }
        if let m = modeOverride { patch["mode"] = m }
        if let lan = allowLanOverride { patch["allow-lan"] = lan }
        if !patch.isEmpty {
            do { try await api.patchConfigs(patch) } catch { errorMessage = "应用设置失败：\(error.localizedDescription)" }
        }

        if tunEnabled {
            if core.isPrivileged {
                await applyTun(true)
            } else {
                tunEnabled = false
                errorMessage = "TUN 模式需要先授权内核（设置 → 内核 → 授权）"
            }
        }
        runtime = try? await api.configs()
        // 配置文件自身开启了 TUN：开关如实显示，并按设置接管系统 DNS
        if !tunEnabled, runtime?.tun?.enable == true, tunSetDNS { await overrideDNS() }
    }

    // MARK: - System proxy

    func setSystemProxy(_ on: Bool) async {
        systemProxyEnabled = on
        if on { await applySystemProxy() } else { await clearSystemProxy() }
    }

    private func applySystemProxy() async {
        guard isRunning, let rt = runtime, rt.httpPort > 0 else { return }
        do {
            try await SystemProxy.enable(httpPort: rt.httpPort, socksPort: rt.socksProxyPort, bypass: bypassList)
            defaults.set(rt.httpPort, forKey: "appliedProxyPort")
        } catch {
            systemProxyEnabled = false
            errorMessage = error.localizedDescription
        }
    }

    /// 仅在系统代理仍指向我们的端口时才关闭，避免误关其他软件的设置
    private func clearSystemProxy() async {
        let port = defaults.integer(forKey: "appliedProxyPort")
        guard port > 0 else { return }
        if await SystemProxy.isPointing(toPort: port) {
            try? await SystemProxy.disable()
        }
        defaults.removeObject(forKey: "appliedProxyPort")
    }

    // MARK: - TUN

    /// 协议栈、DNS 设置变化后，TUN 已开启时立即重新下发
    func tunSettingsChanged() async {
        guard isRunning, tunActive else { return }
        if tunEnabled {
            await applyTun(false)
            await applyTun(true)
            runtime = try? await api?.configs()
        } else if tunSetDNS {
            await overrideDNS()
        } else {
            await restoreDNS()
        }
    }

    func setTun(_ on: Bool) async {
        if on && !core.isPrivileged {
            let ok = await grantPrivilege()
            guard ok else { tunEnabled = false; return }
            tunEnabled = true
            // 已运行的内核仍是普通权限，需要以新权限重启
            await restartCore()
            return
        }
        tunEnabled = on
        guard isRunning else { return }
        await applyTun(on)
        runtime = try? await api?.configs()
    }

    private func applyTun(_ on: Bool) async {
        guard let api else { return }
        var tun: [String: Any] = ["enable": on]
        if on && !tunStack.isEmpty { tun["stack"] = tunStack }
        do {
            try await api.patchConfigs(["tun": tun])
        } catch {
            errorMessage = "切换 TUN 失败：\(error.localizedDescription)"
            tunEnabled = false
            return
        }
        if on {
            try? await Task.sleep(nanoseconds: 500_000_000)
            let enabled = (try? await api.configs())?.tun?.enable ?? false
            if !enabled {
                tunEnabled = false
                errorMessage = "TUN 启动失败，请查看日志\n\(CoreManager.tailLog(lines: 5))"
                return
            }
            if tunSetDNS { await overrideDNS() }
        } else {
            await restoreDNS()
        }
    }

    private func overrideDNS() async {
        let servers = tunDNSServer.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
        guard !servers.isEmpty else { return }
        if defaults.data(forKey: "savedDNS") == nil {
            let current = await SystemProxy.currentDNS()
            defaults.set(try? JSONEncoder().encode(current), forKey: "savedDNS")
        }
        do { try await SystemProxy.setDNSAll(servers) } catch { errorMessage = error.localizedDescription }
    }

    private func restoreDNS() async {
        guard let data = defaults.data(forKey: "savedDNS"),
              let saved = try? JSONDecoder().decode([String: [String]].self, from: data) else { return }
        let existing = Set(await SystemProxy.services())
        try? await SystemProxy.setDNS(saved.filter { existing.contains($0.key) })
        defaults.removeObject(forKey: "savedDNS")
    }

    @discardableResult
    func grantPrivilege() async -> Bool {
        let r = await core.grantPrivilege()
        isPrivileged = core.isPrivileged
        if !r.ok && !r.output.contains("-128") { errorMessage = "授权失败：\(r.output)" }
        return isPrivileged
    }

    func revokePrivilege() async {
        if tunEnabled { await setTun(false) }
        let wasRunning = isRunning
        if wasRunning { await stopCore() }
        let r = await core.revokePrivilege()
        isPrivileged = core.isPrivileged
        if !r.ok && !r.output.contains("-128") { errorMessage = "撤销失败：\(r.output)" }
        if wasRunning { await startCore() }
    }

    // MARK: - Mode / LAN

    func setMode(_ mode: ProxyMode) async {
        modeOverride = mode.rawValue
        guard let api else { return }
        do {
            try await api.patchConfigs(["mode": mode.rawValue])
            if closeConnectionsOnSwitch { try? await api.closeAllConnections() }
        } catch { errorMessage = error.localizedDescription }
        runtime = try? await api.configs()
        await refreshProxies()
    }

    func setAllowLan(_ on: Bool) async {
        allowLanOverride = on
        guard let api else { return }
        try? await api.patchConfigs(["allow-lan": on])
        runtime = try? await api.configs()
    }

    var activeMixedPort: Int {
        if let port = runtime?.httpPort, port > 0 { return port }
        return mixedPortOverride ?? fallbackPort
    }

    static func effectivePatchMixedPort(runtimePort: Int, override: Int?, fallback: Int) -> Int? {
        if let override { return clampedPort(override) }
        return runtimePort == 0 ? clampedPort(fallback) : nil
    }

    /// 配置文件未显式设置 `find-process-mode` 时，默认在运行时应用 `always`
    static func defaultFindProcessMode(forYAML yaml: String?) -> String? {
        guard let yaml else { return "always" }
        return ConfigOverlay.hasFindProcessMode(in: yaml) ? nil : "always"
    }

    /// 实时修改混合监听端口：持久化覆盖、热更新运行中的内核，并在开启系统代理时同步更新系统代理端口
    func setMixedPort(_ rawPort: Int) async {
        let port = Self.clampedPort(rawPort)
        let previousOverride = mixedPortOverride
        let previousFallback = fallbackPort
        mixedPortOverride = port
        fallbackPort = port
        guard isRunning, let api else { return }
        let previousPort = runtime?.httpPort ?? 0
        guard port != previousPort else { return }
        do {
            try await api.patchConfigs(["mixed-port": port])
            runtime = try? await api.configs()
            let actualPort = runtime?.httpPort ?? 0
            guard actualPort == port else {
                mixedPortOverride = previousOverride
                fallbackPort = previousFallback
                errorMessage = "修改混合端口为 \(port) 未生效，请检查端口是否被其他程序占用"
                return
            }
            if systemProxyEnabled {
                await applySystemProxy()
            }
            showToast("混合端口已切换为 \(port)")
        } catch {
            mixedPortOverride = previousOverride
            fallbackPort = previousFallback
            errorMessage = "修改混合端口失败：\(error.localizedDescription)"
            runtime = try? await api.configs()
        }
    }

    // MARK: - Proxies

    func refreshProxies() async {
        _ = try? await reloadProxiesAndProviders()
    }

    @discardableResult
    func reloadProxiesAndProviders() async throws -> (providers: [ProviderItem], proxies: [String: ProxyItem]) {
        let settled = Set(freshDelays.keys)
        guard let api else { throw APIError.notRunning }
        async let proxiesTask = api.proxies()
        async let providersTask = api.proxyProviders()
        let rawProxies = try await proxiesTask
        let providers = try await providersTask

        // 合并与排序放在后台线程，避免大量节点时占用主线程
        let merged = await Task.detached { () -> (all: [String: ProxyItem], providerOf: [String: String], names: [String]) in
            var all = rawProxies
            var providerOf: [String: String] = [:]
            for provider in providers {
                for node in provider.proxies ?? [] where all[node.name] == nil {
                    all[node.name] = node
                    providerOf[node.name] = provider.name
                }
            }
            let order = all["GLOBAL"]?.all ?? []
            var names = order.filter { all[$0]?.isGroup == true && all[$0]?.hidden != true }
            // 补上 GLOBAL.all 中未列出的组
            names += all.values.filter { $0.isGroup && $0.hidden != true && $0.name != "GLOBAL" && !names.contains($0.name) }
                .map(\.name).sorted()
            names.append("GLOBAL")
            return (all, providerOf, names)
        }.value

        cachedProxyProviders = providers
        if proxies != merged.all { proxies = merged.all }
        if groupNames != merged.names { groupNames = merged.names }
        nodeProviders = merged.providerOf
        if let profileID = selectedProfileID {
            updateProviderSubscriptions(for: profileID, providers: providers)
        }
        // 请求前已测完的结果内核数据里都有了；请求期间新测完的留到下次刷新
        for name in settled { freshDelays[name] = nil }
        return (providers, merged.all)
    }

    var currentAllNodesCacheKey: AllNodesCacheKey {
        AllNodesCacheKey(
            running: isRunning,
            profileID: selectedProfileID,
            port: api?.port,
            revision: profileRevision,
            profileIDs: profiles.map(\.id),
            profileUpdatedAts: profiles.map(\.updatedAt)
        )
    }

    /// 「节点列表」首帧瞬时数据：优先命中缓存，其次直接用内存中的运行节点，绝不在点击瞬间阻塞主线程
    func initialAllNodeSections() -> (sections: [NodeSection], fromCache: Bool) {
        let key = currentAllNodesCacheKey
        if let cached = allNodesCache, cached.key == key {
            return (cached.sections, true)
        }
        if isRunning, let selected = selectedProfile, !proxies.isEmpty {
            return (ProfileNodes.liveSections(for: selected, providers: cachedProxyProviders, proxies: proxies), false)
        }
        return ([], false)
    }

    func storeAllNodeSections(_ sections: [NodeSection], for key: AllNodesCacheKey) {
        allNodesCache = (key, sections)
    }

    /// 菜单 / 列表中实际展示的组：全局模式只显示 GLOBAL，直连模式不显示
    var visibleGroups: [ProxyItem] {
        switch currentMode {
        case .global: return proxies["GLOBAL"].map { [$0] } ?? []
        case .direct: return []
        case .rule: return groupNames.filter { $0 != "GLOBAL" }.compactMap { proxies[$0] }
        }
    }

    func select(group: String, proxy: String) async {
        guard let api else { return }
        do {
            try await api.select(group: group, proxy: proxy)
            if closeConnectionsOnSwitch { try? await api.closeAllConnections() }
        } catch { errorMessage = "切换节点失败：\(error.localizedDescription)" }
        await refreshProxies()
    }

    func delay(of name: String) -> Int? {
        Self.effectiveDelay(of: name, proxies: proxies, freshDelays: freshDelays)
    }

    static func effectiveDelay(of name: String, proxies: [String: ProxyItem], freshDelays: [String: Int] = [:]) -> Int? {
        if let group = proxies[name], group.isGroup {
            let chain = resolvedChain(from: group, in: proxies)
            if let leaf = chain.last, leaf != name {
                return freshDelays[leaf] ?? proxies[leaf]?.lastDelay ?? freshDelays[name] ?? group.lastDelay
            }
        }
        return freshDelays[name] ?? proxies[name]?.lastDelay
    }

    static let builtinPolicies = ["DIRECT", "REJECT", "REJECT-DROP", "PASS"]

    /// 当前配置中的节点（不含分组与内置策略），按 GLOBAL 中的顺序
    var nodeNames: [String] {
        let builtin = ProfileNodes.builtinProxyTypes
        let order = proxies["GLOBAL"]?.all ?? []
        let isNode = { (n: String) in self.proxies[n].map { !$0.isGroup && !builtin.contains($0.type) } ?? false }
        let ordered = order.filter(isNode)
        let orderedSet = Set(ordered)
        let rest = proxies.keys.filter { isNode($0) && !orderedSet.contains($0) }.sorted()
        return ordered + rest
    }

    /// 当前配置中的策略组名称（不含 GLOBAL）：内核运行时取自内核，否则从 YAML 读取
    var configuredGroupNames: [String] {
        let groups = isRunning
            ? groupNames : selectedProfile.map { store.groupSummaries(in: $0).map(\.name) } ?? []
        return groups.filter { $0 != "GLOBAL" }
    }

    /// 规则可指向的策略：内置策略、分组、节点
    var policyNames: [String] {
        Self.builtinPolicies + configuredGroupNames + nodeNames
    }

    /// 内核未运行时从当前配置 YAML 读取的策略组概览，便于停核时查看、编辑或删除策略组
    func yamlGroupItems() -> [ProxyItem] {
        guard let profile = selectedProfile else { return [] }
        return store.groupSummaries(in: profile).map { summary in
            ProxyItem(name: summary.name, type: summary.apiType, now: nil, all: summary.proxies)
        }
    }

    /// 主策略组：全局模式为 GLOBAL，规则模式为配置中的第一个分组
    var primaryGroup: ProxyItem? {
        switch currentMode {
        case .direct: return nil
        case .global: return proxies["GLOBAL"]
        case .rule: return visibleGroups.first
        }
    }

    /// 从主策略组沿 now 一路解析到最终节点，例如 [Auto, 香港, 香港 ISP 6]
    var routeChain: [String] {
        guard let group = primaryGroup else { return [] }
        return resolvedChain(from: group)
    }

    /// 从任意策略组沿 now 解析到最终节点（含起点），用于卡片显示实际出站
    func resolvedChain(from group: ProxyItem) -> [String] {
        Self.resolvedChain(from: group, in: proxies)
    }

    static func resolvedChain(from group: ProxyItem, in proxies: [String: ProxyItem]) -> [String] {
        var item = group
        var chain = [item.name]
        while let next = item.now, !next.isEmpty, !chain.contains(next), chain.count < 6 {
            chain.append(next)
            guard let n = proxies[next], n.isGroup else { break }
            item = n
        }
        return chain
    }

    func isTestingItem(_ name: String) -> Bool {
        if testingProxies.contains(name) || testingGroups.contains(name) { return true }
        guard let group = proxies[name], group.isGroup else { return false }
        return resolvedChain(from: group).contains { testingProxies.contains($0) || testingGroups.contains($0) }
    }

    /// 是否真的在接管流量（内核运行且开启了系统代理或 TUN）
    var isProxying: Bool { isRunning && (systemProxyEnabled || tunActive) }

    /// 测一个策略组：组内每个节点单独测速，全部节点先标为测速中，结果逐个出现；自动选择组完成后切到延迟最低节点
    func testGroup(_ group: String) async {
        await testGroups([group])
    }

    /// 多个策略组同时测速：所有组先显示测速中，最多 4 个策略组并发，节点探测统一经过并发上限排队
    static let groupTestConcurrency = 4
    private let groupTestLimiter = AsyncLimiter(limit: AppState.groupTestConcurrency)

    func testGroups(_ names: [String]) async {
        guard api != nil else { return }
        var seen = Set<String>()
        let requested = names.filter { !testingGroups.contains($0) && seen.insert($0).inserted }
        guard !requested.isEmpty else { return }
        // URLTest 分组优先启动探测，确保共享节点优先使用自动选择分组自身的 testUrl
        let ordered = requested.filter { proxies[$0]?.isURLTest == true }
            + requested.filter { proxies[$0]?.isURLTest != true }
        let discoveredAutoGroups = ordered.reduce(into: Set<String>()) { acc, name in
            acc.formUnion(Self.probeTargets(forGroup: name, in: proxies, defaultURL: delayTestURL).urlTestGroups)
        }
        let implicitAutoGroups = discoveredAutoGroups.subtracting(ordered).subtracting(testingGroups)
        testingGroups.formUnion(ordered)
        testingGroups.formUnion(implicitAutoGroups)

        let limiter = groupTestLimiter
        var measured: [String: Int] = [:]
        await withTaskGroup(of: [String: Int].self) { group in
            for name in ordered {
                group.addTask {
                    await limiter.acquire()
                    let result = await self.runGroupTest(name)
                    await limiter.release()
                    return result
                }
            }
            for await result in group {
                for (k, v) in result { measured[k] = v }
            }
        }
        testingGroups.subtract(implicitAutoGroups)
        await finishManualDelayTest(
            measuredDelays: measured,
            explicitGroups: Set(ordered).union(discoveredAutoGroups)
        )
    }

    func testProxy(_ name: String, provider: String? = nil, inGroup: String? = nil) async {
        guard api != nil else { return }
        if let item = proxies[name], item.isGroup {
            if item.isURLTest {
                await testGroup(name)
                return
            }
            let chain = resolvedChain(from: item)
            if let autoName = chain.first(where: { proxies[$0]?.isURLTest == true }) {
                await testGroup(autoName)
                return
            }
            if let leaf = chain.last, leaf != name {
                await testProxy(leaf, inGroup: item.name)
                return
            }
        }
        guard !testingProxies.contains(name) else { return }
        let url = inGroup.flatMap { proxies[$0]?.testUrl }.flatMap { $0.isEmpty ? nil : $0 } ?? delayTestURL
        let delay = await probeDelay(name, url: url, provider: provider).value
        flushStagedDelays()
        await finishManualDelayTest(measuredDelays: [name: delay])
    }

    func testNodes(_ names: [String], provider: String? = nil) async {
        guard api != nil, !names.isEmpty else { return }
        let measured = await runNodeBatchTest(names, url: delayTestURL, provider: provider)
        await finishManualDelayTest(measuredDelays: measured)
    }

    /// 同时进行的节点探测上限：组内节点逐个单独测，避免几百个探测同时发出
    static let delayTestConcurrency = 8
    private let delayLimiter = AsyncLimiter(limit: AppState.delayTestConcurrency)
    /// 正在排队或进行中的节点探测；别的组也包含同一节点时直接等它，不重复测
    private var delayProbes: [String: Task<Int, Never>] = [:]
    /// 已测完、但还没随 refreshProxies 拿到内核数据的延迟，让结果逐个显示
    private var freshDelays: [String: Int] = [:]
    /// 批量测速期间缓冲已完成的节点结果，每 80ms 合并写回一次 @Observable 属性，避免 O(N^2) 重绘
    private var stagedDelays: [String: Int] = [:]
    private var stagedFinishedProxies: Set<String> = []
    private var delayFlushTask: Task<Void, Never>?
    /// 来自 proxy-providers 的节点 → 所属 provider，测速要走 provider 的接口
    private var nodeProviders: [String: String] = [:]

    /// 调用方须先把组放进 testingGroups，结束时由这里移除
    private func runGroupTest(_ group: String) async -> [String: Int] {
        let targets = Self.probeTargets(forGroup: group, in: proxies, defaultURL: delayTestURL).targets
        let measured = await runProbeTargets(targets)
        testingGroups.remove(group)
        return measured
    }

    private func runNodeBatchTest(_ names: [String], url: String, provider: String? = nil) async -> [String: Int] {
        var seen = Set<String>()
        let targets = names.filter { seen.insert($0).inserted }.map { (name: $0, url: url) }
        return await runProbeTargets(targets, provider: provider)
    }

    private func runProbeTargets(_ targets: [(name: String, url: String)], provider: String? = nil) async -> [String: Int] {
        let unprobed = targets.map(\.name).filter { delayProbes[$0] == nil }
        if !unprobed.isEmpty {
            testingProxies.formUnion(unprobed)
        }
        let probes = targets.map { ($0.name, probeDelay($0.name, url: $0.url, provider: provider, markTesting: false)) }
        var measured: [String: Int] = [:]
        for (name, probe) in probes {
            measured[name] = await probe.value
        }
        flushStagedDelays()
        return measured
    }

    private func probeDelay(_ name: String, url: String, provider: String? = nil, markTesting: Bool = true) -> Task<Int, Never> {
        if let probe = delayProbes[name] { return probe }
        if markTesting { testingProxies.insert(name) }
        let api = api, provider = provider ?? nodeProviders[name], timeout = delayTimeout, limiter = delayLimiter
        let probe = Task<Int, Never> {
            await limiter.acquire()
            // 超时或节点不可用时内核返回错误，按超时显示
            let delay = (try? await api?.proxyDelay(name: name, provider: provider, url: url, timeout: timeout)) ?? 0
            await limiter.release()
            stageDelayResult(name: name, delay: delay)
            delayProbes[name] = nil
            return delay
        }
        delayProbes[name] = probe
        return probe
    }

    /// 手动测速完成后刷新节点数据，并将受影响的自动选择策略组切换到延迟最低的存活成员
    private func finishManualDelayTest(measuredDelays: [String: Int], explicitGroups: Set<String> = []) async {
        await refreshProxies()
        guard let api else { return }
        let plan = Self.urlTestSwitchPlan(
            in: proxies,
            probedNodes: Set(measuredDelays.keys),
            explicitGroups: explicitGroups,
            delayOverrides: measuredDelays
        )
        guard !plan.isEmpty else { return }
        var switched = false
        for step in plan {
            if (try? await api.select(group: step.group, proxy: step.target)) != nil {
                proxies[step.group]?.now = step.target
                switched = true
            }
        }
        if switched {
            await refreshProxies()
        }
    }

    /// 展开策略组测速目标：子分组为 URLTest 时一并展开其成员测速，以便测速后切换到最低延迟节点
    static func probeTargets(
        forGroup groupName: String,
        in proxies: [String: ProxyItem],
        defaultURL: String
    ) -> (urlTestGroups: Set<String>, targets: [(name: String, url: String)]) {
        func groupTestURL(_ item: ProxyItem, fallback: String) -> String {
            item.testUrl.flatMap { $0.isEmpty ? nil : $0 } ?? fallback
        }

        // 先收集可达 URLTest 子分组的自定义测速地址，避免父分组先引用同一节点时覆盖子分组专属 testUrl
        var preferredURLs: [String: String] = [:]
        var preVisited = Set<String>()
        func collectPreferredURLs(_ name: String, inheritedURL: String) {
            guard preVisited.insert(name).inserted, let group = proxies[name], group.isGroup else { return }
            let url = groupTestURL(group, fallback: inheritedURL)
            if group.isURLTest {
                for member in group.all ?? [] where proxies[member]?.isGroup != true && preferredURLs[member] == nil {
                    preferredURLs[member] = url
                }
            }
            for member in group.all ?? [] {
                guard let sub = proxies[member], sub.isGroup else { continue }
                if sub.isURLTest {
                    collectPreferredURLs(member, inheritedURL: url)
                } else if let autoName = resolvedChain(from: sub, in: proxies).first(where: { proxies[$0]?.isURLTest == true }) {
                    collectPreferredURLs(autoName, inheritedURL: url)
                }
            }
        }
        collectPreferredURLs(groupName, inheritedURL: defaultURL)

        var visitedGroups = Set<String>()
        var urlTestGroups = Set<String>()
        var seenTargets = Set<String>()
        var targets: [(name: String, url: String)] = []

        func appendTarget(_ name: String, url: String) {
            if seenTargets.insert(name).inserted {
                targets.append((name, preferredURLs[name] ?? url))
            }
        }

        func visitGroup(_ name: String, inheritedURL: String) {
            guard visitedGroups.insert(name).inserted, let group = proxies[name], group.isGroup else { return }
            let url = groupTestURL(group, fallback: inheritedURL)
            if group.isURLTest { urlTestGroups.insert(name) }
            for member in group.all ?? [] {
                guard let sub = proxies[member], sub.isGroup else {
                    appendTarget(member, url: url)
                    continue
                }
                if sub.isURLTest {
                    visitGroup(member, inheritedURL: url)
                } else {
                    let chain = resolvedChain(from: sub, in: proxies)
                    if let autoName = chain.first(where: { proxies[$0]?.isURLTest == true }) {
                        visitGroup(autoName, inheritedURL: url)
                    } else if let leaf = chain.last, leaf != member {
                        appendTarget(leaf, url: url)
                    } else {
                        appendTarget(member, url: url)
                    }
                }
            }
        }

        visitGroup(groupName, inheritedURL: defaultURL)
        return (urlTestGroups, targets)
    }

    /// 计算手动测速后各受影响的 URLTest 策略组应切换到的最低延迟成员（按由内到外的拓扑序返回）
    static func urlTestSwitchPlan(
        in proxies: [String: ProxyItem],
        probedNodes: Set<String>,
        explicitGroups: Set<String> = [],
        delayOverrides: [String: Int] = [:]
    ) -> [(group: String, target: String)] {
        let nonSelectableBuiltins: Set<String> = ["REJECT", "REJECT-DROP", "PASS"]

        var affected = Set(explicitGroups.filter { proxies[$0]?.isURLTest == true })
        func groupDependsOnProbed(_ groupName: String, stack: inout Set<String>) -> Bool {
            if affected.contains(groupName) { return true }
            guard stack.insert(groupName).inserted, let group = proxies[groupName], group.isGroup else { return false }
            defer { stack.remove(groupName) }
            for member in group.all ?? [] {
                if probedNodes.contains(member) { return true }
                guard let sub = proxies[member], sub.isGroup else { continue }
                if sub.isURLTest {
                    if groupDependsOnProbed(member, stack: &stack) { return true }
                } else {
                    let chain = resolvedChain(from: sub, in: proxies)
                    if chain.contains(where: { probedNodes.contains($0) }) { return true }
                    if let autoName = chain.first(where: { proxies[$0]?.isURLTest == true }),
                       groupDependsOnProbed(autoName, stack: &stack) {
                        return true
                    }
                }
            }
            return false
        }
        for (name, item) in proxies where item.isURLTest {
            var stack = Set<String>()
            if groupDependsOnProbed(name, stack: &stack) {
                affected.insert(name)
            }
        }
        guard !affected.isEmpty else { return [] }

        var visited = Set<String>()
        var ordered: [String] = []
        func postOrder(_ name: String) {
            guard affected.contains(name), visited.insert(name).inserted,
                  let group = proxies[name] else { return }
            for member in group.all ?? [] {
                guard let sub = proxies[member], sub.isGroup else { continue }
                if sub.isURLTest {
                    postOrder(member)
                } else {
                    for hop in resolvedChain(from: sub, in: proxies) where proxies[hop]?.isURLTest == true {
                        postOrder(hop)
                    }
                }
            }
            ordered.append(name)
        }
        for name in affected.sorted() { postOrder(name) }

        var simulated = proxies
        var plan: [(group: String, target: String)] = []
        for groupName in ordered {
            guard let group = simulated[groupName], group.isURLTest else { continue }
            let candidates: [(member: String, delay: Int)] = (group.all ?? []).compactMap { member in
                guard !nonSelectableBuiltins.contains(member.uppercased()) else { return nil }
                guard let d = effectiveDelay(of: member, proxies: simulated, freshDelays: delayOverrides), d > 0 else {
                    return nil
                }
                return (member, d)
            }
            guard let minDelay = candidates.map(\.delay).min() else { continue }
            if let current = group.now,
               candidates.contains(where: { $0.member == current && $0.delay == minDelay }) {
                continue
            }
            guard let best = candidates.first(where: { $0.delay == minDelay })?.member,
                  group.now != best else { continue }
            simulated[groupName]?.now = best
            plan.append((groupName, best))
        }
        return plan
    }

    private func stageDelayResult(name: String, delay: Int) {
        stagedDelays[name] = delay
        stagedFinishedProxies.insert(name)
        guard delayFlushTask == nil else { return }
        delayFlushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 80_000_000)
            self?.flushStagedDelays()
        }
    }

    private func flushStagedDelays() {
        delayFlushTask?.cancel()
        delayFlushTask = nil
        if !stagedDelays.isEmpty {
            var updated = freshDelays
            for (k, v) in stagedDelays { updated[k] = v }
            stagedDelays.removeAll()
            freshDelays = updated
        }
        if !stagedFinishedProxies.isEmpty {
            var updated = testingProxies
            // 结果缓冲期间又发起了新的探测的节点继续显示测速中
            updated.subtract(stagedFinishedProxies.filter { delayProbes[$0] == nil })
            stagedFinishedProxies.removeAll()
            testingProxies = updated
        }
    }

    // MARK: - Streams

    private func startStreams() {
        guard let api else { return }
        stopStreams()
        let initialHistory = (0..<60).map { TrafficPoint(id: $0 - 60, up: 0, down: 0) }
        rawTrafficHistory = initialHistory
        trafficHistory = initialHistory

        let traffic = StreamClient(url: api.webSocketURL("/traffic"), session: api.session) { data in
            guard let s = try? JSONDecoder().decode(TrafficSample.self, from: data) else { return }
            Task { @MainActor in AppState.shared.pushTraffic(s) }
        }
        let memory = StreamClient(url: api.webSocketURL("/memory"), session: api.session) { data in
            guard let m = try? JSONDecoder().decode(MemorySample.self, from: data) else { return }
            Task { @MainActor in
                let s = AppState.shared
                s.latestMemory = m.inuse
                if s.isPanelOpen && s.activeTab == .home && s.memory != m.inuse {
                    s.memory = m.inuse
                }
            }
        }
        let streamID = connectionStreamID
        let conns = StreamClient(url: api.webSocketURL("/connections", query: "interval=1000"), session: api.session, onFailure: { message in
            Task { @MainActor in
                let s = AppState.shared
                guard s.connectionStreamID == streamID, s.api === api, s.isRunning else { return }
                s.connectionStreamError = "连接数据流中断，正在重连：\(message)"
            }
        }) { data in
            let snapshot = try? JSONDecoder().decode(ConnectionsSnapshot.self, from: data)
            let sortedConnections = (snapshot?.connections ?? []).sorted { $0.start > $1.start }
            Task { @MainActor in
                let s = AppState.shared
                guard s.connectionStreamID == streamID, s.api === api, s.isRunning else { return }
                guard let snap = snapshot else {
                    s.connectionStreamError = "无法解析内核连接数据，请检查内核版本。"
                    return
                }
                if s.connectionStreamError != nil { s.connectionStreamError = nil }
                if !s.hasConnectionSnapshot { s.hasConnectionSnapshot = true }
                if s.uploadTotal != snap.uploadTotal { s.uploadTotal = snap.uploadTotal }
                if s.downloadTotal != snap.downloadTotal { s.downloadTotal = snap.downloadTotal }
                s.connections = sortedConnections
                s.requestLog.ingest(sortedConnections)
                s.processTrafficTracker.ingest(sortedConnections)
                if s.isPanelOpen && s.activeTab == .home {
                    let latest = s.processTrafficTracker.topProcesses
                    if s.topProcesses != latest { s.topProcesses = latest }
                }
            }
        }
        streams = [traffic, memory, conns]
        streams.forEach { $0.start() }

        // 定期刷新节点（延迟历史、provider 更新后的节点）
        proxyRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                await self?.refreshProxies()
            }
        }
    }

    func clearRequestLog() {
        requestLog.clear()
    }

    func closeConnection(_ id: String) async {
        guard let api else { return }
        do {
            try await api.closeConnection(id)
            requestLog.markClosed(id)
            connections.removeAll { $0.id == id }
            showToast("已断开连接")
        } catch {
            errorMessage = "断开连接失败：\(error.localizedDescription)"
        }
    }

    private func stopStreams() {
        connectionStreamID = UUID()
        hasConnectionSnapshot = false
        connectionStreamError = nil
        requestLog.finish()
        processTrafficTracker.reset()
        if !topProcesses.isEmpty { topProcesses = [] }
        streams.forEach { $0.stop() }
        streams = []
        proxyRefreshTask?.cancel()
        proxyRefreshTask = nil
    }

    private func syncBufferedMetrics() {
        if upSpeed != latestUpSpeed { upSpeed = latestUpSpeed }
        if downSpeed != latestDownSpeed { downSpeed = latestDownSpeed }
        if memory != latestMemory { memory = latestMemory }
        trafficHistory = rawTrafficHistory
        let latestTop = processTrafficTracker.topProcesses
        if topProcesses != latestTop { topProcesses = latestTop }
    }

    private func pushTraffic(_ s: TrafficSample) {
        latestUpSpeed = s.up
        latestDownSpeed = s.down
        trafficCounter += 1
        rawTrafficHistory.append(TrafficPoint(id: trafficCounter, up: s.up, down: s.down))
        if rawTrafficHistory.count > 60 { rawTrafficHistory.removeFirst(rawTrafficHistory.count - 60) }

        let homeVisible = isPanelOpen && activeTab == .home
        if homeVisible || showSpeedInMenuBar {
            if upSpeed != s.up { upSpeed = s.up }
            if downSpeed != s.down { downSpeed = s.down }
        }
        if homeVisible {
            trafficHistory = rawTrafficHistory
        }
    }

    // MARK: - Profiles

    func selectProfile(_ id: UUID) async {
        guard id != selectedProfileID || !isRunning else { return }
        selectedProfileID = id
        runtime = nil
        proxies = [:]
        groupNames = []
        await restartCore()
    }

    private var proxyPortForDownload: Int? {
        subscriptionViaProxy && isRunning ? runtime?.httpPort : nil
    }

    func addRemoteProfile(url: String, name: String) async throws {
        let dl = try await store.download(url, viaProxyPort: proxyPortForDownload)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = (dl.suggestedName.map { ($0 as NSString).deletingPathExtension } ?? URL(string: url)?.host ?? "订阅")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = !trimmedName.isEmpty ? trimmedName : (fallbackName.isEmpty ? "订阅" : fallbackName)
        var profile = Profile(name: resolvedName, kind: .remote, url: url.trimmingCharacters(in: .whitespaces),
                              fileName: store.uniqueFileName(for: resolvedName, in: profiles), updatedAt: Date())
        profile.subscription = dl.subscription
        profile.homepage = dl.homepage
        profile.downloadedHash = ProfileStore.hash(dl.data)
        if let h = dl.updateInterval, h > 0 { profile.updateInterval = h }
        try await store.writeValidated(dl.data, to: profile.fileURL) {
            if self.profiles.contains(where: { $0.fileName.lowercased() == profile.fileName.lowercased() }) {
                throw ProfileError.profileChanged
            }
        }
        profiles.append(profile)
        store.save(profiles)
        if selectedProfileID == nil || !isRunning { await selectProfile(profile.id) }
    }

    func importLocalProfile(from url: URL) async throws {
        let data = try Data(contentsOf: url)
        let rawName = url.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = rawName.isEmpty ? "配置" : rawName
        let profile = Profile(name: name, kind: .local,
                              fileName: store.uniqueFileName(for: name, in: profiles), updatedAt: Date(), updateInterval: 0)
        try await store.writeValidated(data, to: profile.fileURL) {
            if self.profiles.contains(where: { $0.fileName.lowercased() == profile.fileName.lowercased() }) {
                throw ProfileError.profileChanged
            }
        }
        profiles.append(profile)
        store.save(profiles)
        if selectedProfileID == nil || !isRunning { await selectProfile(profile.id) }
    }

    func createBlankProfile() -> Profile? {
        let name = "新配置"
        let profile = Profile(name: name, kind: .local,
                              fileName: store.uniqueFileName(for: name, in: profiles), updatedAt: Date(), updateInterval: 0)
        let template = """
        # mihomo 配置文档: https://wiki.metacubex.one/config/
        mixed-port: \(fallbackPort)
        allow-lan: false
        mode: rule
        log-level: info
        find-process-mode: always
        ipv6: true

        dns:
          enable: true
          enhanced-mode: fake-ip
          fake-ip-range: 198.18.0.1/16
          nameserver:
            - https://doh.pub/dns-query
            - https://dns.alidns.com/dns-query

        proxies: []

        proxy-groups:
          - name: PROXY
            type: select
            proxies: [DIRECT]

        rules:
          - GEOIP,LAN,DIRECT,no-resolve
          - GEOIP,CN,DIRECT
          - MATCH,PROXY

        """
        do {
            try template.write(to: profile.fileURL, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = "新建配置失败：\(error.localizedDescription)"
            return nil
        }
        profiles.append(profile)
        store.save(profiles)
        // 还没有选中任何配置时直接选中，首页「启动内核」即可使用
        if selectedProfile == nil { selectedProfileID = profile.id }
        return profile
    }

    func canUpdateProfileNodes(_ id: UUID) -> Bool {
        isRunning && selectedProfile?.id == id && !busy
            && !updatingProfiles.contains(id) && !editingProfiles.contains(id)
    }

    func updateProfileNodes(_ id: UUID) async {
        guard canUpdateProfileNodes(id), let api else { return }
        busy = true
        updatingProfileNodes.insert(id)
        defer {
            updatingProfileNodes.remove(id)
            busy = false
        }
        do {
            attemptedProviderSubFetches = attemptedProviderSubFetches.filter { !$0.hasPrefix(id.uuidString + ":") }
            let failed = try await api.updateSubscriptionNodes()
            guard self.api === api, selectedProfileID == id, isRunning else { return }
            await refreshProxies()
            guard self.api === api, selectedProfileID == id, isRunning else { return }
            if !failed.isEmpty { errorMessage = "以下节点订阅更新失败：\(failed.joined(separator: "、"))" }
        } catch is CancellationError {
            return
        } catch {
            guard self.api === api, selectedProfileID == id, isRunning else { return }
            errorMessage = "更新订阅节点失败：\(error.localizedDescription)"
        }
    }

    func isLocallyModified(_ id: UUID) -> Bool { locallyModifiedProfiles.contains(id) }

    /// 读取文件计算哈希，只在配置变化的时机调用，不放进视图 body
    func refreshLocalModifications() {
        locallyModifiedProfiles = Set(profiles.filter { store.isLocallyModified($0) }.map(\.id))
    }

    func canUpdateProfile(_ id: UUID) -> Bool {
        guard let profile = profiles.first(where: { $0.id == id }),
              profile.kind == .remote, profile.url != nil else { return false }
        return !updatingProfiles.contains(id) && !updatingProfileNodes.contains(id) && !editingProfiles.contains(id)
    }

    /// 下载订阅并覆盖本地文件；覆盖前把当前文件备份到 backups/。
    /// `background` 为后台自动更新：失败只记在配置卡片上，不弹全局横幅。
    @discardableResult
    func updateProfile(_ id: UUID, background: Bool = false) async -> Bool {
        guard canUpdateProfile(id),
              let profile = profiles.first(where: { $0.id == id }),
              let url = profile.url else { return false }
        updatingProfiles.insert(id)
        defer { updatingProfiles.remove(id) }
        do {
            let dl = try await store.download(url, viaProxyPort: proxyPortForDownload)
            guard profiles.first(where: { $0.id == id }) == profile else { throw ProfileError.profileChanged }
            try await store.writeValidated(dl.data, to: profile.fileURL) {
                guard self.profiles.first(where: { $0.id == id }) == profile else { throw ProfileError.profileChanged }
                self.store.backup(profile)
            }
            guard let i = profiles.firstIndex(where: { $0.id == id }) else { return false }
            profiles[i].updatedAt = Date()
            profiles[i].downloadedHash = ProfileStore.hash(dl.data)
            if let sub = dl.subscription { profiles[i].subscription = sub }
            if let h = dl.updateInterval, h > 0 { profiles[i].updateInterval = h }
            store.save(profiles)
            profileUpdateErrors[id] = nil
            autoUpdateFailures[id] = nil
            locallyModifiedProfiles.remove(id)
            if id == selectedProfileID {
                recordLoadedProfileHash(profiles[i])
                if isRunning {
                    await applyPendingChanges()
                }
            }
            profileRevision &+= 1
            return true
        } catch {
            let message = "更新「\(profile.name)」失败：\(error.localizedDescription)"
            if background {
                profileUpdateErrors[id] = error.localizedDescription
                let failures = (autoUpdateFailures[id]?.count ?? 0) + 1
                autoUpdateFailures[id] = (failures, Date())
            } else {
                errorMessage = message
            }
            return false
        }
    }

    /// 自动更新跳过本地修改过的配置；失败后按 1、2、4…小时退避（最长 6 小时）
    private func autoUpdateProfiles() async {
        refreshLocalModifications()
        for p in profiles where p.needsUpdate {
            if isLocallyModified(p.id) { continue }
            if let failure = autoUpdateFailures[p.id] {
                let backoff = min(3600 * pow(2, Double(failure.count - 1)), 6 * 3600)
                if Date().timeIntervalSince(failure.at) < backoff { continue }
            }
            await updateProfile(p.id, background: true)
        }
    }

    @discardableResult
    func saveProfile(_ profile: Profile) -> Bool {
        guard profiles.contains(where: { $0.id == profile.id }) else { return false }
        guard !updatingProfiles.contains(profile.id), !editingProfiles.contains(profile.id) else {
            errorMessage = ProfileError.profileBusy.localizedDescription
            return false
        }
        do {
            profiles = try store.saveProfile(profile, in: profiles)
            if profile.id == selectedProfileID {
                recordLoadedProfileHash(selectedProfile)
                updateWatchedProfile()
            }
            profileRevision &+= 1
            return true
        } catch {
            errorMessage = "保存配置信息失败：\(error.localizedDescription)"
            return false
        }
    }

    func deleteProfile(_ id: UUID) async {
        guard let p = profiles.first(where: { $0.id == id }) else { return }
        guard !updatingProfiles.contains(id), !editingProfiles.contains(id), !updatingProfileNodes.contains(id) else {
            errorMessage = ProfileError.profileBusy.localizedDescription
            return
        }
        profiles.removeAll { $0.id == id }
        profileUpdateErrors[id] = nil
        locallyModifiedProfiles.remove(id)
        if providerSubscriptions.removeValue(forKey: id) != nil {
            saveProviderSubscriptions()
        }
        store.backup(p)
        try? FileManager.default.removeItem(at: p.fileURL)
        try? FileManager.default.removeItem(at: p.runtimeURL)
        store.save(profiles)
        if selectedProfileID == id {
            selectedProfileID = profiles.first?.id
            if selectedProfileID != nil {
                runtime = nil
                proxies = [:]
                groupNames = []
                await restartCore()
            } else {
                await stopCore()
            }
        }
    }

    private func loadProviderSubscriptions() {
        guard let data = defaults.data(forKey: "providerSubscriptions"),
              let decoded = try? JSONDecoder().decode([UUID: [ProviderSubscription]].self, from: data) else {
            return
        }
        let validIDs = Set(profiles.map(\.id))
        providerSubscriptions = decoded.filter { validIDs.contains($0.key) }
    }

    private func saveProviderSubscriptions() {
        if let data = try? JSONEncoder().encode(providerSubscriptions) {
            defaults.set(data, forKey: "providerSubscriptions")
        }
    }

    private func updateProviderSubscriptions(for profileID: UUID, providers: [ProviderItem]) {
        let profileURL = profiles.first { $0.id == profileID }?.fileURL
        let existingCached = providerSubscriptions[profileID] ?? []
        Task { [weak self] in
            let resolved = await Task.detached { () -> (subscriptions: [ProviderSubscription], missingHTTP: [ProxyProviderDefinition]) in
                let yamlProviders: [ProxyProviderDefinition]
                if let profileURL, let data = try? Data(contentsOf: profileURL) {
                    yamlProviders = ConfigOverlay.proxyProviders(in: String(decoding: data, as: UTF8.self))
                } else {
                    yamlProviders = []
                }
                return ProfileNodes.resolveProviderSubscriptions(
                    yamlProviders: yamlProviders,
                    runtimeProviders: providers,
                    cached: existingCached
                )
            }.value
            guard let self, self.selectedProfileID == profileID else { return }
            self.applyProviderSubscriptions(resolved.subscriptions, for: profileID)

            let pending = resolved.missingHTTP.filter {
                !self.attemptedProviderSubFetches.contains("\(profileID.uuidString):\($0.url)")
            }
            guard !pending.isEmpty else { return }
            self.fetchMissingProviderSubscriptions(pending, for: profileID)
        }
    }

    private func applyProviderSubscriptions(_ items: [ProviderSubscription], for profileID: UUID) {
        if items.isEmpty {
            if providerSubscriptions.removeValue(forKey: profileID) != nil {
                saveProviderSubscriptions()
            }
        } else if providerSubscriptions[profileID] != items {
            providerSubscriptions[profileID] = items
            saveProviderSubscriptions()
        }
    }

    private func fetchMissingProviderSubscriptions(_ defs: [ProxyProviderDefinition], for profileID: UUID) {
        for def in defs {
            attemptedProviderSubFetches.insert("\(profileID.uuidString):\(def.url)")
        }
        let port = proxyPortForDownload
        providerSubFetchTask?.cancel()
        providerSubFetchTask = Task { [weak self] in
            guard let self else { return }
            var fetchedByURL: [String: SubscriptionInfo] = [:]
            for def in defs {
                guard !Task.isCancelled else { return }
                if fetchedByURL[def.url] != nil { continue }
                if let info = (try? await self.store.download(def.url, viaProxyPort: port))?.subscription {
                    fetchedByURL[def.url] = info
                }
            }
            guard !Task.isCancelled, !fetchedByURL.isEmpty,
                  let profile = self.profiles.first(where: { $0.id == profileID }),
                  let data = try? Data(contentsOf: profile.fileURL) else { return }

            let yamlProviders = ConfigOverlay.proxyProviders(in: String(decoding: data, as: UTF8.self))
            let current = self.providerSubscriptions[profileID] ?? []
            var byName = Dictionary(current.map { ($0.name, $0.subscription) }, uniquingKeysWith: { first, _ in first })
            for def in yamlProviders {
                if let info = fetchedByURL[def.url] {
                    byName[def.name] = info
                }
            }
            let updated = yamlProviders.compactMap { def -> ProviderSubscription? in
                byName[def.name].map { ProviderSubscription(name: def.name, subscription: $0) }
            }
            self.applyProviderSubscriptions(updated, for: profileID)
        }
    }

    /// 在外部编辑器修改后，校验并重载当前配置
    func reloadCurrentProfile() async {
        guard let p = selectedProfile else { return }
        if await validateAndApply(p, startIfStopped: true) {
            refreshLocalModifications()
            profileRevision &+= 1
        }
    }

    private func startProfileWatcher() {
        if profileWatcher == nil {
            profileWatcher = ProfileFileWatcher { [weak self] in
                Task { @MainActor in await self?.handleWatchedProfileChange() }
            }
        }
        updateWatchedProfile()
    }

    private func updateWatchedProfile() {
        profileWatcher?.watch(file: selectedProfile?.fileURL)
    }

    private func recordLoadedProfileHash(_ profile: Profile?) {
        guard let profile, let data = try? Data(contentsOf: profile.fileURL), !data.isEmpty else {
            loadedProfileID = profile?.id
            loadedProfileHash = nil
            return
        }
        loadedProfileID = profile.id
        loadedProfileHash = ProfileStore.hash(data)
    }

    private func handleWatchedProfileChange() async {
        guard !quitting, let profile = selectedProfile else { return }
        if restarting || busy || coreState == .starting
            || updatingProfiles.contains(profile.id) || editingProfiles.contains(profile.id) {
            profileWatcherRetryTask?.cancel()
            profileWatcherRetryTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled else { return }
                await self?.handleWatchedProfileChange()
            }
            return
        }
        guard let data = try? Data(contentsOf: profile.fileURL), !data.isEmpty else { return }
        let hash = ProfileStore.hash(data)
        if loadedProfileID == profile.id, loadedProfileHash == hash { return }

        loadedProfileID = profile.id
        loadedProfileHash = hash
        refreshLocalModifications()
        profileRevision &+= 1

        guard isRunning else { return }
        if await validateAndApply(profile, startIfStopped: false, errorPrefix: "检测到「\(profile.name)」已修改，但校验失败：") {
            profileRevision &+= 1
            if isRunning { showToast("配置已自动重载") }
        }
    }

    @discardableResult
    private func validateAndApply(_ profile: Profile, startIfStopped: Bool, errorPrefix: String = "") async -> Bool {
        do {
            let r = await CoreManager.testConfig(try effectiveConfigPath(for: profile))
            guard selectedProfileID == profile.id else { return false }
            if !r.ok { throw ProfileError.invalidConfig(r.output) }
        } catch {
            errorMessage = errorPrefix.isEmpty ? error.localizedDescription : "\(errorPrefix)\n\(error.localizedDescription)"
            return false
        }
        errorMessage = nil
        recordLoadedProfileHash(profile)
        if isRunning {
            await applyPendingChanges()
        } else if startIfStopped {
            await startCore()
        }
        return true
    }

    // MARK: - Official YAML additions / legacy compatibility

    /// Only pre-existing profiles.json overlays use runtime YAML. No bootstrap
    /// migration is performed; a successful explicit addition migrates that profile.
    private func effectiveConfigPath(for profile: Profile) throws -> String {
        guard profile.hasCustomization else { return profile.fileURL.path }
        let yaml = try String(contentsOf: profile.fileURL, encoding: .utf8)
        try ConfigOverlay.apply(rules: profile.customRules ?? [], groups: profile.customGroups ?? [], to: yaml)
            .write(to: profile.runtimeURL, atomically: true, encoding: .utf8)
        return profile.runtimeURL.path
    }

    /// Add or delete directly on the selected official YAML, never via an overlay.
    func addRule(_ rule: String, beforeMatch: Bool = false) async throws {
        try await applyProfileEdit(.addRule(rule, beforeMatch: beforeMatch))
    }

    func addGroup(_ group: CustomGroup) async throws {
        try await applyProfileEdit(.addGroup(group))
    }

    func ruleTarget(_ rule: RuleItem, at fallbackIndex: Int?) -> ConfigOverlay.RuleTarget {
        ConfigOverlay.RuleTarget(index: rule.index ?? fallbackIndex, type: rule.type,
                                 payload: rule.payload, proxy: rule.proxy)
    }

    func ruleText(_ target: ConfigOverlay.RuleTarget) -> String? {
        selectedProfile.flatMap { store.ruleText(target, in: $0) }
    }

    func updateRule(_ target: ConfigOverlay.RuleTarget, to rule: String) async throws {
        try await applyProfileEdit(.updateRule(target, rule))
    }

    func editableRules() throws -> [ConfigOverlay.EditableRule] {
        guard let profile = selectedProfile else { throw ProfileError.missingProfile }
        return try store.editableRules(in: profile)
    }

    func reorderRules(_ order: [Int]) async throws {
        try await applyProfileEdit(.reorderRules(order))
        showToast("已保存规则排序")
    }

    @discardableResult
    func deleteRule(_ rule: RuleItem, at fallbackIndex: Int?) async -> Bool {
        await deleteRule(ruleTarget(rule, at: fallbackIndex))
    }

    @discardableResult
    func deleteRule(_ target: ConfigOverlay.RuleTarget) async -> Bool {
        errorMessage = nil
        do {
            try await applyProfileEdit(.deleteRule(target))
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func groupDefinition(named name: String) -> CustomGroup? {
        selectedProfile.flatMap { store.group(named: name, in: $0) }
    }

    func updateGroup(named name: String, to group: CustomGroup) async throws {
        try await applyProfileEdit(.updateGroup(name, group))
    }

    @discardableResult
    func deleteGroup(named name: String) async -> Bool {
        errorMessage = nil
        do {
            try await applyProfileEdit(.deleteGroup(name))
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func yamlRuleItems() -> [RuleItem] {
        selectedProfile.map { store.ruleItems(in: $0) } ?? []
    }

    func ruleProviderDefinitions() throws -> [RuleProviderDefinition] {
        guard let profile = selectedProfile else { throw ProfileError.missingProfile }
        return try store.ruleProviders(in: profile)
    }

    func saveRuleProvider(_ provider: RuleProviderDefinition, replacing name: String?, profileID: UUID, policy: String? = nil) async throws {
        guard selectedProfileID == profileID else { throw ProfileError.profileChanged }
        guard !busy, coreState != .starting else { throw ProfileError.profileBusy }
        if let name {
            try await applyProfileEdit(.updateRuleProvider(name, provider))
        } else {
            try await applyProfileEdit(.addRuleProvider(provider, policy: policy))
        }
    }

    func deleteRuleProvider(named name: String, profileID: UUID) async throws {
        guard selectedProfileID == profileID else { throw ProfileError.profileChanged }
        guard !busy, coreState != .starting else { throw ProfileError.profileBusy }
        try await applyProfileEdit(.deleteRuleProvider(name))
    }

    /// 更新运行中的 HTTP 规则集；不改写 YAML，也不重启内核。
    func updateRuleProviders(named name: String? = nil) async {
        guard isRunning, !busy, !restarting, !isEditingSelectedProfile,
              let profile = selectedProfile, !updatingProfiles.contains(profile.id), let api else { return }
        busy = true
        defer {
            updatingRuleProviders = []
            busy = false
        }
        do {
            let providers = try await api.ruleProviders().filter {
                $0.isRemoteRuleProvider && (name == nil || $0.name == name)
            }
            guard self.api === api, selectedProfileID == profile.id, isRunning else { return }
            guard !providers.isEmpty else { throw APIError.noRemoteRuleProviders }
            updatingRuleProviders = Set(providers.map(\.name))
            var failed: [String] = []
            for provider in providers {
                try Task.checkCancellation()
                guard self.api === api, selectedProfileID == profile.id, isRunning else { return }
                do {
                    try await api.updateRuleProvider(provider.name)
                } catch {
                    try Task.checkCancellation()
                    failed.append("\(provider.name)：\(error.localizedDescription)")
                }
                updatingRuleProviders.remove(provider.name)
            }
            guard self.api === api, selectedProfileID == profile.id, isRunning else { return }
            if !failed.isEmpty { errorMessage = "以下规则集更新失败：\(failed.joined(separator: "；"))" }
        } catch is CancellationError {
            return
        } catch {
            guard self.api === api, selectedProfileID == profile.id, isRunning else { return }
            errorMessage = "更新规则集失败：\(error.localizedDescription)"
        }
    }

    private func applyProfileEdit(_ edit: ProfileStore.ProfileEdit) async throws {
        guard let profile = selectedProfile else { throw ProfileError.missingProfile }
        guard !updatingProfiles.contains(profile.id), !editingProfiles.contains(profile.id), !restarting else {
            throw ProfileError.profileBusy
        }
        editingProfiles.insert(profile.id)
        defer { editingProfiles.remove(profile.id) }
        let wasRunning = isRunning
        let validated = try await store.prepareEdit(edit, to: profile)
        profiles = try store.commit(validated, profiles: profiles)
        if profile.kind == .remote, profile.downloadedHash != nil { locallyModifiedProfiles.insert(profile.id) }
        if profile.id == selectedProfileID {
            recordLoadedProfileHash(selectedProfile)
            if wasRunning && isRunning {
                await applyPendingChanges()
            }
        }
        profileRevision &+= 1
    }

    // MARK: - Misc

    func confirm(_ title: String, message: String, confirmTitle: String = "删除",
                 destructive: Bool = true, action: @escaping @MainActor () -> Void) {
        confirmation = PanelConfirmation(title: title, message: message, confirmTitle: confirmTitle,
                                         destructive: destructive, action: action)
    }

    func applyAppearance() {
        // 窗口未单独设置外观时会跟随 NSApp，已打开的面板也会立即刷新
        NSApp?.appearance = appearanceMode.nsAppearance
    }

    func checkForUpdates() async {
        let port = isRunning ? runtime?.httpPort : nil
        let preferProxy = isProxying || subscriptionViaProxy
        do {
            let release = try await UpdateChecker.fetchLatestRelease(proxyPort: port, preferProxy: preferProxy)
            // 开发版没有可比较的版本号，总是展示最新发布版本
            if appVersion.map({ UpdateChecker.isNewer(remote: release.version, than: $0) }) ?? true {
                availableUpdate = release
                let summary = release.notes?
                    .split(whereSeparator: \.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty && !$0.hasPrefix("#") }
                    .prefix(4)
                    .joined(separator: "\n") ?? ""
                let msg = summary.isEmpty
                    ? "当前版本 \(appVersionText)，最新版本 v\(release.version)。"
                    : "当前版本 \(appVersionText) → v\(release.version)\n\n\(summary)"
                confirm("发现新版本 v\(release.version)", message: msg, confirmTitle: "前往下载", destructive: false) {
                    NSWorkspace.shared.open(release.htmlURL)
                }
            } else {
                availableUpdate = nil
                showToast("当前已是最新版本（\(appVersionText)）")
            }
        } catch {
            errorMessage = "检查更新失败：\(error.localizedDescription)"
        }
    }

    /// 删除策略组前确认；删除会直接改写当前配置的 YAML
    func confirmDeleteGroup(_ name: String, onDeleted: @escaping @MainActor () -> Void = {}) {
        confirm("删除策略组「\(name)」？", message: "会从当前配置的 YAML 中删除该策略组；仍被规则或其他策略组引用时不会删除。") {
            Task { if await self.deleteGroup(named: name) { onDeleted() } }
        }
    }

    var launchAtLogin: Bool {
        get { launchAtLoginStatus == .enabled || launchAtLoginStatus == .requiresApproval }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch { errorMessage = "设置开机启动失败：\(error.localizedDescription)" }
            refreshLaunchAtLoginStatus()
            if launchAtLoginStatus == .requiresApproval {
                errorMessage = "请在「系统设置 → 通用 → 登录项」中允许 TinyClash 登录时启动"
                SMAppService.openSystemSettingsLoginItems()
            }
        }
    }

    var launchAtLoginNeedsApproval: Bool { launchAtLoginStatus == .requiresApproval }

    func refreshLaunchAtLoginStatus() {
        launchAtLoginStatus = SMAppService.mainApp.status
    }

    func updateGeo() async {
        guard let api else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.updateGeo()
            showToast("Geo 数据库已更新")
        } catch { errorMessage = "更新 Geo 数据库失败：\(error.localizedDescription)" }
    }

    /// 更新所有远程（HTTP）代理集合与规则集合
    func updateAllProviders() async {
        guard let api, !busy, !restarting else { return }
        busy = true
        defer { busy = false }
        var failed: [String] = []
        for p in (try? await api.proxyProviders()) ?? [] where p.vehicleType.caseInsensitiveCompare("HTTP") == .orderedSame {
            do { try await api.updateProxyProvider(p.name) } catch { failed.append(p.name) }
        }
        for p in (try? await api.ruleProviders()) ?? [] where p.isRemoteRuleProvider {
            do { try await api.updateRuleProvider(p.name) } catch { failed.append(p.name) }
        }
        await refreshProxies()
        if failed.isEmpty { showToast("远程规则集与代理集合已更新") } else { errorMessage = "以下资源更新失败：\(failed.joined(separator: "、"))" }
    }

    /// 菜单栏面板没有宿主窗口，直接用 NSOpenPanel 选择文件
    func chooseFile(message: String) -> URL? {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.message = message
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    func importProfileFromFile() async {
        guard let url = chooseFile(message: "选择 mihomo 配置文件（YAML）") else { return }
        do { try await importLocalProfile(from: url) } catch { errorMessage = error.localizedDescription }
    }

    func installCoreFromFile() async {
        guard let url = chooseFile(message: "选择 mihomo 内核可执行文件") else { return }
        await installCore(from: url)
    }

    func installCore(from url: URL) async {
        guard CoreManager.version(of: url) != nil else {
            errorMessage = "所选文件不是可执行的 mihomo 内核"
            return
        }
        let wasRunning = isRunning
        if wasRunning { await stopCore() }
        do { try core.replaceCore(with: url) } catch { errorMessage = "替换内核失败：\(error.localizedDescription)" }
        isPrivileged = core.isPrivileged
        coreVersion = CoreManager.version(of: AppPaths.coreBinary) ?? ""
        if tunEnabled && !isPrivileged { tunEnabled = false }
        if wasRunning { await startCore() }
    }

    var localProxyAddress: String {
        Self.localProxyAddress(isRunning: isRunning, httpPort: runtime?.httpPort)
    }

    static func localProxyAddress(isRunning: Bool, httpPort: Int?) -> String {
        guard isRunning, let port = httpPort, port > 0 else { return "127.0.0.1:—" }
        return "127.0.0.1:\(port)"
    }

    var terminalProxyCommand: String {
        let port = runtime?.httpPort ?? fallbackPort
        let socks = runtime?.socksProxyPort ?? port
        return "export https_proxy=http://127.0.0.1:\(port) http_proxy=http://127.0.0.1:\(port) all_proxy=socks5://127.0.0.1:\(socks)"
    }

    func copyTerminalCommand() {
        copy(terminalProxyCommand, message: "已复制代理命令")
    }

    func copy(_ text: String, message: String = "已复制") {
        Pasteboard.copy(text)
        showToast(message)
    }

    func showToast(_ message: String) {
        let token = UUID()
        toastToken = token
        toast = message
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toastToken == token { toast = nil }
        }
    }

    func flushDNSCache() async {
        guard let api else { return }
        do {
            try await api.flushFakeIP()
            try await api.flushDNS()
            showToast("已清空 DNS 缓存")
        } catch {
            errorMessage = "清空 DNS 缓存失败：\(error.localizedDescription)"
        }
    }
}
