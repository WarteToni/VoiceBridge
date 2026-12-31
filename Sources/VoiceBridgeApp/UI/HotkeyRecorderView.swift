import SwiftUI
import VoiceBridgeCore

public struct HotkeyRecorderView: View {
    let title: String
    let subtitle: String
    let iconName: String
    let iconColor: Color
    let combo: HotkeyCombo
    let modifierOnly: Bool
    let defaultCombo: HotkeyCombo
    let onRecordStart: (@escaping (HotkeyCombo) -> Void) -> Void
    let onRecordCancel: () -> Void
    let onChange: (HotkeyCombo) -> Void

    @State private var isRecording = false

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(iconColor.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(iconColor.opacity(0.25), lineWidth: 0.7))
                Image(systemName: iconName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(iconColor)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(VBTheme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(VBTheme.textTertiary)
            }

            Spacer()

            Button(action: toggleRecording) {
                HStack(spacing: 5) {
                    if isRecording {
                        Circle()
                            .fill(VBTheme.warning)
                            .frame(width: 6.5, height: 6.5)
                        Text("按下组合键…")
                            .font(.system(size: 11.5, weight: .medium))
                    } else {
                        Text(combo.displayString)
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    }
                }
                .foregroundColor(isRecording ? VBTheme.warning : VBTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(minWidth: 124)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isRecording ? VBTheme.warning.opacity(0.12) : VBTheme.inputWell)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isRecording ? VBTheme.warning : Color.white.opacity(0.12), lineWidth: 0.8)
                        )
                )
            }
            .buttonStyle(.plain)

            Button {
                if isRecording {
                    isRecording = false
                    onRecordCancel()
                }
                onChange(defaultCombo)
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11))
                    .foregroundColor(VBTheme.textTertiary)
                    .frame(width: 26, height: 26)
                    .background(VBTheme.inputWell, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .help("恢复默认快捷键")
        }
        .padding(.vertical, 5)
        .onDisappear {
            if isRecording {
                isRecording = false
                onRecordCancel()
            }
        }
    }

    private func toggleRecording() {
        if isRecording {
            isRecording = false
            onRecordCancel()
        } else {
            isRecording = true
            onRecordStart { recorded in
                isRecording = false
                onChange(recorded)
            }
        }
    }
}
