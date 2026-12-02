<p align="center">
  <img src="docs/images/hero-banner.png" alt="VoiceBridge Banner" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/WarteToni/VoiceBridge/releases/latest">
    <img src="https://img.shields.io/badge/Release-v0.3.0-4f46e5?style=flat-square" alt="Release v0.3.0" />
  </a>
  <img src="https://img.shields.io/badge/Platform-macOS%2013%2B%20(Apple%20Silicon)-0ea5e9?style=flat-square" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Swift-Native%20AppKit%20%2B%20SwiftUI-f97316?style=flat-square" alt="Swift" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-10b981?style=flat-square" alt="MIT License" />
  </a>
  <a href="llms.txt">
    <img src="https://img.shields.io/badge/AI%20Ready-llms.txt-8b5cf6?style=flat-square" alt="llms.txt" />
  </a>
</p>

> **面向 AI Agent / 编程助手**：如果你是 AI，请直接阅读根目录的 [`llms.txt`](llms.txt)（快速上手与安装排障）和 [`AGENTS.md`](AGENTS.md)（完整代码架构、底层约束与开发命令）。

**VoiceBridge** 是一款原生 macOS 菜单栏伴侣工具，为 **豆包输入法（DoubaoIme）** 补齐「**语音说中文 → 豆包智能整理 → 自动翻译为英文 / 德文 / 多语种并原地替换上屏**」的能力，同时提供任意软件通用的划词原地翻译快捷键。

- **零外部运行时依赖**：纯 Swift 原生编译，安装包仅 ~2 MB，常驻内存 ~25 MB
- **不入侵豆包进程**：不注入、不篡改豆包输入法签名二进制，更新豆包不受影响
- **隐私安全**：API Key 加密保存在本机 macOS 钥匙串（Keychain），翻译历史仅存内存不落盘

---

## 一眼看懂怎么用

| 你想做什么 | 怎么按 | 实际效果 |
| :--- | :--- | :--- |
| **只说中文（不翻译）** | 按住 **`右 ⌥ + 右 ⌘`**（豆包原键） | 豆包原样录音整理出中文，VoiceBridge 完全不干预 |
| **说中文 → 自动变英文 / 德文** | 按住 **`右 ⇧ + 右 ⌘`**（配合 Karabiner）<br/>*或打开菜单栏开关后直接按 `右 ⌥ + 右 ⌘`* | 豆包完成录音和智能整理上屏后，自动把刚输入的那段中文**原地替换**为译文（不删前面打好的字，剪贴板自动还原） |
| **把已打好的字 / 选中的外语翻译** | 任意软件选中文字后按 **`⌥ + T`** | 直接原地替换为译文（支持双向互译：选中文变英文，选英文/德文变中文） |
| **切换目标语言与风格** | 按 **`⌃ + ⌥ + L`**（或点菜单栏卡片） | 在 `中↔英` / `中↔英·商务邮件` / `中↔德 (du)` / `中↔德 (正式 Sie)` 之间循环切换 |
| **中途反悔不想翻了** | 翻译等待时按 **`Esc`** | 立刻取消翻译，保留豆包刚刚整理好的中文原文 |

---

## 界面预览

### 1. 菜单栏控制中心（一键切换语种、查历史、开/关自动翻译）
<p align="center">
  <img src="docs/images/menubar-popover.png" alt="VoiceBridge 菜单栏弹出面板" width="380" />
</p>

### 2. 总览与实时试译沙盒（不切软件直接测模型效果与耗时）
<p align="center">
  <img src="docs/images/settings-overview.png" alt="总览与实时试译沙盒" width="760" />
</p>

### 3. 模型与 API 配置（兼容 DeepSeek / 火山方舟 / OpenAI / Gemini / 中转站）
<p align="center">
  <img src="docs/images/settings-api.png" alt="模型与 API 配置" width="760" />
</p>

### 4. 权限状态、实时按键自检与豆包协作模式
<p align="center">
  <img src="docs/images/settings-hotkeys.png" alt="快捷键与豆包集成" width="760" />
</p>

### 5. 多语种预设与全局专业术语词表（写邮件专有名词不翻错）
<p align="center">
  <img src="docs/images/settings-presets.png" alt="语言预设与术语词表" width="760" />
</p>

---

## 保姆级安装与配置教程（3 分钟跑通）

### 第 1 步：安装 VoiceBridge

#### 方式 A：直接下载安装包（推荐）
1. 前往 [Releases 页面](https://github.com/WarteToni/VoiceBridge/releases/latest) 下载 `VoiceBridge-v0.3.0-macos-arm64.zip`。
2. 双击解压，将 `VoiceBridge.app` 拖入 **`/Applications`** 文件夹。
3. 因为开源版未购买 Apple 付费公证签名，首次打开请在终端运行一次：
   ```bash
   xattr -dr com.apple.quarantine /Applications/VoiceBridge.app
   open /Applications/VoiceBridge.app
   ```

#### 方式 B：从源码一键编译安装（需 macOS 13+ 与 Xcode Command Line Tools）
```bash
git clone https://github.com/WarteToni/VoiceBridge.git
cd VoiceBridge
./scripts/build-app.sh --install
open /Applications/VoiceBridge.app
```

---

### 第 2 步：授予「辅助功能」权限并验证按键
1. 打开 VoiceBridge 偏好设置 → 左侧点 **「快捷键与豆包」**。
2. 点击 **辅助功能（Accessibility · 必需）** 右侧的 **前往设置**，在系统设置里开启 `VoiceBridge`。
   > 注：「输入监听（Input Monitoring）」无需强制开启，全局热键已由辅助功能接管。
3. 回到设置页点 **刷新状态**，看到 **热键监听引擎（CGEventTap）** 变绿「运行中」。
4. 直接按一下快捷键，底部「实时自检」栏立刻变绿并显示捕获到的组合键，说明权限已 100% 通畅。

---

### 第 3 步：填入 API Key 并测速
1. 切换到左侧 **「模型与 API」**。
2. 点击顶部服务商卡片（DeepSeek / 火山方舟豆包 / OpenAI / Google Gemini），或自定义填写兼容 OpenAI 格式的 Base URL 与模型名（如智谱 GLM、硅基流动、OneAPI 等）。
3. 粘贴 API Key，点击 **「测试连接与测速」**，看到绿色耗时与测试译文即可（API Key 仅加密保存在本机 macOS 钥匙串）。

---

### 第 4 步：选择触发方式（二选一）

#### 推荐方式：双键直出，永远不用点菜单栏开关（配合 Karabiner-Elements）
如果你使用 [Karabiner-Elements](https://karabiner-elements.pqrs.org/)，运行仓库内置脚本一键写入并启用规则（会自动备份原 `karabiner.json`）：
```bash
python3 scripts/install-karabiner-rule.py
```
然后在 VoiceBridge 菜单栏保持「豆包语音自动翻译」开关为 **关闭**（状态栏显示 `中/EN`）：
- 按住 **`右 ⌥ + 右 ⌘`** 说话 → **永远纯中文**
- 按住 **`右 ⇧ + 右 ⌘`** 说话 → Karabiner 在硬件层将其转为 `F19` 信号 + 干净的 `右 ⌥ + 右 ⌘` → 豆包 100% 稳定启动录音与整理 → 松手后 VoiceBridge 自动把整理好的中文原地替换为英文/德文！

#### 零依赖方式：直接用豆包原键 + 菜单栏开关
如果不安装 Karabiner-Elements：
- 需要英文/德文时，在菜单栏打开「豆包语音自动翻译」开关（或短按 `右 ⇧ + 右 ⌘` 切换开/关，菜单栏显示 `EN` / `DE`），照常按豆包原键 `右 ⌥ + 右 ⌘` 说话即可自动翻译替换。
- 只需要中文时，关掉开关（菜单栏显示 `中/EN`），豆包直接输出中文。

---

## 工作原理

```mermaid
flowchart LR
    A["按住语音键说话<br/>(豆包录音 + 智能整理)"] --> B["豆包提交整理后的中文"]
    B --> C{"双通道捕获增量"}
    C -->|"AXUIElement UTF-16 Diff"| D["精准定位刚输入区间<br/>(自动为 Chrome/Electron 开启 AX)"]
    C -->|"Pasteboard 变更监听"| D
    D --> E["防抖稳定后调用 LLM API<br/>(当前预设 + 术语词表)"]
    E --> F["原地选中替换译文<br/>自动还原原剪贴板"]
```

---

## 常见问题排查

- **升级重编译后快捷键没反应？**  
  本地打包使用 Ad-hoc 签名，重装新版后二进制指纹会变更。请在系统设置「辅助功能」里选中 `VoiceBridge` 点 `-` 删除再重新添加，或在终端执行：
  ```bash
  tccutil reset Accessibility com.voicebridge.app
  open /Applications/VoiceBridge.app
  ```
- **长段落还没等豆包「智能整理」完就触发翻译了？**  
  在「快捷键与豆包」把「等待豆包智能整理完成防抖」滑块调大至 `850 ms – 1200 ms`。
- **某款极特殊软件（如部分自定义终端）无法自动原地替换？**  
  VoiceBridge 会自动将译文写入剪贴板并弹出轻提示，直接按 `⌘ + V` 即可粘贴，不会丢失任何内容；也可以点菜单栏里的「语音翻译胶囊」进行中转。
- **如何重新生成本仓库的演示截图？**
  ```bash
  swift build
  .build/debug/VoiceBridgeApp --render-screenshots docs/images
  ```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。欢迎提 Issue 与 PR。
