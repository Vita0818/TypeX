#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="${TYPEX_BUILD_ROOT:-$PWD/.build}"
mkdir -p "$root/modules"
if [[ ! -x "$root/TypeXTests" ]]; then bash test.sh; fi
for tool in AXFixture WebFixture; do
    swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/modules" "Tests/Fixtures/$tool.swift" -o "$root/$tool"
done
python3 Tests/Fixtures/live.py "$root"
