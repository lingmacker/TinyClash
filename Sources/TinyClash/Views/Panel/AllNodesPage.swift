import SwiftUI

struct AllNodesPage: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var back: () -> Void
    private let seededFromCache: Bool
    @State private var sections: [NodeSection]
    @State private var search = ""
    @State private var collapsed: Set<String> = []
    @State private var testingSections: Set<String> = []
    @State private var loading: Bool
    @State private var hasCompletedFirstLoad = false
    @State private var error: String?

    init(initialSections: [NodeSection] = [], seededFromCache: Bool = false, back: @escaping () -> Void) {
        self.back = back
        self.seededFromCache = seededFromCache
        _sections = State(initialValue: initialSections)
        _loading = State(initialValue: initialSections.isEmpty)
    }

    private enum Row: Identifiable {
        case header(section: NodeSection, isExpanded: Bool, forceExpanded: Bool, isFirst: Bool)
        case offlineHint(sectionID: String, text: String)
        case pair(sectionID: String, rowIndex: Int, isLive: Bool, providerName: String?, left: ProxyItem, right: ProxyItem?)

        var id: String {
            switch self {
            case .header(let section, _, _, _): return "h:\(section.id)"
            case .offlineHint(let sectionID, _): return "hint:\(sectionID)"
            case .pair(let sectionID, let rowIndex, _, _, _, _): return "p:\(sectionID):\(rowIndex)"
            }
        }
    }

    private var loadKey: AppState.AllNodesCacheKey {
        state.currentAllNodesCacheKey
    }

    private func computeFilteredSections(query: String) -> [NodeSection] {
        guard !query.isEmpty else { return sections }
        return sections.compactMap { section in
            if section.title.localizedCaseInsensitiveContains(query)
                || section.profileName.localizedCaseInsensitiveContains(query) {
                return section
            }
            let matching = section.nodes.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.type.localizedCaseInsensitiveContains(query)
            }
            guard !matching.isEmpty else { return nil }
            var copy = section
            copy.nodes = matching
            return copy
        }
    }

    private func buildRows(from displayed: [NodeSection], forceExpanded: Bool) -> [Row] {
        var rows: [Row] = []
        for (sectionIndex, section) in displayed.enumerated() {
            let isExpanded = forceExpanded || !collapsed.contains(section.id)
            rows.append(.header(section: section, isExpanded: isExpanded, forceExpanded: forceExpanded, isFirst: sectionIndex == 0))
            guard isExpanded else { continue }
            if section.nodes.isEmpty {
                rows.append(.offlineHint(sectionID: section.id, text: section.offlineHint ?? "暂无节点"))
            } else {
                let count = section.nodes.count
                var index = 0
                while index < count {
                    let left = section.nodes[index]
                    let right = (index + 1 < count) ? section.nodes[index + 1] : nil
                    rows.append(.pair(
                        sectionID: section.id,
                        rowIndex: index / 2,
                        isLive: section.isLive,
                        providerName: section.providerName,
                        left: left,
                        right: right
                    ))
                    index += 2
                }
            }
        }
        return rows
    }

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasQuery = !query.isEmpty
        let displayed = computeFilteredSections(query: query)
        let totalCount = sections.reduce(0) { $0 + $1.nodes.count }
        let filteredCount = hasQuery ? displayed.reduce(0) { $0 + $1.nodes.count } : totalCount
        let rows = buildRows(from: displayed, forceExpanded: hasQuery)

        return VStack(spacing: 0) {
            SubpageHeader(title: "节点列表", back: back) {
                ZStack {
                    if loading {
                        ProgressView().controlSize(.small)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: loading)
            }
            if totalCount > 10 || hasQuery {
                PanelSearchField(placeholder: "搜索节点、协议或来源", text: $search, accessibilityLabel: "搜索节点")
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
            if !sections.isEmpty || error != nil {
                summaryBar(displayedCount: displayed.count, totalCount: totalCount, filteredCount: filteredCount, hasQuery: hasQuery)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            contentView(displayedEmpty: displayed.isEmpty, rows: rows)
        }
        .task(id: loadKey) { await load() }
    }

    @ViewBuilder
    private func summaryBar(displayedCount: Int, totalCount: Int, filteredCount: Int, hasQuery: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(hasQuery
                     ? "\(filteredCount) / \(totalCount) 个节点"
                     : "共 \(totalCount) 个节点")
                if sections.count > 1 {
                    Text("· \(displayedCount) 个来源")
                }
                Spacer()
                if !state.isRunning && !sections.isEmpty {
                    Text("内核未运行，启动后可测速")
                }
            }
            .font(.caption2)
            .foregroundStyle(Theme.inkSecondary)
            if let error {
                HStack(spacing: 8) {
                    Text("读取运行节点失败：\(error)")
                        .font(.caption2)
                        .foregroundStyle(Theme.failure)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("重试") { Task { await load(immediate: true) } }
                        .font(.caption2)
                        .buttonStyle(.toolbarButton)
                        .toolbarAction(prominent: true)
                }
            }
        }
    }

    @ViewBuilder
    private func contentView(displayedEmpty: Bool, rows: [Row]) -> some View {
        if state.coreState == .starting && sections.isEmpty {
            LoadingHint(text: "内核启动中…")
        } else if state.profiles.isEmpty {
            EmptyHint(text: "还没有配置，请先添加订阅或导入配置")
                .multilineTextAlignment(.center)
        } else if loading && sections.isEmpty {
            LoadingHint(text: "读取节点中…")
        } else if sections.isEmpty {
            EmptyHint(text: state.isRunning ? "当前配置中没有节点" : "当前配置中没有可显示的节点\n若使用远程 Provider，请先启动内核")
                .multilineTextAlignment(.center)
        } else if displayedEmpty {
            EmptyHint(text: "没有匹配的节点")
                .multilineTextAlignment(.center)
        } else {
            // 单层扁平 LazyVStack：避免 LazyVGrid 嵌套在 LazyVStack 内破坏惰性加载，仅实例化当前视口可见行
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Space.s) {
                    ForEach(rows) { row in
                        switch row {
                        case .header(let section, let isExpanded, let forceExpanded, let isFirst):
                            sectionHeader(section, isExpanded: isExpanded, forceExpanded: forceExpanded)
                                .padding(.top, isFirst ? 0 : Theme.Space.m - Theme.Space.s)
                        case .offlineHint(_, let text):
                            Text(text)
                                .font(.caption)
                                .foregroundStyle(Theme.inkSecondary)
                                .padding(.horizontal, 4)
                                .transition(.opacity)
                        case .pair(_, _, let isLive, let providerName, let left, let right):
                            HStack(spacing: Theme.Space.s) {
                                nodeCell(left, isLive: isLive, providerName: providerName)
                                if let right {
                                    nodeCell(right, isLive: isLive, providerName: providerName)
                                } else {
                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                }
                            }
                            .transition(.opacity)
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    private func nodeCell(_ node: ProxyItem, isLive: Bool, providerName: String?) -> some View {
        NodeCell(
            name: node.name,
            canTest: isLive,
            showLatency: isLive,
            detail: node.udp == true ? "\(node.type) · UDP" : node.type,
            delay: isLive ? state.delay(of: node.name) : nil,
            isTesting: isLive && state.testingProxies.contains(node.name),
            onTest: {
                guard isLive else { return }
                Task { await state.testProxy(node.name, provider: providerName) }
            },
            onCopy: { state.copy(node.name) }
        )
        .equatable()
    }

    private func sectionHeader(_ section: NodeSection, isExpanded: Bool, forceExpanded: Bool) -> some View {
        HStack(spacing: 6) {
            Button {
                guard !forceExpanded else { return }
                withAnimation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state) {
                    if collapsed.contains(section.id) {
                        collapsed.remove(section.id)
                    } else {
                        collapsed.insert(section.id)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Theme.inkTertiary)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                        .animation(reduceMotion ? nil : Theme.Motion.pop, value: isExpanded)
                        .frame(width: 10)
                    Text(section.title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    sourceTag(for: section.source)
                    if state.profiles.count > 1 {
                        if case .provider = section.source {
                            Text(section.profileName)
                                .font(.caption2)
                                .foregroundStyle(Theme.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if section.isActiveProfile {
                            Tag(text: "当前", tint: Theme.accentForeground)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .hoverHighlight(cornerRadius: Theme.Radius.chip, enabled: !forceExpanded)
            }
            .buttonStyle(PressableStyle(scale: 0.99, pressedOpacity: 0.84))
            .accessibilityAddTraits(.isHeader)

            if !section.nodes.isEmpty {
                let isTesting = testingSections.contains(section.id)
                let helpText = !section.isActiveProfile
                    ? "需先切换到此配置并启动内核后才可测速"
                    : (section.isLive ? "测试本列表全部节点的延迟" : "启动内核后可测速")
                Button {
                    testSection(section)
                } label: {
                    TestingLabel(testing: isTesting)
                }
                .buttonStyle(.toolbarButton)
                .font(.caption)
                .toolbarAction(prominent: true)
                .fixedSize()
                .disabled(!section.isLive || isTesting)
                .help(helpText)
            }

            HStack(spacing: 2) {
                Text("\(section.nodes.count)").font(Theme.numeral(10, weight: .regular))
                Text("个").font(.caption2)
            }
            .foregroundStyle(Theme.inkSecondary)
            .fixedSize()
        }
    }

    private func testSection(_ section: NodeSection) {
        guard section.isLive, !testingSections.contains(section.id) else { return }
        testingSections.insert(section.id)
        let names = section.nodes.map(\.name)
        let provider = section.providerName
        Task {
            defer { testingSections.remove(section.id) }
            await state.testNodes(names, provider: provider)
        }
    }

    @ViewBuilder
    private func sourceTag(for source: NodeSection.Source) -> some View {
        switch source {
        case .provider(_, let vehicleType, _):
            let upper = vehicleType.uppercased()
            let label = upper == "HTTP" ? "Provider · 远程"
                : upper == "FILE" ? "Provider · 本地"
                : upper == "INLINE" ? "Provider · 内联"
                : "Provider · \(vehicleType)"
            let tint = Theme.ruleProviderSourceTint(vehicleType.lowercased())
            Tag(text: label, tint: tint)
        case .profile:
            Tag(text: "配置文件")
        }
    }

    private func load(immediate: Bool = false) async {
        let key = loadKey
        // 首次进入先让 260ms 推入动画以满帧跑完，再在后台静默拉取最新节点，避免动画中途抢占主线程
        if !immediate && !hasCompletedFirstLoad {
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
        }
        hasCompletedFirstLoad = true

        let showSpinner = sections.isEmpty || (!seededFromCache && immediate)
        if showSpinner { loading = true }
        error = nil
        defer { loading = false }

        let ordered = ProfileNodes.orderedProfiles(state.profiles, selectedProfileID: state.selectedProfileID)
        let selectedID = state.selectedProfileID
        var result: [NodeSection] = []
        var liveLoadedProfileID: UUID?

        if state.isRunning, let selected = ordered.first(where: { $0.id == selectedID }) {
            do {
                let (providers, proxies) = try await state.reloadProxiesAndProviders()
                guard !Task.isCancelled else { return }
                let liveAndPending = await Task.detached { () -> [NodeSection] in
                    let live = ProfileNodes.liveSections(for: selected, providers: providers, proxies: proxies)
                    let loadedNames = Set(providers.map(\.name))
                    let pending = ProfileNodes.pendingOfflineProviders(for: selected, loadedProviderNames: loadedNames)
                    return live + pending
                }.value
                guard !Task.isCancelled else { return }
                result.append(contentsOf: liveAndPending)
                liveLoadedProfileID = selected.id
            } catch is CancellationError {
                return
            } catch {
                self.error = error.localizedDescription
            }
        }

        let remaining = ordered.filter { $0.id != liveLoadedProfileID }
        if !remaining.isEmpty {
            let offline = await Task.detached {
                remaining.flatMap { profile in
                    ProfileNodes.offlineSections(for: profile, isActiveProfile: profile.id == selectedID)
                }
            }.value
            guard !Task.isCancelled else { return }
            result.append(contentsOf: offline)
        }

        guard !Task.isCancelled else { return }
        state.storeAllNodeSections(result, for: key)
        if sections != result {
            if sections.isEmpty {
                withAnimation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state) {
                    sections = result
                }
            } else {
                sections = result
            }
        }
    }
}
