@preconcurrency import ApplicationServices
import Foundation

@MainActor
final class CurtainInput {
    enum Action { case pass, block, unlock }

    private static let events: [CGEventType] = [
        .keyDown, .keyUp, .flagsChanged, .scrollWheel, .mouseMoved,
        .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged,
    ]
    private static let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var onUnlock: (() -> Void)?

    nonisolated static func action(for type: CGEventType, sourcePID: Int64) -> Action {
        // Quartz 通常将硬件事件标记为 PID 0. 这只能区分常见输入来源, 不能验证进程身份.
        if sourcePID > 0 { return .pass }
        switch type {
        case .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown: return .unlock
        default: return .block
        }
    }

    var enabled: Bool {
        guard let tap else { return false }
        return CFMachPortIsValid(tap) && CGEvent.tapIsEnabled(tap: tap)
    }

    static func hasAccess(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        var options: [String: Any] = [key: prompt]
        // macOS 27.3 起, 只获准操作单个 App 也可能通过普通的信任检查.
        #if compiler(>=6.4.4)
            if #available(macOS 27.3, *) {
                options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = kAXTrustedCheckTargetAllApplications
            }
        #endif
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    func start(prompt: Bool) throws {
        guard Self.hasAccess(prompt: prompt) else {
            throw PowerError(
                tr(
                    "Allow WakeBar to filter local input, then try again.", "请先允许 WakeBar 拦截本机键鼠输入.",
                    "キーボードとマウスの入力を制限するため, WakeBar を許可してください."))
        }
        let error = PowerError(
            tr(
                "Can't filter local input. Check permissions and reopen WakeBar.",
                "无法拦截本机键鼠. 请检查控制权限并重新打开 WakeBar.",
                "キーボードとマウスを制限できません. 権限を確認し, WakeBar を開き直してください."))
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: Self.mask,
                callback: { _, type, event, info in
                    guard let info else { return Unmanaged.passUnretained(event) }
                    let input = Unmanaged<CurtainInput>.fromOpaque(info).takeUnretainedValue()
                    return MainActor.assumeIsolated { input.filter(type, event) }
                }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        else { throw error }
        tap = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        // macOS 可能只移除无权限监听的键盘事件, 同时保留一个有效的鼠标过滤器.
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success, count > 0 else {
            stop()
            throw error
        }
        var taps = Array(repeating: CGEventTapInformation(), count: Int(count))
        guard enabled, CGGetEventTapList(count, &taps, &count) == .success,
            taps.contains(where: {
                $0.tappingProcess == getpid() && $0.enabled && $0.eventsOfInterest & Self.mask == Self.mask
            })
        else {
            stop()
            throw error
        }
    }

    private func filter(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if type == .tapDisabledByTimeout, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return nil
        }
        switch Self.action(for: type, sourcePID: event.getIntegerValueField(.eventSourceUnixProcessID)) {
        case .pass: return Unmanaged.passUnretained(event)
        case .block: return nil
        case .unlock:
            DispatchQueue.main.async { [weak self] in self?.onUnlock?() }
            return nil
        }
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }
}
