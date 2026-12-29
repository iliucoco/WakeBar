import Combine
import IOKit.ps
import SwiftUI
import notify

@main
@MainActor
final class WakeBar: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let monitor = Monitor()
    private let curtain = ScreenCurtain()
    private let panel = NSPopover()
    private var serviceWindow: NSWindow?
    private var item: NSStatusItem!
    private var activity: AnyCancellable?
    private var powerTokens: [Int32] = []

    static func main() {
        let app = NSApplication.shared
        let delegate = WakeBar()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(togglePanel)
        activity = monitor.$temporary.combineLatest(monitor.$language).sink { temporary, language in
            let title =
                temporary.active
                ? "WakeBar · " + language.text("Keeping awake", "临时常亮中", "スリープを一時停止中")
                : "WakeBar"
            button.setAccessibilityLabel(title)
            let icon = menuBarIcon(keepingAwake: temporary.active)
            icon.accessibilityDescription = title
            button.image = icon
            button.toolTip = title
        }
        panel.delegate = self
        panel.behavior = .transient
        panel.animates = false
        curtain.reportError = { [weak monitor] in monitor?.message = $0 }
        panel.contentViewController = NSHostingController(
            rootView: Dashboard(monitor: monitor, showServiceGuide: { [weak self] in self?.showServiceGuide() }) {
                [weak self] mode in
                guard let self else { return }
                try self.curtain.start(mode)
                self.closePanel()
                NSApp.deactivate()
            })
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(sourceChanged), name: NSWorkspace.didWakeNotification, object: nil)
        for key in [kIOPSNotifyPowerSource, "com.apple.system.powermanagement.prefschange"] {
            var token: Int32 = 0
            if notify_register_dispatch(key, &token, .main, { [weak self] _ in self?.sourceChanged() })
                == NOTIFY_STATUS_OK
            {
                powerTokens.append(token)
            } else {
                monitor.message = tr("Unable to monitor power changes.", "无法监听电源变化.", "電源の変更を検出できません.")
            }
        }
        monitor.prepareService()
        sourceChanged()
        if monitor.offersInstallation, !UserDefaults.standard.bool(forKey: "powerServiceGuideShown") {
            showServiceGuide()
        }
    }

    private func showServiceGuide() {
        closePanel()
        monitor.serviceGuideVisible = true
        monitor.serviceMessage = nil
        monitor.refresh()
        if serviceWindow == nil {
            let guide = PowerServiceGuide(monitor: monitor) { [weak self] in self?.serviceWindow?.close() }
            let window = NSWindow(contentViewController: NSHostingController(rootView: guide))
            window.styleMask = [.titled, .closable]
            window.delegate = self
            window.isReleasedWhenClosed = false
            window.title = "WakeBar"
            window.center()
            serviceWindow = window
        }
        NSApp.activate()
        serviceWindow?.makeKeyAndOrderFront(nil)
        if PowerInstallation.inApplications {
            UserDefaults.standard.set(true, forKey: "powerServiceGuideShown")
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === serviceWindow else { return }
        monitor.serviceGuideVisible = false
        serviceWindow = nil
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if serviceWindow?.isVisible == true { monitor.refresh() }
    }

    @objc private func sourceChanged() { monitor.refresh() }

    func applicationDidResignActive(_ notification: Notification) { closePanel() }

    @objc private func closePanel() {
        if panel.isShown { panel.performClose(nil) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    @objc private func togglePanel() {
        if panel.isShown {
            panel.performClose(nil)
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        if curtain.active {
            curtain.requestUnlock()
            return
        }
        if let serviceWindow, serviceWindow.isVisible {
            NSApp.activate()
            serviceWindow.makeKeyAndOrderFront(nil)
            return
        }
        guard let button = item.button, !panel.isShown else { return }
        NSApp.activate()
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panel.contentViewController?.view.window?.makeKey()
    }

    func popoverWillShow(_ notification: Notification) { monitor.watch() }

    func popoverDidShow(_ notification: Notification) {
        guard let window = panel.contentViewController?.view.window else { return }
        window.makeFirstResponder(nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(panelLostFocus),
            name: NSWindow.didResignKeyNotification, object: window)
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(keepPanelVisible), name: name, object: window)
        }
        keepPanelVisible()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        keepPanelVisible()
    }

    @objc private func keepPanelVisible() {
        // 等 AppKit 完成菜单栏定位和内容布局, 再纠正越界的弹窗.
        DispatchQueue.main.async { [weak self] in
            guard let self, panel.isShown, let window = panel.contentViewController?.view.window,
                let screen = item.button?.window?.screen ?? window.screen
            else { return }
            let origin = Self.panelOrigin(for: window.frame, in: screen.visibleFrame)
            if origin != window.frame.origin { window.setFrameOrigin(origin) }
        }
    }

    nonisolated static func panelOrigin(for frame: NSRect, in visible: NSRect) -> NSPoint {
        NSPoint(
            x: max(visible.minX, min(frame.minX, visible.maxX - frame.width)),
            y: min(visible.maxY - frame.height, max(frame.minY, visible.minY)))
    }

    @objc private func panelLostFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.panel.contentViewController?.view.window?.isKeyWindow != true else { return }
            self.closePanel()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        for name in [NSWindow.didResignKeyNotification, NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        monitor.pause()
    }

    func applicationWillTerminate(_ notification: Notification) {
        curtain.stop()
        monitor.pause()
        for token in powerTokens { notify_cancel(token) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        monitor.stopTemporary()
    }
}
