#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ "$(xcode-select -p)" = /Library/Developer/CommandLineTools ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

mkdir -p build
work=$(mktemp -d "$PWD/build/dmg.XXXXXX")
trap 'rm -rf "$work"' EXIT

xcodebuild -project CrossRPC.xcodeproj -scheme CrossRPC -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$PWD/build/.derived" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- build

app=build/.derived/Build/Products/Release/CrossRPC.app
archs=$(lipo -archs "$app/Contents/MacOS/CrossRPC")
for arch in arm64 x86_64; do
    echo "$archs" | grep -qw "$arch" || { echo "Missing $arch in $archs" >&2; exit 1; }
done
test "$(plutil -extract CFBundleIconFile raw "$app/Contents/Info.plist")" = CrossRPC.icns
cmp Sources/App/CrossRPC.icns "$app/Contents/Resources/CrossRPC.icns"
codesign --verify --strict "$app"

mkdir "$work/volume"
ditto "$app" "$work/volume/CrossRPC.app"
ln -s /Applications "$work/volume/Applications"
hdiutil create -volname CrossRPC -srcfolder "$work/volume" \
    -fs HFS+ -format UDZO "$work/CrossRPC.dmg"
hdiutil verify "$work/CrossRPC.dmg"
mv -f "$work/CrossRPC.dmg" build/CrossRPC.dmg
