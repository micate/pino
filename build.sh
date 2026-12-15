#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=$(xcrun --sdk macosx --show-sdk-version | cut -d. -f1,2)
build_release() {
    swift build -c release "$@"
    binary="$(swift build -c release "$@" --show-bin-path)/Pino"
    linked_sdk=$(xcrun otool -l "$binary" | awk '$1 == "sdk" {print $2; exit}')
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
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Pino.icns "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
install -m 755 "$binary" "$app/Contents/MacOS/Pino"
codesign --force --sign - "$app"
codesign --verify "$app"
echo "$app"
