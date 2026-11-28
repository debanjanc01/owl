import AppKit

/// The menu bar owl: an egg-shaped filled silhouette with ear tufts, and
/// goggle eyes and beak cut out. 16pt tall like other menu bar icons; solid
/// shapes with negative-space features read better at this size than thin
/// line art. Drawn as a template image so AppKit tints it for light and dark
/// menu bars. Geometry is in an 80×100 box, y up.
enum OwlIcon {
    static func image(height: CGFloat = 16) -> NSImage {
        let img = NSImage(size: NSSize(width: height * 0.8, height: height), flipped: false) { rect in
            let t = NSAffineTransform()
            t.scale(by: rect.height / 100)
            t.concat()
            let ctx = NSGraphicsContext.current!
            NSColor.black.set()

            // Body: egg-shaped, widest just below the eyes, with ear tufts flaring out.
            let body = NSBezierPath()
            body.move(to: NSPoint(x: 40, y: 6))
            body.curve(to: NSPoint(x: 1, y: 44), controlPoint1: NSPoint(x: 15, y: 6), controlPoint2: NSPoint(x: 1, y: 22))
            body.curve(to: NSPoint(x: 8, y: 97), controlPoint1: NSPoint(x: 1, y: 70), controlPoint2: NSPoint(x: 4, y: 88))
            body.curve(to: NSPoint(x: 40, y: 82), controlPoint1: NSPoint(x: 17, y: 89), controlPoint2: NSPoint(x: 29, y: 82))
            body.curve(to: NSPoint(x: 72, y: 97), controlPoint1: NSPoint(x: 51, y: 82), controlPoint2: NSPoint(x: 63, y: 89))
            body.curve(to: NSPoint(x: 79, y: 44), controlPoint1: NSPoint(x: 76, y: 88), controlPoint2: NSPoint(x: 79, y: 70))
            body.curve(to: NSPoint(x: 40, y: 6), controlPoint1: NSPoint(x: 79, y: 22), controlPoint2: NSPoint(x: 65, y: 6))
            body.close()
            body.fill()

            // Goggle eyes and beak are punched out of the body.
            let (ey, r): (CGFloat, CGFloat) = (58, 13.5)
            let beak = NSBezierPath()
            beak.move(to: NSPoint(x: 35.5, y: 44.5))
            beak.line(to: NSPoint(x: 44.5, y: 44.5))
            beak.line(to: NSPoint(x: 40, y: 33.5))
            beak.close()
            beak.lineJoinStyle = .round
            beak.lineWidth = 2.5

            ctx.compositingOperation = .clear
            for cx in [40 - r, 40 + r] {
                NSBezierPath(ovalIn: NSRect(x: cx - r, y: ey - r, width: 2 * r, height: 2 * r)).fill()
            }
            beak.stroke()
            beak.fill()
            ctx.compositingOperation = .sourceOver

            let p = r * 0.42
            for cx in [40 - r, 40 + r] {
                NSBezierPath(ovalIn: NSRect(x: cx - p, y: ey - p, width: 2 * p, height: 2 * p)).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
