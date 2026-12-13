import AppKit
import SwiftUI

@main
@MainActor
enum TinyClashApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var termSource: DispatchSourceSignal?
    private var panelController: StatusBarPanelController?
    #if TINYCLASH_PREVIEW
    private var previewWindow: NSWindow?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = makeMainMenu()
        // kill / launchctl 发来的 SIGTERM 默认直接结束进程，跳过 shutdown，内核和系统代理会残留；
        // 转成正常退出流程。terminate 要等主线程上的 shutdown 任务，不能在主队列回调里直接调用
        // （会互相等待卡死），改为经 run loop 定时器调度。
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)
        }
        source.resume()
        termSource = source

        let controller = StatusBarPanelController(state: AppState.shared)
        controller.start()
        panelController = controller

        Task { @MainActor in await AppState.shared.bootstrap() }

        #if TINYCLASH_PREVIEW
        if UserDefaults.standard.bool(forKey: "uiPanelPreview") {
            showPreviewWindow()
        }
        #endif
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        panelController?.teardown()
        Task { @MainActor in
            await AppState.shared.shutdown()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            urls.forEach(AppState.shared.handleOpenURL)
            if AppState.shared.addSubscriptionRequest != nil {
                panelController?.showPanel()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController?.showPanel()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// 提供标准应用与编辑菜单，确保输入框内的 ⌘C/⌘V/⌘X/⌘A/⌘Z 与 ⌘Q 正常工作，同时不创建任何多余窗口
    private func makeMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 TinyClash", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        return mainMenu
    }

    #if TINYCLASH_PREVIEW
    private func showPreviewWindow() {
        let size = NSSize(width: PanelMetrics.width, height: PanelMetrics.height)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "TinyClash 面板预览"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: MenuPanel().environment(AppState.shared))
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        previewWindow = window
    }
    #endif
}
