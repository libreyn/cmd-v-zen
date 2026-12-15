#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
# Build the pinned helper in isolation. SwiftPM's intermediate object layout varies by toolchain.
swift package resolve
swiftc -parse-as-library -module-name ZenCompatibility -emit-module -emit-library -static \
    -emit-module-path "$stage/ZenCompatibility.swiftmodule" \
    .build/checkouts/zen-kit/Sources/ZenCompatibility/*.swift -o "$stage/libZenCompatibility.a"
swiftc -I "$stage" "$stage/libZenCompatibility.a" \
    Sources/Platform/PasteTarget.swift Tests/Live/WindowGuard.swift -o "$stage/guard-check"
if [[ ${1:-} == --build-only ]]; then exit 0; fi
"$stage/guard-check"
