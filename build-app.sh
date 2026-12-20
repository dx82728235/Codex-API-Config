#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
APP_VERSION="${APP_VERSION:-$(cat VERSION)}"
APP_BUILD_NUMBER="${APP_BUILD_NUMBER:-1}"
if [[ ! "$APP_VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]]; then
  echo "APP_VERSION must look like 1.2 or 1.2.3" >&2
  exit 1
fi
if [[ ! "$APP_BUILD_NUMBER" =~ ^[0-9]+$ ]]; then
  echo "APP_BUILD_NUMBER must contain only digits" >&2
  exit 1
fi
if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  swift build -c release --triple x86_64-apple-macosx13.0
fi
PROJECT_DIR="$(pwd)"
BUILD_ROOT="$(mktemp -d /private/tmp/codex-api-config.XXXXXX)"
trap 'rm -rf "$BUILD_ROOT"' EXIT
APP="$BUILD_ROOT/Codex API配置.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD_ROOT/AppIcon.iconset"
BIN_DIR="$(swift build -c release --triple x86_64-apple-macosx13.0 --show-bin-path)"
BINARY="$BIN_DIR/CodexConfigSwitcher"
if [[ ! -f "$BINARY" ]]; then
  echo "Intel release binary not found at $BINARY; build with ./build-app.sh first" >&2
  exit 1
fi
ARCHS="$(/usr/bin/lipo -archs "$BINARY")"
if [[ "$ARCHS" != "x86_64" ]]; then
  echo "Expected an Intel x86_64 binary, found: $ARCHS" >&2
  exit 1
fi
cp "$BINARY" "$APP/Contents/MacOS/CodexConfigSwitcher"
swift Tools/MakeIcon.swift "$BUILD_ROOT/AppIcon-1024.png"
cp "$BUILD_ROOT/AppIcon-1024.png" "$PROJECT_DIR/docs/assets/codex-api-config-icon.png"
for spec in "16 16x16" "32 16x16@2x" "32 32x32" "64 32x32@2x" "128 128x128" "256 128x128@2x" "256 256x256" "512 256x256@2x" "512 512x512" "1024 512x512@2x"; do
  size="${spec%% *}"
  name="${spec#* }"
  sips -z "$size" "$size" "$BUILD_ROOT/AppIcon-1024.png" --out "$BUILD_ROOT/AppIcon.iconset/icon_$name.png" >/dev/null
done
iconutil -c icns --output "$APP/Contents/Resources/AppIcon.icns" "$BUILD_ROOT/AppIcon.iconset"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>CodexConfigSwitcher</string>
  <key>CFBundleIdentifier</key><string>local.codex.config-switcher</string>
  <key>CFBundleName</key><string>Codex API配置</string>
  <key>CFBundleDisplayName</key><string>Codex API配置</string>
  <key>CFBundleShortVersionString</key><string>$APP_VERSION</string>
  <key>CFBundleVersion</key><string>$APP_BUILD_NUMBER</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict>
</plist>
PLIST
if [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]]; then
  codesign --force --deep --options runtime --timestamp --sign "$DEVELOPER_ID_APPLICATION" "$APP"
else
  codesign --force --deep --sign - "$APP"
fi
codesign --verify --deep --strict "$APP"
cd "$BUILD_ROOT"
zip -X -qr "$BUILD_ROOT/Codex-API-Config-macOS-Intel.zip" "Codex API配置.app"
DMG_ROOT="$BUILD_ROOT/dmg-root"
mkdir -p "$DMG_ROOT"
ditto "Codex API配置.app" "$DMG_ROOT/Codex API配置.app"
ln -s /Applications "$DMG_ROOT/Applications"
hdiutil create -quiet -volname "Codex API配置 $APP_VERSION" -srcfolder "$DMG_ROOT" -ov -format UDZO "$BUILD_ROOT/Codex-API-Config-macOS-Intel.dmg"
mkdir -p "$PROJECT_DIR/dist"
mv -f "$BUILD_ROOT/Codex-API-Config-macOS-Intel.zip" "$PROJECT_DIR/dist/Codex-API-Config-macOS-Intel.zip"
mv -f "$BUILD_ROOT/Codex-API-Config-macOS-Intel.dmg" "$PROJECT_DIR/dist/Codex-API-Config-macOS-Intel.dmg"
cd "$PROJECT_DIR/dist"
shasum -a 256 Codex-API-Config-macOS-Intel.dmg Codex-API-Config-macOS-Intel.zip > SHA256SUMS
echo "Built Intel app artifacts in $PROJECT_DIR/dist"
