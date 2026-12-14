#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="${TYPEX_BUILD_ROOT:-$PWD/.build}"
mkdir -p "$root/modules"
swiftc -swift-version 6 -target arm64-apple-macosx14.0 -parse-as-library -module-cache-path "$root/modules" -D TYPEX_TEST -module-name TypeXTests Sources/*.swift Sources/Accessibility/*.swift Tests/Offline.swift Tests/Preview.swift Tests/NotchTests.swift -o "$root/TypeXTests"
"$root/TypeXTests" "$@"
