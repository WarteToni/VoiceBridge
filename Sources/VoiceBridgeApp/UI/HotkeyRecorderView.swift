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
                    .fill(iconColor.opacity(0.15))
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(iconColor)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button(action: toggleRecording) {
                HStack(spacing: 5) {
                    if isRecording {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 7, height: 7)
                        Text("按下组合键…")
                            .font(.system(size: 11.5, weight: .medium))
                    } else {
                        Text(combo.displayString)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                }
                .foregroundColor(isRecording ? .orange : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(minWidth: 128)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isRecording ? Color.orange.opacity(0.12) : Color.primary.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isRecording ? Color.orange : Color.primary.opacity(0.14), lineWidth: 1)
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
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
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
