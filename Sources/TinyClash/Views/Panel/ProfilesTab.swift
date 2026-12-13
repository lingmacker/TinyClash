import SwiftUI

struct ProfilesTab: View {
    @Environment(AppState.self) private var state
    var resetToken: Int = 0
    @State private var adding = false
    @State private var editing: Profile?
    @State private var viewingNodes = false
    @State private var initialNodesSeed: (sections: [NodeSection], fromCache: Bool) = ([], false)

    private enum RouteID: Equatable { case list, add, edit(UUID), nodes }

    private var routeID: RouteID {
        if let p = editing { return .edit(p.id) }
        if adding { return .add }
        if viewingNodes { return .nodes }
        return .list
    }

    private var presentationStyle: SubpagePresentationStyle {
        viewingNodes && editing == nil && !adding ? .push : .sheet
    }

    var body: some View {
        SubpageOverlayContainer(routeID: routeID, isShowingSubpage: routeID != .list, style: presentationStyle) {
            list
        } subpage: {
            if let p = editing {
                EditProfilePage(profile: p) { editing = nil }
            } else if adding {
                AddSubscriptionPage(initialURL: state.addSubscriptionRequest ?? "") {
                    adding = false
                    state.addSubscriptionRequest = nil
                }
            } else if viewingNodes {
                AllNodesPage(initialSections: initialNodesSeed.sections,
                             seededFromCache: initialNodesSeed.fromCache) {
                    viewingNodes = false
                }
            }
        }
        .onAppear(perform: takeAddRequest)
        .onChange(of: state.addSubscriptionRequest) { takeAddRequest() }
        .onChange(of: state.profiles) {
            if let p = editing, !state.profiles.contains(where: { $0.id == p.id }) {
                editing = nil
            }
        }
        .onChange(of: resetToken) {
            editing = nil
            viewingNodes = false
            if adding {
                adding = false
                state.addSubscriptionRequest = nil
            }
        }
    }

    private func takeAddRequest() {
        guard state.addSubscriptionRequest != nil else { return }
        editing = nil
        viewingNodes = false
        adding = true
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Text("\(state.profiles.count)").font(Theme.numeral(11.5, weight: .medium))
                    Text("个配置").font(.system(size: 11.5))
                }
                .foregroundStyle(Theme.inkSecondary)
                Spacer(minLength: 4)
                Button {
                    initialNodesSeed = state.initialAllNodeSections()
                    viewingNodes = true
                } label: {
                    Label("节点列表", systemImage: "square.grid.3x3")
                }
                .toolbarAction()
                .help("查看全部节点")
                Menu {
                    Button("添加订阅…") { adding = true }
                    Button("导入 YAML 文件…") { Task { await state.importProfileFromFile() } }
                    Button("新建空白配置") {
                        if let p = state.createBlankProfile() { NSWorkspace.shared.open(p.fileURL) }
                    }
                } label: {
                    Label("添加", systemImage: "plus")
                        .labelStyle(.compact)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .toolbarAction(prominent: true)
                .help("添加订阅、导入本地 YAML 或新建空白配置")
            }
            .font(Theme.toolbarFont)
            .buttonStyle(.toolbarButton)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            ScrollView {
                VStack(spacing: Theme.Space.s) {
                    if state.profiles.isEmpty {
                        Text("还没有配置。添加订阅链接，或导入 mihomo 官方格式的 YAML 文件。")
                            .font(.caption).foregroundStyle(Theme.inkSecondary).multilineTextAlignment(.center)
                            .padding(.vertical, 40)
                    }
                    ForEach(state.profiles) { p in
                        ProfileCard(profile: p, onEdit: { editing = p })
                    }
                }
                .padding(14)
            }
        }
    }
}

private struct ProfileCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let profile: Profile
    var onEdit: () -> Void

    private var locallyModified: Bool { state.isLocallyModified(profile.id) }

    var body: some View {
        let selected = state.selectedProfileID == profile.id
        let isUpdating = isUpdatingSubscription || isUpdatingNodes
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
        let actionTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        ZStack(alignment: .topTrailing) {
            Button {
                guard !selected else { return }
                Task { await state.selectProfile(profile.id) }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        EmissionBar(color: Theme.accent, doubled: true, height: 14, active: selected)
                        Text(profile.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(selected ? Theme.accentForeground : Theme.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Tag(text: profile.kind == .remote ? "订阅" : "本地")
                        if locallyModified {
                            Tag(text: "本地已修改", tint: Theme.warningText, icon: "pencil")
                                .transition(.opacity)
                                .help("此订阅在本地改过，已暂停自动更新；手动更新会覆盖修改（覆盖前自动备份）")
                        }
                    }
                    .padding(.trailing, 56)
                    HStack(spacing: Theme.Space.s) {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            Text("更新于 \(Format.updateAge(profile.updatedAt, now: context.date))")
                        }
                        if let exp = profile.subscription?.expire {
                            SubscriptionExpireLabel(date: exp)
                        }
                    }
                    .font(.caption2).foregroundStyle(Theme.inkSecondary).lineLimit(1)
                    .padding(.leading, 11)
                    if let sub = profile.subscription, sub.total > 0 {
                        SubscriptionUsageBar(subscription: sub).padding(.leading, 11)
                    } else if profile.subscription == nil,
                              let providerSubs = state.providerSubscriptions[profile.id], !providerSubs.isEmpty {
                        ForEach(providerSubs) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: Theme.Space.s) {
                                    Text(item.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                    if let exp = item.subscription.expire {
                                        SubscriptionExpireLabel(date: exp)
                                    }
                                }
                                .font(.caption2).foregroundStyle(Theme.inkSecondary).lineLimit(1)
                                if item.subscription.total > 0 {
                                    SubscriptionUsageBar(subscription: item.subscription)
                                }
                            }
                            .padding(.leading, 11)
                        }
                    }
                    if let message = state.profileUpdateErrors[profile.id] {
                        Label("自动更新失败：\(message)", systemImage: "exclamationmark.triangle.fill")
                            .labelStyle(.compact)
                            .font(.caption2).foregroundStyle(Theme.failure).lineLimit(2)
                            .padding(.leading, 11)
                            .transition(.opacity)
                            .help(message)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(selected ? "当前使用的配置" : "点击切换到此配置")
            HStack(spacing: 8) {
                Color.clear.frame(width: 16, height: 16).overlay {
                    ZStack {
                        if isUpdating {
                            ProgressView().controlSize(.mini)
                                .transition(actionTransition)
                        } else if profile.kind == .remote {
                            Button(action: triggerSubscriptionUpdate) {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(.iconAction)
                            .disabled(!state.canUpdateProfile(profile.id))
                            .transition(actionTransition)
                            .help("更新订阅")
                            .accessibilityLabel("更新订阅")
                        }
                    }
                    .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.pop, value: isUpdating)
                }
                menu
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Theme.controlFill : Theme.panel, in: shape)
        .overlay(shape.strokeBorder(selected ? Theme.accent.opacity(0.48) : Theme.panelBorder, lineWidth: selected ? 0.85 : 0.5))
        .hoverHighlight(cornerRadius: Theme.Radius.panel)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: selected)
        .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: locallyModified)
    }

    private var menu: some View {
        Menu {
            if profile.kind == .remote {
                Button(subscriptionUpdateTitle, action: triggerSubscriptionUpdate)
                    .disabled(!state.canUpdateProfile(profile.id))
            }
            Button("在编辑器中打开 YAML") { NSWorkspace.shared.open(profile.fileURL) }
            if profile.kind == .local {
                Button(nodeUpdateTitle) {
                    Task { await state.updateProfileNodes(profile.id) }
                }
                .disabled(!state.canUpdateProfileNodes(profile.id))
            }
            Button("编辑信息…", action: onEdit)
            Button("在 Finder 中显示") { NSWorkspace.shared.activateFileViewerSelecting([profile.fileURL]) }
            if let url = profile.url {
                Button("复制订阅链接") { state.copy(url, message: "已复制订阅链接") }
            }
            if let home = profile.homepage, let u = URL(string: home) {
                Button("打开订阅主页") { NSWorkspace.shared.open(u) }
            }
            Divider()
            Button("删除…", role: .destructive, action: confirmDelete)
        } label: { HoverMenuIcon() }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("更多操作")
            .accessibilityLabel("「\(profile.name)」的更多操作")
    }

    private var isUpdatingSubscription: Bool { state.updatingProfiles.contains(profile.id) }
    private var isUpdatingNodes: Bool { state.updatingProfileNodes.contains(profile.id) }

    private var subscriptionUpdateTitle: String {
        if isUpdatingSubscription { return "正在更新订阅…" }
        return "更新订阅"
    }

    private var nodeUpdateTitle: String {
        if isUpdatingNodes { return "正在更新订阅节点…" }
        if state.selectedProfileID != profile.id { return "更新订阅节点（需先切换到此配置）" }
        if !state.isRunning { return "更新订阅节点（需先启动内核）" }
        return "更新订阅节点"
    }

    private func triggerSubscriptionUpdate() {
        guard state.canUpdateProfile(profile.id) else { return }
        if locallyModified {
            confirmOverwrite()
        } else {
            Task { await state.updateProfile(profile.id) }
        }
    }

    private func confirmDelete() {
        let id = profile.id
        state.confirm("删除配置「\(profile.name)」？",
                      message: state.selectedProfileID == id
                          ? "会删除配置文件，并切换到其他配置重启内核。删除前会在 backups 目录保留一份备份。"
                          : "会删除配置文件。删除前会在 backups 目录保留一份备份。") {
            Task { await state.deleteProfile(id) }
        }
    }

    private func confirmOverwrite() {
        let id = profile.id
        state.confirm("覆盖本地修改？",
                      message: "「\(profile.name)」在本地改过，更新订阅会用下载内容覆盖这些修改。覆盖前会在 backups 目录保留一份备份。",
                      confirmTitle: "更新并覆盖") {
            Task { await state.updateProfile(id) }
        }
    }
}

struct SubscriptionExpireLabel: View {
    let date: Date

    var body: some View {
        let soon = date.timeIntervalSinceNow < 7 * 86400
        HStack(spacing: 3) {
            if soon { Image(systemName: "exclamationmark.circle.fill") }
            Text("到期 \(date.formatted(date: .numeric, time: .omitted))")
        }
        .foregroundStyle(soon ? Theme.warningText : Theme.inkSecondary)
    }
}

/// 精密余量校准轨：凹槽细轨 + 589 nm / 615 nm / 656 nm 光谱条 + 等宽数值
struct SubscriptionUsageBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let subscription: SubscriptionInfo

    static func tint(forRemainingRatio ratio: Double) -> Color {
        if ratio < 0.1 { return Theme.failure }
        if ratio < 0.25 { return Theme.warning }
        return Theme.accent
    }

    static func fillWidth(trackWidth: CGFloat, remainingRatio: Double) -> CGFloat {
        guard trackWidth > 0, remainingRatio > 0 else { return 0 }
        return min(trackWidth, max(3, trackWidth * remainingRatio))
    }

    var body: some View {
        let ratio = subscription.remainingRatio
        let tint = Self.tint(forRemainingRatio: ratio)
        let trackShape = RoundedRectangle(cornerRadius: 1.5, style: .continuous)
        HStack(spacing: Theme.Space.s) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    trackShape.fill(Theme.inset)
                        .overlay(trackShape.strokeBorder(Theme.panelBorder, lineWidth: 0.5))
                    trackShape.fill(tint)
                        .frame(width: Self.fillWidth(trackWidth: geo.size.width, remainingRatio: ratio))
                        .animation(reduceMotion ? nil : Theme.Motion.reorder, value: ratio)
                }
            }
            .frame(height: 4)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("剩余")
                    .font(.system(size: 10))
                Text("\(Format.bytes(subscription.remaining)) / \(Format.bytes(subscription.total))")
                    .font(Theme.numeral(10, weight: .regular))
                    .contentTransition(reduceMotion ? .identity : .numericText())
            }
            .foregroundStyle(Theme.inkSecondary)
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("剩余流量 \(Format.bytes(subscription.remaining))，总计 \(Format.bytes(subscription.total))")
        .help("剩余 \(Format.bytes(subscription.remaining)) · 已用 \(Format.bytes(subscription.used))（上传 \(Format.bytes(subscription.upload)) · 下载 \(Format.bytes(subscription.download))）")
    }
}

private struct AddSubscriptionPage: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var back: () -> Void
    @State private var url: String

    init(initialURL: String, back: @escaping () -> Void) {
        _url = State(initialValue: initialURL)
        self.back = back
    }
    @State private var name = ""
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        let slotTransition: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.78).combined(with: .opacity)
        VStack(spacing: 0) {
            SubpageHeader(title: "添加订阅", back: back) {
                ZStack {
                    if loading {
                        ProgressView().controlSize(.small)
                            .transition(slotTransition)
                    } else {
                        Button("添加", action: add)
                            .buttonStyle(.toolbarButton)
                            .toolbarAction(prominent: true)
                            .keyboardShortcut(.defaultAction)
                            .disabled(url.trimmingCharacters(in: .whitespaces).isEmpty)
                            .transition(slotTransition)
                    }
                }
                .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: loading)
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                PanelSection(footer: "订阅需返回 mihomo / Clash 格式的 YAML；添加时会用内核校验。") {
                    PanelRow(title: "订阅链接") {
                        TextField("https://", text: $url).panelField().frame(width: PanelMetrics.fieldWidth)
                    }
                    PanelRow(title: "名称", divider: false) {
                        TextField("可选", text: $name).panelField().frame(width: PanelMetrics.fieldWidth)
                    }
                }
                if loading {
                    Text("下载并校验中…").font(.caption).foregroundStyle(Theme.inkSecondary)
                        .transition(.opacity)
                }
                if let error {
                    ScrollView {
                        Text(error).font(.caption).foregroundStyle(Theme.failure).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 120)
                    .transition(reduceMotion ? .opacity : .offset(y: -4).combined(with: .opacity))
                }
            }
            .padding(14)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: loading)
            .animation(reduceMotion ? Theme.Motion.reduceFade : Theme.Motion.state, value: error != nil)
            Spacer()
        }
    }

    private func add() {
        loading = true
        error = nil
        Task {
            do {
                try await state.addRemoteProfile(url: url, name: name)
                back()
            } catch let e {
                error = e.localizedDescription
            }
            loading = false
        }
    }
}

private struct EditProfilePage: View {
    @Environment(AppState.self) private var state
    @State var profile: Profile
    var back: () -> Void

    init(profile: Profile, back: @escaping () -> Void) {
        _profile = State(initialValue: profile)
        self.back = back
    }

    var body: some View {
        VStack(spacing: 0) {
            SubpageHeader(title: "编辑配置", back: back) {
                Button("保存") {
                    if state.saveProfile(profile) {
                        back()
                    }
                }
                .buttonStyle(.toolbarButton)
                .toolbarAction(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty
                          || (profile.kind == .remote && (profile.url ?? "").trimmingCharacters(in: .whitespaces).isEmpty))
            }
            Rectangle().fill(Theme.panelBorder).frame(height: 0.5)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                PanelSection {
                    PanelRow(title: "名称", divider: profile.kind == .remote) {
                        TextField("名称", text: $profile.name).panelField().frame(width: PanelMetrics.fieldWidth)
                    }
                    if profile.kind == .remote {
                        PanelRow(title: "订阅链接") {
                            TextField("https://", text: Binding(get: { profile.url ?? "" }, set: { profile.url = $0 }))
                                .panelField().frame(width: PanelMetrics.fieldWidth)
                        }
                        PanelRow(title: "自动更新", divider: false) {
                            Stepper(profile.updateInterval == 0 ? "关闭" : "每 \(profile.updateInterval) 小时",
                                    value: $profile.updateInterval, in: 0...168)
                                .font(.callout)
                        }
                    }
                }
            }
            .padding(14)
            Spacer()
        }
    }
}
