#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates a crisp multi-resolution macOS AppIcon.iconset (16..1024px)
/// featuring VoiceBridge's signature indigo-violet squircle + acoustic bridge motif.

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-AppIcon.icns-path>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

func renderIconBitmap(size: Int, scale: CGFloat = 1.0) -> NSBitmapImageRep {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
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
    ) else {
        fatalError("Failed to allocate NSBitmapImageRep")
    }
    rep.size = NSSize(width: s / scale, height: s / scale)

    guard let graphicsContext = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Failed to create NSGraphicsContext")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphicsContext
    defer { NSGraphicsContext.restoreGraphicsState() }

    let ctx = graphicsContext.cgContext
    if scale != 1.0 {
        ctx.scaleBy(x: 1.0 / scale, y: 1.0 / scale)
    }
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.045
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(cardPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.34, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Rich indigo -> royal blue -> violet background gradient
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.09, green: 0.12, blue: 0.29, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.20, green: 0.25, blue: 0.68, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.43, green: 0.24, blue: 0.78, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.minY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.maxY),
            options: []
        )
    }

    // Soft ambient glow in upper right (cyan/teal accent)
    let glowColors = [
        NSColor(calibratedRed: 0.28, green: 0.82, blue: 0.98, alpha: 0.42).cgColor,
        NSColor(calibratedRed: 0.28, green: 0.82, blue: 0.98, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: cardRect.maxX * 0.78, y: cardRect.maxY * 0.80),
            startRadius: 0,
            endCenter: CGPoint(x: cardRect.maxX * 0.78, y: cardRect.maxY * 0.80),
            endRadius: cardRect.width * 0.58,
            options: []
        )
    }

    // Subtle top specular highlight
    let sheenRect = CGRect(x: cardRect.minX, y: cardRect.midY, width: cardRect.width, height: cardRect.height * 0.5)
    let sheenColors = [
        NSColor.white.withAlphaComponent(0.16).cgColor,
        NSColor.white.withAlphaComponent(0.0).cgColor
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: sheenRect.midX, y: sheenRect.maxY),
            end: CGPoint(x: sheenRect.midX, y: sheenRect.minY),
            options: []
        )
    }

    // Center glowing glass badge circle behind motif
    let ringDiameter = cardRect.width * 0.72
    let ringRect = CGRect(
        x: cardRect.midX - ringDiameter / 2,
        y: cardRect.midY - ringDiameter / 2,
        width: ringDiameter,
        height: ringDiameter
    )
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.08).cgColor)
    ctx.fillEllipse(in: ringRect)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.20).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokeEllipse(in: ringRect)

    // Left acoustic waveform bars (voice input side)
    let barHeights: [CGFloat] = [0.16, 0.30, 0.22]
    let barWidth = cardRect.width * 0.056
    let barSpacing = cardRect.width * 0.086
    let startX = cardRect.midX - cardRect.width * 0.255
    let waveCenterY = cardRect.midY + cardRect.height * 0.02

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.008), blur: s * 0.02, color: NSColor.black.withAlphaComponent(0.22).cgColor)

    for (idx, hFactor) in barHeights.enumerated() {
        let h = cardRect.height * hFactor
        let x = startX + CGFloat(idx) * barSpacing
        let barRect = CGRect(x: x - barWidth / 2, y: waveCenterY - h / 2, width: barWidth, height: h)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.addPath(barPath)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillPath()
    }

    // Bridge arc connecting voice wave to translated language spark
    let arcPath = CGMutablePath()
    let arcStart = CGPoint(x: cardRect.midX - cardRect.width * 0.02, y: waveCenterY + cardRect.height * 0.09)
    let arcControl = CGPoint(x: cardRect.midX + cardRect.width * 0.08, y: waveCenterY + cardRect.height * 0.21)
    let arcEnd = CGPoint(x: cardRect.midX + cardRect.width * 0.17, y: waveCenterY + cardRect.height * 0.10)
    arcPath.move(to: arcStart)
    arcPath.addQuadCurve(to: arcEnd, control: arcControl)
    ctx.addPath(arcPath)
    ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.92, blue: 1.0, alpha: 0.95).cgColor)
    ctx.setLineWidth(max(1.5, s * 0.028))
    ctx.setLineCap(.round)
    ctx.strokePath()

    // Right translation badge ("A" / bilingual card)
    let glyphCardSize = cardRect.width * 0.26
    let glyphRect = CGRect(
        x: cardRect.midX + cardRect.width * 0.035,
        y: waveCenterY - glyphCardSize * 0.62,
        width: glyphCardSize,
        height: glyphCardSize
    )
    let glyphPath = CGPath(roundedRect: glyphRect, cornerWidth: glyphCardSize * 0.28, cornerHeight: glyphCardSize * 0.28, transform: nil)
    ctx.addPath(glyphPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.36, green: 0.88, blue: 1.0, alpha: 0.96).cgColor)
    ctx.fillPath()

    // Crisp "A" letter inside right badge
    let font = NSFont.systemFont(ofSize: glyphCardSize * 0.64, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor(calibratedRed: 0.09, green: 0.13, blue: 0.34, alpha: 1.0)
    ]
    let str = NSAttributedString(string: "A", attributes: attrs)
    let strSize = str.size()
    str.draw(at: NSPoint(
        x: glyphRect.midX - strSize.width / 2,
        y: glyphRect.midY - strSize.height / 2 - glyphCardSize * 0.03
    ))

    // Lower return arc (bidirectional translation cue)
    let lowerArc = CGMutablePath()
    lowerArc.move(to: CGPoint(x: cardRect.midX + cardRect.width * 0.08, y: waveCenterY - cardRect.height * 0.17))
    lowerArc.addQuadCurve(
        to: CGPoint(x: cardRect.midX - cardRect.width * 0.12, y: waveCenterY - cardRect.height * 0.15),
        control: CGPoint(x: cardRect.midX - cardRect.width * 0.02, y: waveCenterY - cardRect.height * 0.26)
    )
    ctx.addPath(lowerArc)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.75).cgColor)
    ctx.setLineWidth(max(1.2, s * 0.022))
    ctx.setLineCap(.round)
    ctx.strokePath()

    ctx.restoreGState()

    // Crisp inner glass rim border
    ctx.addPath(cardPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.26).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    ctx.restoreGState()
    return rep
}

func encodePNG(_ rep: NSBitmapImageRep) throws -> Data {
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    return png
}

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

// Standard macOS ICNS PNG chunk types (16px through 1024px Retina)
let icnsEntries: [(tag: String, px: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var pngByPx: [Int: Data] = [:]
for px in Set(icnsEntries.map(\.px)).sorted() {
    let rep = renderIconBitmap(size: px, scale: 1.0)
    pngByPx[px] = try encodePNG(rep)
}

var body = Data()
for entry in icnsEntries {
    guard let png = pngByPx[entry.px] else { continue }
    body.append(Data(entry.tag.utf8))
    appendUInt32BE(UInt32(8 + png.count), to: &body)
    body.append(png)
}

var icns = Data("icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icns)
icns.append(body)

try icns.write(to: outputURL)
print("Generated AppIcon.icns (\(icns.count) bytes) at \(outputURL.path)")
