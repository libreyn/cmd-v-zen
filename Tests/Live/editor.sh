#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/CVZEditor.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.thezensuite.CmdVZen.TestEditor</string>
  <key>CFBundleName</key><string>CVZEditor</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>CVZEditor</string>
</dict></plist>
PLIST
swiftc TestEditor.swift -o "$app/Contents/MacOS/CVZEditor"
codesign --force --sign - "$app"
"$app/Contents/MacOS/CVZEditor"
