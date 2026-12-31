import AppKit
import SwiftUI

/// VoiceBridge Obsidian Glass design tokens — restrained monochrome surfaces,
/// specular hairline rims, high-contrast crisp typography, and glacier-cyan accents.
public enum VBTheme {
    public static let canvas = Color(red: 0.067, green: 0.071, blue: 0.086)          // #111216
    public static let sidebar = Color(red: 0.047, green: 0.051, blue: 0.063)         // #0C0D10
    public static let surface = Color(red: 0.098, green: 0.106, blue: 0.125)         // #191B20
    public static let surfaceElevated = Color(red: 0.129, green: 0.137, blue: 0.165) // #21232A
    public static let inputWell = Color(red: 0.063, green: 0.067, blue: 0.082)       // #101115

    public static let textPrimary = Color(red: 0.95, green: 0.96, blue: 0.98)
    public static let textSecondary = Color(red: 0.60, green: 0.63, blue: 0.70)
    public static let textTertiary = Color(red: 0.42, green: 0.45, blue: 0.52)

    public static let accentIce = Color(red: 0.22, green: 0.74, blue: 0.97)          // #38BDF8
    public static let accentSoft = Color(red: 0.50, green: 0.85, blue: 1.0)
    public static let success = Color(red: 0.20, green: 0.83, blue: 0.60)            // #34D399
    public static let warning = Color(red: 0.98, green: 0.75, blue: 0.15)            // #FBBF24
    public static let danger = Color(red: 0.98, green: 0.44, blue: 0.52)             // #FB7185

    public static var rimGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.16),
                Color.white.opacity(0.05),
                Color.white.opacity(0.02)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public static var activeRimGradient: LinearGradient {
        LinearGradient(
            colors: [
                accentIce.opacity(0.75),
                Color.white.opacity(0.28),
                accentIce.opacity(0.20)
            ],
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
            .foregroundColor(Color(red: 0.05, green: 0.06, blue: 0.08))
            .padding(.horizontal, compact ? 11 : 14)
            .padding(.vertical, compact ? 5.5 : 7.5)
            .background(
                RoundedRectangle(cornerRadius: compact ? 7 : 9, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.82 : 0.95))
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 7 : 9, style: .continuous)
                    .stroke(Color.white.opacity(0.4), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.28), radius: 6, y: 2)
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
                RoundedRectangle(cornerRadius: compact ? 7 : 9, style: .continuous)
                    .fill(VBTheme.surfaceElevated.opacity(configuration.isPressed ? 0.75 : 1.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 7 : 9, style: .continuous)
                    .stroke(Color.white.opacity(0.11), lineWidth: 0.75)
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
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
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
                    .fill(Color.white.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.18), Color.white.opacity(0.05)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.7
                            )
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
                        .stroke(VBTheme.rimGradient, lineWidth: 0.85)
                )
        )
    }
}
