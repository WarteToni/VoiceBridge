# VoiceBridge 设计文档

> 日期：2026-12-02  
> 目标平台：macOS（Apple Silicon / macOS 13+，SwiftPM 原生应用）

## 1. 背景与目标

用户日常使用 **豆包输入法**（`/Library/Input Methods/DoubaoIme.app`）进行中文语音输入（按住 `右 ⌘ + 右 ⌥` 触发按住说话），认可其语音识别与口语整理质量，但缺少「语音识别后自动翻译为英文/德文等其他语言并上屏」的能力。

**VoiceBridge** 作为一款轻量级原生 macOS 菜单栏伴侣工具，以「方案 B（悬浮胶囊中转捕获） + 方案 A（划词原地翻译替换）」结合的方式，无缝补齐多语言语音翻译能力，兼容聊天软件、邮件客户端、浏览器、编辑器与终端等全场景应用。

## 2. 核心交互设计

### 2.1 快捷键方案（默认配置，全部可在设置页自定义）
| 快捷键 | 用途 | 行为 |
| :--- | :--- | :--- |
| `右 ⌘ + 右 ⌥` | 豆包原生语音键 | 不拦截、不干预，照常直接输出中文 |
| `右 ⌘ + 右 ⇧`（可配） | **翻译语音键（方案 B）** | 按住弹出底部悬浮胶囊并代触发豆包录音 → 松手等待豆包把文字输入胶囊 → 调 LLM 翻译 → 隐藏胶囊并粘贴译文回原光标处 |
| `⌃ + ⌥ + L`（可配） | 切换当前语言预设 | 循环切换内置/自定义语言预设，屏幕轻提示 1 秒 |
| `⌥ + T`（可配） | **划词原地翻译键（方案 A）** | 复制当前选中文本 → 按当前预设翻译 → 原地粘贴替换 |
| `Esc`（胶囊激活时） | 取消当前翻译 | 立即中止并关闭胶囊，恢复原应用焦点，不污染原输入框 |

> **双触发兼容保障**：如果部分系统环境下豆包输入法不响应软件合成的 `右 ⌘ + 右 ⌥`，应用同时支持「短按热键唤起胶囊 → 直接按豆包原键说话 → 自动收字翻译回填」以及 Karabiner-Elements 虚拟 HID 规则。

### 2.2 语言与场景预设
内置 4 个高频预设，设置页支持自由增删改（如中↔日、中↔法等）：
1. **中 ↔ 英（自然）**：自动识别源语言，中文译地道英文，英文译自然中文。
2. **中 ↔ 英（商务邮件）**：输出专业、礼貌、得体的商务邮件表达。
3. **中 ↔ 德（日常 du）**：自动中德互译，自然日常口语风格。
4. **中 ↔ 德（正式 Sie）**：自动中德互译，商务/邮件正式体，德语使用尊称 `Sie`。

### 2.3 界面形态
- **菜单栏常驻**：`LSUIElement = true` 无 Dock 图标，菜单栏直接展示当前预设短码（如 `EN` / `EN·Mail` / `DE` / `DE·Sie`）。
- **悬浮胶囊（HUD）**：底部居中半透明毛玻璃浮窗，展示状态（`聆听中` / `原文预览 + 翻译中` / `错误提示`），内置原生 `NSTextView` 接收豆包输入法输出。
- **最近历史**：菜单栏保留最近 10 条（内存级）原文与译文，点击即可复制，防止网络异常丢话。

## 3. 技术架构

采用 Swift Package Manager 分离核心逻辑与 macOS UI/系统层：

```text
Sources/
├── VoiceBridgeCore/          # 纯 Swift 核心逻辑，零 UI 依赖，100% 可单测
│   ├── Models/               # TranslationPreset, HotkeyCombo, AppConfig, HistoryItem
│   └── Services/             # KeychainStore, PromptBuilder, TranslationClient, BridgeStateMachine
└── VoiceBridgeApp/           # 原生 AppKit + SwiftUI 菜单栏应用
    ├── System/               # PermissionManager, HotkeyMonitor, DoubaoTrigger, PasteboardService
    ├── Coordinator/          # VoiceBridgeCoordinator（串联热键、HUD、翻译与粘贴）
    └── UI/                   # HUDPanelController, ToastPanelController, SettingsView, HotkeyRecorderView
```

### 3.1 方案 B 状态机与防抖捕获
`idle → listening → capturing → translating → pasting → idle`
- **焦点保留**：唤起胶囊前记录 `NSWorkspace.shared.frontmostApplication`；翻译完成后隐藏胶囊并切回原应用。
- **输入完成防抖**：豆包松手后文本可能分批上屏，收到首次文本变动后启动防抖计时器（默认 350ms 无新变化即视为上屏完成）；超过 4 秒无任何输入则自动静默退出。
- **剪贴板无痕恢复**：粘贴前备份当前 `NSPasteboard` 全部类型数据，写入译文并发送 `⌘V`，延迟 350ms 后还原原剪贴板内容。

### 3.2 翻译引擎与安全
- 统一支持 **OpenAI 兼容格式**（DeepSeek / 火山方舟豆包 / OpenAI / 自定义中转站）及 **Gemini 原生 REST API**。
- API Key 仅存储于 macOS **Keychain**，配置文件（`UserDefaults`）仅保存非敏感字段（Base URL、Model、预设、快捷键）。
- 请求超时默认 15 秒；失败时在胶囊显示简洁报错并把豆包刚识别的原文写入历史记录，绝不丢失用户口述内容。

## 4. 权限与打包
- 需系统授予 **辅助功能（Accessibility）** 与 **输入监听（Input Monitoring）** 权限，首次启动在菜单栏与设置页引导一键跳转系统设置。
- 提供 `scripts/build-app.sh` 编译发布版并组装 `dist/VoiceBridge.app`，附带 `scripts/spike-doubao-trigger.swift` 独立验证脚本用于快速确认豆包对合成键位的响应。
