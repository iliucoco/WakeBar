import Foundation
import IOKit.pwr_mgt
import PowerIPC

actor PowerSystem {
    typealias Run = @Sendable (String, [String]) throws -> String
    private let run: Run
    private let power: @Sendable () -> PowerSource
    let sleepDisabled: @Sendable () -> Bool?
    private let serviceWrite: (@Sendable (PowerRequest) throws -> Void)?
    nonisolated var requiresAdministrator: Bool { serviceWrite == nil }
    private let saverDomain: String
    private let preferences: UserDefaults
    private let profileKey = "screenSaverProfiles"

    init(
        run: @escaping Run = PowerSystem.execute, saverDomain: String = "com.apple.screensaver",
        power: @escaping @Sendable () -> PowerSource = PowerSource.current,
        sleepDisabled: @escaping @Sendable () -> Bool? = PowerSystem.kernelSleepDisabled,
        serviceWrite: (@Sendable (PowerRequest) throws -> Void)? = PowerClient.hasSigningTeam ? PowerClient.send : nil
    ) {
        self.run = run
        self.power = power
        self.sleepDisabled = sleepDisabled
        self.serviceWrite = serviceWrite
        self.saverDomain = saverDomain
        self.preferences = saverDomain == "com.apple.screensaver" ? .standard : UserDefaults(suiteName: saverDomain)!
    }

    // pmset -g 读取保存的偏好, IOPMrootDomain 反映内核收到的设置.
    static func kernelSleepDisabled() -> Bool? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool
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
            throw PowerError(tr("\(tool) failed.", "\(tool) 执行失败.", "\(tool) の実行に失敗しました.") + " " + text.prefix(100))
        }
        return text
    }

    private func saverTime() throws -> Int? {
        let domain = saverDomain as CFString
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) else {
            throw PowerError(tr("Could not sync screen saver settings.", "无法同步本机屏保偏好设置.", "スクリーンセーバの設定を同期できません."))
        }
        guard
            let value = CFPreferencesCopyValue(
                "idleTime" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost
            )
        else { return nil }
        if let seconds = Int("\(value)"), seconds >= 0 { return seconds }
        throw PowerError(tr("Unknown screen saver delay.", "无法识别屏保时间.", "スクリーンセーバの開始時間を認識できません."))
    }

    private func setSaver(_ value: Int?) throws {
        CFPreferencesSetValue(
            "idleTime" as CFString, value.map { $0 as CFNumber }, saverDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        guard try saverTime() == value else {
            throw PowerError(tr("Screen saver change did not take effect.", "屏保时间未生效.", "スクリーンセーバの開始時間が反映されませんでした."))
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
                throw PowerError(
                    tr(
                        "Screen saver changed elsewhere. Try again.", "屏保时间已在别处修改, 请重试.",
                        "スクリーンセーバの設定がほかで変更されました. やり直してください."))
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
            power: power(), blockers: Blocker.current()
        )
        snapshot.kernelSleepDisabled = sleepDisabled()
        if let source = snapshot.source {
            let profiles = try syncSaver(source: source, edits: saverEdits)
            for choice in Supply.allCases { snapshot.values[.saver(choice)] = profiles[choice] }
        }
        return snapshot
    }

    func read() throws -> Snapshot { try readSnapshot() }

    func refresh(_ previous: Snapshot?, changes: Set<StateChange>) throws -> Snapshot {
        guard var snapshot = previous, !changes.contains(.settings) else { return try read() }
        if changes.contains(.battery) {
            let current = power()
            if current.source != snapshot.source { return try read() }
            if current != snapshot.power {
                snapshot.power = current
                snapshot.date = Date()
            }
        }
        if changes.contains(.assertions) {
            let blockers = Blocker.current()
            if blockers != snapshot.blockers {
                snapshot.blockers = blockers
                snapshot.date = Date()
            }
        }
        return snapshot
    }

    func installationStatus() -> PowerInstallation.Status { PowerInstallation.status() }

    func configureService(remove: Bool) throws {
        let command: String
        let prompt: String
        if remove {
            command = PowerInstallation.uninstall
            prompt = tr("Remove WakeBar's background power service.", "卸载 WakeBar 后台电源服务.", "WakeBar の電源サービスを削除します.")
        } else {
            guard PowerInstallation.inApplications else {
                throw PowerError(
                    tr(
                        "Move WakeBar to Applications first.", "请先把 WakeBar 拖到应用程序文件夹.",
                        "先に WakeBar をアプリケーションに移動してください."))
            }
            _ = try run("/usr/bin/codesign", ["--verify", "--strict", "--deep", PowerInstallation.appPath])
            let digest = Bundle.main.infoDictionary?["PowerServiceSHA256"] as? String ?? ""
            command = try PowerInstallation.install(hash: PowerRequest.currentHash(), digest: digest)
            prompt = tr(
                "Install WakeBar's background power service for administrator accounts.",
                "为管理员账户安装 WakeBar 后台电源服务.", "管理者用の WakeBar 電源サービスをインストールします.")
        }
        try authorize(
            command, prompt: prompt,
            failure: tr(
                "Could not change the power service. Check background permissions.",
                "后台服务操作失败, 请检查管理员权限和后台运行权限.", "電源サービスを変更できません. 権限を確認してください."))
    }

    private func write(_ request: PowerRequest, installed: Bool) throws {
        if let serviceWrite { return try serviceWrite(request) }
        if installed { return try PowerClient.sendInstalled(request) }

        // arguments() 只生成固定选项和白名单内的整数. 一次手动操作只请求一次授权.
        let command = try request.arguments().map { "/usr/bin/pmset " + $0.joined(separator: " ") }
            .joined(separator: " && ")
        let prompt = tr(
            "WakeBar needs administrator approval to change power settings.",
            "WakeBar 需要管理员授权才能修改电源设置.", "WakeBar が電源設定を変更するには管理者の承認が必要です.")
        try authorize(
            command, prompt: prompt,
            failure: tr(
                "Could not change power settings. Check administrator access.",
                "无法修改电源设置, 请检查管理员权限.", "電源設定を変更できません. 管理者権限を確認してください."))
    }

    private func authorize(_ command: String, prompt: String, failure: String) throws {
        let script = """
            on run argv
                try
                    do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges
                    return 0
                on error number errorCode
                    return errorCode
                end try
            end run
            """
        let result = try run("/usr/bin/osascript", ["-e", script, command, prompt])
        switch result {
        case "0": return
        case "-128", "-60006":
            throw PowerError(tr("Authorization canceled.", "已取消管理员授权.", "管理者の承認をキャンセルしました."))
        default:
            throw PowerError(failure)
        }
    }

    func apply(_ change: SettingsChange, installed: Bool = false) async throws -> Snapshot {
        let current = try read()
        var request = try change.request(against: current.values)
        if let target = change.targets[.disableSleep], current.sleepMismatch {
            request.disableSleep = target == 1
        }
        let saverEdits = change.targets.filter { $0.key.isSaver }
        guard current.source != nil || saverEdits.isEmpty else {
            throw PowerError(tr("Unknown power source.", "无法识别供电状态.", "電源の種類を認識できません."))
        }
        if request != PowerRequest() { try write(request, installed: installed) }
        var verified = try readSnapshot(saverEdits: saverEdits)
        if request.disableSleep != nil && verified.sleepMismatch {
            // powerd 异步应用设置, 给内核一次同步的机会.
            try await Task.sleep(for: .milliseconds(250))
            verified = try read()
        }
        guard change.targets.allSatisfy({ verified.values[$0.key] == $0.value }),
            change.targets[.disableSleep] == nil || !verified.sleepMismatch
        else {
            throw PowerError(
                tr(
                    "Some changes failed. Showing current settings.", "部分设置未生效, 已刷新当前值.",
                    "一部の設定が反映されなかったため, 現在の値を再取得しました."))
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
            ("WakeBar · " + tr("Keep awake", "临时常亮", "スリープを一時停止")) as CFString, nil, nil, nil,
            Double(seconds), kIOPMAssertionTimeoutActionTurnOff as CFString, &id
        )
        guard result == kIOReturnSuccess else {
            throw PowerError(
                tr("Could not keep awake (\(result)).", "无法开始临时常亮 (\(result)).", "スリープを一時停止できません (\(result))."))
        }
        assertion = id
        end = seconds > 0 ? Date().addingTimeInterval(Double(seconds)) : nil
    }

    mutating func stop() throws {
        guard let assertion else { return }
        guard IOPMAssertionRelease(assertion) == kIOReturnSuccess else {
            throw PowerError(
                tr(
                    "Could not end the session. Try again or quit.", "结束临时常亮失败, 请重试或退出 WakeBar.",
                    "一時停止を解除できません. やり直すか WakeBar を終了してください."))
        }
        self.assertion = nil
        end = nil
    }
}
