import SwiftUI
import VoiceBridgeCore

public struct OverviewSettingsTab: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator
    @Binding var draftConfig: AppConfig
    let onSave: () -> Void
    let onJumpToSection: (SettingsSection) -> Void

    @State private var launchAtLogin = LaunchAtLoginManager.isEnabled
    @State private var launchError = ""
    @State private var sandboxInput = "明天下午三点方便发一份更新后的报价单给我吗？谢谢！"
    @State private var sandboxOutput = ""
    @State private var sandboxMeta = ""
    @State private var isTranslatingSandbox = false

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerBanner
                statusSummaryGrid
                sandboxCard
                generalTogglesCard
            }
            .padding(20)
        }
    }

    private var headerBanner: some View {
        HStack(spacing: 14) {
            BrandLogoView(size: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text("欢迎使用 VoiceBridge")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text("豆包语音输入法的多语言翻译伴侣 · 支持中↔英、中↔德与商务邮件润色")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.top, 6)
    }

    private var statusSummaryGrid: some View {
        HStack(spacing: 10) {
            statusTile(
                icon: "checkmark.shield.fill",
                color: coordinator.isHotkeyEngineReady ? .green : .orange,
                title: "热键监听",
                value: coordinator.isHotkeyEngineReady ? "运行中" : "待授权",
                action: { onJumpToSection(.hotkeys) }
            )

            let hasKey = !coordinator.loadAPIKey(for: draftConfig).isEmpty
            statusTile(
                icon: "cpu.fill",
                color: hasKey ? .indigo : .orange,
                title: "翻译引擎",
                value: hasKey ? draftConfig.modelName : "未填 Key",
                action: { onJumpToSection(.api) }
            )

            statusTile(
                icon: "globe",
                color: .cyan,
                title: "当前预设",
                value: draftConfig.activePreset.shortLabel,
                action: { onJumpToSection(.presets) }
            )
        }
    }

    private func statusTile(icon: String, color: Color, title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(color.opacity(0.16))
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(color)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Text(value)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var sandboxCard: some View {
        SettingsCard(
            title: "实时试译沙盒",
            subtitle: "可以直接在下方用豆包语音输入中文（或打字），立即测试当前「\(draftConfig.activePreset.name)」翻译效果"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                TextEditor(text: $sandboxInput)
                    .font(.system(size: 13))
                    .frame(height: 64)
                    .padding(6)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12), lineWidth: 1))

                HStack(spacing: 10) {
                    Button {
                        runSandboxTranslation()
                    } label: {
                        HStack(spacing: 6) {
                            if isTranslatingSandbox {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text(isTranslatingSandbox ? "翻译中…" : "立即试译（\(draftConfig.activePreset.shortLabel)）")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.27, green: 0.35, blue: 0.86))
                    .disabled(isTranslatingSandbox || sandboxInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !sandboxMeta.isEmpty {
                        Text(sandboxMeta)
                            .font(.system(size: 11.5))
                            .foregroundColor(sandboxMeta.hasPrefix("✓") ? .green : .red)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                if !sandboxOutput.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Text(sandboxOutput)
                            .font(.system(size: 13, weight: .medium))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            coordinator.copyToClipboard(sandboxOutput)
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.borderless)
                        .help("复制译文")
                    }
                    .padding(10)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private var generalTogglesCard: some View {
        SettingsCard(title: "常规与行为") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("登录 macOS 时自动启动 VoiceBridge", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            try LaunchAtLoginManager.setEnabled(newValue)
                            launchAtLogin = newValue
                            launchError = ""
                        } catch {
                            launchError = "需将 VoiceBridge.app 放入 /Applications 后再开启开机自启"
                        }
                    }
                ))
                if !launchError.isEmpty {
                    Text(launchError)
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                }

                Toggle("粘贴译文后自动还原原剪贴板内容（不污染剪贴板）", isOn: Binding(
                    get: { draftConfig.restoreClipboardAfterPaste },
                    set: { draftConfig.restoreClipboardAfterPaste = $0; onSave() }
                ))

                Toggle("切换语言与划词翻译时显示顶部轻提示", isOn: Binding(
                    get: { draftConfig.showToastNotifications },
                    set: { draftConfig.showToastNotifications = $0; onSave() }
                ))

                Toggle("极轻原生提示音（开始聆听 / 翻译完成 / 需补救时提醒）", isOn: Binding(
                    get: { draftConfig.enableSoundFeedback },
                    set: { draftConfig.enableSoundFeedback = $0; onSave() }
                ))
            }
            .font(.system(size: 12.5))
        }
    }

    private func runSandboxTranslation() {
        isTranslatingSandbox = true
        sandboxMeta = ""
        let text = sandboxInput
        Task {
            defer { isTranslatingSandbox = false }
            do {
                let res = try await coordinator.translatePreview(text: text)
                sandboxOutput = res.output
                sandboxMeta = "✓ 耗时 \(res.latencyMs) ms"
            } catch {
                sandboxMeta = "⚠ \(error.localizedDescription)"
            }
        }
    }
}
