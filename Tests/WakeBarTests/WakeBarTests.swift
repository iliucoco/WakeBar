import Foundation
import PowerIPC
import Testing
import os

@testable import WakeBar

private let profiles = """
    Battery Power:
     sleep                15
     displaysleep         5
     disksleep            10
     Sleep On Power Button 1
    AC Power:
     displaysleep         0
     sleep                0
    UPS Power:
     sleep                60
    """

@Test func readBothProfilesAndGlobalState() throws {
    let snapshot = try Snapshot(
        custom: profiles, live: "SleepDisabled\t\t1\n sleep 15 (sleep prevented by powerd)",
        power: PowerSource(source: .battery, percent: 89), blockers: nil
    )
    #expect(snapshot.values[.display(.battery)] == 5)
    #expect(snapshot.values[.sleep(.battery)] == 15)
    #expect(snapshot.values[.sleep(.adapter)] == 0)
    #expect(snapshot.values[.display(.adapter)] == 0)
    #expect(snapshot.values[.disableSleep] == 1)
    #expect(snapshot.source == .battery)
    #expect(snapshot.percent == 89)
    #expect(Setting.saver(.adapter).label(300) == tr("5 min", "5 分钟", "5分"))
    #expect(Setting.saver(.battery).label(90) == tr("90 sec", "90 秒", "90秒"))
}

@Test func missingIsNotDisabled() throws {
    let result = try Snapshot(
        custom: "AC Power:\n sleep 0", live: "", power: .init(source: .adapter, percent: nil), blockers: []
    )
    #expect(result.values[.display(.battery)] == nil)
    #expect(result.values[.disableSleep] == nil)
    #expect(result.source == .adapter)
    #expect(Setting.saver(.battery).label(result.values[.saver(.battery)]) == tr("Not set", "未设置", "未設定"))
    #expect(throws: PowerError.self) {
        try Snapshot(custom: "", live: "", power: .init(source: nil, percent: nil), blockers: nil)
    }
}

@Test func filterAndGroupAssertions() throws {
    let list = Blocker.parse([
        17: [["Process Name": "WindowServer", "AssertType": "UserIsActive"]],
        99: [
            ["Process Name": "My Player", "AssertType": "PreventUserIdleDisplaySleep"],
            ["Process Name": "My Player", "AssertType": "PreventUserIdleSystemSleep"],
            ["Process Name": "My Player", "AssertType": "PreventUserIdleSystemSleep"],
            ["Process Name": "My Player", "AssertType": "PreventSystemSleep", "AssertLevel": 0],
        ],
        101: [["Process Name": "powerd", "AssertType": "PreventSystemSleep"]],
    ])
    try #require(list.map(\.pid) == [99, 101])
    #expect(list.map(\.name) == ["My Player", "powerd"])
    let idle = tr("Idle sleep", "空闲睡眠", "自動スリープ")
    #expect(list[0].requests.map(\.kind) == [tr("Display sleep", "自动息屏", "画面をオフ"), idle, idle])
    #expect(list[1].requests.map(\.kind) == [tr("System sleep", "系统睡眠", "システムスリープ")])
}

@Test func keepSleepRequestReasonsAndTimingSeparate() throws {
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    let entries: [[String: Any]] = [
        [
            "Process Name": "Player", "AssertType": "PreventUserIdleSystemSleep",
            "AssertName": "Audio", "HumanReadableReason": " Playing music ", "Details": "AirPlay",
            "AssertStartWhen": start, "TimeoutSeconds": 120,
        ],
        [
            "AssertType": "PreventUserIdleSystemSleep", "AssertName": "Sync", "HumanReadableReason": " ",
            "Details": "Sync", "TimeoutSeconds": 0,
        ],
        ["AssertType": "PreventUserIdleSystemSleep", "Details": "Export", "AssertStartWhen": "invalid"],
        ["AssertType": "PreventUserIdleSystemSleep", "AssertLevel": 0, "AssertName": "Finished"],
    ]
    let item = try #require(Blocker.parse([12: entries]).first)
    #expect(item.requests.map(\.reason) == ["Playing music", "Sync", "Export"])
    #expect(item.requests.map(\.details) == ["AirPlay", nil, nil])
    #expect(item.requests.map(\.started) == [start, nil, nil])
    #expect(item.requests.map(\.timeout) == [120, nil, nil])
}

@Test func presetsOnlyWriteChangedFields() throws {
    let current = Preset.always.values
    let change = SettingsChange(targets: Preset.balanced.values, original: current)
    #expect(
        try change.request(against: current).arguments() == [
            ["-b", "displaysleep", "5", "sleep", "15"], ["-a", "disablesleep", "0"],
        ])
    #expect(try change.request(against: Preset.balanced.values).arguments().isEmpty)
    let single = SettingsChange(targets: [.sleep(.adapter): 30], original: current)
    #expect(try single.request(against: current).arguments() == [["-c", "sleep", "30"]])
}

@Test func protectExternalEditsAndRejectInvalidValues() throws {
    var current = Preset.open.values
    let change = SettingsChange(targets: [.display(.battery): 10], original: current)
    current[.sleep(.battery)] = 30
    #expect(try change.request(against: current).batteryDisplay == 10)
    current[.display(.battery)] = 5
    #expect(throws: PowerError.self) { try change.request(against: current) }
    let invalid = SettingsChange(targets: [.display(.battery): -1], original: current)
    #expect(throws: PowerError.self) { try invalid.request(against: current) }
    let unavailable = SettingsChange(targets: [.disableSleep: 1], original: [:])
    #expect(throws: PowerError.self) { try unavailable.request(against: [:]) }
}

@Test func privilegedRequestIsRestricted() throws {
    var request = PowerRequest()
    request.batterySleep = 5
    request.adapterDisplay = 0
    request.disableSleep = true
    let decoded = try JSONDecoder().decode(PowerRequest.self, from: JSONEncoder().encode(request))
    #expect(
        try decoded.arguments() == [
            ["-b", "sleep", "5"], ["-c", "displaysleep", "0"], ["-a", "disablesleep", "1"],
        ])
    request.adapterSleep = -1
    #expect(throws: CocoaError.self) { try request.arguments() }
    request.adapterSleep = 999
    #expect(throws: CocoaError.self) { try request.arguments() }
}

@Test func appNameIsIndependentOfLanguage() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let localizations = Language.allCases.filter { $0 != .system }
    let files = ["Info.plist"] + localizations.map { "Resources/\($0.rawValue).lproj/InfoPlist.strings" }
    for file in files {
        let data = try Data(contentsOf: root.appendingPathComponent(file))
        let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        #expect(info?["CFBundleName"] as? String == "WakeBar", "\(file)")
        #expect(info?["CFBundleDisplayName"] as? String == "WakeBar", "\(file)")
    }
}

@Test func followsSystemLanguage() {
    #expect(Language.system.resolved(["zh-Hans-CN"]) == .chinese)
    #expect(Language.system.resolved(["en-GB"]) == .english)
    #expect(Language.system.resolved(["ja-JP", "en"]) == .japanese)
    #expect(Language.system.resolved(["fr", "ja"]) == .japanese)
    #expect(Language.japanese.resolved(["zh-CN"]) == .japanese)
    #expect(Language.japanese.text("Display sleep", "自动息屏", "画面をオフ") == "画面をオフ")
    #expect(Language.system.resolved(["de-DE"]) == .english)
    #expect(Language.english.resolved(["zh-CN"]) == .english)
    #expect(Language.chinese.resolved(["en-US"]) == .chinese)
}

private func testDomain() -> String { "local.coco.WakeBarTests.\(UUID().uuidString)" }

private func clearDomain(_ domain: String) {
    UserDefaults.standard.removePersistentDomain(forName: domain)
    CFPreferencesSetValue(
        "idleTime" as CFString, nil, domain as CFString,
        kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
}

private func adapter() -> PowerSource { PowerSource(source: .adapter, percent: nil) }

private func fakeRead(_ args: [String]) -> String {
    switch args {
    case ["-g", "custom"]: profiles
    case ["-g"]: "SleepDisabled 0"
    default: ""
    }
}

@Test func separateScreenSaversSurvivePowerSwitchesAndRelaunch() async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let source = OSAllocatedUnfairLock(initialState: Supply.battery)
    let run: PowerSystem.Run = { path, args in
        #expect(path == "/usr/bin/pmset")
        return fakeRead(args)
    }
    let supply: @Sendable () -> PowerSource = { PowerSource(source: source.withLock { $0 }, percent: 80) }
    let power = PowerSystem(
        run: run, saverDomain: domain, power: supply, write: { _ in Issue.record("Unexpected power request") })
    let initial = try await power.read()
    #expect(initial.values[.saver(.battery)] == nil)
    let off = SettingsChange(targets: [.saver(.battery): 0], original: initial.values)
    let battery = try await power.apply(off)
    #expect(battery.values[.saver(.battery)] == 0)
    #expect(battery.values[.saver(.adapter)] == nil)
    let delay = SettingsChange(targets: [.saver(.adapter): 300], original: battery.values)
    let edited = try await power.apply(delay)
    #expect(edited.values[.saver(.battery)] == 0)
    #expect(edited.values[.saver(.adapter)] == 300)
    func idleTime() throws -> String {
        try PowerSystem.execute("/usr/bin/defaults", ["-currentHost", "read", domain, "idleTime"])
    }
    #expect(try idleTime() == "0")
    source.withLock { $0 = .adapter }
    let reopened = PowerSystem(run: run, saverDomain: domain, power: supply)
    #expect(try await reopened.read().values[.saver(.adapter)] == 300)
    #expect(try idleTime() == "300")
    _ = try PowerSystem.execute("/usr/bin/defaults", ["-currentHost", "write", domain, "idleTime", "-int", "900"])
    #expect(try await reopened.read().values[.saver(.adapter)] == 900)
    source.withLock { $0 = .battery }
    #expect(try await reopened.read().values[.saver(.battery)] == 0)
    #expect(try idleTime() == "0")
    source.withLock { $0 = .adapter }
    #expect(try await reopened.read().values[.saver(.adapter)] == 900)
    #expect(try idleTime() == "900")
}

@Test func successfulAdminWriteVerified() async throws {
    let applied = OSAllocatedUnfairLock(initialState: false)
    let domain = testDomain()
    defer { clearDomain(domain) }
    let system = PowerSystem(
        run: { path, args in
            #expect(path == "/usr/bin/pmset")
            if applied.withLock({ $0 }) {
                if args == ["-g"] { return "SleepDisabled 1" }
                if args == ["-g", "custom"] {
                    return profiles.replacingOccurrences(of: "displaysleep         5", with: "displaysleep 10")
                }
            }
            return fakeRead(args)
        }, saverDomain: domain, power: adapter,
        write: { request in
            let arguments = try request.arguments()
            #expect(arguments == [["-b", "displaysleep", "10"], ["-a", "disablesleep", "1"]])
            applied.withLock { $0 = true }
        })
    let change = SettingsChange(targets: [.display(.battery): 10, .disableSleep: 1], original: Preset.balanced.values)
    let snapshot = try await system.apply(change)
    #expect(snapshot.values[.display(.battery)] == 10)
    #expect(snapshot.values[.disableSleep] == 1)
}

@Test(arguments: [true, false])
func unavailableServiceOrIncompleteWriteIsNotSuccess(unavailable: Bool) async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let system = PowerSystem(
        run: { _, args in fakeRead(args) }, saverDomain: domain, power: adapter,
        write: { _ in
            if unavailable { throw PowerError("No permission") }
        })
    let original = try await system.read().values
    let change = SettingsChange(targets: [.disableSleep: 1, .saver(.adapter): 60], original: original)
    await #expect(throws: PowerError.self) { try await system.apply(change) }
    let current = try await system.read().values
    #expect(current[.saver(.adapter)] == (unavailable ? nil : 60))
    #expect(current[.disableSleep] == 0)
}

@Test func temporaryWakeTimesOutOnThisMac() async throws {
    func hasAssertion() throws -> Bool {
        let list = try #require(Blocker.current())
        return list.contains {
            $0.pid == Int(ProcessInfo.processInfo.processIdentifier)
                && $0.requests.contains { $0.kind == tr("Display sleep", "自动息屏", "画面をオフ") }
        }
    }

    var wake = TemporaryWake()
    try wake.start(seconds: 2)
    defer { try? wake.stop() }
    #expect(try hasAssertion())
    try await Task.sleep(for: .seconds(3))
    #expect(try !hasAssertion())
    try wake.stop()
    #expect(!wake.active)
}

@Test func incrementalUpdatesAvoidReadingUnchangedSettings() async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let reads = OSAllocatedUnfairLock(initialState: 0)
    let source = OSAllocatedUnfairLock(initialState: PowerSource(source: .battery, percent: 80))
    let system = PowerSystem(
        run: { _, args in
            reads.withLock { $0 += 1 }
            return fakeRead(args)
        }, saverDomain: domain, power: { source.withLock { $0 } })
    let initial = try await system.read()
    let same = try await system.refresh(initial, changes: [.battery])
    #expect(same.date == initial.date)
    source.withLock { $0 = PowerSource(source: .battery, percent: 79) }
    let battery = try await system.refresh(same, changes: [.battery, .assertions])
    #expect(battery.percent == 79)
    #expect(reads.withLock { $0 } == 2)
    source.withLock { $0 = adapter() }
    let switched = try await system.refresh(battery, changes: [.battery])
    #expect(switched.source == .adapter)
    #expect(reads.withLock { $0 } == 4)
}

@MainActor
@Test func liveNotificationsOnThisMac() async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
    process.arguments = ["-d", "-t", "5"]
    var preferencesChanged = false
    var active = false
    let updates = LiveUpdates { change in
        if change == .settings { preferencesChanged = true }
        if change == .assertions {
            active = Blocker.current()?.contains { $0.pid == Int(process.processIdentifier) } == true
        }
    } onFailure: {
        Issue.record("Live event stream failed")
    }
    updates.start(saverDomain: domain)
    defer {
        updates.stop()
        if process.isRunning { process.terminate() }
    }
    _ = try PowerSystem.execute("/usr/bin/defaults", ["-currentHost", "write", domain, "idleTime", "-int", "60"])
    try process.run()
    let start = ContinuousClock.now
    while (!preferencesChanged || !active) && .now - start < .seconds(2) {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(preferencesChanged)
    #expect(active)
    process.terminate()
    let end = ContinuousClock.now
    while active && .now - end < .seconds(2) {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(!active)
    updates.stop()
    preferencesChanged = false
    _ = try PowerSystem.execute("/usr/bin/defaults", ["-currentHost", "write", domain, "idleTime", "-int", "120"])
    try await Task.sleep(for: .milliseconds(150))
    #expect(!preferencesChanged)
}
