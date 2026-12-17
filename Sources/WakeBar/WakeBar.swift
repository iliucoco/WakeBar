import Combine
import IOKit.ps
import SwiftUI
import notify

@main
@MainActor
final class WakeBar: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let monitor = Monitor()
    private let panel = NSPopover()
    private var item: NSStatusItem!
    private var activity: AnyCancellable?
    private var sourceToken: Int32 = 0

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
            let chinese = language.resolved() == .chinese
            let title =
                chinese
                ? (temporary.active ? "醒屏 · 临时常亮中" : "醒屏")
                : (temporary.active ? "WakeBar · Keeping awake" : "WakeBar")
            button.setAccessibilityLabel(title)
            button.image = NSImage(
                systemSymbolName: temporary.active ? "sun.max.fill" : "sun.max",
                accessibilityDescription: title
            )
            button.toolTip = title
        }
        panel.delegate = self
        panel.behavior = .transient
        panel.animates = false
        panel.contentViewController = NSHostingController(rootView: Dashboard(monitor: monitor))
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(sourceChanged), name: NSWorkspace.didWakeNotification, object: nil)
        if notify_register_dispatch(
            kIOPSNotifyPowerSource, &sourceToken, .main,
            { [weak self] _ in
                self?.sourceChanged()
            }) != NOTIFY_STATUS_OK
        {
            monitor.message = tr("Unable to monitor power changes.", "无法监听供电变化.")
        }
        monitor.prepareService()
        sourceChanged()
    }

    @objc private func sourceChanged() { monitor.powerSourceChanged() }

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
    }

    @objc private func panelLostFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.panel.contentViewController?.view.window?.isKeyWindow != true else { return }
            self.closePanel()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        monitor.pause()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.pause()
        notify_cancel(sourceToken)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        monitor.stopTemporary()
    }
}
