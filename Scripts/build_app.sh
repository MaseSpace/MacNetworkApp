#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Network Watch"
APP_VERSION="1.1.0"
APP_BUILD="11"
APP_DIR="$ROOT_DIR/build/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICON_NAME="NetworkWatch"
ICONSET_DIR="$ROOT_DIR/build/$ICON_NAME.iconset"
ICON_FILE="$RESOURCES_DIR/$ICON_NAME.icns"

cd "$ROOT_DIR"
swift build -c release

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp ".build/release/NetworkWatch" "$MACOS_DIR/NetworkWatch"

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
if [[ -f "$ROOT_DIR/Assets/AppIcon.svg" ]]; then
    for size in 16 32 128 256 512; do
        sips -s format png -z "$size" "$size" "$ROOT_DIR/Assets/AppIcon.svg" --out "$ICONSET_DIR/icon_${size}x${size}.png" >/dev/null
        sips -s format png -z "$((size * 2))" "$((size * 2))" "$ROOT_DIR/Assets/AppIcon.svg" --out "$ICONSET_DIR/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET_DIR" -o "$ICON_FILE"
fi

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>NetworkWatch</string>
    <key>CFBundleIdentifier</key>
    <string>local.networkwatch.app</string>
    <key>CFBundleName</key>
    <string>Network Watch</string>
    <key>CFBundleDisplayName</key>
    <string>Network Watch</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$APP_VERSION</string>
    <key>CFBundleVersion</key>
    <string>$APP_BUILD</string>
    <key>CFBundleIconFile</key>
    <string>$ICON_NAME</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

echo "Built $APP_DIR"
