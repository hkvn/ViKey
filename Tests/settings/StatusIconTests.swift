import AppKit

@MainActor func testStatusIcons() {
    let lock = StatusIcon.icon(vietnamese: true, usingIMK: false, secureInput: true, monochrome: false)
    check("Secure Input replaces the language only on Event Tap", lock.label.contains("Secure Input") && lock.image.isTemplate)

    for mono in [true, false] {
        for vietnamese in [true, false] {
            let tap = StatusIcon.icon(vietnamese: vietnamese, usingIMK: false, secureInput: false, monochrome: mono)
            let imk = StatusIcon.icon(vietnamese: vietnamese, usingIMK: true, secureInput: false, monochrome: mono)
            let secured = StatusIcon.icon(vietnamese: vietnamese, usingIMK: true, secureInput: true, monochrome: mono)
            check("Secure Input leaves the IMK indicator visible", secured === imk)
            check("menu icon describes both modes", tap.label.contains("Event Tap") && imk.label.contains("IMK")
                  && imk.label.contains(vietnamese ? "Tiếng Việt" : "English"))
            check("menu icon respects monochrome and highlight", imk.image.isTemplate == mono && (imk.alternateImage == nil) == mono)
            for scale in [1, 2] {
                let eventTap = pixels(tap.image, scale: scale)
                let inputMethod = pixels(imk.image, scale: scale)
                check("switching keeps the language letter at \(scale)x", eventTap.letter == inputMethod.letter && eventTap.letter.contains(255))
                check("switching changes the badge at \(scale)x", eventTap.badge != inputMethod.badge && inputMethod.badge.contains(255))
            }
        }
    }
}

//Render without a menu bar or a running application. Compare alpha, independent of the desktop tint.
private func pixels(_ image: NSImage, scale: Int) -> (letter: [UInt8], badge: [UInt8]) {
    let width = 22 * scale
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = image.size
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(origin: .zero, size: image.size))
    var letter: [UInt8] = [], badge: [UInt8] = []
    for y in 0..<width {
        for x in 0..<width {
            let alpha = bitmap.bitmapData![y * bitmap.bytesPerRow + 4 * x + 3]
            if x < width / 2 { letter.append(alpha) } else { badge.append(alpha) }
        }
    }
    return (letter, badge)
}
