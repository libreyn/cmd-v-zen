#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
swift build --target App
bin=$(swift build --show-bin-path)
swiftc -I "$bin" -I "$bin/Modules" "$bin"/ZenCompatibility.build/*.swift.o \
    Sources/Platform/PasteTarget.swift Tests/Live/WindowGuard.swift -o "$stage/guard-check"
if [[ ${1:-} == --build-only ]]; then exit 0; fi
"$stage/guard-check"
