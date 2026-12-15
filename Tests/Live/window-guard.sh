#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
swiftc Sources/Platform/PasteTarget.swift Tests/Live/WindowGuard.swift -o "$stage/guard-check"
"$stage/guard-check"
