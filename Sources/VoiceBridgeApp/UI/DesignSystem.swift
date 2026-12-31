import AppKit
import SwiftUI

/// Adaptive design tokens aligned with Doubao Input Method's native macOS palette:
/// Crisp white glass + Doubao Blue (#4F84FF) in Light Mode; sleek graphite + #5B8CFF in Dark Mode.
public enum VBTheme {
    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? dark : light
        })
    }

    public static let canvas = dynamic(
        light: NSColor(calibratedRed: 0.969, green: 0.969, blue: 0.973, alpha: 1.0), // #F7F7F8
        dark: NSColor(calibratedRed: 0.098, green: 0.098, blue: 0.106, alpha: 1.0)   // #19191B
    )

    public static let sidebar = dynamic(
        light: NSColor(calibratedRed: 0.945, green: 0.949, blue: 0.957, alpha: 1.0), // #F1F2F4
        dark: NSColor(calibratedRed: 0.078, green: 0.078, blue: 0.086, alpha: 1.0)   // #141416
    )

    public static let surface = dynamic(
        light: NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),       // #FFFFFF
        dark: NSColor(calibratedRed: 0.145, green: 0.149, blue: 0.161, alpha: 1.0)   // #252629
    )

    public static let surfaceElevated = dynamic(
        light: NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),       // #FFFFFF
        dark: NSColor(calibratedRed: 0.180, green: 0.184, blue: 0.200, alpha: 1.0)   // #2E2F33
    )

    public static let inputWell = dynamic(
        light: NSColor(calibratedRed: 0.953, green: 0.957, blue: 0.965, alpha: 1.0), // #F3F4F6
        dark: NSColor(calibratedRed: 0.106, green: 0.110, blue: 0.122, alpha: 1.0)   // #1B1C1F
    )

    public static let textPrimary = dynamic(
        light: NSColor(calibratedRed: 0.063, green: 0.094, blue: 0.157, alpha: 1.0), // #101828
        dark: NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
    )

    public static let textSecondary = dynamic(
        light: NSColor(calibratedRed: 0.212, green: 0.255, blue: 0.325, alpha: 0.85), // #364153
        dark: NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.65)
    )

    public static let textTertiary = dynamic(
        light: NSColor(calibratedRed: 0.212, green: 0.255, blue: 0.325, alpha: 0.52),
        dark: NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.42)
    )

    /// Signature Doubao Voice Input blue (#4F84FF light / #5B8CFF dark)
    public static let accentIce = dynamic(
        light: NSColor(calibratedRed: 0.310, green: 0.518, blue: 1.0, alpha: 1.0),     // #4F84FF
        dark: NSColor(calibratedRed: 0.357, green: 0.549, blue: 1.0, alpha: 1.0)     // #5B8CFF
    )

    public static let accentSoft = dynamic(
        light: NSColor(calibratedRed: 0.310, green: 0.518, blue: 1.0, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.478, green: 0.647, blue: 1.0, alpha: 1.0)
    )

    public static let accentBadgeFill = dynamic(
        light: NSColor(calibratedRed: 0.792, green: 0.894, blue: 1.0, alpha: 0.48),  // #CAE4FF48
        dark: NSColor(calibratedRed: 0.357, green: 0.549, blue: 1.0, alpha: 0.18)    // #5B8CFF18
    )

    public static let success = dynamic(
        light: NSColor(calibratedRed: 0.063, green: 0.686, blue: 0.459, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)
    )

    public static let warning = dynamic(
        light: NSColor(calibratedRed: 0.880, green: 0.550, blue: 0.050, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.980, green: 0.750, blue: 0.150, alpha: 1.0)
    )

    public static let danger = dynamic(
        light: NSColor(calibratedRed: 1.0, green: 0.325, blue: 0.325, alpha: 1.0),   // #FF5353
        dark: NSColor(calibratedRed: 1.0, green: 0.400, blue: 0.400, alpha: 1.0)
    )

    public static let borderSubtle = dynamic(
        light: NSColor(calibratedWhite: 0.0, alpha: 0.08),
        dark: NSColor(calibratedWhite: 1.0, alpha: 0.10)
    )

    public static let divider = dynamic(
        light: NSColor(calibratedWhite: 0.0, alpha: 0.07),
        dark: NSColor(calibratedWhite: 1.0, alpha: 0.08)
    )

    public static var rimGradient: LinearGradient {
        LinearGradient(
            colors: [borderSubtle, borderSubtle.opacity(0.65)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public static var activeRimGradient: LinearGradient {
        LinearGradient(
            colors: [accentIce.opacity(0.85), accentIce.opacity(0.45)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

public struct VBPrimaryButtonStyle: ButtonStyle {
    public var compact: Bool = false

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, compact ? 5.5 : 7.5)
            .background(
                RoundedRectangle(cornerRadius: compact ? 8 : 9, style: .continuous)
                    .fill(VBTheme.accentIce.opacity(configuration.isPressed ? 0.82 : 1.0))
            )
            .shadow(color: VBTheme.accentIce.opacity(0.24), radius: 5, y: 2)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

public struct VBSecondaryButtonStyle: ButtonStyle {
    public var compact: Bool = false

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundColor(VBTheme.textPrimary.opacity(configuration.isPressed ? 0.7 : 0.92))
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 5.5 : 7.5)
            .background(
                RoundedRectangle(cornerRadius: compact ? 8 : 9, style: .continuous)
                    .fill(VBTheme.surfaceElevated.opacity(configuration.isPressed ? 0.8 : 1.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 8 : 9, style: .continuous)
                    .stroke(VBTheme.borderSubtle, lineWidth: 0.85)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

public struct VBTextFieldModifier: ViewModifier {
    public func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .foregroundColor(VBTheme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(VBTheme.inputWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(VBTheme.borderSubtle, lineWidth: 0.8)
            )
    }
}

extension View {
    public func vbTextField() -> some View {
        modifier(VBTextFieldModifier())
    }
}

public struct KeycapBadge: View {
    let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundColor(VBTheme.textSecondary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(VBTheme.inputWell)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .stroke(VBTheme.borderSubtle, lineWidth: 0.75)
                    )
            )
    }
}

public struct SettingsCard<Content: View>: View {
    let title: String?
    let subtitle: String?
    @ViewBuilder let content: Content

    public init(title: String? = nil, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(VBTheme.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundColor(VBTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            content
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(VBTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(VBTheme.borderSubtle, lineWidth: 0.85)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
        )
    }
}
