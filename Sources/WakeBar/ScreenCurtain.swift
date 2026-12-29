import AppKit
import LocalAuthentication

@MainActor
final class ScreenCurtain: NSObject {
    private let input = CurtainInput()
    private var mode: CurtainMode?
    private var windows: [CurtainWindow] = []
    private let blackout = DisplayBlackout()
    private var wake = TemporaryWake()
    private var authentication: LAContext?
    private var watch: Task<Void, Never>?
    private var warning: String?
    var reportError: ((String) -> Void)?

    var active: Bool { mode != nil }

    func start(_ mode: CurtainMode) throws {
        guard !active else { return }
        var error: NSError?
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw error ?? PowerError(tr("Authentication unavailable.", "系统验证不可用.", "認証を利用できません."))
        }
        input.onUnlock = { [weak self] in self?.requestUnlock() }
        do {
            try input.start(prompt: true)
            try wake.start(seconds: 0)
            self.mode = mode
            try cover()
        } catch {
            stop()
            throw error
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(displayChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(displayChanged), name: name, object: nil)
        }
        watch = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self else { return }
                if authentication != nil { continue }
                if !input.enabled && (windows.isEmpty || windows[0].ignoresMouseEvents) { inputFailed() }
                if blackout.active && !blackout.verified { displayChanged() }
            }
        }
    }

    private func cover() throws {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            throw PowerError(tr("No display detected.", "未检测到显示器.", "画面が見つかりません."))
        }
        if mode == .blackout {
            let displays = screens.compactMap { $0.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID }
            guard displays.count == screens.count,
                displays.allSatisfy({ CGDisplayIsInMirrorSet($0) == 0 }),
                blackout.begin(displays)
            else {
                throw PowerError(
                    tr(
                        "Can't verify blackout on every display. Use the lock screen instead.",
                        "无法确认所有显示器都已变黑, 请使用锁屏页.",
                        "すべての画面の暗転を確認できません. ロック画面を使用してください."))
            }
            hideWindows()
        } else {
            showWindows()
        }
    }

    private func showWindows() {
        let old = windows
        let interactive = !input.enabled || authentication != nil
        let message =
            authentication == nil
            ? warning
            : tr("Authenticate in the macOS dialog", "请在 macOS 系统对话框中验证身份", "macOS のダイアログで認証してください")
        windows = NSScreen.screens.map { screen in
            let window = CurtainWindow(frame: screen.frame, message: message, interactive: interactive)
            window.onUnlock = { [weak self] in self?.requestUnlock() }
            window.orderFrontRegardless()
            window.display()
            return window
        }
        for window in old { window.orderOut(nil) }
        if interactive {
            NSApp.activate()
            windows.first?.makeKey()
        }
        // 先提交锁屏窗口, 再恢复显示器的色彩, 避免直接露出桌面.
        CATransaction.flush()
        blackout.restore()
    }

    private func hideWindows() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
    }

    @objc private func displayChanged() {
        guard active else { return }
        if mode == .blackout {
            mode = .clock
            warning = tr(
                "Display changed. Click to authenticate.", "显示状态已变化, 已切换至锁屏页. 点击验证身份.",
                "画面の状態が変わりました. クリックして認証してください.")
        }
        showWindows()
    }

    private func inputFailed() {
        input.stop()
        mode = .clock
        warning = tr(
            "Input filter unavailable. Click to authenticate.", "本机键鼠拦截已失效. 请点击锁屏页验证身份.",
            "入力制限が無効になりました. クリックして認証してください.")
        showWindows()
    }

    func requestUnlock() {
        guard active, authentication == nil else { return }
        let context = LAContext()
        authentication = context
        showWindows()
        // 系统验证期间停止过滤, 密码只在 macOS 的验证框中输入.
        input.stop()
        let reason = tr("Return to the desktop", "返回桌面", "デスクトップに戻る")
        Task { @MainActor [weak self] in
            let success = await withCheckedContinuation { continuation in
                context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                    continuation.resume(returning: success)
                }
            }
            guard let self, self.authentication === context else { return }
            self.authentication = nil
            if success {
                self.stop()
                NSApp.deactivate()
            } else {
                self.resume()
            }
        }
    }

    private func resume() {
        do {
            try input.start(prompt: false)
        } catch {
            inputFailed()
            return
        }
        do {
            try cover()
        } catch {
            mode = .clock
            warning = error.localizedDescription
            showWindows()
        }
        NSApp.deactivate()
    }

    func stop() {
        watch?.cancel()
        watch = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        authentication?.invalidate()
        authentication = nil
        input.stop()
        blackout.restore()
        hideWindows()
        mode = nil
        warning = nil
        do { try wake.stop() } catch { reportError?(error.localizedDescription) }
    }
}
