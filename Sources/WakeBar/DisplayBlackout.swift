import CoreGraphics

struct GammaTable: Equatable {
    let red: [CGGammaValue]
    let green: [CGGammaValue]
    let blue: [CGGammaValue]

    static func read(_ display: CGDirectDisplayID) -> Self? {
        let capacity = CGDisplayGammaTableCapacity(display)
        guard capacity > 1 else { return nil }
        var red = [CGGammaValue](repeating: 0, count: Int(capacity))
        var green = red
        var blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &red, &green, &blue, &count) == .success,
            count > 1
        else { return nil }
        return Self(
            red: Array(red.prefix(Int(count))), green: Array(green.prefix(Int(count))),
            blue: Array(blue.prefix(Int(count))))
    }

    static func write(_ display: CGDirectDisplayID, _ table: Self) -> Bool {
        CGSetDisplayTransferByTable(display, UInt32(table.red.count), table.red, table.green, table.blue) == .success
    }

    var isBlack: Bool {
        [red, green, blue].allSatisfy { $0.allSatisfy { $0 == 0 } }
    }
}

final class DisplayBlackout {
    var read: (CGDirectDisplayID) -> GammaTable? = GammaTable.read
    var write: (CGDirectDisplayID, GammaTable) -> Bool = GammaTable.write
    var reset: () -> Void = CGDisplayRestoreColorSyncSettings
    private var originals: [CGDirectDisplayID: GammaTable] = [:]

    var active: Bool { !originals.isEmpty }
    var verified: Bool { active && originals.keys.allSatisfy { read($0)?.isBlack == true } }

    func begin(_ displays: [CGDirectDisplayID]) -> Bool {
        guard !active, !displays.isEmpty else { return false }
        var saved: [(CGDirectDisplayID, GammaTable)] = []
        for display in displays {
            guard let table = read(display), !table.isBlack else { return false }
            saved.append((display, table))
        }
        for (display, table) in saved {
            originals[display] = table
            let zeros = [CGGammaValue](repeating: 0, count: table.red.count)
            guard write(display, GammaTable(red: zeros, green: zeros, blue: zeros)) else {
                restore(rollback: true)
                return false
            }
        }
        guard verified else {
            restore(rollback: true)
            return false
        }
        return true
    }

    func restore(rollback: Bool = false) {
        var needsReset = false
        for (display, saved) in originals {
            // 系统或其他调色工具可能已经接管这块屏幕.
            if let current = read(display) {
                if current == saved || (!rollback && !current.isBlack) { continue }
            } else if CGDisplayIsOnline(display) == 0 {
                continue
            }
            if !write(display, saved) || read(display)?.isBlack != false { needsReset = true }
        }
        if needsReset { reset() }
        originals.removeAll()
    }
}
