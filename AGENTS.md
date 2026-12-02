# AGENTS.md — VoiceBridge Engineering Guide

This guide helps AI coding agents and human contributors understand, modify, test, and release **VoiceBridge** safely.

## Architecture Overview

VoiceBridge is a two-target SwiftPM package (`macOS 13+`):

1. **`VoiceBridgeCore`** (`Sources/VoiceBridgeCore/`): Pure Swift models, prompt construction, OpenAI/Gemini HTTP translation client, Keychain store protocol, UTF-16 diff engine, and deterministic state machine. **Zero UI or CGEvent side effects; 100% unit-testable via `swift test`.**
2. **`VoiceBridgeApp`** (`Sources/VoiceBridgeApp/`): Thin native macOS shell using AppKit (`NSStatusItem`, `NSPopover`, `NSPanel`, `NSTextView`, `CGEventTap`, `AXUIElement`, `NSPasteboard`) and SwiftUI (Popover & sidebar Settings window).

## Key Engineering Invariants (Do Not Break)

- **Hardware Left/Right Modifier Masks**: `HotkeyMonitor` decodes pressed modifiers directly from `CGEventFlags.rawValue` using Apple `IOLLEvent.h` device-dependent bitmasks (`0x00000001`..`0x00000040`, `0x00002000`). Do not replace this with toggle state tracking (which desyncs on repeated `flagsChanged` events).
- **Synthetic Event Loop Guard**: Every synthetic `CGEvent` posted by `DoubaoTrigger` or `PasteboardService` MUST set `eventSourceUserData = HotkeyEventConstants.syntheticEventTag` (`0x5642_5247`), and `HotkeyMonitor` MUST pass through events carrying that tag without re-triggering.
- **UTF-16 Coordinates for AX**: macOS `kAXSelectedTextRangeAttribute` (`CFRange`) operates in **UTF-16 code units**, not Swift `Character` indices. Always compute insertion ranges via `TextDiffEngine.computeInsertion(...)` (which operates on `.utf16` views).
- **Electron / Chromium Accessibility**: `AccessibilityTextBridge` sets `AXManualAccessibility = true` per frontmost PID so Chrome, Arc, VS Code, Feishu, Slack, and Doubao Browser expose `AXValue` and `AXSelectedTextRange`.
- **Non-Activating Passive HUD**: In `interceptDoubaoNative` mode, the HUD banner MUST use `showPassiveBanner(...)` (`orderFrontRegardless()`) and NEVER call `NSApp.activate` or `makeKey`, otherwise macOS `InputMethodKit` deactivates Doubao's active client session mid-recording.
- **Permission Source of Truth**: `VoiceBridgeCoordinator.isHotkeyEngineReady` is `isAccessibilityGranted && isMonitorRunning`. Do not gate functionality on `CGPreflightListenEventAccess()`.
- **Config Backward Compatibility**: `AppConfig.init(from:)` uses `decodeIfPresent` for all new fields so existing `UserDefaults` configs upgrade cleanly without losing API settings or custom presets.
- **Security & Privacy**: Never write API keys to `UserDefaults`, logs, git, or screenshot fixtures. Keep all secrets inside `KeychainStore` (or `SecretStore` protocol mocks for tests/screenshots).

## Development & Verification Workflow

```bash
# 1. Run unit tests (must pass 100% before committing)
swift test

# 2. Build release bundle (and optionally install to /Applications or create zip)
./scripts/build-app.sh
./scripts/build-app.sh --install
./scripts/build-app.sh --zip

# 3. Regenerate deterministic 2x Retina screenshots for docs/images/
swift build
.build/debug/VoiceBridgeApp --render-screenshots docs/images
```

## Coding Style
- Keep files focused and modular (prefer splitting views/coordinators before exceeding ~300 lines).
- Use Swift concurrency (`async/await`, `@MainActor`, `Sendable`) cleanly with zero compiler warnings.
- Follow Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`).
