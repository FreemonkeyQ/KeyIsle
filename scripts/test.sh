#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 scripts/locales.py "$tmp/KeyIsleCatalog.inc"
xcrun clang -fobjc-arc -fblocks -Wno-deprecated-declarations -I macos -I "$tmp" \
  tests/native-rules.m macos/Backup.m macos/CloudSync.m macos/SystemInput.m macos/WindowCapture.m macos/MenuBar.m \
  -framework AppKit -framework Carbon -framework ApplicationServices \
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
./scripts/compile-native.sh "$tmp" "$app/MacOS/WindowTests" tests/menu-window.m macos/Engine.m \
  macos/Backup.m macos/CloudSync.m macos/SystemInput.m macos/MenuBar.m macos/WindowCapture.m
# LaunchServices gives the GUI fixture a normal foreground activation.
codesign --force --sign - "$app/.."
open -n -W --env "KEYISLE_SAMPLE_DIR=${KEYISLE_SAMPLE_DIR:-}" --stdout "$tmp/window.out" \
  --stderr "$tmp/window.err" "$app/.."
cat "$tmp/window.out" "$tmp/window.err"
# open reports launch success independently of the test process exit status.
grep -Fxq 'Window suite complete.' "$tmp/window.out"
