import SwiftUI
import VoiceBridgeCore

public struct HotkeysSettingsTab: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator
    @Binding var draftConfig: AppConfig
    let onSave: () -> Void

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("快捷键与豆包集成")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .padding(.top, 6)

                permissionsCard
                triggerModeCard
                hotkeysCard
            }
            .padding(20)
        }
    }

    private var permissionsCard: some View {
        SettingsCard(
            title: "macOS 系统权限与实时按键自检",
            subtitle: "授权后每秒自动生效无需重启；若系统设置看似已开却仍显示未授权，点击「重置旧权限」即可清理旧签名残留"
        ) {
            VStack(spacing: 10) {
                if !PermissionManager.isRunningFromApplications {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("当前未从 /Applications 运行，可能导致权限无法持久化。建议拖入 /Applications 后启动。")
                            .font(.system(size: 11))
                            .foregroundColor(.orange)
                        Spacer()
                    }
                    .padding(8)
                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                }

                HStack {
                    Image(systemName: coordinator.isAccessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(coordinator.isAccessibilityGranted ? .green : .orange)
                    Text("辅助功能（Accessibility · 必需）")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Text(coordinator.isAccessibilityGranted ? "已授权" : "未授权")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(coordinator.isAccessibilityGranted ? .green : .secondary)
                    if !coordinator.isAccessibilityGranted {
                        Button("重置旧权限") {
                            PermissionManager.resetStaleAccessibilityPermission()
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                        Button("前往设置") {
                            _ = PermissionManager.requestAccessibilityPrompt()
                            PermissionManager.openAccessibilitySettings()
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                    }
                }
                Divider()
                permissionRow(
                    title: "热键监听引擎（CGEventTap）",
                    granted: coordinator.isMonitorRunning,
                    statusText: coordinator.isMonitorRunning ? "运行中" : "未启动",
                    onOpen: { coordinator.refreshPermissions() },
                    buttonTitle: "重试启动"
                )
                Divider()
                permissionRow(
                    title: "Karabiner 双键直出规则",
                    granted: PermissionManager.isKarabinerRuleInstalled,
                    statusText: PermissionManager.isKarabinerRuleInstalled ? "已检测到 VoiceBridge 规则" : "未检测到（可选）",
                    onOpen: {},
                    buttonTitle: ""
                )

                HStack(spacing: 8) {
                    Image(systemName: coordinator.lastDetectedChordPreview.isEmpty ? "keyboard" : "checkmark.circle.fill")
                        .foregroundColor(coordinator.lastDetectedChordPreview.isEmpty ? .secondary : .green)
                    Text(
                        coordinator.lastDetectedChordPreview.isEmpty
                            ? "实时自检：现在按一下 右⌥ + 右⌘，如果这里立即显示按键就说明监听完全正常"
                            : "实时自检通过 · 刚刚捕获按键：\(coordinator.lastDetectedChordPreview)"
                    )
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(coordinator.lastDetectedChordPreview.isEmpty ? .secondary : .green)
                    Spacer()
                    Button {
                        coordinator.refreshPermissions()
                    } label: {
                        Label("刷新状态", systemImage: "arrow.clockwise")
                            .font(.system(size: 11.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(9)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(coordinator.lastDetectedChordPreview.isEmpty ? Color.primary.opacity(0.04) : Color.green.opacity(0.10))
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
                .foregroundColor(granted ? .green : .orange)
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
            Spacer()
            Text(statusText)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(granted ? .green : .secondary)
            if !granted && !buttonTitle.isEmpty {
                Button(buttonTitle, action: onOpen)
                    .controlSize(.small)
                    .buttonStyle(.bordered)
            }
        }
    }

    private var triggerModeCard: some View {
        SettingsCard(
            title: "豆包语音协作模式",
            subtitle: "推荐直接用豆包原键说话，100% 物理按键稳定触发，松手整理完自动原地替换为外语"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                modeOptionCard(
                    mode: .interceptDoubaoNative,
                    title: "直接按豆包原键说话 → 自动原地翻译替换（推荐）",
                    desc: "照常按住 右⌥+右⌘ 说中文，豆包智能整理上屏后自动原地换成英文/德文；按 右⇧+右⌘ 一键暂停/开启翻译。"
                )

                HStack(spacing: 10) {
                    modeOptionCard(
                        mode: .manualInHUD,
                        title: "中转胶囊模式",
                        desc: "短按 右⇧+右⌘ 弹胶囊后，再按豆包原键说话，适合极少数特殊输入框。"
                    )
                    modeOptionCard(
                        mode: .autoTriggerDoubao,
                        title: "独立键代触发（实验）",
                        desc: "按住 右⇧+右⌘ 后台模拟豆包按键，部分系统版本可能被豆包忽略。"
                    )
                }

                HStack {
                    Text("长段智能整理最大防抖：\(draftConfig.captureDebounceMs) ms")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { Double(draftConfig.captureDebounceMs) },
                            set: { draftConfig.captureDebounceMs = Int($0); onSave() }
                        ),
                        in: 250...1600,
                        step: 50
                    )
                }

                Toggle("智能自适应防抖（剪贴板整段 240 ms / 短句 360 ms 极速触发）", isOn: Binding(
                    get: { draftConfig.adaptiveDebounceEnabled },
                    set: { draftConfig.adaptiveDebounceEnabled = $0; onSave() }
                ))
                .font(.system(size: 12))

                Toggle("微信 4.x / 非辅助功能软件自动兼容捕获（强烈推荐）", isOn: Binding(
                    get: { draftConfig.enableCompatibleAppFallback },
                    set: { draftConfig.enableCompatibleAppFallback = $0; onSave() }
                ))
                .font(.system(size: 12))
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
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected ? .accentColor : .secondary)
                }
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.03))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var hotkeysCard: some View {
        SettingsCard(title: "全局快捷键绑定", subtitle: "点击右侧键帽即可重新录制，支持区分左右 Command / Option / Shift") {
            VStack(spacing: 4) {
                HotkeyRecorderView(
                    title: "豆包原语音键（按住说话）",
                    subtitle: "请与豆包输入法中设置的按住说话快捷键保持一致（默认 右⌥ + 右⌘）",
                    iconName: "mic.fill",
                    iconColor: .cyan,
                    combo: draftConfig.doubaoNativeHotkey,
                    modifierOnly: true,
                    defaultCombo: .defaultDoubaoNative,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: true, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.doubaoNativeHotkey = $0; onSave() }
                )
                Divider()
                HotkeyRecorderView(
                    title: "一键开/关自动翻译（或中转胶囊键）",
                    subtitle: "推荐模式下按一下即可在「自动翻译 ↔ 豆包直出中文」间秒切",
                    iconName: "waveform",
                    iconColor: .indigo,
                    combo: draftConfig.voiceTranslateHotkey,
                    modifierOnly: true,
                    defaultCombo: .defaultVoiceTranslate,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: true, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.voiceTranslateHotkey = $0; onSave() }
                )
                Divider()
                HotkeyRecorderView(
                    title: "循环切换语言预设",
                    subtitle: "在中↔英、中↔德等预设间快速切换",
                    iconName: "globe",
                    iconColor: .teal,
                    combo: draftConfig.switchLanguageHotkey,
                    modifierOnly: false,
                    defaultCombo: .defaultSwitchLanguage,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: false, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.switchLanguageHotkey = $0; onSave() }
                )
                Divider()
                HotkeyRecorderView(
                    title: "划词原地翻译 / 只读弹窗（方案 A）",
                    subtitle: "可编辑框直接原地替换，网页/PDF 等只读区自动弹出译文卡片",
                    iconName: "text.cursor",
                    iconColor: .orange,
                    combo: draftConfig.selectionTranslateHotkey,
                    modifierOnly: false,
                    defaultCombo: .defaultSelectionTranslate,
                    onRecordStart: { coordinator.beginHotkeyRecording(modifierOnly: false, completion: $0) },
                    onRecordCancel: { coordinator.cancelHotkeyRecording() },
                    onChange: { draftConfig.selectionTranslateHotkey = $0; onSave() }
                )
                Divider()
                HotkeyRecorderView(
                    title: "一键救场翻译（补救未触发 / 整框翻译）",
                    subtitle: "若某次语音未自动触发或忘开翻译，按一下立即抓取当前输入框并原地翻译替换",
                    iconName: "lifepreserver.fill",
                    iconColor: .pink,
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
