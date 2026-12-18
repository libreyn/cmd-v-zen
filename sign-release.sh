#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export LC_ALL=C
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
prefix=$(plutil -extract releaseAssetPrefix raw ZenApp.json)
asset="$prefix-$version-arm64.dmg"
test "$(uname -m)" = arm64
case "${1:-release}" in
    release)
        name="release/$asset"
        ./notarize.sh verify-image "dist/$name"
        ;;
    dev)
        # Local developer builds use the app name. Stage the stable release name
        # only inside the disposable release checkout after verifying the build.
        dev="$(plutil -extract product raw ZenApp.json)-$version-arm64.dmg"
        (
            cd dist
            shasum -a 256 -c "$dev.sha256"
            # Do not replace an older download in a developer's working directory.
            ln "$dev" "$asset"
            (set -C; shasum -a 256 "$asset" > "$asset.sha256")
        )
        name="$asset"
        ;;
    *) echo "Usage: ./sign-release.sh [dev|release]" >&2; exit 2 ;;
esac
out="dist/$(dirname "$name")"
(cd "$out" && shasum -a 256 -c "$asset.sha256")
tools=$(dirname "$(find .build/artifacts -name generate_appcast -type f -print -quit)")
bundle=$(plutil -extract CFBundleIdentifier raw Info.plist)
# Keep the existing signing key. Only the generated feed follows the new bundle ID.
account=$(plutil -extract sparkleSigningAccount raw ZenApp.json)
expected=$(plutil -extract SUPublicEDKey raw Info.plist)
test "$("$tools/generate_keys" --account "$account" -p)" = "$expected"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp "dist/$name" "$stage/"
base="https://github.com/thezensuite/clipboard-zen/releases/download/v$version"
"$tools/generate_appcast" --account "$account" --download-url-prefix "$base/" "$stage"
grep -Fq "$base/$asset" "$stage/appcast.xml"
grep -Fq "<sparkle:bundleIdentifier>$bundle</sparkle:bundleIdentifier>" "$stage/appcast.xml"
grep -q 'sparkle:edSignature=' "$stage/appcast.xml"
signature=$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$stage/appcast.xml")
"$tools/sign_update" --account "$account" --verify "$stage/appcast.xml"
"$tools/sign_update" --account "$account" --verify "$stage/$asset" "$signature"
mv "$stage/appcast.xml" "$out/appcast.xml"
