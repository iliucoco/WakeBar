import Foundation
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
        saverSeconds: 300, assertions: nil
    )
    #expect(snapshot.values[.display(.battery)] == 5)
    #expect(snapshot.values[.sleep(.battery)] == 15)
    #expect(snapshot.values[.sleep(.adapter)] == 0)
    #expect(snapshot.values[.display(.adapter)] == 0)
    #expect(snapshot.values[.disableSleep] == 1)
    #expect(snapshot.source == .battery)
    #expect(snapshot.percent == 89)
    #expect(Setting.saver.label(snapshot.values[.saver]) == "5 分钟")
    #expect(Setting.saver.label(90) == "90 秒")
}

@Test func missingIsNotDisabled() throws {
    let result = try Snapshot(
        custom: "AC Power:\n sleep 0", live: "", battery: "Now drawing from 'AC Power'",
        saverSeconds: nil, assertions: ""
    )
    #expect(result.values[.display(.battery)] == nil)
    #expect(result.values[.disableSleep] == nil)
    #expect(result.source == .adapter)
    #expect(Setting.saver.label(result.values[.saver]) == "未设置")
    #expect(throws: PowerError.self) {
        try Snapshot(custom: "", live: "", battery: "", saverSeconds: nil, assertions: nil)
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
            Blocker(pid: 99, name: "My Player", kinds: ["自动息屏", "空闲睡眠"]),
            Blocker(pid: 101, name: "powerd", kinds: ["系统睡眠"]),
        ])
}

@Test func presetsOnlyWriteChangedFields() throws {
    let current = Preset.always.values
    var draft = Draft()
    for (key, value) in Preset.balanced.values { draft.set(key, to: value, current: current) }
    #expect(
        try draft.commands(against: current) == [
            "/usr/bin/pmset -b displaysleep 5 sleep 15",
            "/usr/bin/pmset -a disablesleep 0",
        ])
    draft.reconcile(with: Preset.open.values)
    #expect(draft.changes.count == 2)
    draft.reconcile(with: Preset.balanced.values)
    #expect(draft.isEmpty)
    draft.set(.sleep(.adapter), to: 30, current: current)
    #expect(try draft.commands(against: current) == ["/usr/bin/pmset -c sleep 30"])
    draft.set(.sleep(.adapter), to: 0, current: current)
    #expect(draft.isEmpty)
}

@Test func protectExternalEditsAndRejectInvalidValues() throws {
    var current = Preset.open.values
    var draft = Draft()
    draft.set(.display(.battery), to: 10, current: current)
    current[.sleep(.battery)] = 30
    #expect(!draft.conflicts(with: current))
    current[.display(.battery)] = 5
    #expect(throws: PowerError.self) { try draft.commands(against: current) }
    draft.set(.display(.battery), to: -1, current: current)
    #expect(throws: PowerError.self) { try draft.commands(against: current) }
    draft = Draft()
    draft.set(.disableSleep, to: 1, current: [:])
    #expect(throws: PowerError.self) { try draft.commands(against: [:]) }
}

private func testDomain() -> String { "local.coco.WakeBarTests.\(UUID().uuidString)" }

private func clearDomain(_ domain: String) {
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

@Test func screenSaverOnlyUsesCurrentHostWithoutElevation() async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let power = PowerSystem(
        run: { path, args in
            #expect(path == "/usr/bin/pmset")
            return fakeRead(args)
        }, saverDomain: domain)
    var draft = Draft()
    draft.set(.saver, to: 300, current: [:])
    let result = try await power.apply(draft)
    #expect(result.values[.saver] == 300)
    let stored = try PowerSystem.execute("/usr/bin/defaults", ["-currentHost", "read", domain, "idleTime"])
    #expect(stored == "300")
    draft.set(.saver, to: 0, current: result.values)
    #expect(try await power.apply(draft).values[.saver] == 0)
}

@Test func successfulAdminWriteVerified() async throws {
    let applied = OSAllocatedUnfairLock(initialState: false)
    let system = PowerSystem(
        run: { path, args in
            if path == "/usr/bin/osascript" {
                #expect(
                    args == [
                        "-e",
                        "do shell script \"/usr/bin/pmset -b displaysleep 10 && /usr/bin/pmset -a disablesleep 1\" with administrator privileges",
                    ])
                applied.withLock { $0 = true }
            } else if applied.withLock({ $0 }) {
                if args == ["-g"] { return "SleepDisabled 1" }
                if args == ["-g", "custom"] {
                    return profiles.replacingOccurrences(of: "displaysleep         5", with: "displaysleep 10")
                }
            }
            return fakeRead(args)
        }, saverDomain: testDomain())
    var draft = Draft()
    draft.set(.display(.battery), to: 10, current: Preset.balanced.values)
    draft.set(.disableSleep, to: 1, current: Preset.balanced.values)
    let snapshot = try await system.apply(draft)
    #expect(snapshot.values[.display(.battery)] == 10)
    #expect(snapshot.values[.disableSleep] == 1)
}

@Test(arguments: [true, false])
func cancelledOrIncompleteWriteIsNotSuccess(cancelled: Bool) async throws {
    let domain = testDomain()
    defer { clearDomain(domain) }
    let system = PowerSystem(
        run: { path, args in
            if path == "/usr/bin/osascript", cancelled { throw PowerError("取消授权") }
            return fakeRead(args)
        }, saverDomain: domain)
    var draft = Draft()
    draft.set(.disableSleep, to: 1, current: Preset.balanced.values)
    draft.set(.saver, to: 60, current: [:])
    await #expect(throws: PowerError.self) { try await system.apply(draft) }
    let current = try await system.read().values
    #expect(current[.saver] == (cancelled ? nil : 60))
    draft.reconcile(with: current)
    #expect(draft.changes.count == (cancelled ? 2 : 1))
}

@Test func temporaryWakeTimesOutOnThisMac() async throws {
    func hasAssertion() throws -> Bool {
        let output = try PowerSystem.execute("/usr/bin/pmset", ["-g", "assertions"])
        return Blocker.parse(output).contains {
            $0.pid == Int(ProcessInfo.processInfo.processIdentifier) && $0.kinds.contains("自动息屏")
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
