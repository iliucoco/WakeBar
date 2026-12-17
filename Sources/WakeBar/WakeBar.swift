import Combine
import SwiftUI

@main
@MainActor
final class WakeBar: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let monitor = Monitor()
    private let panel = NSPopover()
    private var item: NSStatusItem!
    private var activity: AnyCancellable?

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
        button.setAccessibilityLabel("醒屏")
        activity = monitor.$temporary.sink { temporary in
            let title = temporary.active ? "醒屏 · 临时常亮中" : "醒屏"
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
        showPanel()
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
    func popoverDidClose(_ notification: Notification) { monitor.pause() }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.pause()
        monitor.stopTemporary()
    }
}
