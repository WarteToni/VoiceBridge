import SwiftUI
import VoiceBridgeCore

public struct KeycapBadge: View {
    let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundColor(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.primary.opacity(0.12), lineWidth: 0.7)
                    )
            )
    }
}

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
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            BrandLogoView(size: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text("VoiceBridge")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6.5, height: 6.5)
                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Button(action: {
                onClosePopover()
                onOpenSettings()
            }) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .help("偏好设置 (⌘,)")

            Button(action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .help("退出 VoiceBridge")
        }
    }

    private var statusDotColor: Color {
        if !coordinator.isHotkeyEngineReady {
            return .orange
        }
        if coordinator.loadAPIKey(for: coordinator.config).isEmpty {
            return .yellow
        }
        return .green
    }

    private var statusSubtitle: String {
        if !coordinator.isHotkeyEngineReady {
            return "需要辅助功能权限"
        }
        if coordinator.loadAPIKey(for: coordinator.config).isEmpty {
            return "尚未配置 API Key"
        }
        return "\(coordinator.config.modelName) · 监听中"
    }

    private var permissionAlertBanner: some View {
        Button {
            onClosePopover()
            onOpenSettings()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundColor(.orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text("请先授予「辅助功能」权限")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.primary)
                    Text("点击前往设置授权并激活全局热键监听")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.orange.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.orange.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var autoTranslateToggleCard: some View {
        let enabled = coordinator.config.isAutoTranslateEnabled
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(enabled ? "豆包语音自动翻译：已开启" : "豆包直出中文（翻译已暂停）")
                    .font(.system(size: 12.5, weight: .semibold))
                Text(
                    enabled
                        ? "按住 \(coordinator.config.doubaoNativeHotkey.displayString) 说话 → 松手自动变为 \(coordinator.config.activePreset.shortLabel)"
                        : "按住 \(coordinator.config.doubaoNativeHotkey.displayString) 说话 → 豆包原样输出中文"
                )
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { coordinator.config.isAutoTranslateEnabled },
                set: { coordinator.setAutoTranslateEnabled($0) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(enabled ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(enabled ? Color.accentColor.opacity(0.4) : Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var presetGridSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("目标语言预设")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                KeycapBadge(coordinator.config.switchLanguageHotkey.displayString)
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(coordinator.config.presets) { preset in
                    let isSelected = preset.id == coordinator.config.activePreset.id
                    Button {
                        coordinator.selectPreset(id: preset.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(preset.shortLabel)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(isSelected ? .white : .accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? Color.white.opacity(0.22) : Color.accentColor.opacity(0.14))
                                    )
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(.white)
                                }
                            }
                            Text(preset.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(isSelected ? .white : .primary)
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(
                                    isSelected
                                        ? AnyShapeStyle(LinearGradient(
                                            colors: [Color(red: 0.22, green: 0.30, blue: 0.80), Color(red: 0.44, green: 0.26, blue: 0.82)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ))
                                        : AnyShapeStyle(Color.primary.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(isSelected ? Color.white.opacity(0.25) : Color.primary.opacity(0.08), lineWidth: 1)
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
                        .font(.system(size: 12, weight: .semibold))
                    Text("语音翻译胶囊")
                        .font(.system(size: 12, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.27, green: 0.35, blue: 0.86))

            Button {
                onClosePopover()
                coordinator.translateClipboardText()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11.5))
                    Text("译剪贴板")
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 10)
            }
            .buttonStyle(.bordered)
        }
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("最近翻译")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if !coordinator.history.isEmpty {
                    Text("点击复制")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }

            if coordinator.history.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundColor(.secondary)
                    Text("按住 \(coordinator.config.voiceTranslateHotkey.displayString) 说中文试试看")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
            } else {
                VStack(spacing: 5) {
                    ForEach(coordinator.history.prefix(3)) { entry in
                        Button {
                            coordinator.copyToClipboard(entry.translatedText ?? entry.sourceText)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(entry.presetShortLabel)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(.accentColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                                    Text(entry.sourceText)
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Spacer()
                                    if let ms = entry.translationLatencyMs {
                                        Text("\(ms)ms")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                if let translated = entry.translatedText {
                                    Text(translated)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                } else if let err = entry.errorMessage {
                                    Text("⚠ \(err)")
                                        .font(.system(size: 11))
                                        .foregroundColor(.red)
                                        .lineLimit(1)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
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
                    .foregroundColor(.secondary)
                KeycapBadge(coordinator.config.doubaoNativeHotkey.displayString)
            }
            Spacer()
            HStack(spacing: 4) {
                Text("救场")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                KeycapBadge(coordinator.config.rescueTranslateHotkey.displayString)
            }
            HStack(spacing: 4) {
                Text("划词")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                KeycapBadge(coordinator.config.selectionTranslateHotkey.displayString)
            }
        }
        .padding(.top, 2)
    }
}
