#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
profile=${1:-debug}
target=${KEYISLE_BUILD_DIR:-target}
case "$profile" in
  debug) flags="-O0 -g"; bundle="$target/KeyIsle.app" ;;
  release) flags="-O2"; bundle="$target/release/KeyIsle.app" ;;
  *) echo "Usage: $0 [debug|release]" >&2; exit 2 ;;
esac
version=$(cat VERSION)
work="$target/native-$profile"
mkdir -p "$work" "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
if ! cmp -s ui/package-lock.json ui/node_modules/.keyisle-lock; then
  npm ci --prefix ui --no-audit --no-fund
  cp ui/package-lock.json ui/node_modules/.keyisle-lock
fi
npm run build --prefix ui
python3 scripts/locales.py "$work/KeyIsleCatalog.inc"
xcrun clang -fobjc-arc -fblocks -Wno-deprecated-declarations $flags -I "$work" macos/*.m \
  -framework AppKit -framework WebKit -framework ApplicationServices -framework Carbon \
  -framework UniformTypeIdentifiers -weak_framework ScreenCaptureKit -o "$work/KeyIsle"
install -m 755 "$work/KeyIsle" "$bundle/Contents/MacOS/KeyIsle.new"
mv -f "$bundle/Contents/MacOS/KeyIsle.new" "$bundle/Contents/MacOS/KeyIsle"
cp ui/dist/index.html "$bundle/Contents/Resources/index.html"
iconset="$target/KeyIsle.iconset"
mkdir -p "$iconset"
xcrun swiftc macos/icon.swift -o "$target/keyisle-icon"
"$target/keyisle-icon" 1024 "$target/keyisle-master.png"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$target/keyisle-master.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$target/keyisle-master.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$bundle/Contents/Resources/KeyIsle.icns"
cat > "$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.keyisle.desktop</string>
<key>CFBundleName</key><string>KeyIsle</string>
<key>CFBundleDisplayName</key><string>KeyIsle</string>
<key>CFBundleExecutable</key><string>KeyIsle</string>
<key>CFBundleIconFile</key><string>KeyIsle.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>$MACOSX_DEPLOYMENT_TARGET</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string><string>ja</string><string>ko</string><string>fr</string><string>es</string><string>de</string><string>pt</string></array>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
cp LICENSE "$bundle/Contents/Resources/LICENSE"
python3 scripts/notices.py "$bundle/Contents/Resources/ThirdPartyNotices.txt"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
