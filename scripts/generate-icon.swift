#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates a crisp multi-resolution macOS AppIcon.iconset (16..1024px)
/// featuring VoiceBridge's Obsidian Glass squircle + precision orbital ring + 5 symmetric acoustic bars.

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
    let cornerRadius = cardRect.width * 0.228
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Deep drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.38).cgColor)
    ctx.addPath(cardPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.055, green: 0.06, blue: 0.08, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Obsidian vertical gradient base
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.045, green: 0.048, blue: 0.065, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.105, green: 0.118, blue: 0.155, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: cardRect.midX, y: cardRect.minY),
            end: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            options: []
        )
    }

    // Subtle glacier-cyan ambient dome light from top
    let glowColors = [
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.34).cgColor,
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: cardRect.midX, y: cardRect.maxY * 0.92),
            startRadius: 0,
            endCenter: CGPoint(x: cardRect.midX, y: cardRect.maxY * 0.92),
            endRadius: cardRect.width * 0.68,
            options: []
        )
    }

    // Precision orbital ring
    let ringDiameter = cardRect.width * 0.66
    let ringRect = CGRect(
        x: cardRect.midX - ringDiameter / 2,
        y: cardRect.midY - ringDiameter / 2,
        width: ringDiameter,
        height: ringDiameter
    )
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
    ctx.setLineWidth(max(1.5, s * 0.026))
    ctx.strokeEllipse(in: ringRect)

    // Illuminated glacier-cyan 250-degree vector arc
    let arcPath = CGMutablePath()
    arcPath.addArc(
        center: CGPoint(x: cardRect.midX, y: cardRect.midY),
        radius: ringDiameter / 2,
        startAngle: .pi * 0.15,
        endAngle: .pi * 1.35,
        clockwise: false
    )
    ctx.addPath(arcPath)
    ctx.setStrokeColor(NSColor(calibratedRed: 0.28, green: 0.80, blue: 0.98, alpha: 0.95).cgColor)
    ctx.setLineWidth(max(1.5, s * 0.030))
    ctx.setLineCap(.round)
    ctx.strokePath()

    // 5 crisp symmetric diamond waveform bars in center
    let heights: [CGFloat] = [0.13, 0.24, 0.34, 0.24, 0.13]
    let barW = cardRect.width * 0.052
    let gap = cardRect.width * 0.048
    let totalW = barW * 5 + gap * 4
    let startX = cardRect.midX - totalW / 2

    for (idx, hFactor) in heights.enumerated() {
        let h = cardRect.height * hFactor
        let x = startX + CGFloat(idx) * (barW + gap)
        let barRect = CGRect(x: x, y: cardRect.midY - h / 2, width: barW, height: h)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        ctx.addPath(barPath)
        if idx == 2 {
            ctx.setFillColor(NSColor.white.cgColor)
        } else if idx == 1 || idx == 3 {
            ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.96, blue: 1.0, alpha: 0.94).cgColor)
        } else {
            ctx.setFillColor(NSColor(calibratedRed: 0.28, green: 0.80, blue: 0.98, alpha: 0.92).cgColor)
        }
        ctx.fillPath()
    }

    // Crisp hairline specular glass rim border
    ctx.addPath(cardPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24).cgColor)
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
