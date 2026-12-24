import AppKit

enum MenuDateIcon {
    static let size = NSSize(width: 28, height: 20)

    /// A single template keeps the badge inline and lets macOS tint the whole date together.
    static func image(date: String, dayRange: NSRange, font: NSFont, filled: Bool) -> NSImage {
        let text = date as NSString
        let prefix = text.substring(to: dayRange.location)
        let number = text.substring(with: dayRange)
        let suffix = text.substring(from: NSMaxRange(dayRange))
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let before = NSAttributedString(string: prefix, attributes: attrs)
        let after = NSAttributedString(string: suffix, attributes: attrs)
        let width = ceil(before.size().width) + size.width + ceil(after.size().width)
        let image = NSImage(size: NSSize(width: width, height: size.height), flipped: false) { rect in
            let badge = NSRect(x: ceil(before.size().width), y: 0, width: size.width, height: size.height)
            let baseline = (rect.midY - font.capHeight / 2).rounded()
            func draw(_ label: NSAttributedString, at x: CGFloat, font: NSFont) {
                label.draw(at: NSPoint(x: x, y: baseline - (label.size().height - font.ascender)))
            }
            draw(before, at: 0, font: font)
            draw(after, at: badge.maxX, font: font)
            let path = NSBezierPath(roundedRect: badge.insetBy(dx: 0.75, dy: 0.75), xRadius: 5, yRadius: 5)
            NSColor.black.set()
            path.lineWidth = 1.5
            if filled { path.fill() } else { path.stroke() }

            let digits = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .bold)
            let day = NSAttributedString(string: number, attributes: [.font: digits, .foregroundColor: NSColor.black])
            NSGraphicsContext.saveGraphicsState()
            if filled { NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut) }
            draw(day, at: badge.midX - day.size().width / 2, font: digits)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = date
        return image
    }
}
