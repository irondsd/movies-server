import AppKit

@main
struct Icon {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        for points in [16, 32, 128, 256, 512] {
            for scale in 1...2 {
                let size = points * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                let transform = NSAffineTransform()
                transform.scale(by: CGFloat(size) / 1024)
                transform.concat()
                let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                                        xRadius: 190, yRadius: 190)
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowBlurRadius = 26
                shadow.shadowOffset = NSSize(width: 0, height: -14)
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.36)
                shadow.set()
                tile.fill()
                NSGraphicsContext.restoreGraphicsState()
                NSGradient(colors: [NSColor(srgbRed: 0.10, green: 0.82, blue: 0.81, alpha: 1),
                                    NSColor(srgbRed: 0.08, green: 0.39, blue: 0.75, alpha: 1),
                                    NSColor(srgbRed: 0.13, green: 0.09, blue: 0.42, alpha: 1)])!
                    .draw(in: tile, angle: -65)
                NSColor.white.withAlphaComponent(0.23).setStroke()
                tile.lineWidth = 4
                tile.stroke()
                let mark = NSAffineTransform()
                mark.translateX(by: 206, yBy: 206)
                mark.scale(by: 34)
                mark.concat()
                Mark.draw(ink: .white)
                NSGraphicsContext.restoreGraphicsState()
                let filename = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
                try rep.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(filename))
            }
        }
    }
}
