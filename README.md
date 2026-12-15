<p align="center"><img src="Resources/AppIcon.png" width="108" alt="CmdVZen icon"></p>
<h1 align="center">CmdVZen</h1>
<p align="center">Search, preview and reuse your clipboard history on macOS.</p>
<p align="center">macOS 14+ · Apple silicon · English · GPL-3.0-only</p>

![CmdVZen showing sample clips and a link preview](docs/preview.png)

## Download

[Download CmdVZen 0.3.1](https://github.com/thezensuite/cmd-v-zen/releases/download/v0.3.1/CmdVZen-0.3.1-arm64.dmg) · [SHA-256](https://github.com/thezensuite/cmd-v-zen/releases/download/v0.3.1/CmdVZen-0.3.1-arm64.dmg.sha256) · [Releases](https://github.com/thezensuite/cmd-v-zen/releases)

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks a verified download, review the app in System Settings → Privacy & Security after the first launch attempt. Only use Open Anyway if you trust the source. macOS may ask you to grant Accessibility or Keychain access again after an update.

## Get started

1. Open the DMG and drag CmdVZen to Applications. Launch it from there.
2. Open Privacy and add apps you want to exclude before recording anything.
3. Turn on **Save clipboard history** in Clipboard. Only new copies are collected.
4. Copy a few items. Press Shift-Command-V or click the overlapping squares in the menu bar to open the picker. Right-click the menu bar icon for settings and Quit.
5. Allow Accessibility in System Settings if you want direct paste. Otherwise select an item, return to the target app and press Command-V.

Direct paste checks that the original app and window are still focused when you release the shortcut. If the window changes or macOS cannot identify it, the selected item stays on the clipboard for manual paste.

Change the shortcut if an app uses it for plain-text paste. Use the menu bar only option to release the shortcut entirely.

| Keys | Action |
| --- | --- |
| ↑ / ↓ | Select |
| Return or click | Paste or copy |
| Shift-Return | Use plain text for text and links |
| Command-1 through 9 | Use a numbered result |
| Space with empty search, Tab while searching | Toggle preview |
| Command-P | Pin or unpin |
| Command-Delete | Remove selected item |
| Command-comma | Settings |
| Escape | Close |

## Privacy and limits

History is off at first launch. Recording checks the pasteboard every 350 ms and once just before the picker opens. Very rapid copies can be missed. App attribution uses the frontmost app at observation time, so exclusions are best effort. Pause recording before handling sensitive data. Standard concealed, transient and auto-generated markers are skipped. Unmarked secrets can still be saved.

The local archive uses AES-GCM with a key in the login Keychain. App preferences including excluded bundle IDs use UserDefaults. The app has no sync or analytics. Turning off recording keeps existing history. Clear All History also removes pinned entries from the archive but leaves the system clipboard unchanged. Pins are exempt from age and count expiry, not the total content limit. File copies store references only. Images use PNG or TIFF. Individual items above 10 MiB are skipped. Rich text preservation is limited to RTF.

## Updates

Under Settings → System, use Check Now or enable automatic updates. Sparkle checks GitHub Releases daily and can install downloaded updates when you quit. Both the feed and DMG carry EdDSA signatures. Clipboard data stays local.

## Testing

See the [end-to-end test guide](Tests/E2E.md) for Smoke, Full and individual cases. Use `./Tests/Live/editor.sh` for two disposable editor windows. Check the clipboard safeguards before copying anything.

Run `./Tests/Live/window-guard.sh` on an idle Mac from a terminal with Accessibility access. The test opens a temporary app with two windows and moves focus between them. It checks that the same window passes the direct paste check and a different window fails it. The test does not read or write the system clipboard or send a paste shortcut.

## Build

Run `swift test` with Xcode 15.3 or newer, then `./build.sh` to produce a native-architecture app and DMG in dist. The tests use separate named pasteboards. Run `dist/CmdVZen.app/Contents/MacOS/CmdVZen --demo` for a sample panel without clipboard capture. Demo mode skips update checks.

For your own distribution, configure your own Sparkle key, bundle ID, feed and release URLs before building. The release script expects a matching private key in the login Keychain under the configured signing account. Never commit a private key.

### Shared interface

Left-click opens clipboard history. Right-click or Control-click opens the menu. Press ⌘, from the panel or choose **Settings…**. Each settings session starts on **Clipboard** and ends with **System**. Press Escape to dismiss the panel without selecting anything.

The app pins [ZenKit](https://github.com/thezensuite/zen-kit) in Swift Package Manager. Follow the [design conventions](https://github.com/thezensuite/zen-kit/blob/0.2.0/DESIGN.md) for shared controls and icon exports. Product behavior stays in this repository. See [ZenApp.json](ZenApp.json) and [the light and dark settings snapshots](Tests/References).

Run `swift test` for the logic and offscreen UI tests. CI runs on macOS 15, 26 and 27. Each host renders synthetic views and compares its reviewed [reference set](https://github.com/thezensuite/zen-kit/blob/0.2.0/DESIGN.md#compatibility) when present. Run `python3 -B Tests/verify_app.py` after resolving dependencies to check metadata, the icon master and tracked text. [Device E2E](Tests/E2E.md) is separate.

### Bundle migration

This source uses `com.thezensuite.CmdVZen`. Quit the previous app before testing a replacement. The first launch imports missing preferences once and leaves the original domain intact. Check Accessibility and launch at login again in System Settings. macOS may require fresh approval.

Existing encrypted history keeps its original directory and Keychain service. New archives use the new bundle ID. If both archives exist, recording stops instead of merging or overwriting them. Never reset the key to recover a locked archive.

The signed appcast for the last public release identifies the previous bundle. Its automatic updates cannot deliver this bundle directly. Keep the existing key in Keychain. Only its account name goes in `ZenApp.json` as `sparkleSigningAccount`. A rehearsal can sign a candidate for the new ID. Publication checks the previous tag and stops on an identity change until a separate upgrade path preserves the signed feed for older installations.

### Release automation

Use an Apple silicon Mac with Xcode, Python 3.9+, Git and the matching Sparkle key in the login Keychain. Start from a clean feature branch containing the latest `origin/main`. This workflow produces the current ad hoc build without Apple notarization.

```sh
./release.py patch
```

The default command rehearses the release in a temporary copy of tracked files. It bumps the marketing version and build number, updates download links, runs the release tool tests and both Swift test configurations, builds the DMG, signs the update and checks the mounted app, architecture, checksum and feed. Look in the printed folder under `dist/releases/`. This mode leaves the checkout, GitHub and installed app unchanged.

For a public release, authenticate GitHub CLI with push and release access, check your Git author and prepare English Markdown notes outside the checkout. Run **one** command with the intended version. Use `patch`, `minor`, `major` or a higher stable `X.Y.Z`.

```sh
./release.py patch --publish --notes /path/to/notes.md
```

Publication builds a fresh candidate, commits only the version metadata and README, pushes the current branch and waits for its GitHub build. It verifies a draft by downloading all three assets, fast-forwards `main`, publishes the latest stable release and checks the public downloads. It never force-pushes or overwrites an asset. If interrupted after the version commit, keep the same branch and use the printed `./release.py --publish --resume DIR` command. Check any reported tag, draft or branch mismatch before retrying. Keep private keys out of Git.

## License

Starting with v0.3.1, CmdVZen is licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`). Earlier releases through v0.3.0 retain their MIT terms. The [notices](NOTICE) preserve the original copyright and permission notice.

For the corresponding source, open the [release for your version](https://github.com/thezensuite/cmd-v-zen/releases) and download **Source code (zip)** or **Source code (tar.gz)**. The app includes the license and notices for CmdVZen, ZenKit and Sparkle in `Contents/Resources`.

---

Part of [Zen Suite](https://github.com/thezensuite).

## Standalone app and library

The CmdVZen executable and an embedding host use the same ClipboardModule library product.
Import ClipboardModule and ZenModule, then register ClipboardModule() with ZenModuleHost.
Registration is inert. Start shared services once in the host, enable the module explicitly,
and await disable or shutdown before discarding it. Embedded settings use an isolated domain.
The standalone launcher retains the existing app identity, updater and settings.
Use the full ZenKit revision in Package.swift across all feature dependencies until the module API is tagged.
