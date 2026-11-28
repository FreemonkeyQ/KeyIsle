#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 scripts/locales.py "$tmp/KeyIsleCatalog.inc"
npm --prefix ui run typecheck
cargo fmt --all --check
xcrun clang -fobjc-arc -fblocks -Wno-deprecated-declarations -I macos -I "$tmp" \
  tests/native-rules.m macos/Backup.m macos/CloudSync.m macos/SystemInput.m macos/Toolbar.m macos/WindowCapture.m \
  -framework AppKit -framework WebKit -framework Carbon -framework ApplicationServices \
  -framework UniformTypeIdentifiers -weak_framework ScreenCaptureKit -o "$tmp/native"
"$tmp/native"
xcrun clang -fobjc-arc -fblocks -I macos tests/cloud-sync.m macos/CloudSync.m -framework Foundation -o "$tmp/sync"
"$tmp/sync" "$@"
