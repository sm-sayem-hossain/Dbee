import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let iconsetPath = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS app icon outer padding & squircle-like rounded rect
    let pad = s * 0.095
    let cardRect = NSRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cornerRadius, yRadius: cornerRadius)

    // Deep sleek charcoal gradient backdrop
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.17, green: 0.18, blue: 0.21, alpha: 1.0),
        NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
    ])!
    gradient.draw(in: cardPath, angle: -90)

    // Subtle top-inner rim highlight
    NSColor.white.withAlphaComponent(0.14).setStroke()
    cardPath.lineWidth = max(1.0, s * 0.012)
    cardPath.stroke()

    // Centered 3-row horizontal equalizer glyph (matches menu bar icon)
    NSColor(calibratedWhite: 0.96, alpha: 1.0).setFill()
    let glyphScale = cardRect.width / 18.0
    let rowHeight = 2.6 * glyphScale
    let rowGap = 2.3 * glyphScale
    let totalHeight = 3 * rowHeight + 2 * rowGap
    let startY = cardRect.midY - totalHeight / 2.0
    let startX = cardRect.midX - 6.6 * glyphScale
    let segGap = 1.9 * glyphScale
    let dotWidth = 2.6 * glyphScale

    // Bottom -> Top (AppKit y=0 is bottom)
    let barLengths: [CGFloat] = [5.0, 9.2, 7.1]
    for (i, rawW) in barLengths.enumerated() {
        let barW = rawW * glyphScale
        let y = startY + CGFloat(i) * (rowHeight + rowGap)
        let r = rowHeight / 2.0

        let barRect = NSRect(x: startX, y: y, width: barW, height: rowHeight)
        NSBezierPath(roundedRect: barRect, xRadius: r, yRadius: r).fill()

        let dotRect = NSRect(x: startX + barW + segGap, y: y, width: dotWidth, height: rowHeight)
        NSBezierPath(roundedRect: dotRect, xRadius: r, yRadius: r).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, size) in specs {
    guard let data = renderIcon(size: size) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    let url = URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename)
    try data.write(to: url)
}
