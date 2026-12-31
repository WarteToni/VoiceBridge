import AppKit
import SwiftUI

/// Precision obsidian-glass pure-vector brand mark matching the floating VectorOrbView.
public struct BrandLogoView: View {
    public var size: CGFloat

    public init(size: CGFloat = 44) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            // Deep obsidian squircle with subtle top specular glow
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.11, green: 0.125, blue: 0.165),
                            Color(red: 0.055, green: 0.06, blue: 0.08)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RadialGradient(
                        colors: [
                            VBTheme.accentIce.opacity(0.28),
                            Color.clear
                        ],
                        center: .top,
                        startRadius: 1,
                        endRadius: size * 0.78
                    )
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.32),
                                    Color.white.opacity(0.08),
                                    Color.white.opacity(0.03)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: max(0.8, size * 0.022)
                        )
                )

            // Crisp vector inner orbital ring + symmetric diamond voice-wave bridge
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [
                            VBTheme.accentIce.opacity(0.85),
                            Color.white.opacity(0.20),
                            VBTheme.accentIce.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.1, size * 0.034)
                )
                .frame(width: size * 0.68, height: size * 0.68)

            HStack(alignment: .center, spacing: size * 0.055) {
                Capsule()
                    .fill(VBTheme.accentIce.opacity(0.85))
                    .frame(width: size * 0.055, height: size * 0.14)
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: size * 0.055, height: size * 0.27)
                Capsule()
                    .fill(Color.white)
                    .frame(width: size * 0.060, height: size * 0.36)
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: size * 0.055, height: size * 0.27)
                Capsule()
                    .fill(VBTheme.accentIce.opacity(0.85))
                    .frame(width: size * 0.055, height: size * 0.14)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.45), radius: size * 0.14, y: size * 0.06)
    }
}

/// Crisp monochrome template icon for the macOS menu bar (auto-adapts to Light/Dark mode).
public enum MenuBarIconFactory {
    public static func makeTemplateIcon(hasWarning: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.setFill()
            NSColor.labelColor.setStroke()

            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 1.6, dy: 1.6))
            ring.lineWidth = 1.35
            ring.stroke()

            let bars: [(x: CGFloat, h: CGFloat)] = [
                (5.4, 4.6),
                (8.1, 8.6),
                (10.8, 4.6)
            ]
            for bar in bars {
                let barRect = NSRect(x: bar.x, y: rect.midY - bar.h / 2, width: 1.7, height: bar.h)
                NSBezierPath(roundedRect: barRect, xRadius: 0.85, yRadius: 0.85).fill()
            }

            if hasWarning {
                let warnRect = NSRect(x: 13.0, y: 12.6, width: 3.8, height: 3.8)
                NSBezierPath(ovalIn: warnRect).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
