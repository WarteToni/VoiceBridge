import SwiftUI
import VoiceBridgeCore

public struct HotkeysSettingsTab: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator
    @Binding var draftConfig: AppConfig
    let isScreenshotDemo: Bool
    let onSave: () -> Void

    public init(
        coordinator: VoiceBridgeCoordinator,
        draftConfig: Binding<AppConfig>,
        isScreenshotDemo: Bool = false,
        onSave: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self._draftConfig = draftConfig
        self.isScreenshotDemo = isScreenshotDemo
        self.onSave = onSave
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("快捷键与豆包集成")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(VBTheme.textPrimary)
                    .padding(.top, 4)

                permissionsCard
                triggerModeCard
                hotkeysCard
            }
            .padding(22)
        }
    }

    private var permissionsCard: some View {
        SettingsCard(
            title: "macOS 系统权限与实时按键自检",
            subtitle: "授权后每秒自动生效无需重启；如系统设置看似已开却仍未就绪，点「重置旧权限」即可清理旧签名残留"
        ) {
            VStack(spacing: 10) {
                if !isScreenshotDemo && !PermissionManager.isRunningFromApplications {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(VBTheme.warning)
                        Text("当前未从 /Applications 运行，建议移入 /Applications 后启动以保持权限持久。")
                            .font(.system(size: 11))
                            .foregroundColor(VBTheme.warning)
                        Spacer()
                    }
                    .padding(9)
                    .background(VBTheme.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                HStack {
                    Image(systemName: coordinator.isAccessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(coordinator.isAccessibilityGranted ? VBTheme.success : VBTheme.warning)
                    Text("辅助功能（Accessibility · 必需）")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(VBTheme.textPrimary)
                    Spacer()
                    Text(coordinator.isAccessibilityGranted ? "已授权" : "未授权")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(coordinator.isAccessibilityGranted ? VBTheme.success : VBTheme.textSecondary)
                    if !coordinator.isAccessibilityGranted {
                        Button("重置旧权限") {
                            PermissionManager.resetStaleAccessibilityPermission()
                        }
                        .buttonStyle(VBSecondaryButtonStyle(compact: true))
                        Button("前往设置") {
                            _ = PermissionManager.requestAccessibilityPrompt()
                            PermissionManager.openAccessibilitySettings()
                        }
                        .buttonStyle(VBPrimaryButtonStyle(compact: true))
                    }
                }
                Divider().opacity(0.2)
                permissionRow(
                    title: "热键监听引擎（CGEventTap）",
                    granted: coordinator.isMonitorRunning,
                    statusText: coordinator.isMonitorRunning ? "运行中" : "未启动",
                    onOpen: { coordinator.refreshPermissions() },
                    buttonTitle: "重试启动"
                )
                Divider().opacity(0.2)
                permissionRow(
                    title: "Karabiner 双键直出规则",
                    granted: isScreenshotDemo || PermissionManager.isKarabinerRuleInstalled,
                    statusText: (isScreenshotDemo || PermissionManager.isKarabinerRuleInstalled) ? "已检测到 VoiceBridge 规则" : "未检测到（可选）",
                    onOpen: {},
                    buttonTitle: ""
                )

                HStack(spacing: 8) {
                    Image(systemName: coordinator.lastDetectedChordPreview.isEmpty ? "keyboard" : "checkmark.circle.fill")
                        .foregroundColor(coordinator.lastDetectedChordPreview.isEmpty ? VBTheme.textTertiary : VBTheme.success)
                    Text(
                        coordinator.lastDetectedChordPreview.isEmpty
                            ? "实时自检：现在按一下 右⌥ + 右⌘，立即显示按键即说明监听畅通"
                            : "自检通过 · \(coordinator.lastDetectedChordPreview)"
                    )
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(coordinator.lastDetectedChordPreview.isEmpty ? VBTheme.textSecondary : VBTheme.success)
                    Spacer()
                    Button {
                        coordinator.refreshPermissions()
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(VBSecondaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(coordinator.lastDetectedChordPreview.isEmpty ? VBTheme.inputWell : VBTheme.success.opacity(0.10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(coordinator.lastDetectedChordPreview.isEmpty ? Color.white.opacity(0.06) : VBTheme.success.opacity(0.25), lineWidth: 0.7)
                        )
                )
            }
        }
    }

    private func permissionRow(
        title: String,
        granted: Bool,
        statusText: String,
        onOpen: @escaping () -> Void,
        buttonTitle: String = "前往设置"
    ) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(granted ? VBTheme.success : VBTheme.warning)
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(VBTheme.textPrimary)
            Spacer()
            Text(statusText)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(granted ? VBTheme.success : VBTheme.textSecondary)
            if !granted && !buttonTitle.isEmpty {
                Button(buttonTitle, action: onOpen)
                    .buttonStyle(VBSecondaryButtonStyle(compact: true))
            }
        }
    }

    private var triggerModeCard: some View {
        SettingsCard(
            title: "豆包语音协作模式",
            subtitle: "推荐直接用豆包原键说话，等豆包整理出清晰终稿后原地替换为地道外语"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                modeOptionCard(
                    mode: .interceptDoubaoNative,
                    title: "直接按豆包原键说话 → 整理后自动原地替换（推荐）",
                    desc: "照常按住 右⌥+右⌘ 说中文（或配合 Karabiner 右⇧+右⌘ 直译），豆包整理上屏后自动原地替换；绝不打断豆包录音。"
                )

                HStack(spacing: 10) {
                    modeOptionCard(
                        mode: .manualInHUD,
                        title: "中转胶囊模式",
                        desc: "短按 右⇧+右⌘ 弹胶囊后再按豆包原键说话，适合极少数特殊输入框。"
                    )
                    modeOptionCard(
                        mode: .autoTriggerDoubao,
                        title: "独立键代触发（实验）",
                        desc: "按住 右⇧+右⌘ 后台模拟豆包按键，部分系统版本可能被豆包忽略。"
                    )
                }

                HStack {
                    Text("等待豆包智能整理最大防抖：\(draftConfig.captureDebounceMs) ms")
                        .font(.system(size: 12))
                        .foregroundColor(VBTheme.textSecondary)
                    Slider(
                        value: Binding(
                            get: { Double(draftConfig.captureDebounceMs) },
                            set: { draftConfig.captureDebounceMs = Int($0); onSave() }
                        ),
                        in: 250...1600,
                        step: 50
                    )
                    .tint(VBTheme.accentIce)
                }

                Divider().opacity(0.2)

                HStack {
                    Text("智能整理感知防抖（检测到豆包整理终稿覆盖后立刻加速翻译）")
                        .font(.system(size: 12))
                        .foregroundColor(VBTheme.textPrimary.opacity(0.92))
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { draftConfig.adaptiveDebounceEnabled },
                        set: { draftConfig.adaptiveDebounceEnabled = $0; onSave() }
                    ))
                    .toggleStyle(.switch)
                    .tint(VBTheme.accentIce)
                    .controlSize(.small)
                    .labelsHidden()
                }

                HStack {
                    Text("微信 4.x / 非辅助功能软件自动兼容捕获（强烈推荐）")
                        .font(.system(size: 12))
                        .foregroundColor(VBTheme.textPrimary.opacity(0.92))
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { draftConfig.enableCompatibleAppFallback },
                        set: { draftConfig.enableCompatibleAppFallback = $0; onSave() }
                    ))
                    .toggleStyle(.switch)
                    .tint(VBTheme.accentIce)
                    .controlSize(.small)
                    .labelsHidden()
                }
            }
        }
    }

    private func modeOptionCard(mode: VoiceTriggerMode, title: String, desc: String) -> some View {
        let selected = draftConfig.voiceTriggerMode == mode
        return Button {
            draftConfig.voiceTriggerMode = mode
            onSave()
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(selected ? VBTheme.textPrimary : VBTheme.textSecondary)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected ? VBTheme.accentIce : VBTheme.textTertiary)
                }
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundColor(VBTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? VBTheme.surfaceElevated : VBTheme.inputWell)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(selected ? VBTheme.activeRimGradient : VBTheme.rimGradient, lineWidth: selected ? 1.0 : 0.7)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var hotkeysCard: some View {
        SettingsCard(title: "全局快捷键绑定", subtitle: "点击右侧键帽重新录制，支持精准区分左右 Command / Option / Shift") {
            VStack(spacing: 4) {
                HotkeyRecorderView(
                    title: "豆包原语音键（按住说话）",
                    subtitle: "与豆包输入法中设置的按住说话快捷键保持一致（默认 右⌥ + 右⌘）",
                    iconName: "mic",
                    iconColor: VBTheme.accentIce,
                    combo: draftConfig.doubaoNativeHotkey,
                    modifierOnly: true,
                    defaultCombo: .defaultDoubaoNative,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: true, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.doubaoNativeHotkey = $0; onSave() }
                )
                Divider().opacity(0.2)
                HotkeyRecorderView(
                    title: "一键开/关自动翻译（或中转胶囊键）",
                    subtitle: "推荐模式下按一下即可在「自动翻译 ↔ 豆包直出中文」间切换",
                    iconName: "waveform",
                    iconColor: VBTheme.accentSoft,
                    combo: draftConfig.voiceTranslateHotkey,
                    modifierOnly: true,
                    defaultCombo: .defaultVoiceTranslate,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: true, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.voiceTranslateHotkey = $0; onSave() }
                )
                Divider().opacity(0.2)
                HotkeyRecorderView(
                    title: "循环切换语言预设",
                    subtitle: "在中↔英、中↔德等预设间快速切换",
                    iconName: "globe",
                    iconColor: VBTheme.success,
                    combo: draftConfig.switchLanguageHotkey,
                    modifierOnly: false,
                    defaultCombo: .defaultSwitchLanguage,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: false, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.switchLanguageHotkey = $0; onSave() }
                )
                Divider().opacity(0.2)
                HotkeyRecorderView(
                    title: "划词原地翻译 / 只读弹窗",
                    subtitle: "可编辑框直接原地替换，网页/PDF 等只读区自动弹出译文卡片",
                    iconName: "text.cursor",
                    iconColor: VBTheme.warning,
                    combo: draftConfig.selectionTranslateHotkey,
                    modifierOnly: false,
                    defaultCombo: .defaultSelectionTranslate,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: false, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.selectionTranslateHotkey = $0; onSave() }
                )
                Divider().opacity(0.2)
                HotkeyRecorderView(
                    title: "一键救场翻译（补救未触发 / 整框翻译）",
                    subtitle: "若某次未自动触发或忘开翻译，按一下立即抓取当前输入框原地翻译替换",
                    iconName: "bolt.shield",
                    iconColor: VBTheme.danger,
                    combo: draftConfig.rescueTranslateHotkey,
                    modifierOnly: false,
                    defaultCombo: .defaultRescueTranslate,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: false, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.rescueTranslateHotkey = $0; onSave() }
                )
            }
        }
    }
}
