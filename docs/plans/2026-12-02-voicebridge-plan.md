# VoiceBridge Implementation Plan

**Goal:** Build `VoiceBridge`, a native macOS menu bar companion app for Doubao Input Method that enables push-to-talk voice translation (CN↔EN, CN↔DE, extensible) via a floating HUD capture capsule plus in-place selection translation (Scheme B + Scheme A).

**Architecture:** A two-target SwiftPM package separating `VoiceBridgeCore` (pure Swift models, prompt builder, OpenAI/Gemini HTTP translation client, Keychain store, and deterministic state machine with unit tests) from `VoiceBridgeApp` (AppKit/SwiftUI menu bar UI, `CGEventTap` hotkey monitor, Doubao trigger, HUD panel with native `NSTextView`, and clipboard snapshot/restore paste service).

**Tech Stack:** Swift 6 / SwiftPM, AppKit, SwiftUI, CoreGraphics (`CGEventTap`), Security (`Keychain`), Foundation (`URLSession`), XCTest.

---

### Task 1: Project Scaffolding & Core Models (TDD)

**Files:**
- Create: `Package.swift`
- Create: `Sources/VoiceBridgeCore/Models/TranslationPreset.swift`
- Create: `Sources/VoiceBridgeCore/Models/HotkeyCombo.swift`
- Create: `Sources/VoiceBridgeCore/Models/AppConfig.swift`
- Create: `Sources/VoiceBridgeCore/Models/HistoryItem.swift`
- Create: `Tests/VoiceBridgeCoreTests/HotkeyComboTests.swift`
- Create: `Tests/VoiceBridgeCoreTests/AppConfigTests.swift`

**Steps:**
1. Create `Package.swift` with `VoiceBridgeCore` library, `VoiceBridgeApp` executable target, and `VoiceBridgeCoreTests` test target (`macOS(.v13)`).
2. Implement models:
   - `TranslationPreset`: `id`, `name`, `shortLabel`, `sourceLanguage`, `targetLanguage`, `toneInstruction`, `isBidirectional`, plus 4 built-in defaults (`中↔英 自然`, `中↔英 商务邮件`, `中↔德 日常 du`, `中↔德 正式 Sie`).
   - `HotkeyCombo`: represents modifier-only chords (distinguishing left/right `⌘/⌥/⇧/⌃` via hardware keyCodes `54/55/58/61/56/60/59/62`) OR modifier + key combinations, with `displayString` formatting and exact matching helpers.
   - `APIProviderKind`: `.openAICompatible`, `.geminiNative` with provider presets (DeepSeek, Doubao Ark, OpenAI, Gemini, Custom).
   - `AppConfig`: Codable settings store (active preset ID, presets, provider/baseURL/model, hotkeys, capture debounce ms, trigger mode).
   - `HistoryItem`: timestamp, preset label, source text, translated text, optional error message.
3. Write unit tests verifying hotkey matching (especially distinguishing `Right ⌘ + Right ⌥` vs `Right ⌘ + Right ⇧`), config Codable round-trip, and default preset invariants.
4. Run `swift test` and verify PASS.
5. Commit.

---

### Task 2: PromptBuilder, KeychainStore & TranslationClient (TDD)

**Files:**
- Create: `Sources/VoiceBridgeCore/Services/PromptBuilder.swift`
- Create: `Sources/VoiceBridgeCore/Services/KeychainStore.swift`
- Create: `Sources/VoiceBridgeCore/Services/TranslationClient.swift`
- Create: `Tests/VoiceBridgeCoreTests/PromptBuilderTests.swift`
- Create: `Tests/VoiceBridgeCoreTests/TranslationClientTests.swift`

**Steps:**
1. Write tests for `PromptBuilder`:
   - Bidirectional CN↔EN / CN↔DE prompt includes strict "output ONLY the translation, no quotes/explanations" instruction, handles mixed-language input, and includes tone instructions (e.g., German formal `Sie` vs informal `du`, business email style).
2. Write tests for `TranslationClient` using a mock `URLProtocol` / injected HTTP transport:
   - OpenAI-compatible request body & headers (`Authorization: Bearer ...`, `/chat/completions`), response parsing & whitespace trimming.
   - Gemini native request URL (`/v1beta/models/{model}:generateContent`), header (`x-goog-api-key`), response parsing.
   - Error mapping (HTTP 401/429/500, empty choices, missing API key, network timeout).
3. Implement `PromptBuilder`, `KeychainStore` (wrapper around `SecItemAdd`/`SecItemCopyMatching`/`SecItemDelete`), and `TranslationClient`.
4. Run `swift test` and verify PASS.
5. Commit.

---

### Task 3: BridgeStateMachine (TDD)

**Files:**
- Create: `Sources/VoiceBridgeCore/Services/BridgeStateMachine.swift`
- Create: `Tests/VoiceBridgeCoreTests/BridgeStateMachineTests.swift`

**Steps:**
1. Define states (`idle`, `listening`, `capturing(draftText:)`, `translating(sourceText:)`, `pasting(translatedText:)`, `error(message:sourceText:)`) and events (`voiceKeyDown`, `voiceKeyUp`, `hudTextChanged(String)`, `captureDebounceFired`, `captureTimeoutFired`, `translationSucceeded(String)`, `translationFailed(String)`, `pasteCompleted`, `cancelRequested`, `errorDismissed`).
2. Write unit tests covering:
   - Full happy path: `idle → listening → capturing → translating → pasting → idle`.
   - `voiceKeyUp` when text already arrived vs arriving after release.
   - Empty capture timeout returning cleanly to `idle`.
   - `Esc` cancellation from `listening`, `capturing`, and `translating` states (and ignoring stale translation callbacks after cancel!).
   - Translation error preserving `sourceText` in error state so no speech is lost.
3. Implement `BridgeStateMachine` returning explicit `Effect` enums so the coordinator layer stays thin and deterministic.
4. Run `swift test` and verify PASS.
5. Commit.

---

### Task 4: macOS System Layer (Permissions, HotkeyMonitor, DoubaoTrigger, PasteboardService)

**Files:**
- Create: `Sources/VoiceBridgeApp/System/PermissionManager.swift`
- Create: `Sources/VoiceBridgeApp/System/HotkeyMonitor.swift`
- Create: `Sources/VoiceBridgeApp/System/DoubaoTrigger.swift`
- Create: `Sources/VoiceBridgeApp/System/PasteboardService.swift`
- Create: `scripts/spike-doubao-trigger.swift`

**Steps:**
1. Implement `PermissionManager`: checks `AXIsProcessTrusted()` and `CGPreflightListenEventAccess()`, opens exact macOS System Settings privacy panes.
2. Implement `HotkeyMonitor`: `CGEventTap` tracking exact pressed hardware keyCodes (`flagsChanged` + `keyDown`/`keyUp`) so `Right ⌘ + Right ⇧` never collides with Doubao's `Right ⌘ + Right ⌥`, ignores synthetic self-tagged events (`eventSourceUserData`), emits hold-start/hold-end for voice key and press events for language-switch / Scheme A / `Esc`.
3. Implement `DoubaoTrigger`: synthesizes tagged `flagsChanged` events for `Right ⌘ + Right ⌥` down/up (plus configurable delay and toggle-only fallback mode when user prefers manual Doubao trigger inside HUD).
4. Implement `PasteboardService`: multi-type `NSPasteboardItem` snapshot & restore, synthetic `⌘C` / `⌘V` via `CGEvent`, Scheme A helper (`copySelectedText` with changeCount polling).
5. Create `scripts/spike-doubao-trigger.swift` for quick standalone verification of `CGEvent → DoubaoIme`.
6. Build with `swift build` and verify zero warnings/errors.
7. Commit.

---

### Task 5: HUD Capsule, Toast, Settings UI, MenuBar & Coordinator

**Files:**
- Create: `Sources/VoiceBridgeApp/UI/HUDPanelController.swift`
- Create: `Sources/VoiceBridgeApp/UI/ToastPanelController.swift`
- Create: `Sources/VoiceBridgeApp/UI/HotkeyRecorderView.swift`
- Create: `Sources/VoiceBridgeApp/UI/SettingsView.swift`
- Create: `Sources/VoiceBridgeApp/Coordinator/VoiceBridgeCoordinator.swift`
- Create: `Sources/VoiceBridgeApp/AppDelegate.swift`
- Create: `Sources/VoiceBridgeApp/main.swift`

**Steps:**
1. Implement `HUDPanelController`: sleek bottom-center frosted glass `NSPanel` with live status pill (`🎤 中↔EN · 聆听中...` / `✨ 翻译中...` / error banner) and focused native `NSTextView` capturing Doubao input + `Esc` cancel support.
2. Implement `ToastPanelController`: non-activating 1-second pill notification for language switching (`已切换：中 ↔ 德 (正式 Sie)`).
3. Implement `SettingsView` + `HotkeyRecorderView`:
   - Tab 1 (API): Provider selector (DeepSeek / 火山方舟豆包 / OpenAI / Gemini / 自定义), Base URL, Model, Keychain API Key field, "测试连接" button with latency display.
   - Tab 2 (语言预设): Built-in & custom presets CRUD (name, short label, source/target languages, bidirectional toggle, tone prompt).
   - Tab 3 (快捷键与触发): Recorder for Translate Voice Key, Switch Language Key, In-Place Translate Key; toggle between "自动代触发豆包 (右⌘+右⌥)" and "唤起胶囊后手动按豆包原键"; Permissions status banner.
4. Implement `VoiceBridgeCoordinator` wiring `HotkeyMonitor`, `BridgeStateMachine`, `HUDPanelController`, `DoubaoTrigger`, `PasteboardService`, and `TranslationClient` (for both Scheme B voice translation and Scheme A selection translation) + 10-item history ring buffer.
5. Implement `AppDelegate` & `main.swift` (`NSStatusItem` showing active preset short label, preset radio list, recent history submenu with one-click copy, settings & quit).
6. Run `swift build` and verify PASS.
7. Commit.

---

### Task 6: App Bundling Script, Karabiner Fallback Config & Final Verification

**Files:**
- Create: `scripts/build-app.sh`
- Create: `docs/karabiner-fallback.json`
- Create: `README.md`

**Steps:**
1. Create `scripts/build-app.sh` that compiles `VoiceBridgeApp` in release mode, creates `dist/VoiceBridge.app/Contents/{MacOS,Info.plist}` with `LSUIElement = true`, ad-hoc codesigns it cleanly so macOS Accessibility permissions persist across launches.
2. Add optional `docs/karabiner-fallback.json` rule in case the user wants hardware-level HID triggering via Karabiner-Elements.
3. Run full test suite (`swift test`) and bundle build (`./scripts/build-app.sh`), verify `dist/VoiceBridge.app` launches cleanly.
4. Commit and present usage & verification instructions to the user.
