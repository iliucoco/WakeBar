import ApplicationServices
import Testing

@testable import WakeBar

@Test func softwareInputPassesThroughTheCurtain() {
    for type: CGEventType in [
        .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseDragged, .mouseMoved, .scrollWheel,
    ] {
        #expect(CurtainInput.action(for: type, sourcePID: 123) == .pass)
    }
}

@Test func localClicksAndKeyPressesRequestAuthentication() {
    for type: CGEventType in [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown] {
        #expect(CurtainInput.action(for: type, sourcePID: 0) == .unlock)
    }
    for type: CGEventType in [.keyUp, .flagsChanged, .leftMouseUp, .leftMouseDragged, .mouseMoved, .scrollWheel] {
        #expect(CurtainInput.action(for: type, sourcePID: 0) == .block)
    }
}

@MainActor
@Test func missingAccessibilityPermissionLeavesNoInputFilter() {
    guard !CurtainInput.hasAccess() else { return }
    let input = CurtainInput()
    defer { input.stop() }
    #expect(throws: PowerError.self) { try input.start(prompt: false) }
    #expect(!input.enabled)
}

private let primary = GammaTable(red: [0, 1], green: [0, 0.9], blue: [0, 0.8])
private let secondary = GammaTable(red: [0, 0.8], green: [0, 0.9], blue: [0, 1])

private final class TestDisplays {
    var tables: [CGDirectDisplayID: GammaTable] = [1: primary, 2: secondary]
    var resets = 0
    var writes = 0

    func blackout() -> DisplayBlackout {
        let blackout = DisplayBlackout()
        blackout.read = { self.tables[$0] }
        blackout.write = {
            self.writes += 1
            self.tables[$0] = $1
            return true
        }
        blackout.reset = { self.resets += 1 }
        return blackout
    }
}

@Test func restoresDistinctColorTablesOnce() {
    let displays = TestDisplays()
    let blackout = displays.blackout()
    #expect(blackout.begin([1, 2]))
    #expect(blackout.verified)
    #expect(!blackout.begin([1]))
    #expect(displays.tables.values.allSatisfy { $0.isBlack })
    blackout.restore()
    blackout.restore()
    #expect(!blackout.active)
    #expect(displays.tables == [1: primary, 2: secondary])
    #expect(displays.writes == 4)
    #expect(displays.resets == 0)
}

@Test func unreadableDisplayPreventsAnyBlackout() {
    let displays = TestDisplays()
    let blackout = displays.blackout()
    #expect(!blackout.begin([]))
    #expect(!blackout.begin([1, 3]))
    #expect(displays.writes == 0)
    #expect(!blackout.active)
}

@Test(arguments: [false, true])
func failedOrPartialBlackoutRollsBackEveryDisplay(reportsSuccess: Bool) {
    let displays = TestDisplays()
    let blackout = displays.blackout()
    let write = blackout.write
    blackout.write = { display, table in
        if display == 2 && table.isBlack {
            displays.tables[2] = GammaTable(red: [0, 0], green: [0, 0], blue: [0, 0.1])
            return reportsSuccess
        }
        return write(display, table)
    }
    #expect(!blackout.begin([1, 2]))
    #expect(displays.tables == [1: primary, 2: secondary])
    #expect(!blackout.active)
}

@Test func externalColorChangeEndsVerificationAndIsPreserved() {
    let displays = TestDisplays()
    let blackout = displays.blackout()
    #expect(blackout.begin([1, 2]))
    displays.tables[2] = primary
    #expect(!blackout.verified)
    blackout.restore()
    #expect(displays.tables == [1: primary, 2: primary])
}

@Test func failedColorRestoreFallsBackToColorSync() {
    let displays = TestDisplays()
    let blackout = displays.blackout()
    #expect(blackout.begin([1]))
    blackout.write = { _, _ in false }
    blackout.restore()
    #expect(displays.resets == 1)
    #expect(!blackout.active)
}
