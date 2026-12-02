#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="VoiceBridge"
BUNDLE_ID="com.voicebridge.app"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"

SWIFT_BUILD_ARGS=(build -c release --product VoiceBridgeApp)
if [[ -n "${SWIFT_CACHE_DIR:-}" ]]; then
    mkdir -p "$SWIFT_CACHE_DIR/clang" "$SWIFT_CACHE_DIR/swiftpm" "$SWIFT_CACHE_DIR/tmp"
    TMPDIR="$SWIFT_CACHE_DIR/tmp" \
    CLANG_MODULE_CACHE_PATH="$SWIFT_CACHE_DIR/clang" \
    swift "${SWIFT_BUILD_ARGS[@]}" --disable-sandbox --cache-path "$SWIFT_CACHE_DIR/swiftpm"
else
    swift "${SWIFT_BUILD_ARGS[@]}"
fi

BIN_PATH="$ROOT_DIR/.build/release/VoiceBridgeApp"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

echo "Generating custom vector AppIcon.icns..."
if [[ -n "${SWIFT_CACHE_DIR:-}" ]]; then
    TMPDIR="$SWIFT_CACHE_DIR/tmp" \
    CLANG_MODULE_CACHE_PATH="$SWIFT_CACHE_DIR/clang" \
    swift "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"
else
    swift "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.3.0</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "Signing $APP_BUNDLE (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built successfully: $APP_BUNDLE"

for arg in "$@"; do
    case "$arg" in
        --install)
            echo "Installing to /Applications/$APP_NAME.app..."
            rm -rf "/Applications/$APP_NAME.app"
            cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"
            echo "Installed: /Applications/$APP_NAME.app"
            ;;
        --zip)
            ZIP_PATH="$DIST_DIR/$APP_NAME-v0.3.0-macos-arm64.zip"
            rm -f "$ZIP_PATH"
            ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
            echo "Packaged archive: $ZIP_PATH"
            ;;
    esac
done
