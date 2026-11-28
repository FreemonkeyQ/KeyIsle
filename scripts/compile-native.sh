#!/bin/bash
set -eu
work=$1
output=$2
shift 2
mkdir -p "$work"
export MACOSX_DEPLOYMENT_TARGET=14.0
triple="$(uname -m)-apple-macos$MACOSX_DEPLOYMENT_TARGET"
optimization=-Onone
clang_flags=(-O0 -g)
if [[ ${KEYISLE_PROFILE:-debug} == release ]]; then
    optimization=-O
    clang_flags=(-O2)
fi
objects=("$work/Workspace.o")
xcrun swiftc -swift-version 5 -target "$triple" "$optimization" -whole-module-optimization \
    -import-objc-header macos/Workspace/Bridge.h -parse-as-library -c macos/Workspace/*.swift -o "${objects[0]}"
for source in "$@"; do
    object="$work/$(basename "$source" .m).o"
    xcrun clang -target "$triple" -fobjc-arc -fblocks -Wno-deprecated-declarations \
        "${clang_flags[@]}" -I macos -I "$work" -c "$source" -o "$object"
    objects+=("$object")
done
xcrun swiftc -target "$triple" "${objects[@]}" -framework AppKit -framework Carbon \
    -framework ApplicationServices -framework UniformTypeIdentifiers -Xlinker -weak_framework \
    -Xlinker ScreenCaptureKit -o "$output"
