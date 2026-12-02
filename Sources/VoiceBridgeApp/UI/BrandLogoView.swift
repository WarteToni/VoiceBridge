import AppKit
import SwiftUI

/// Vector SwiftUI brand mark matching the generated AppIcon.icns.
public struct BrandLogoView: View {
    public var size: CGFloat

    public init(size: CGFloat = 44) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.11, green: 0.14, blue: 0.36),
                            Color(red: 0.22, green: 0.27, blue: 0.72),
                            Color(red: 0.45, green: 0.25, blue: 0.80)
                        ],
                        startPoint: .bottomLeading,
                        endPoint: .topTrailing
                    )
                )
                .overlay(
                    RadialGradient(
                        colors: [
                            Color(red: 0.30, green: 0.86, blue: 1.0).opacity(0.38),
                            Color.clear
                        ],
                        center: .topTrailing,
                        startRadius: 2,
                        endRadius: size * 0.8
                    )
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.02))
                )

            HStack(spacing: size * 0.065) {
                HStack(alignment: .center, spacing: size * 0.045) {
                    Capsule().fill(.white).frame(width: size * 0.065, height: size * 0.18)
                    Capsule().fill(.white).frame(width: size * 0.065, height: size * 0.34)
                    Capsule().fill(.white).frame(width: size * 0.065, height: size * 0.24)
                }

                RoundedRectangle(cornerRadius: size * 0.09, style: .continuous)
                    .fill(Color(red: 0.36, green: 0.89, blue: 1.0))
                    .frame(width: size * 0.30, height: size * 0.30)
                    .overlay(
                        Text("A")
                            .font(.system(size: size * 0.19, weight: .heavy, design: .rounded))
                            .foregroundColor(Color(red: 0.09, green: 0.13, blue: 0.34))
                    )
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color(red: 0.22, green: 0.26, blue: 0.70).opacity(0.32), radius: size * 0.14, y: size * 0.06)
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
                (2.4, 5.4),
                (5.6, 10.6),
                (8.8, 7.6)
            ]
            for bar in bars {
                let barRect = NSRect(x: bar.x, y: rect.midY - bar.h / 2, width: 2.0, height: bar.h)
                NSBezierPath(roundedRect: barRect, xRadius: 1.0, yRadius: 1.0).fill()
            }

            let badgeRect = NSRect(x: 11.4, y: rect.midY - 4.2, width: 5.4, height: 8.4)
            let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 2.0, yRadius: 2.0)
            badgePath.lineWidth = 1.4
            badgePath.stroke()

            let dotRect = NSRect(x: 13.1, y: rect.midY - 1.1, width: 2.0, height: 2.0)
            NSBezierPath(ovalIn: dotRect).fill()

            if hasWarning {
                let warnRect = NSRect(x: 13.0, y: 12.2, width: 4.0, height: 4.0)
                NSBezierPath(ovalIn: warnRect).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
