import AppKit

enum Mark {
    // The same 18-point drawing is used in the menu bar and the application icon.
    static func draw(ink: NSColor) {
        ink.setFill()
        let body = NSBezierPath(roundedRect: NSRect(x: 1, y: 0.5, width: 16, height: 10.5),
                                xRadius: 2, yRadius: 2)
        body.windingRule = .evenOdd
        let play = NSBezierPath()
        play.move(to: NSPoint(x: 7, y: 3.3))
        play.curve(to: NSPoint(x: 8, y: 2.8), controlPoint1: NSPoint(x: 7, y: 2.7),
                   controlPoint2: NSPoint(x: 7.5, y: 2.5))
        play.line(to: NSPoint(x: 12.1, y: 5.15))
        play.curve(to: NSPoint(x: 12.1, y: 6.35), controlPoint1: NSPoint(x: 12.65, y: 5.45),
                   controlPoint2: NSPoint(x: 12.65, y: 6.05))
        play.line(to: NSPoint(x: 8, y: 8.7))
        play.curve(to: NSPoint(x: 7, y: 8.2), controlPoint1: NSPoint(x: 7.5, y: 9),
                   controlPoint2: NSPoint(x: 7, y: 8.8))
        play.close()
        body.append(play)
        body.fill()

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let transform = NSAffineTransform()
        transform.translateX(by: 0.85, yBy: 12)
        transform.rotate(byDegrees: 10)
        transform.concat()
        let slate = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 16, height: 3), xRadius: 0.8, yRadius: 0.8)
        slate.addClip()
        slate.windingRule = .evenOdd
        for x: CGFloat in [2, 7, 12] {
            slate.move(to: NSPoint(x: x - 1, y: -1))
            slate.line(to: NSPoint(x: x + 0.6, y: -1))
            slate.line(to: NSPoint(x: x + 3.6, y: 4))
            slate.line(to: NSPoint(x: x + 2, y: 4))
            slate.close()
        }
        slate.fill()
    }

    static func menuIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            draw(ink: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Movies Server"
        return image
    }
}
