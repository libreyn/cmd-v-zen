#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/ClipboardZenEditor.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.thezensuite.ClipboardZen.TestEditor</string>
  <key>CFBundleName</key><string>ClipboardZenEditor</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>ClipboardZenEditor</string>
</dict></plist>
PLIST
swiftc TestEditor.swift -o "$app/Contents/MacOS/ClipboardZenEditor"
codesign --force --sign - "$app"
"$app/Contents/MacOS/ClipboardZenEditor"
