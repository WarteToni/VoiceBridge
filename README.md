# VoiceBridge

**VoiceBridge** 是一款轻量级原生 macOS 菜单栏伴侣工具，为 **豆包输入法（DoubaoIme）** 补齐「语音输入中文 → 智能整理 → 自动翻译为英文 / 德文 / 多语种并原地替换上屏」的能力，同时提供任意软件通用的划词原地翻译快捷键。

> 原生 Swift（AppKit + SwiftUI）开发 · 零运行时依赖 · 仅 ~1.2 MB · API Key 仅存本机 macOS 钥匙串（Keychain）

---

## 为什么做这个工具？

豆包输入法的中文语音识别与「口语智能整理」体验非常好，但目前缺少**语音整理后直接翻译为外语上屏**的能力。  
VoiceBridge 在不修改豆包输入法二进制的前提下，结合 macOS `CGEventTap`、双通道文本捕获（`AXUIElement` UTF-16 精准增量 + 剪贴板捕获）与低延迟大模型翻译 API，实现以下 3 种无缝体验：

1. **只输中文**：按豆包原语音键（如 `右 ⌥ + 右 ⌘`），VoiceBridge 完全不干预，豆包原样输出中文。
2. **中文语音 → 自动译成英文 / 德文上屏**：按住专属语音翻译键（或打开菜单栏自动翻译开关后直接按豆包原键），豆包完成录音和智能整理上屏后，VoiceBridge 自动将刚输入的中文文档**原地替换**为地道外语（不误删输入框里原有内容，自动还原剪贴板）。
3. **手打 / 阅读划词原地翻译**：在邮件、微信、飞书、浏览器、VS Code、终端等任意软件中选中文字，按 `⌥ + T` 直接原地替换为译文。

---

## 核心特性

- **双键直出互不干扰（推荐配合 Karabiner-Elements）**：
  - `右 ⌥ + 右 ⌘` = 永远纯中文
  - `右 ⇧ + 右 ⌘` = 硬件层触发豆包录音 + 单次自动翻译（说完自动恢复中文，无需频繁开关）
- **多语种与邮件风格预设**：
  - 内置 `中 ↔ 英（自然）`、`中 ↔ 英（商务邮件）`、`中 ↔ 德（日常 du）`、`中 ↔ 德（正式 Sie）`
  - 设置页支持一键新增 `中 ↔ 日`、`中 ↔ 法`、`中 ↔ 韩`、`中 ↔ 西`、`英 ↔ 德` 或完全自定义 Prompt
- **全局专业术语词表（Glossary）**：支持按行配置固定专有名词译法（如 `大模型 -> LLM`、`季度复盘 -> QBR`），写邮件和专业沟通更准确
- **通用 LLM 翻译引擎**：
  - 支持 **OpenAI 兼容格式**（DeepSeek、火山方舟豆包、智谱 GLM、OpenAI 及任意兼容中转站）
  - 支持 **Google Gemini 原生 REST API**
  - 内置实时试译沙盒与测速连接测试
- **绝不丢话 & 无痕剪贴板**：
  - 粘贴译文前完整备份剪贴板，粘贴后自动还原
  - 内存保留最近 10 条原文与译文（菜单栏一键复制），即使网络超时也保留豆包已识别好的中文原文

---

## 工作原理

```mermaid
flowchart LR
    A["按住语音键说话<br/>(豆包录音 + 智能整理)"] --> B["豆包提交整理后的中文"]
    B --> C{"双通道捕获增量"}
    C -->|"AXUIElement UTF-16 Diff"| D["精准定位刚输入区间"]
    C -->|"Pasteboard 变更监听"| D
    D --> E["防抖稳定后调用 LLM API<br/>(按当前语言预设 + 术语词表)"]
    E --> F["原地选中替换译文<br/>自动还原原剪贴板"]
```

---

## 安装与使用指南

### 方式一：直接下载 Release 安装包（推荐）

1. 前往本仓库 [Releases](https://github.com/WarteToni/VoiceBridge/releases) 下载最新的 `VoiceBridge-v0.3.0-macos-arm64.zip`。
2. 解压后将 `VoiceBridge.app` 拖入 `/Applications` 目录。
3. 如遇 macOS 提示“无法验证开发者”（开源软件未购买 Apple 付费公证签名），在终端执行一次解除隔离属性后即可打开：
   ```bash
   xattr -dr com.apple.quarantine /Applications/VoiceBridge.app
   open /Applications/VoiceBridge.app
   ```

### 方式二：从源码自行编译（macOS 13+，需 Xcode Command Line Tools）

```bash
git clone https://github.com/WarteToni/VoiceBridge.git
cd VoiceBridge

# 运行全部单元测试
swift test

# 编译打包并安装到 /Applications/VoiceBridge.app
./scripts/build-app.sh --install
open /Applications/VoiceBridge.app
```

---

## 首次配置（1 分钟完成）

### 1. 授予「辅助功能」权限
- 打开 VoiceBridge 偏好设置 → **「快捷键与豆包」** → 点击「辅助功能」旁的 **前往设置**，在系统设置中勾选 `VoiceBridge`。
- 返回设置页点击 **刷新状态**，确认 **热键监听引擎（CGEventTap）** 显示绿色「运行中」。
- 可直接在页面底部的「实时自检」栏按一下快捷键验证按键捕获是否正常。

### 2. 配置翻译模型与 API Key
- 打开 **「模型与 API」**，点击服务商模板（DeepSeek / 火山方舟 / OpenAI / Gemini）或填入自定义兼容接口 Base URL 与 Model。
- 填入你的 API Key（加密保存在本机 macOS 钥匙串，不会写入配置文件）并点击 **「测试连接与测速」**。

### 3. 选择你喜欢的语音触发方式

#### 方案 A：双键直出，完全不用点菜单栏开关（推荐，需 Karabiner-Elements）
如果你已安装 [Karabiner-Elements](https://karabiner-elements.pqrs.org/)，运行内置脚本一键写入并启用规则（会自动备份原有 `karabiner.json`）：
```bash
python3 scripts/install-karabiner-rule.py
```
然后在 VoiceBridge 菜单栏保持「豆包语音自动翻译」开关为**关闭**（菜单栏显示 `中/EN`）：
- **`右 ⌥ + 右 ⌘`**（豆包原键）：永远纯中文
- **`右 ⇧ + 右 ⌘`**（一键直译）：直接启动豆包录音并整理 → 松手自动替换为英文/德文（单次生效）

#### 方案 B：零外部依赖，直接用豆包原键 + 菜单栏开关
如果不使用 Karabiner-Elements，直接打开菜单栏顶部的 **「豆包语音自动翻译」** 开关（或按 `右 ⇧ + 右 ⌘` 一键切换开/关）：
- 开关**开启**（菜单栏显示 `EN` / `DE`）：按豆包原键 `右 ⌥ + 右 ⌘` 说完自动翻译替换
- 开关**关闭**（菜单栏显示 `中/EN`）：按豆包原键 `右 ⌥ + 右 ⌘` 直出中文

---

## 默认快捷键一览（设置页均可自定义录制）

| 快捷键 | 功能 |
| :--- | :--- |
| `右 ⌥ + 右 ⌘` | 豆包原语音键（与你在豆包输入法中配置的快捷键保持一致） |
| `右 ⇧ + 右 ⌘` | 一键语音直译（配合 Karabiner），或一键切换自动翻译开/关 |
| `⌃ + ⌥ + L` | 循环切换目标语言预设（`EN` / `EN·Mail` / `DE` / `DE·Sie` 等） |
| `⌥ + T` | 任意软件划词原地翻译替换 |
| `Esc` | 翻译等待期间随时取消，保留原中文 |

---

## 常见问题排查

- **升级重编译后快捷键没反应？**  
  由于本地打包使用 Ad-hoc 签名，重编译后二进制指纹会变化。请在系统设置「辅助功能」里选中 `VoiceBridge` 点 `-` 删除再重新添加，或在终端执行：
  ```bash
  tccutil reset Accessibility com.voicebridge.app
  ```
  然后重启 `VoiceBridge.app` 重新授权一次即可。
- **长段落还没等豆包「智能整理」完就开始翻译了？**  
  在「快捷键与豆包」里将「等待豆包智能整理完成防抖」滑块适当调大（例如调到 `850 ms – 1100 ms`）。
- **某款极特殊软件无法原地替换？**  
  VoiceBridge 会自动把译文写入剪贴板并弹出轻提示，直接按 `⌘ + V` 即可粘贴，不会丢失任何内容；也可以在菜单栏使用「语音翻译胶囊」中转模式。

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
