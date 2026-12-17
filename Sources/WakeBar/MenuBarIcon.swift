import AppKit

func menuBarIcon(keepingAwake: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()
        let center = NSPoint(x: 9, y: 6.25)
        let mark = NSBezierPath()
        mark.lineWidth = 1.5
        mark.lineCapStyle = .round
        mark.appendArc(withCenter: center, radius: 4.5, startAngle: 0, endAngle: 180)
        if keepingAwake { mark.fill() }

        mark.move(to: NSPoint(x: 1.25, y: center.y))
        mark.line(to: NSPoint(x: 16.75, y: center.y))
        mark.move(to: NSPoint(x: 4.75, y: 3.25))
        mark.line(to: NSPoint(x: 13.25, y: 3.25))
        for degrees: CGFloat in [22, 56, 90, 124, 158] {
            let angle = degrees * .pi / 180
            let x = cos(angle)
            let y = sin(angle)
            mark.move(to: NSPoint(x: center.x + 7 * x, y: center.y + 7 * y))
            mark.line(to: NSPoint(x: center.x + 8.75 * x, y: center.y + 8.75 * y))
        }
        mark.stroke()
        return true
    }
    image.isTemplate = true
    return image
}
