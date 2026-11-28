#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
./macos/bundle.sh release
target=${KEYISLE_BUILD_DIR:-target}
version=$(plutil -extract CFBundleShortVersionString raw "$target/release/KeyIsle.app/Contents/Info.plist")
arch=$(uname -m)
dir="$target/distribution"
mkdir -p "$dir"
zip="KeyIsle-$version-macOS-$arch.zip"
ditto -c -k --sequesterRsrc --keepParent "$target/release/KeyIsle.app" "$dir/$zip"
(cd "$dir" && shasum -a 256 "$zip" > "$zip.sha256" && shasum -a 256 -c "$zip.sha256")
