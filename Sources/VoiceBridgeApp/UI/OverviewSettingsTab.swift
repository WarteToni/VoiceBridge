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
            .padding(22)
        }
    }

    private var headerBanner: some View {
        HStack(spacing: 14) {
            BrandLogoView(size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text("VoiceBridge")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(VBTheme.textPrimary)
                Text("豆包语音输入法的多语言实时翻译伴侣 · 说中文，直出地道外语")
                    .font(.system(size: 12))
                    .foregroundColor(VBTheme.textSecondary)
            }
            Spacer()
        }
        .padding(.top, 4)
    }

    private var statusSummaryGrid: some View {
        HStack(spacing: 10) {
            statusTile(
                icon: "checkmark.shield",
                accent: coordinator.isHotkeyEngineReady ? VBTheme.success : VBTheme.warning,
                title: "热键监听",
                value: coordinator.isHotkeyEngineReady ? "运行中" : "待授权",
                action: { onJumpToSection(.hotkeys) }
            )

            let hasKey = !coordinator.loadAPIKey(for: draftConfig).isEmpty
            statusTile(
                icon: "cpu",
                accent: hasKey ? VBTheme.accentIce : VBTheme.warning,
                title: "翻译引擎",
                value: hasKey ? draftConfig.modelName : "未填 Key",
                action: { onJumpToSection(.api) }
            )

            statusTile(
                icon: "globe",
                accent: VBTheme.accentSoft,
                title: "当前预设",
                value: draftConfig.activePreset.shortLabel,
                action: { onJumpToSection(.presets) }
            )
        }
    }

    private func statusTile(icon: String, accent: Color, title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(accent.opacity(0.13))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(accent.opacity(0.26), lineWidth: 0.7)
                        )
                    Image(systemName: icon)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(accent)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 10.5))
                        .foregroundColor(VBTheme.textTertiary)
                    Text(value)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(VBTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(VBTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(VBTheme.rimGradient, lineWidth: 0.8)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var sandboxCard: some View {
        SettingsCard(
            title: "实时试译沙盒",
            subtitle: "可以直接在下方用豆包语音输入中文，立即测试当前「\(draftConfig.activePreset.name)」效果与延迟"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                TextEditor(text: $sandboxInput)
                    .font(.system(size: 13))
                    .foregroundColor(VBTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(height: 62)
                    .padding(8)
                    .background(VBTheme.inputWell, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 0.8))

                HStack(spacing: 10) {
                    Button {
                        runSandboxTranslation()
                    } label: {
                        HStack(spacing: 6) {
                            if isTranslatingSandbox {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(isTranslatingSandbox ? "翻译中…" : "立即试译 · \(draftConfig.activePreset.shortLabel)")
                        }
                    }
                    .buttonStyle(VBPrimaryButtonStyle(compact: true))
                    .disabled(isTranslatingSandbox || sandboxInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !sandboxMeta.isEmpty {
                        Text(sandboxMeta)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(sandboxMeta.hasPrefix("✓") ? VBTheme.success : VBTheme.danger)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                if !sandboxOutput.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Text(sandboxOutput)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(VBTheme.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            coordinator.copyToClipboard(sandboxOutput)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .foregroundColor(VBTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                        .help("复制译文")
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(VBTheme.accentIce.opacity(0.09))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(VBTheme.accentIce.opacity(0.25), lineWidth: 0.8))
                    )
                }
            }
        }
    }

    private var generalTogglesCard: some View {
        SettingsCard(title: "常规与反馈") {
            VStack(alignment: .leading, spacing: 11) {
                toggleRow("登录 macOS 时自动启动 VoiceBridge", isOn: Binding(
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
                        .foregroundColor(VBTheme.warning)
                }

                Divider().opacity(0.2)

                toggleRow("粘贴译文后自动还原原剪贴板内容（不污染剪贴板历史）", isOn: Binding(
                    get: { draftConfig.restoreClipboardAfterPaste },
                    set: { draftConfig.restoreClipboardAfterPaste = $0; onSave() }
                ))

                Divider().opacity(0.2)

                toggleRow("翻译完成与切换语言时显示极简状态提示", isOn: Binding(
                    get: { draftConfig.showToastNotifications },
                    set: { draftConfig.showToastNotifications = $0; onSave() }
                ))

                Divider().opacity(0.2)

                toggleRow("极轻原生提示音（开始聆听 / 替换完成 / 需补救时提醒）", isOn: Binding(
                    get: { draftConfig.enableSoundFeedback },
                    set: { draftConfig.enableSoundFeedback = $0; onSave() }
                ))
            }
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundColor(VBTheme.textPrimary.opacity(0.92))
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .tint(VBTheme.accentIce)
                .controlSize(.small)
                .labelsHidden()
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
                sandboxMeta = "✓ \(res.latencyMs) ms"
            } catch {
                sandboxMeta = "⚠ \(error.localizedDescription)"
            }
        }
    }
}
