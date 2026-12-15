#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=$(xcrun --sdk macosx --show-sdk-version | cut -d. -f1,2)
build_release() {
    swift build -c release "$@"
    binary="$(swift build -c release "$@" --show-bin-path)/Pino"
    linked_sdk=$(xcrun otool -l "$binary" | awk '$1 == "sdk" {print $2}' | sort -u)
}
build_release
# Some SwiftPM versions record the deployment target as the SDK.
if [[ "$linked_sdk" != "$sdk" ]]; then
    build_release --build-system native
fi
if [[ "$linked_sdk" != "$sdk" ]]; then
    echo "Pino SDK $linked_sdk does not match macOS SDK $sdk" >&2
    exit 1
fi
app="$PWD/dist/Pino.app"
if [[ ${1:-} == --universal ]]; then
    mkdir -p dist/release
    for arch in arm64 x86_64; do
        build_release --build-system native --arch "$arch"
        [[ "$linked_sdk" == "$sdk" ]] || exit 1
        cp "$binary" "dist/release/$arch"
    done
    binary="$PWD/dist/release/Pino"
    lipo -create dist/release/{arm64,x86_64} -output "$binary"
    app="$PWD/dist/release/Pino.app"
fi
mkdir -p "$app/Contents/Frameworks"
framework="$app/Contents/Frameworks/Sparkle.framework"
rm -rf "$framework"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$framework"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Pino.icns "$app/Contents/Resources/"
rm -rf "$app/Contents/Resources/release-notes"
ditto release-notes "$app/Contents/Resources/release-notes"
cp Info.plist "$app/Contents/"
install -m 755 "$binary" "$app/Contents/MacOS/Pino"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "$app"
