#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
app=build/CrossRPC.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
work=$(mktemp -d "$PWD/build/universal.XXXXXX")
trap 'rm -rf "$work"' EXIT
for arch in arm64 x86_64; do
    swiftc -target "$arch-apple-macos${MACOSX_DEPLOYMENT_TARGET:-14.0}" \
        -swift-version 6 -O -module-cache-path build/.cache Sources/*/*.swift -o "$work/$arch"
done
lipo -create "$work/arm64" "$work/x86_64" -output "$app/Contents/MacOS/CrossRPC"
cp Config/Info.plist "$app/Contents/"
cp Sources/App/CrossRPC.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
