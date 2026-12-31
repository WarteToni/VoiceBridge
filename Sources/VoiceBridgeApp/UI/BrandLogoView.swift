import AppKit
import SwiftUI

/// Pure-vector brand mark harmonizing with Doubao Input Method's clean blue (#4F84FF) aesthetic.
public struct BrandLogoView: View {
    public var size: CGFloat

    public init(size: CGFloat = 44) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.36, green: 0.58, blue: 1.0),
                            Color(red: 0.25, green: 0.44, blue: 0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: max(0.7, size * 0.02))
                )

            HStack(alignment: .center, spacing: size * 0.06) {
                Capsule()
                    .fill(Color.white.opacity(0.68))
                    .frame(width: size * 0.062, height: size * 0.16)
                Capsule()
                    .fill(Color.white.opacity(0.90))
                    .frame(width: size * 0.062, height: size * 0.30)
                Capsule()
                    .fill(Color.white)
                    .frame(width: size * 0.066, height: size * 0.42)
                Capsule()
                    .fill(Color.white.opacity(0.90))
                    .frame(width: size * 0.062, height: size * 0.30)
                Capsule()
                    .fill(Color.white.opacity(0.68))
                    .frame(width: size * 0.062, height: size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color(red: 0.31, green: 0.52, blue: 1.0).opacity(0.28), radius: size * 0.14, y: size * 0.05)
    }
}

/// Crisp monochrome template icon for the macOS menu bar (auto-adapts to Light/Dark mode).
public enum MenuBarIconFactory {
    public static func makeTemplateIcon(hasWarning: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.setFill()
            NSColor.labelColor.setStroke()

            let bars: [(x: CGFloat, h: CGFloat)] = [
                (2.2, 4.4),
                (5.2, 8.8),
                (8.2, 12.2),
                (11.2, 8.8),
                (14.2, 4.4)
            ]
            for bar in bars {
                let barRect = NSRect(x: bar.x, y: rect.midY - bar.h / 2, width: 1.75, height: bar.h)
                NSBezierPath(roundedRect: barRect, xRadius: 0.875, yRadius: 0.875).fill()
            }

            if hasWarning {
                let warnRect = NSRect(x: 13.4, y: 12.8, width: 3.8, height: 3.8)
                NSBezierPath(ovalIn: warnRect).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
