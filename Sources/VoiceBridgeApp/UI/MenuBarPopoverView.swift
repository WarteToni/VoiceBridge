import SwiftUI
import VoiceBridgeCore

public struct MenuBarPopoverView: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator
    let onOpenSettings: () -> Void
    let onClosePopover: () -> Void
    let onQuit: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar

            if !coordinator.isHotkeyEngineReady {
                permissionAlertBanner
            }

            autoTranslateToggleCard
            presetGridSection
            quickActionsSection
            recentHistorySection
            footerShortcutsBar
        }
        .padding(14)
        .frame(width: 356)
        .background(VBTheme.canvas)
        .preferredColorScheme(.dark)
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            BrandLogoView(size: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text("VoiceBridge")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundColor(VBTheme.textPrimary)
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: statusDotColor.opacity(0.6), radius: 3)
                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundColor(VBTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button(action: {
                onClosePopover()
                onOpenSettings()
            }) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(VBTheme.textSecondary)
                    .frame(width: 28, height: 28)
                    .background(VBTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .help("偏好设置")

            Button(action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(VBTheme.textSecondary)
                    .frame(width: 28, height: 28)
                    .background(VBTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .help("退出 VoiceBridge")
        }
    }

    private var statusDotColor: Color {
        if !coordinator.isHotkeyEngineReady { return VBTheme.warning }
        if coordinator.loadAPIKey(for: coordinator.config).isEmpty { return VBTheme.warning }
        return VBTheme.success
    }

    private var statusSubtitle: String {
        if !coordinator.isHotkeyEngineReady { return "需要辅助功能权限" }
        if coordinator.loadAPIKey(for: coordinator.config).isEmpty { return "尚未配置 API Key" }
        return "\(coordinator.config.modelName) · 就绪"
    }

    private var permissionAlertBanner: some View {
        Button {
            onClosePopover()
            onOpenSettings()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 14))
                    .foregroundColor(VBTheme.warning)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("请先授予「辅助功能」权限")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(VBTheme.textPrimary)
                    Text("点击前往设置激活全局热键监听")
                        .font(.system(size: 10.5))
                        .foregroundColor(VBTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(VBTheme.textTertiary)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(VBTheme.warning.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(VBTheme.warning.opacity(0.35), lineWidth: 0.8)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var autoTranslateToggleCard: some View {
        let enabled = coordinator.config.isAutoTranslateEnabled
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(enabled ? VBTheme.accentIce : VBTheme.textTertiary)
                        .frame(width: 6, height: 6)
                    Text(enabled ? "豆包语音自动翻译" : "豆包直出中文")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(VBTheme.textPrimary)
                }
                Text(
                    enabled
                        ? "按住 \(coordinator.config.doubaoNativeHotkey.displayString) → 整理后自动变为 \(coordinator.config.activePreset.shortLabel)"
                        : "按住 \(coordinator.config.doubaoNativeHotkey.displayString) 输出中文 · 右⇧+右⌘ 直译外语"
                )
                .font(.system(size: 10.5))
                .foregroundColor(VBTheme.textSecondary)
                .lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { coordinator.config.isAutoTranslateEnabled },
                set: { coordinator.setAutoTranslateEnabled($0) }
            ))
            .toggleStyle(.switch)
            .tint(VBTheme.accentIce)
            .labelsHidden()
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(enabled ? VBTheme.surfaceElevated : VBTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(enabled ? VBTheme.activeRimGradient : VBTheme.rimGradient, lineWidth: 0.85)
                )
        )
    }

    private var presetGridSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("目标语言")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(VBTheme.textTertiary)
                Spacer()
                KeycapBadge(coordinator.config.switchLanguageHotkey.displayString)
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(coordinator.config.presets) { preset in
                    let isSelected = preset.id == coordinator.config.activePreset.id
                    Button {
                        coordinator.selectPreset(id: preset.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(preset.shortLabel)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(isSelected ? Color(red: 0.04, green: 0.05, blue: 0.07) : VBTheme.accentSoft)
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? Color.white : VBTheme.accentIce.opacity(0.14))
                                    )
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(VBTheme.accentIce)
                                }
                            }
                            Text(preset.name)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .foregroundColor(isSelected ? VBTheme.textPrimary : VBTheme.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(isSelected ? VBTheme.surfaceElevated : VBTheme.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(isSelected ? VBTheme.activeRimGradient : VBTheme.rimGradient, lineWidth: isSelected ? 1.0 : 0.75)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var quickActionsSection: some View {
        HStack(spacing: 8) {
            Button {
                onClosePopover()
                coordinator.openManualHUDNow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("语音中转胶囊")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(VBPrimaryButtonStyle())

            Button {
                onClosePopover()
                coordinator.translateClipboardText()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11))
                    Text("译剪贴板")
                }
            }
            .buttonStyle(VBSecondaryButtonStyle())
        }
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("最近翻译")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(VBTheme.textTertiary)
                Spacer()
                if !coordinator.history.isEmpty {
                    Text("点击复制")
                        .font(.system(size: 10.5))
                        .foregroundColor(VBTheme.textTertiary)
                }
            }

            if coordinator.history.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12))
                        .foregroundColor(VBTheme.accentIce)
                    Text("按住 \(coordinator.config.voiceTranslateHotkey.displayString) 说中文试试看")
                        .font(.system(size: 11.5))
                        .foregroundColor(VBTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(11)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(VBTheme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(VBTheme.rimGradient, lineWidth: 0.7))
                )
            } else {
                VStack(spacing: 6) {
                    ForEach(coordinator.history.prefix(3)) { entry in
                        Button {
                            coordinator.copyToClipboard(entry.translatedText ?? entry.sourceText)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(entry.presetShortLabel)
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(VBTheme.accentSoft)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(VBTheme.accentIce.opacity(0.14), in: Capsule())
                                    Text(entry.sourceText)
                                        .font(.system(size: 11))
                                        .foregroundColor(VBTheme.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    if let ms = entry.translationLatencyMs {
                                        Text("\(ms)ms")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(VBTheme.textTertiary)
                                    }
                                }
                                if let translated = entry.translatedText {
                                    Text(translated)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(VBTheme.textPrimary)
                                        .lineLimit(2)
                                } else if let err = entry.errorMessage {
                                    Text("⚠ \(err)")
                                        .font(.system(size: 11))
                                        .foregroundColor(VBTheme.danger)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(VBTheme.surface)
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(VBTheme.rimGradient, lineWidth: 0.7))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var footerShortcutsBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Text("说话")
                    .font(.system(size: 10.5))
                    .foregroundColor(VBTheme.textTertiary)
                KeycapBadge(coordinator.config.doubaoNativeHotkey.displayString)
            }
            Spacer()
            HStack(spacing: 4) {
                Text("救场")
                    .font(.system(size: 10.5))
                    .foregroundColor(VBTheme.textTertiary)
                KeycapBadge(coordinator.config.rescueTranslateHotkey.displayString)
            }
            HStack(spacing: 4) {
                Text("划词")
                    .font(.system(size: 10.5))
                    .foregroundColor(VBTheme.textTertiary)
                KeycapBadge(coordinator.config.selectionTranslateHotkey.displayString)
            }
        }
        .padding(.top, 2)
    }
}
