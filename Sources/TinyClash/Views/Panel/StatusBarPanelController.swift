import AppKit
import Observation
import SwiftUI

enum PanelPositioning {
    static let edgeMargin: CGFloat = 8
    static let menuBarGap: CGFloat = 6
    static let dragHeaderHeight: CGFloat = 48
    static let minVisibleHeaderWidth: CGFloat = 60
    static let minVisibleHeaderHeight: CGFloat = 24

    /// 计算菜单栏图标正下方的面板原点，并限制在目标屏幕可见区域内
    static func anchoredOrigin(
        panelSize: NSSize,
        statusButtonFrame: NSRect,
        visibleFrame: NSRect
    ) -> NSPoint {
        let minX = visibleFrame.minX + edgeMargin
        let maxX = max(minX, visibleFrame.maxX - panelSize.width - edgeMargin)
        let idealX = round(statusButtonFrame.midX - panelSize.width / 2)
        let x = min(max(idealX, minX), maxX)

        let topY = min(statusButtonFrame.minY, visibleFrame.maxY) - menuBarGap
        let minY = visibleFrame.minY + edgeMargin
        let y = max(minY, round(topY - panelSize.height))
        return NSPoint(x: x, y: y)
    }

    /// 拖动固定窗口时约束坐标，确保顶栏不会滑到菜单栏后方或完全脱离屏幕
    static func clampedDraggedOrigin(
        _ origin: NSPoint,
        panelSize: NSSize,
        visibleFrame: NSRect
    ) -> NSPoint {
        let minX = visibleFrame.minX - panelSize.width + minVisibleHeaderWidth
        let maxX = visibleFrame.maxX - minVisibleHeaderWidth
        let x = min(max(round(origin.x), minX), max(minX, maxX))

        let minY = visibleFrame.minY - panelSize.height + dragHeaderHeight
        let maxY = visibleFrame.maxY - panelSize.height
        let y = min(max(round(origin.y), minY), max(minY, maxY))
        return NSPoint(x: x, y: y)
    }

    /// 检查自定义固定位置是否仍位于任一已连接屏幕的可见区域内（至少顶栏可触达）
    static func isOriginReachable(
        _ origin: NSPoint,
        panelSize: NSSize,
        visibleFrames: [NSRect]
    ) -> Bool {
        let headerRect = NSRect(
            x: origin.x,
            y: origin.y + panelSize.height - dragHeaderHeight,
            width: panelSize.width,
            height: dragHeaderHeight
        )
        return visibleFrames.contains { frame in
            let intersection = frame.intersection(headerRect)
            return !intersection.isNull
                && intersection.width >= minVisibleHeaderWidth
                && intersection.height >= minVisibleHeaderHeight
        }
    }

    /// 判断一次失焦或外部点击是否应自动收起面板
    static func shouldAutoDismiss(
        isPinned: Bool,
        isVisible: Bool,
        hasModalWindow: Bool
    ) -> Bool {
        !isPinned && isVisible && !hasModalWindow
    }
}

/// 使用原生 NSStatusItem + NSPanel 承载菜单栏面板，支持固定（Pin）后失焦不消失与顶栏拖动
@MainActor
final class StatusBarPanelController: NSObject, NSWindowDelegate {
    private static let panelCornerRadius: CGFloat = 12

    private let state: AppState
    private var statusItem: NSStatusItem?
    private var panel: FloatingMenuPanel?
    private var globalMouseMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var spaceChangeObserver: NSObjectProtocol?
    private var pinnedOrigin: NSPoint?
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    private var isPositioningProgrammatically = false
    private var isTornDown = false

    init(state: AppState) {
        self.state = state
        super.init()
    }

    func start() {
        guard statusItem == nil else { return }
        state.isPanelOpen = false

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "TinyClashStatusItem"
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseDown])
        }
        statusItem = item

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.dismissIfUnpinned()
            }
        }

        spaceChangeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.dismissIfUnpinned()
            }
        }

        observeStatusItemState()
        observePinState()
    }

    func teardown() {
        isTornDown = true
        removeGlobalMouseMonitor()
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
        if let spaceChangeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceChangeObserver)
            self.spaceChangeObserver = nil
        }
        panel?.orderOut(nil)
        panel = nil
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    func togglePanel() {
        if panel?.isVisible == true {
            hidePanel()
        } else {
            showPanel()
        }
    }

    func showPanel() {
        let panel = ensurePanel()
        positionPanel(panel)
        state.isPanelOpen = true
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        updateGlobalMouseMonitor()
        DispatchQueue.main.async { [weak self] in
            self?.updateStatusButtonHighlight()
        }
        Task { await state.panelDidOpen() }
    }

    func hidePanel() {
        dragStart = nil
        removeGlobalMouseMonitor()
        panel?.makeFirstResponder(nil)
        panel?.orderOut(nil)
        statusItem?.button?.highlight(false)
        state.isPanelOpen = false
    }

    // MARK: - Actions & Observation

    @objc private func statusItemClicked(_ sender: AnyObject?) {
        togglePanel()
    }

    private func observeStatusItemState() {
        guard !isTornDown else { return }
        withObservationTracking {
            updateStatusItemButton()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeStatusItemState()
            }
        }
    }

    private func updateStatusItemButton() {
        guard let button = statusItem?.button else { return }
        if state.showSpeedInMenuBar && state.isRunning {
            let up = state.upSpeed
            let down = state.downSpeed
            button.image = MenuBarSpeedImage.image(upload: up, download: down, active: state.isProxying)
            let summary = "上传 \(Format.speed(up)) · 下载 \(Format.speed(down))"
            button.toolTip = summary
            button.setAccessibilityLabel("TinyClash，上传 \(Format.speed(up))，下载 \(Format.speed(down))")
        } else {
            let image = NSImage(named: state.isProxying ? "MenuBarIcon" : "MenuBarIconIdle")
                ?? NSImage(systemSymbolName: "network", accessibilityDescription: "TinyClash")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "TinyClash"
            button.setAccessibilityLabel("TinyClash")
        }
    }

    private func observePinState() {
        guard !isTornDown else { return }
        let pinned = withObservationTracking {
            state.isPanelPinned
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observePinState()
            }
        }
        applyPinState(pinned)
    }

    private func applyPinState(_ pinned: Bool) {
        if !pinned {
            pinnedOrigin = nil
            dragStart = nil
        }
        updateGlobalMouseMonitor()
    }

    // MARK: - Panel Construction & Positioning

    private func ensurePanel() -> FloatingMenuPanel {
        if let panel { return panel }

        let size = NSSize(width: PanelMetrics.width, height: PanelMetrics.height)
        let panel = FloatingMenuPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = true
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.delegate = self
        panel.onCancel = { [weak self] in
            self?.dismissIfUnpinned()
        }

        let appState = state
        let rootView = FloatingPanelChrome(
            cornerRadius: Self.panelCornerRadius,
            content: MenuPanel(
                suppressLifecycle: true,
                onHeaderDragChanged: { [weak self] in self?.handleHeaderDragChanged() },
                onHeaderDragEnded: { [weak self] in self?.handleHeaderDragEnded() }
            )
            .environment(appState)
        )
        let hostingView = FirstMouseHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.cornerRadius = Self.panelCornerRadius
        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.masksToBounds = true
        panel.contentView = hostingView
        self.panel = panel
        return panel
    }

    private func positionPanel(_ panel: NSPanel) {
        let size = NSSize(width: PanelMetrics.width, height: PanelMetrics.height)
        let screens = NSScreen.screens
        let visibleFrames = screens.map(\.visibleFrame)

        let origin: NSPoint
        if state.isPanelPinned,
           let saved = pinnedOrigin,
           PanelPositioning.isOriginReachable(saved, panelSize: size, visibleFrames: visibleFrames) {
            origin = saved
        } else if let buttonFrame = statusItemButtonScreenFrame(),
                  let screen = statusItem?.button?.window?.screen ?? NSScreen.main ?? screens.first {
            origin = PanelPositioning.anchoredOrigin(
                panelSize: size,
                statusButtonFrame: buttonFrame,
                visibleFrame: screen.visibleFrame
            )
        } else if let screen = NSScreen.main ?? screens.first {
            let visible = screen.visibleFrame
            origin = NSPoint(
                x: round(visible.maxX - size.width - PanelPositioning.edgeMargin),
                y: round(visible.maxY - size.height - PanelPositioning.menuBarGap)
            )
        } else {
            origin = .zero
        }

        isPositioningProgrammatically = true
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
        isPositioningProgrammatically = false
    }

    private func statusItemButtonScreenFrame() -> NSRect? {
        guard let button = statusItem?.button, let buttonWindow = button.window else { return nil }
        return buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
    }

    // MARK: - Header Dragging (Pinned Only)

    private func handleHeaderDragChanged() {
        guard state.isPanelPinned, let panel else { return }
        let currentMouse = NSEvent.mouseLocation
        if dragStart == nil {
            dragStart = (mouse: currentMouse, origin: panel.frame.origin)
        }
        guard let start = dragStart else { return }
        let candidate = NSPoint(
            x: start.origin.x + (currentMouse.x - start.mouse.x),
            y: start.origin.y + (currentMouse.y - start.mouse.y)
        )
        let targetScreen = NSScreen.screens.first { $0.frame.contains(currentMouse) }
            ?? panel.screen
            ?? NSScreen.main
        let finalOrigin: NSPoint
        if let visible = targetScreen?.visibleFrame {
            finalOrigin = PanelPositioning.clampedDraggedOrigin(candidate, panelSize: panel.frame.size, visibleFrame: visible)
        } else {
            finalOrigin = NSPoint(x: round(candidate.x), y: round(candidate.y))
        }
        isPositioningProgrammatically = true
        panel.setFrameOrigin(finalOrigin)
        isPositioningProgrammatically = false
        pinnedOrigin = finalOrigin
    }

    private func handleHeaderDragEnded() {
        dragStart = nil
    }

    // MARK: - Auto-Dismiss & Monitors

    private func dismissIfUnpinned() {
        guard PanelPositioning.shouldAutoDismiss(
            isPinned: state.isPanelPinned,
            isVisible: panel?.isVisible == true,
            hasModalWindow: NSApp.modalWindow != nil
        ) else { return }
        hidePanel()
    }

    private func updateGlobalMouseMonitor() {
        let shouldMonitor = (panel?.isVisible == true) && !state.isPanelPinned
        if shouldMonitor {
            guard globalMouseMonitor == nil else { return }
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleGlobalMouseDown()
                }
            }
        } else {
            removeGlobalMouseMonitor()
        }
    }

    private func removeGlobalMouseMonitor() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
    }

    private func handleGlobalMouseDown() {
        guard let panel,
              PanelPositioning.shouldAutoDismiss(
                isPinned: state.isPanelPinned,
                isVisible: panel.isVisible,
                hasModalWindow: NSApp.modalWindow != nil
              ) else { return }
        let location = NSEvent.mouseLocation
        if panel.frame.contains(location) { return }
        if let buttonFrame = statusItemButtonScreenFrame(), buttonFrame.contains(location) { return }
        hidePanel()
    }

    private func updateStatusButtonHighlight() {
        let highlighted = (panel?.isVisible == true) && (panel?.isKeyWindow == true)
        statusItem?.button?.highlight(highlighted)
    }

    // MARK: - NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        updateStatusButtonHighlight()
    }

    func windowDidResignKey(_ notification: Notification) {
        updateStatusButtonHighlight()
    }

    func windowDidMove(_ notification: Notification) {
        guard !isPositioningProgrammatically, state.isPanelPinned, let origin = panel?.frame.origin else { return }
        pinnedOrigin = origin
    }
}

private final class FloatingMenuPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct FloatingPanelChrome<Content: View>: View {
    let cornerRadius: CGFloat
    let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.strongBorder, lineWidth: 0.5))
    }
}
