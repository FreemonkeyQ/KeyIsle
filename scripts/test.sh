#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 scripts/locales.py "$tmp/KeyIsleCatalog.inc"
npm --prefix ui run typecheck
xcrun clang -fobjc-arc -fblocks -Wno-deprecated-declarations -I macos -I "$tmp" \
  tests/native-rules.m macos/Backup.m macos/CloudSync.m macos/SystemInput.m macos/Toolbar.m macos/WindowCapture.m macos/MenuBar.m \
  -framework AppKit -framework WebKit -framework Carbon -framework ApplicationServices \
  -framework UniformTypeIdentifiers -weak_framework ScreenCaptureKit -o "$tmp/native"
"$tmp/native"
xcrun clang -fobjc-arc -fblocks -I macos tests/cloud-sync.m macos/CloudSync.m -framework Foundation -o "$tmp/sync"
"$tmp/sync" "$@"

app="$tmp/WindowTests.app/Contents"
mkdir -p "$app/Resources" "$app/MacOS"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>WindowTests</string>
<key>CFBundleIdentifier</key><string>local.keyisle.window-tests</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
echo '<!DOCTYPE html><title>Local test fixture</title>' > "$app/Resources/index.html"
xcrun clang -fobjc-arc -fblocks -Wno-deprecated-declarations -I macos -I "$tmp" \
  tests/menu-window.m macos/Engine.m macos/Backup.m macos/CloudSync.m macos/SystemInput.m \
  macos/Toolbar.m macos/MenuBar.m macos/WindowCapture.m -framework AppKit -framework WebKit \
  -framework Carbon -framework ApplicationServices -framework UniformTypeIdentifiers \
  -weak_framework ScreenCaptureKit -o "$app/MacOS/WindowTests"
"$app/MacOS/WindowTests"
