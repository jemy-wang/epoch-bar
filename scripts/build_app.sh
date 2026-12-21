#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="TimestampBar"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"

cd "$ROOT_DIR"

echo "==> Building release binary..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Packaging ${APP_NAME}.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
strip -x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}" 2>/dev/null || true
chmod +x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>TimestampBar</string>
    <key>CFBundleExecutable</key>
    <string>TimestampBar</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.TimestampBar</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>TimestampBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSServices</key>
    <array>
        <dict>
            <key>NSMenuItem</key>
            <dict>
                <key>default</key>
                <string>时间戳转时间 (TimestampBar)</string>
            </dict>
            <key>NSMessage</key>
            <string>convertTimestampService</string>
            <key>NSPortName</key>
            <string>TimestampBar</string>
            <key>NSSendTypes</key>
            <array>
                <string>NSStringPboardType</string>
                <string>public.utf8-plain-text</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

SIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
    if security find-identity -v -p codesigning 2>/dev/null | grep -q '"TimestampBar Local"'; then
        SIGN_IDENTITY="TimestampBar Local"
    else
        SIGN_IDENTITY="-"
    fi
fi

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "==> Ad-hoc code signing ${APP_NAME}.app..."
    codesign --force --deep --sign - --identifier "com.local.TimestampBar" "$APP_BUNDLE"
    # Ad-hoc builds change CDHash on every rebuild; clear any stale Accessibility TCC entry
    # so macOS System Settings doesn't keep an outdated CDHash that appears enabled but fails.
    tccutil reset Accessibility com.local.TimestampBar >/dev/null 2>&1 || true
else
    echo "==> Code signing ${APP_NAME}.app with identity: ${SIGN_IDENTITY}..."
    codesign --force --deep --sign "$SIGN_IDENTITY" --identifier "com.local.TimestampBar" "$APP_BUNDLE"
fi

echo "==> Done: $APP_BUNDLE"
