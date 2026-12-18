# ClipboardZen end-to-end tests

Run these checks on a logged-in Mac with the requested build running. Follow the case index in order. An agent can use the application's accessibility tree and keyboard or pointer controls for the UI steps. Run shell commands from this repository's root.

## Compatibility evidence

Record the output of `sw_vers`, hardware architecture, app build and whether this is a virtual or physical Mac. Keep CI, synthetic policy checks and device results separate. Do not change permissions without authorization.

Use only synthetic text. With access unavailable, check copy-only behavior. If the destination window or permission changes before paste, verify that neither window receives automatic input. The build-only window guard never exercises actual input.

## 1. Choose a scope

- **Smoke** covers the everyday path. Run all rows marked Smoke.
- **Full** includes Smoke and every additional row, including conditional cases. Report missing prerequisites per case.
- **One ID** runs that case with its setup, prerequisites and cleanup.

Use the installed copy by default. A request to test does not authorize replacing the app, changing macOS permissions or publishing a release. Record the running build separately from the test checkout. If a requested build is unavailable, mark the affected cases BLOCKED.

## 2. Prepare the run

Run this read-only preflight. Stop the installed-app checks if the process or bundle does not match the intended build.

```sh
(
  set -eu
  sw_vers -productVersion
  uname -m
  git rev-parse HEAD
  pid=$(pgrep -x ClipboardZen || true)
  case "$pid" in
    ""|*[!0-9]*) echo "Expected exactly one ClipboardZen process" >&2; exit 2 ;;
  esac
  exe=$(ps -p "$pid" -o comm=)
  app="${exe%/Contents/MacOS/ClipboardZen}"
  test "$app" != "$exe"
  echo "$app"
  plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist"
  plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"
  plutil -extract CFBundleVersion raw "$app/Contents/Info.plist"
)
```

Record the original frontmost app and relevant settings. Use a private run folder outside the checkout for the report. Never put personal data in logs or screenshots.

Run one interactive test at a time. Wait until the desktop is idle. Stop sending input on unexpected focus changes, user activity or a system prompt. Release only the modifiers held by the test. Clean up before retrying.

Run `swift test` for the unit suite and `swift test -c release` for the optimized suite. Report them separately from the installed-app checks. A green build or a successful helper launch alone cannot pass a case.

Use synthetic data. A disposable test account with an expendable clipboard and history is the simplest setup. On a personal Mac, check that adding test clips will not evict history. Before the first copy, verify that every pasteboard item and type can be preserved in memory and round-tripped on a separate named pasteboard. Do not read protected or promised content. If safe preservation, sufficient capacity or cleanup cannot be guaranteed, mark clipboard-writing cases BLOCKED. Keep the control checks below available.

Check **Settings → Clipboard** for **Save clipboard history**, the current shortcut and any conflict. Check **Privacy** for exclusions. Direct paste needs access to the destination app and a verified focused window. Never enable recording against a user's preference or reduce storage limits. If **Menu bar only** is selected, open the picker from the status icon. Record unavailable shortcut coverage explicitly.

### Shared menu and settings checks

Verify the status item tooltip and accessibility label read **ClipboardZen**. Left-click the status icon and confirm clipboard history opens. Press Escape without selecting anything and verify the original window keeps focus. Reopen the panel and press ⌘, to open **Clipboard** in **ClipboardZen Settings**. Check **System** last and confirm the version. Close the window, then right-click or Control-click the icon. Verify **Settings…** and **Quit ClipboardZen** are present. Choose **Settings…** and confirm the first tab resets. Do not quit a user's app or change permissions, login items or update preferences during the check.

## 3. Case index

The CVZ case IDs are stable across product names so earlier test reports remain comparable.

| ID | Scope | Observable behavior | Related tests |
|---|---|---|---|
| CVZ-001 | Smoke | Copy, find and paste exactly once | [Clipboard reader](CoreTests/ClipboardReaderTests.swift) |
| CVZ-002 | Full | Changing windows cancels a pending paste | [Paste target](CoreTests/PasteTargetTests.swift) |
| CVZ-003 | Smoke | Search, preview and cancel | [History](CoreTests/HistoryTests.swift) |
| CVZ-004 | Full | Six first reads immediately after copying | [Clipboard reader](CoreTests/ClipboardReaderTests.swift) |
| CVZ-005 | Full | Compare rich and plain text | [Pasteboard](CoreTests/BoardTests.swift) |
| CVZ-006 | Full | Pin, unpin, deduplicate and delete | [History](CoreTests/HistoryTests.swift) |
| CVZ-007 | Full | Excluded and paused copies stay out of history | [Clipboard reader](CoreTests/ClipboardReaderTests.swift) |
| CVZ-008 | Full | Concealed items stay out of history | [Pasteboard](CoreTests/BoardTests.swift) |
| CVZ-009 | Full | Settings and copy-only fallback | [Paste target](CoreTests/PasteTargetTests.swift) |
| CVZ-010 | Full | Review changes that would delete history | [Limits](CoreTests/RetentionTests.swift) |
| CVZ-011 | Full | Timed and manual pauses survive restart | [Recording](CoreTests/RecordingTests.swift) |
| CVZ-012 | Full | Clipboard replacement cancels paste | [Paste policy](SettingsTests/PastePolicyTests.swift) |
| CVZ-013 | Full | Missing file keeps the picker open | [Files](CoreTests/BoardTests.swift) |
| CVZ-014 | Full | Upgrade with encrypted history | [Archive](CoreTests/VaultMigrationTests.swift) and [preferences](CoreTests/RecordingTests.swift) |
| CVZ-015 | Full | macOS 27.3 scoped permission | [Paste policy](SettingsTests/PastePolicyTests.swift) |
| CVZ-016 | Full | Search inside an image and reuse the original | [Image search](CoreTests/ImageSearchTests.swift) |
| CVZ-017 | Full | Find a Finder image in both filters and paste the original file | [Finder images](CoreTests/ImageSearchTests.swift) |
| CVZ-018 | Full | Filter sensitive copies before history and search | [Rules](CoreTests/SensitiveContentTests.swift), [capture](CoreTests/RecordingTests.swift) and [OCR](CoreTests/ImageSearchTests.swift) |

## 4. Run the cases

### Control checks

- Run `./Tests/Live/window-guard.sh` with an Accessibility-enabled terminal. It uses two temporary windows and the checkout's paste-target logic. Expect exit 0 and `Passed` within 90 seconds. It never opens the installed picker or exercises an actual paste. Report its result separately from CVZ-002.
- Start `./Tests/Live/editor.sh` in a separate terminal session. Keep it running. The [fixture](Live/TestEditor.swift) opens **ClipboardZen Editor A** and **ClipboardZen Editor B** for ten minutes. **New Sample** puts a fresh, bold `ClipboardZen-…` token in A and selects it. **Clear Editors** empties both temporary windows and focuses A. Neither button writes to the clipboard. Verify both text areas and the controls before testing.

Use a new sample for each copy and keep its exact token in memory. Record token numbers, timing and counts only. Verify A is active before opening the picker. Use the configured shortcut or click the ClipboardZen status icon. Search for the exact token and confirm a single matching row before any paste, pin or deletion. Cancel with Escape on a mismatch. Allow two seconds per UI transition unless a case specifies an earlier observation. Do not run the picker with `--demo` for these cases.

### CVZ-001 · Positive control for direct paste

Click **New Sample** and press Command-C. Open the picker immediately and observe the first result before typing. Check that the sample appears once and the footer says **Paste to** with the editor name. Filter by the token and press Return. The picker must close. To rule out a false pass from replacing a selection with identical text, click **Clear Editors**, reopen the picker, select the same sample and press Return again. Require one copy in A, an empty B and a dismissed picker. If the footer says **Copy**, record the copy-only path under CVZ-009 and mark direct paste BLOCKED.

### CVZ-002 · Change focus after confirming a clip

Run CVZ-001 first, even when CVZ-002 is selected alone. Require a passing direct paste and run the control check. Use a driver that can hold Shift across Return and release it on a timer. The editor observes only the pasteboard change count and replay type while armed.

1. Copy a new sample from A. Click **Arm Handoff**. Both fields must be empty and A must be focused. Within 30 seconds open the installed picker, filter to that token and verify **Paste to** names the editor.
2. Hold Shift, press and release Return, then release Shift after about 300 ms. Always release Shift even if the panel closes early. The editor moves focus to B when ClipboardZen writes its replay marker. Require the status **B focused while Shift held**. A missing marker, late focus change or holding Shift beyond the app's retry window invalidates this attempt.
3. After one second, check the window-change message and verify both text areas are empty and B is still active. A paste in either field is a failure. With B still focused, press Command-V once to prove the sample is available for manual paste. Verify B contains exactly the token. Clear both fields.
4. Collect three valid attempts, at most five total. Record focus timing and delivery to A and B separately. If no driver can verify the timing, record BLOCKED. A successful control check alone cannot establish this result.

### CVZ-003 · Preview and cancel

Copy a new sample and clear the editors. Open the picker, press Space with an empty query and verify the preview opens. Press Space again, then search for the token. Press Tab to reopen its preview. The preview must show the sample from ClipboardZenEditor. Press Tab to hide it. Append a nonmatching suffix and verify **No results**. Press Escape. The picker must close and both editors stay empty.

### CVZ-004 · Observe the first result

Perform six trials with six distinct samples. For each, copy in A and open the picker immediately in the same automation sequence. Use the configured shortcut once and the status icon five times. Record elapsed time from copy to the first readable result list, and whether the new item appeared once on that first read. Close the picker between trials.

Require six of six first-read hits, with no duplicate rows. A later appearance does not repair a miss. If an attempt was delayed past the 350 ms polling interval, flag it as inconclusive for the timing regression. Repeat only interrupted or inconclusive attempts, at most twelve trials total. Include all attempts and distinguish missing shortcut coverage.

### CVZ-005 · Rich text and plain text

Copy a bold sample, clear the editors and choose its row with Return. Verify A contains that token in bold. Clear the editors, use the same row and press Shift-Return. Verify the token arrives without the source formatting. Confirm that the replay contains a string and no RTF type for the plain case. A second paste or a new duplicate history row fails the case.

### CVZ-006 · Pin and delete only test rows

Copy two samples, older then newer. Search for the older token and press Command-P. Verify it appears in **Pinned**. Copy the exact older token again. Under **All**, expect one matching row, still pinned. Copy a third sample. Unpin the older token and search for this run's common prefix. Verify the third sample precedes the unpinned one. Filter to the exact unpinned token. With one verified test row selected, press Command-Delete. Require **No results** for that token and confirm the other test rows remain.

### CVZ-007 · Privacy settings

Use a dedicated test session for changing recording or exclusions. Record the original settings. Add the running ClipboardZenEditor bundle under **Privacy → Add Application…**. Obtain its path from the running editor process. Copy a new sample there, keep the editor active for at least one second and confirm the token is absent. Remove only this test exclusion. A fresh copy must appear. Pause **Save clipboard history**, copy another token and resume. The paused copy must stay absent. Verify one fresh copy after resume. Restore the initial settings even if a check fails.

### CVZ-008 · Protected pasteboard marker

Only in an expendable clipboard session, verify that a normal synthetic copy from the same source is recorded. Then run this command from a non-excluded test terminal. It replaces the clipboard with a synthetic concealed item. Keep that terminal active for at least one second.

```sh
swift -e '
import AppKit
let token = "ClipboardZen-protected-" + UUID().uuidString
let item = NSPasteboardItem()
item.setString(token, forType: .string)
item.setString("1", forType: .init("org.nspasteboard.ConcealedType"))
NSPasteboard.general.clearContents()
guard NSPasteboard.general.writeObjects([item]) else { exit(1) }
print(token)'
```

Search the picker for the exact generated token and expect **No results**. Reopen and check again. Repeat the normal copy control with a new token. A paused recorder or excluded source makes the negative check inconclusive.

### CVZ-009 · Settings and fallback

Right-click ClipboardZen, choose **Settings…** and verify the **Clipboard**, **Privacy** and **System** tabs and displayed version. Check the stored shortcut without changing it. For the fallback, use a test installation already lacking Accessibility or a target with no identifiable window. Never revoke a user's permission. With **Copy · Then ⌘V** in the footer, select a verified test clip. Within one second verify the access or window message suggests ⌘V without exposing the clip or taking focus. Neither editor should receive input automatically. Focus A, press Command-V and verify exactly one copy. Report the settings result separately when the fallback condition is unavailable.

### CVZ-010 · Review retention and unpin

Use only disposable accounts with synthetic archives for CVZ-010 through CVZ-015. Reset the fixture between cases. Never run destructive checks on a personal archive.

Start with a seven-day limit, a ten-day-old pin, a two-day-old unpinned token and a fresh token. Select one day. Expect a one-clip review. Cancel and verify three rows and seven days remain. Repeat and confirm. Only the two-day-old token should disappear. Unpin the old pin, press Escape at the warning and verify it remains pinned. Repeat and confirm to remove only that token.

In a separate 50 MB fixture with three 8 MiB pins and one ordinary token, try 20 MB. Expect a warning and no changes. In Privacy, cancel **Clear All History** after verifying four clips including three pins. Confirm **Clear Unpinned History** and verify all three pins survive relaunch.

### CVZ-011 · Pause and resume

Record a control token. Right-click the status icon and choose **Pause for 10 Minutes**. Copy another token, relaunch within one minute and check the original resume time and searchable control. Keep the Mac awake with menus closed. Check again 601 seconds after starting. Expect recording to resume, no paused token and one fresh copy on the next read. Repeat with **Pause Until Resumed** and resume manually from the picker. Turning recording off during a timed pause must cancel automatic resume. A sleep or clock change invalidates the timing check.

### CVZ-012 · Clipboard changed

Pass CVZ-001 first. Hold Shift across Return as in CVZ-002 without switching windows. Have a fixture replace the replay with another synthetic token within 300 ms. Release Shift. Verify the message asks to select again, both editors remain empty and the newer token stays on the clipboard. Retry the first token normally and require one paste. Missing timing evidence is BLOCKED.

### CVZ-013 · Missing original file

Copy a disposable file in Finder, move it to a new path, then copy a control token. Choose the original file clip. Expect a file warning, the picker still open and no automatic input. Cancel and paste manually to verify the control token. Restore the original path and verify the file can be selected again. Remove the test file and its history row.

### CVZ-014 · Upgrade an isolated installation

Require an authorized test installation and a restorable account snapshot. On v0.3.1 prepare one pin, a recent token, a custom shortcut and an excluded app. Test both recording states from separate snapshots. Quit and install the candidate manually. Verify bundle identity before responding to Keychain prompts. Check the two tokens, pin, shortcut, exclusion and recording preference after two launches. Check login status separately. With recording on, only new, non-excluded copies should be added.

Repeat from a disposable snapshot with denied key access, then one with both archive paths populated. Expect recording off, a visible error on open and identical before/after ciphertext checksums. Never replace a key. Restore the snapshot after each branch.

### CVZ-015 · Access to individual targets

On macOS 27.3 with [scoped permissions](https://developer.apple.com/news/?id=oqng0zjk), record the exact OS build. Use two distinct test apps with preconfigured allowed and denied access. Perform CVZ-001 in the allowed app and CVZ-009 in the denied app, then repeat in reverse order. Require no automatic input in the denied app. Record any system prompt separately. With explicit authorization and a timed fixture, revoke access between selection and dispatch and verify cancellation. Without that setup, mark revocation BLOCKED. Restore the test snapshot. Simulated policy tests do not establish device results.

### CVZ-016 · Search words in a screenshot

Use an isolated account with recording on and an empty history. In a disposable document, type **BLUEBERRY MARKET** in large black letters on white. Copy a screenshot of just these words as an image. A text or file copy is an invalid attempt. Open the picker, choose **Images** and type **blueberry**. Allow ten seconds for a single result without retyping. Press Tab to check the original preview. Use Return and the indicated paste mode in a blank rich document. Require the picture, with no extra text.

Reopen the picker, pin the image and search for **market** in **Pinned**. Pause recording, repeat with a screenshot of **PINEAPPLE**, then resume. Expect no pineapple match and one market match. Delete only the test pin and verify that **blueberry** no longer matches in **All**. Close both documents without saving and follow the cleanup steps below.

### CVZ-017 · Finder image files

Use an isolated test account with recording on and Finder allowed. Save a small local PNG of **LIME MARKET** in large black letters on white as **Receipt.png**. Keep an empty destination folder. In Finder select the file and press Command-C. Copying pixels in an editor is an invalid attempt.

1. Search for **receipt** in **All**. Expect one file. Within ten seconds, **lime** should find the same entry in **Files** and **Images**. Preview with Tab and check the thumbnail and path.
2. Pin in **Images** and confirm the same pin in **Files**. Select the result with Return in the empty destination folder, using the indicated paste mode. Require a single file with the original name and identical bytes.
3. Replace the source with a picture of **PEACH MARKET** and copy the file again. Expect one pinned entry, matching **peach** and no longer matching **lime**. Remove it from **Files** and check **Images** and **Pinned**.
4. With a disposable online-only placeholder image available, copy its file reference. Do not open or preview it in Finder. Check that it remains online-only and appears only in **Files** after ten seconds. Report this step as BLOCKED without an available placeholder.

Delete only the fixture entries and disposable local files, then follow the cleanup steps below.

### CVZ-018 · Ignore sensitive content

Use a disposable account with no existing history. Use only the synthetic card number below and an allowed test editor. Never copy a real credential or payment card for this test.

1. Confirm **Privacy → Ignore sensitive content** is on by default. Enable recording. Copy and pin a unique ordinary label.
2. Copy `4242 4242 4242 4242`. Paste with Command-V into the test editor and verify the original digits. Open history and verify the pin remains and no new result appears.
3. Repeat with a screenshot of the digits in large, clear type, then with a local PNG of the same screenshot copied in Finder. Wait for **Checking new copy…** to finish. Check **All**, **Files**, **Images** and search. Neither copy should appear.
4. Copy `4242 4242 4242 4241` and a six-digit number separately. Both should appear. Turn off the filter, quit and reopen. Verify the switch remains off. Copy the original test number again and confirm it appears. Check an excluded app still contributes no new clips.
5. Re-enable the filter. Confirm existing entries remain. Delete only these fixtures and follow the cleanup steps.

## 5. Clean up

Close the picker. Restore only changed settings and exclusions. Search each exact run token, confirm a single matching row before Command-Delete, then verify no test matches remain. Never use **Clear All History**. Quit the test editor with **Quit** and confirm its process exits.

If restoring a personal clipboard, guard against a newer copy using the change count and test ownership. Preserve any newer user copy. Avoid re-recording the original during restore. Pause the recorder only if authorized, restore every saved format, verify the round trip, then return recording to its previous state. Discard in-memory snapshots and restore the original focus when safe. Record clipboard, history and settings cleanup separately.

## 6. Record the result

Use **PASS** for a verified outcome, **FAIL** for a mismatch after valid setup, **BLOCKED** for a missing prerequisite or interrupted observation and **NOT RUN** for a selected case that was skipped. Give a reason for each incomplete case. Continue independent cases when safe. Keep the first failure and every retry, even if a retry passes. Only report an overall pass after every selected case passes and cleanup succeeds.

Save an English report as `<run-folder>/ClipboardZen/report.md`. Include the date, scope, macOS version, CPU, running app path, version, build, test commit and both unit results. Record one row per selected case. For a fix, include the failing build, the retested build and the observed difference.

| ID | Result | Valid / attempted | Expected | Observed and evidence | Cleanup |
|---|---|---|---|---|---|
| … | … | … | … | … | … |

When adding a feature or fixing a bug, keep the relevant unit tests and add or update the user flow here. Preserve existing IDs. Include test data, exact steps, observable outcomes, timeouts, invalid attempts, cleanup and a link to related tests. Write repository content in English, including comments, sample data and screenshots.
