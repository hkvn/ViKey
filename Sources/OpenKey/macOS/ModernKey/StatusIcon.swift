import AppKit

/// The large letter is the language. The small letter identifies the input mechanism.
@MainActor @objc(VKStatusIcon) final class StatusIcon: NSObject {
    private enum Face { case vietnamese, english, lock }
    private struct Style: Hashable {
        let face: Face
        let imk: Bool
        let monochrome: Bool
    }

    private static var cache: [Style: StatusIcon] = [:]
    @objc let image: NSImage
    @objc let alternateImage: NSImage?
    @objc let label: String

    @objc(iconForVietnamese:usingIMK:secureInput:monochrome:)
    static func icon(vietnamese: Bool, usingIMK: Bool, secureInput: Bool, monochrome: Bool) -> StatusIcon {
        let blocked = secureInput && !usingIMK
        let style = Style(face: blocked ? .lock : (vietnamese ? .vietnamese : .english),
                          imk: usingIMK, monochrome: blocked || monochrome)
        if let existing = cache[style] { return existing }
        let icon = StatusIcon(style)
        cache[style] = icon
        return icon
    }

    private init(_ style: Style) {
        let title: String
        let color: NSColor
        switch style.face {
        case .vietnamese:
            title = "Tiếng Việt"
            color = NSColor(srgbRed: 0.94, green: 0.29, blue: 0.29, alpha: 1)
        case .english:
            title = "English"
            color = NSColor(srgbRed: 0.02, green: 0.56, blue: 0.79, alpha: 1)
        case .lock:
            title = "Secure Input đang bật"
            color = .black
        }
        label = ["ViKey", title, style.imk ? "IMK" : "Event Tap"].joined(separator: " · ")
        image = Self.draw(style, color: style.monochrome ? .black : color)
        image.isTemplate = style.monochrome
        alternateImage = style.monochrome ? nil : Self.draw(style, color: .white)
        super.init()
        image.accessibilityDescription = label
        alternateImage?.accessibilityDescription = label
    }

    //Keep the original 22 pt footprint. Draw at the display's scale, including after moving between screens.
    private static func draw(_ style: Style, color: NSColor) -> NSImage {
        let symbol = style.face == .lock ? NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .bold)) : nil
        let letter = glyph(style.face == .english ? "E" : "V", height: 13,
                           center: CGPoint(x: style.face == .english ? 5.5 : 6, y: 12.5), rounded: true)
        let badge = CGRect(x: 11, y: 3, width: 11, height: 11)
        let mark = glyph(style.imk ? "i" : "e", height: style.imk ? 8 : 6,
                         center: CGPoint(x: badge.midX, y: badge.midY))
        return NSImage(size: NSSize(width: 22, height: 22), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(color.cgColor)
            if let symbol {
                symbol.draw(in: NSRect(x: -2, y: 5, width: 14, height: 15))
            } else {
                context.addPath(letter)
                context.fillPath()
            }
            //Cut the letter out of the badge so macOS can tint the entire template in either appearance.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.fillEllipse(in: badge)
            context.setBlendMode(.clear)
            context.addPath(mark)
            context.fillPath()
            context.endTransparencyLayer()
            return true
        }
    }

    private static func glyph(_ text: String, height: CGFloat, center: CGPoint, rounded: Bool = false) -> CGPath {
        var font = NSFont.systemFont(ofSize: rounded ? 18 : 10, weight: .bold)
        if rounded, let descriptor = font.fontDescriptor.withDesign(.rounded) {
            font = NSFont(descriptor: descriptor, size: font.pointSize) ?? font
        }
        var character = text.utf16.first!
        var glyph = CGGlyph()
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return CGMutablePath() }
        let bounds = path.boundingBoxOfPath
        let scale = height / bounds.height
        var transform = CGAffineTransform(translationX: center.x, y: center.y)
            .scaledBy(x: scale, y: scale).translatedBy(x: -bounds.midX, y: -bounds.midY)
        return path.copy(using: &transform) ?? path
    }
}
