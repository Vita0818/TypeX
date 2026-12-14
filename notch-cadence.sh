#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="${TYPEX_BUILD_ROOT:-$PWD/.build}"
mkdir -p "$root/modules"
swiftc -O -whole-module-optimization -swift-version 6 -parse-as-library -target arm64-apple-macosx14.0 -module-cache-path "$root/modules" -D TYPEX_TEST -module-name TypeXCadence Sources/*.swift Sources/Accessibility/*.swift Tools/NotchCadence.swift -o "$root/TypeXCadence"
"$root/TypeXCadence"
