import Foundation
import IOKit.pwr_mgt
import PowerIPC

actor PowerSystem {
    typealias Run = @Sendable (String, [String]) throws -> String
    private let run: Run
    private let write: @Sendable (PowerRequest) throws -> Void
    private let saverDomain: String
    private let preferences: UserDefaults
    private let profileKey = "screenSaverProfiles"

    init(
        run: @escaping Run = PowerSystem.execute, saverDomain: String = "com.apple.screensaver",
        write: @escaping @Sendable (PowerRequest) throws -> Void = PowerClient.send
    ) {
        self.run = run
        self.write = write
        self.saverDomain = saverDomain
        self.preferences = saverDomain == "com.apple.screensaver" ? .standard : UserDefaults(suiteName: saverDomain)!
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
            let tool = URL(fileURLWithPath: path).lastPathComponent
            throw PowerError(tr("\(tool) failed.", "\(tool) 执行失败.") + " " + text.prefix(100))
        }
        return text
    }

    private func saverTime() throws -> Int? {
        let domain = saverDomain as CFString
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) else {
            throw PowerError(tr("Could not sync screen saver settings.", "无法同步本机屏保偏好设置."))
        }
        guard
            let value = CFPreferencesCopyValue(
                "idleTime" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost
            )
        else { return nil }
        if let seconds = Int("\(value)"), seconds >= 0 { return seconds }
        throw PowerError(tr("Unknown screen saver delay.", "无法识别屏保时间."))
    }

    private func setSaver(_ value: Int?) throws {
        CFPreferencesSetValue(
            "idleTime" as CFString, value.map { $0 as CFNumber }, saverDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        guard try saverTime() == value else {
            throw PowerError(tr("Screen saver change did not take effect.", "屏保时间未生效."))
        }
    }

    private struct Profiles: Codable, Equatable {
        var source: Supply
        var battery: Int?
        var adapter: Int?

        subscript(_ source: Supply) -> Int? {
            get { source == .battery ? battery : adapter }
            set {
                if source == .battery { battery = newValue } else { adapter = newValue }
            }
        }
    }

    // macOS 只存一份 idleTime. 首次主动设置前沿用系统值, 此后只在换电源时切换.
    private func syncSaver(source: Supply, edits: Values = [:]) throws -> Profiles {
        let current = try saverTime()
        let stored = try preferences.data(forKey: profileKey).map { try JSONDecoder().decode(Profiles.self, from: $0) }
        var profiles = stored ?? Profiles(source: source, battery: current, adapter: current)
        if profiles.source == source { profiles[source] = current }
        profiles.source = source
        for choice in Supply.allCases {
            if let seconds = edits[.saver(choice)] { profiles[choice] = seconds }
        }
        if current != profiles[source] {
            guard try saverTime() == current else {
                throw PowerError(tr("Screen saver changed elsewhere. Try again.", "屏保时间已在别处修改, 请重试."))
            }
            try setSaver(profiles[source])
        }
        if profiles != stored && (stored != nil || !edits.isEmpty) {
            preferences.set(try JSONEncoder().encode(profiles), forKey: profileKey)
        }
        return profiles
    }

    private func readSnapshot(saverEdits: Values = [:]) throws -> Snapshot {
        var snapshot = try Snapshot(
            custom: run("/usr/bin/pmset", ["-g", "custom"]),
            live: run("/usr/bin/pmset", ["-g"]),
            battery: run("/usr/bin/pmset", ["-g", "batt"]),
            assertions: try? run("/usr/bin/pmset", ["-g", "assertions"])
        )
        if let source = snapshot.source {
            let profiles = try syncSaver(source: source, edits: saverEdits)
            for choice in Supply.allCases { snapshot.values[.saver(choice)] = profiles[choice] }
        }
        return snapshot
    }

    func read() throws -> Snapshot { try readSnapshot() }

    func apply(_ change: SettingsChange) throws -> Snapshot {
        let current = try read()
        let request = try change.request(against: current.values)
        let saverEdits = change.targets.filter { $0.key.isSaver }
        guard current.source != nil || saverEdits.isEmpty else {
            throw PowerError(tr("Unknown power source.", "无法识别供电状态."))
        }
        if request != PowerRequest() { try write(request) }
        let verified = try readSnapshot(saverEdits: saverEdits)
        guard change.targets.allSatisfy({ verified.values[$0.key] == $0.value }) else {
            throw PowerError(tr("Some changes failed. Showing current settings.", "部分设置未生效, 已刷新当前值."))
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
            tr("WakeBar · Keep awake", "醒屏 · 临时常亮") as CFString, nil, nil, nil,
            Double(seconds), kIOPMAssertionTimeoutActionTurnOff as CFString, &id
        )
        guard result == kIOReturnSuccess else {
            throw PowerError(tr("Could not keep awake (\(result)).", "无法开始临时常亮 (\(result))."))
        }
        assertion = id
        end = seconds > 0 ? Date().addingTimeInterval(Double(seconds)) : nil
    }

    mutating func stop() throws {
        guard let assertion else { return }
        guard IOPMAssertionRelease(assertion) == kIOReturnSuccess else {
            throw PowerError(tr("Could not end the session. Try again or quit.", "结束临时常亮失败, 请重试或退出醒屏."))
        }
        self.assertion = nil
        end = nil
    }
}
