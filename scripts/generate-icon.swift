#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates a crisp multi-resolution macOS AppIcon.iconset (16..1024px)
/// styled in Doubao Input Method's clean blue (#4F84FF) + pure white 5-bar waveform motif.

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

    // Soft ambient shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.04, color: NSColor(calibratedRed: 0.20, green: 0.42, blue: 0.96, alpha: 0.34).cgColor)
    ctx.addPath(cardPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.310, green: 0.518, blue: 1.0, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Signature Doubao Blue gradient (#5B94FF -> #3D6EFF)
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.24, green: 0.44, blue: 0.96, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.36, green: 0.58, blue: 1.0, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            end: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            options: []
        )
    }

    // Gentle top specular highlight
    let glowColors = [
        NSColor.white.withAlphaComponent(0.24).cgColor,
        NSColor.white.withAlphaComponent(0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: cardRect.midX, y: cardRect.maxY * 0.94),
            startRadius: 0,
            endCenter: CGPoint(x: cardRect.midX, y: cardRect.maxY * 0.94),
            endRadius: cardRect.width * 0.65,
            options: []
        )
    }

    // 5 crisp symmetric white acoustic waveform bars
    let heights: [CGFloat] = [0.16, 0.31, 0.44, 0.31, 0.16]
    let alphas: [CGFloat] = [0.68, 0.90, 1.0, 0.90, 0.68]
    let barW = cardRect.width * 0.062
    let gap = cardRect.width * 0.056
    let totalW = barW * 5 + gap * 4
    let startX = cardRect.midX - totalW / 2

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.008), blur: s * 0.022, color: NSColor(calibratedRed: 0.10, green: 0.24, blue: 0.68, alpha: 0.24).cgColor)
    for (idx, hFactor) in heights.enumerated() {
        let h = cardRect.height * hFactor
        let x = startX + CGFloat(idx) * (barW + gap)
        let barRect = CGRect(x: x, y: cardRect.midY - h / 2, width: barW, height: h)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        ctx.addPath(barPath)
        ctx.setFillColor(NSColor.white.withAlphaComponent(alphas[idx]).cgColor)
        ctx.fillPath()
    }
    ctx.restoreGState()

    // Subtle glass rim border
    ctx.addPath(cardPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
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
