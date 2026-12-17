import Foundation
import IOKit.pwr_mgt

actor PowerSystem {
    typealias Run = @Sendable (String, [String]) throws -> String
    private let run: Run
    private let saverDomain: String

    init(run: @escaping Run = PowerSystem.execute, saverDomain: String = "com.apple.screensaver") {
        self.run = run
        self.saverDomain = saverDomain
    }

    static func execute(_ path: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else {
            if text.contains("(-128)") { throw PowerError("已取消授权, 未写入设置.") }
            throw PowerError("\(process.executableURL!.lastPathComponent) 执行失败. \(text.prefix(120))")
        }
        return text
    }

    private func saverTime() throws -> Int? {
        let domain = saverDomain as CFString
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) else {
            throw PowerError("无法同步本机屏保偏好设置.")
        }
        guard
            let value = CFPreferencesCopyValue(
                "idleTime" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost
            )
        else { return nil }
        if let seconds = Int("\(value)"), seconds >= 0 { return seconds }
        throw PowerError("无法识别屏保时间.")
    }

    func read() throws -> Snapshot {
        try Snapshot(
            custom: run("/usr/bin/pmset", ["-g", "custom"]),
            live: run("/usr/bin/pmset", ["-g"]),
            battery: run("/usr/bin/pmset", ["-g", "batt"]),
            saverSeconds: saverTime(),
            assertions: try? run("/usr/bin/pmset", ["-g", "assertions"])
        )
    }

    func apply(_ draft: Draft) throws -> Snapshot {
        let current = try read().values
        let commands = try draft.commands(against: current)
        if !commands.isEmpty {
            let command = commands.joined(separator: " && ")
            let script = "do shell script \"\(command)\" with administrator privileges"
            _ = try run("/usr/bin/osascript", ["-e", script])
        }
        if let seconds = draft.changes[.saver]?.target, current[.saver] != seconds {
            guard try saverTime() == current[.saver] else {
                throw PowerError("屏保时间已在其他位置修改, 请核对当前设置.")
            }
            CFPreferencesSetValue(
                "idleTime" as CFString, seconds as CFNumber, saverDomain as CFString,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost
            )
        }
        let verified = try read()
        guard draft.changes.allSatisfy({ verified.values[$0.key] == $0.value.target }) else {
            throw PowerError("部分设置未生效, 请核对保留的待应用项.")
        }
        return verified
    }
}

struct TemporaryWake {
    private(set) var assertion: IOPMAssertionID?
    private(set) var end: Date?
    var active: Bool { assertion != nil }

    mutating func start(seconds: Int) throws {
        guard !active else { return }
        var id: IOPMAssertionID = 0
        // 显示器常亮断言也会阻止空闲睡眠, 不影响强制睡眠或屏保偏好.
        let result = IOPMAssertionCreateWithDescription(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            "醒屏 · 临时常亮" as CFString, nil, nil, nil,
            Double(seconds), kIOPMAssertionTimeoutActionTurnOff as CFString, &id
        )
        guard result == kIOReturnSuccess else { throw PowerError("无法开始临时常亮 (\(result)).") }
        assertion = id
        end = seconds > 0 ? Date().addingTimeInterval(Double(seconds)) : nil
    }

    mutating func stop() throws {
        guard let assertion else { return }
        guard IOPMAssertionRelease(assertion) == kIOReturnSuccess else {
            throw PowerError("结束临时常亮失败, 请重试或退出醒屏.")
        }
        self.assertion = nil
        end = nil
    }
}
