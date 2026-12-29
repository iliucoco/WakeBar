import Foundation
import Testing

@testable import WakeBar

@Test func panelAboveMenuBarMovesBackBelowIt() {
    let visible = NSRect(x: 0, y: 0, width: 1920, height: 1205)
    let frame = NSRect(x: 1393, y: 867, width: 410, height: 630)
    let origin = WakeBar.panelOrigin(for: frame, in: visible)
    #expect(origin == NSPoint(x: 1393, y: 575))
    let corrected = NSRect(origin: origin, size: frame.size)
    #expect(WakeBar.panelOrigin(for: corrected, in: visible) == origin)
}

@Test func panelRespectsSecondaryDisplayAndDock() {
    let visible = NSRect(x: -1440, y: 90, width: 1440, height: 800)
    let frame = NSRect(x: -340, y: 40, width: 410, height: 630)
    #expect(WakeBar.panelOrigin(for: frame, in: visible) == NSPoint(x: -410, y: 90))
    let tall = NSRect(x: -1500, y: 30, width: 410, height: 900)
    #expect(WakeBar.panelOrigin(for: tall, in: visible) == NSPoint(x: visible.minX, y: visible.maxY - tall.height))
}
