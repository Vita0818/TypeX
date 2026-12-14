#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="${TYPEX_BUILD_ROOT:-$PWD/.build}"
mkdir -p "$root/modules"
swiftc -swift-version 6 -target arm64-apple-macosx14.0 -parse-as-library -module-cache-path "$root/modules" -D TYPEX_TEST -module-name NotchDemo Sources/*.swift Sources/Accessibility/*.swift Tools/NotchDemo.swift -o "$root/NotchDemo"
if [[ "${1:-}" == "--movie" ]]; then
    "$root/NotchDemo" "$root/stills" "$@" | ffmpeg -hide_banner -loglevel error -f rawvideo -pix_fmt rgba -s 1536x336 -framerate 60 -i - -c:v libx264 -crf 14 -pix_fmt yuv420p -movflags +faststart -an -y "$root/TypeX-Notch.mp4"
else
    "$root/NotchDemo" "$root/stills" "$@"
fi
