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
        battery: "Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1)\t89%; discharging;",
        assertions: nil
    )
    #expect(snapshot.values[.display(.battery)] == 5)
    #expect(snapshot.values[.sleep(.battery)] == 15)
    #expect(snapshot.values[.sleep(.adapter)] == 0)
    #expect(snapshot.values[.display(.adapter)] == 0)
    #expect(snapshot.values[.disableSleep] == 1)
    #expect(snapshot.source == .battery)
    #expect(snapshot.percent == 89)
    #expect(Setting.saver(.adapter).label(300) == tr("5 min", "5 分钟"))
    #expect(Setting.saver(.battery).label(90) == tr("90 sec", "90 秒"))
}

@Test func missingIsNotDisabled() throws {
    let result = try Snapshot(
        custom: "AC Power:\n sleep 0", live: "", battery: "Now drawing from 'AC Power'",
        assertions: ""
    )
    #expect(result.values[.display(.battery)] == nil)
    #expect(result.values[.disableSleep] == nil)
    #expect(result.source == .adapter)
    #expect(Setting.saver(.battery).label(result.values[.saver(.battery)]) == tr("Not set", "未设置"))
    #expect(throws: PowerError.self) {
        try Snapshot(custom: "", live: "", battery: "", assertions: nil)
    }
}

@Test func filterAndGroupAssertions() {
    let list = Blocker.parse(
        """
        pid 17(WindowServer): [0x012] 00:00:01 UserIsActive named: "idle"
        pid 99(My Player): [0x345] 00:00:10 PreventUserIdleDisplaySleep named: "playing"
        pid 99(My Player): [0x456] 00:00:11 PreventUserIdleSystemSleep named: "playing"
        pid 99(My Player): [0x457] 00:00:11 PreventUserIdleSystemSleep named: "another reason"
        pid 101(powerd): [0x458] 00:02:00 PreventSystemSleep named: "test"
        """)
    #expect(
        list == [
            Blocker(pid: 99, name: "My Player", kinds: [tr("Display sleep", "自动息屏"), tr("Idle sleep", "空闲睡眠")]),
            Blocker(pid: 101, name: "powerd", kinds: [tr("System sleep", "系统睡眠")]),
        ])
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

@Test func followsSystemLanguage() {
    #expect(Language.system.resolved(["zh-Hans-CN"]) == .chinese)
    #expect(Language.system.resolved(["en-GB"]) == .english)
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

private func fakeRead(_ args: [String]) -> String {
    switch args {
    case ["-g", "custom"]: profiles
    case ["-g"]: "SleepDisabled 0"
    case ["-g", "batt"]: "Now drawing from 'AC Power'"
    default: ""
    }
}

@Test func separateScreenSaversSurvivePowerSwitchesAndRelaunch() async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let source = OSAllocatedUnfairLock(initialState: Supply.battery)
    let run: PowerSystem.Run = { path, args in
        #expect(path == "/usr/bin/pmset")
        if args == ["-g", "batt"] { return "Now drawing from '\(source.withLock { $0.rawValue })'" }
        return fakeRead(args)
    }
    let power = PowerSystem(run: run, saverDomain: domain, write: { _ in Issue.record("Unexpected power request") })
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
    let reopened = PowerSystem(run: run, saverDomain: domain)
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
        }, saverDomain: domain,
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
        run: { _, args in fakeRead(args) }, saverDomain: domain,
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
        let output = try PowerSystem.execute("/usr/bin/pmset", ["-g", "assertions"])
        return Blocker.parse(output).contains {
            $0.pid == Int(ProcessInfo.processInfo.processIdentifier) && $0.kinds.contains(tr("Display sleep", "自动息屏"))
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
