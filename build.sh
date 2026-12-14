#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
base="$PWD"
root="${TYPEX_BUILD_ROOT:-$base/.build}"
mkdir -p "$root/modules"
dir="$(mktemp -d "$root/release.XXXXXX")"
app="$dir/TypeX.app"
mkdir -p "$app/Contents/"{Resources,MacOS}
cp Assets/Info.plist "$app/Contents/"
cp Assets/KWWK-LICENSE.txt "$app/Contents/Resources/"
swift -module-cache-path "$root/modules" Tools/Icon.swift "$dir/TypeX.iconset" Assets/TypeX-1024.png
iconutil -c icns "$dir/TypeX.iconset" -o "$app/Contents/Resources/TypeXMint.icns"
cp "$dir/TypeX.iconset/icon_128x128.png" "$app/Contents/Resources/TypeXMark.png"
swiftc -parse-as-library -target arm64-apple-macosx14.0 -swift-version 6 -O -whole-module-optimization -module-cache-path "$root/modules" -module-name TypeXApp Sources/*.swift Sources/Accessibility/*.swift -o "$app/Contents/MacOS/TypeX"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=1 "$app"
printf '%s\n' "$app" > "$root/latest.txt"
echo "$app"
