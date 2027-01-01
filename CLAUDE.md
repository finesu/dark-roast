# Dark Roast

A tiny macOS app for `caffeinate`. Swift and SwiftUI, macOS 14 or later. The only third-party dependency is Sparkle, for updates, pinned to an exact version.

## Commands

Build:

```bash
xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
```

Test (opens the app for a moment, because the tests run inside it):

```bash
xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build test
```

Test the keyboard focus. These tests are skipped unless Keyboard navigation is on in System Settings > Keyboard and the app is in front. They take the keyboard for about a minute, so don't use the Mac meanwhile. The command brings the app to the front by its PID once the tests have started. Don't use `open` for that: if the tests are already over, it starts a normal copy with your own settings.

```bash
xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build build-for-testing && (
  set -o pipefail
  xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build -only-testing:DarkRoastTests/KeyboardFocusTests test-without-building | while IFS= read -r line; do
    printf '%s\n' "$line"
    if [[ $line == "Test Suite 'KeyboardFocusTests' started"* ]]; then
      pid=$(pgrep -nf "$PWD/build/Build/Products/Debug/Dark Roast.app/Contents/MacOS/Dark Roast")
      osascript -l JavaScript -e "ObjC.import('AppKit'); \$.NSRunningApplication.runningApplicationWithProcessIdentifier($pid).activateWithOptions(0)"
    fi
  done
)
```

Open the built app:

```bash
open "build/Build/Products/Debug/Dark Roast.app"
```

## Release

1. In a PR raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`, in both configurations of the app. Sparkle compares only the second one. The first release needs no change.
2. After the merge: Actions > Release > Run workflow, on `main`. The environment `release` waits for an approval and holds the secrets. Only Al approves a run. No Claude session does it, not through Al's `gh` either, on any machine.
3. The result is a draft release with the DMG and `appcast.xml`. Publish it by hand, only after a green run and never while its title says NOT READY. Write the changelog in it first. Publishing makes the tag. A second run for the same version replaces the files of the draft.

Never edit `appcast.xml` by hand: the app refuses a feed whose signature doesn't fit. Every published release needs its `appcast.xml`, because the app always reads the one of the latest release.

## Layout

- `DarkRoast/DarkRoastApp.swift`: entry point and the window.
- `DarkRoast/AppDelegate.swift`: the About window, what the red button and the Dock icon do, and stopping `caffeinate` on quit.
- `DarkRoast/Brew.swift`: starts, stops and restarts `caffeinate`, and keeps the choices and the pane's log. Kill all is here too.
- `DarkRoast/CaffeinateProcess.swift`: the list of running `caffeinate` processes. Only reads.
- `DarkRoast/KillAllCard.swift`: the warning in place of the buttons, when Kill all would end other apps' processes too.
- `DarkRoast/AboutView.swift`: what the About window shows.
- `DarkRoast/Updates.swift`: the "Check for updates" choice and the menu item, on top of Sparkle.
- `Info.plist`: Sparkle's settings and the public key. Xcode merges it with the generated one. It stays outside `DarkRoast/`, or it would be copied as a resource.
- `DarkRoast/ContentView.swift`: what the window shows.
- `DarkRoast/Controls.swift`: the flag tile, the segmented row with its one sliding highlight, the checkbox and the button style.
- `DarkRoast/PressLook.swift`: how a button looks while it is pressed. Start and Stop share one look, because one takes the other's place.
- `DarkRoast/Sounds.swift`, `DarkRoast/steam-start.wav`, `DarkRoast/steam-stop.wav`: the two sounds and their player. `Brew` decides when they play.
- `tools/make_sounds.py`: makes the two WAV files, the same ones on every run. Needs numpy. Not part of the app.
- `tools/release.sh`: the steps of a release, one per call. The version guard works on a Mac too, and only reads: `tools/release.sh guard`. The start check wants a copy with its own bundle id there.
- `tools/dmg/`: the look of the DMG window. `background.tiff` is the picture in 1x and 2x, `DS_Store` is Finder's layout file. `make_dmg` only copies them.
- `tools/make_dmg_layout.py`: makes `DS_Store`, the same bytes on every run. Standard library only. Not part of a release run.
- `tools/check_appcast.swift`: checks the finished feed and DMG with the public key from the app.
- `DarkRoast/WindowDrag.swift`: moves the window when it is dragged by an empty place or by its title, and gives the controls their mouse cursors.
- `DarkRoast/HoursField.swift`: the field for the user's own number of hours.
- `DarkRoast/TerminalPane.swift`: the pane that shows what has run, and shows and copies the command.
- `DarkRoast/FeedbackLine.swift`: the line under the pane. A click copies the feedback address, it never opens a mail app.
- `DarkRoast/Localizable.xcstrings`: the Ukrainian texts, by the English ones. The app follows the list of languages in macOS: the first one it has, Ukrainian or English, and English if it has none of them.
- `DarkRoast/CommandText.swift`: the command inside the pane. Only the command can be selected, not the `$` or the cursor.
- `DarkRoast/MugView.swift`, `DarkRoast/Theme.swift`: the mug and the design's colors.
- `DarkRoast/CaffeinateSettings.swift`: the user's choices and the command they turn into. Pure, runs nothing.
- `DarkRoast/Hint.swift`: the line under the controls. Pure. Not the hint card.
- `DarkRoast/HintCard.swift`: the card beside the window that explains the control under the pointer or the one Tab has reached. One view behind the content watches all the controls, and a panel shows the card.
- `DarkRoast/HintRules.swift`: when the card comes and goes, and where it stands. Pure, the time is passed in.
- `DarkRoast/ControlHint.swift`: the texts of the cards.
- `DarkRoast/PowerSource.swift`: tells whether the Mac is on battery.
- `DarkRoast/Lid.swift`: tells whether the Mac has a lid.
- `DarkRoast/AppIcon.icon`: the app icon, an Icon Composer document. The default look is dark on purpose, the same as the dark one, and clear and tinted have mono colors. Xcode also makes the plain icon for older macOS from it.
- `DarkRoastTests/`: tests. `BrewTests` and `KillAllTests` run the real `caffeinate`, `ClickTests`, `PointerTests`, `PressLookTests`, `HighlightTests`, `HintCardTests` and `FeedbackLineTests` send real mouse events, `KeyboardFocusTests` is skipped unless Keyboard navigation is on and the app is in front, `DockClickTests` and `RealWindowDragTests` use the app's own windows. `TranslationTests` checks the catalog and measures the Ukrainian texts in their places. The shared scheme runs all tests in English, whatever the Mac's language is.
- `.github/workflows/ci.yml`: build and test, only for PRs that are not drafts.
- `.github/workflows/mistral-review.yml`: Mistral reads each push to a PR, drafts too, and its findings become a comment by the GitHub App Le Chatron. The job with the key `MISTRAL_API_KEY` can't write to GitHub. The job that comments has only the App's key, the secret `LE_CHATRON_PRIVATE_KEY`, and finds the App by the repository variable `LE_CHATRON_CLIENT_ID`. Its token may only write to this repository's PRs. PRs from forks are skipped, and while a PR conflicts with `main`, GitHub doesn't start the workflow.
- `.github/workflows/release.yml`: runs `tools/release.sh` by hand and ends with a draft release. It never publishes and never makes a tag.

Xcode picks up files added to `DarkRoast/` and `DarkRoastTests/` by itself. Don't list them in `project.pbxproj`.

## Rules

- Launch processes from `CaffeinateSettings.arguments`, never through a shell string. `shellLine` is only for showing and copying.
- Stop only our own process, through its `Process` object. Never by name.
- Kill all is the one exception: it sends SIGTERM to this user's processes whose program is `/usr/bin/caffeinate`, after a warning if other apps started any. Each PID is checked right before the signal. No `killall`, because it goes by a name that any program can use.
- Tests never signal a process they didn't start. Pass `Brew` a list and a signal of your own.
- Tests never run the real `pmset displaysleepnow`: it turns the screen off. Pass a stand-in to `Brew`.
- Every new text of the app needs both languages: English in the code and Ukrainian in `Localizable.xcstrings`. A build on the command line doesn't add it there. SwiftUI looks up only literals. A `String` needs `String(localized:)`, and so does each side of a `? :`. What must not be translated is `Text(verbatim:)`.
- What the pane prints stays English: no `String(localized:)` in `printCommand` and `printOutput`, and errors go through `Brew.english`.
- `-d` and `pmset displaysleepnow` never appear together.
- No `.help`: it brings the system tooltip back, next to the hint card. A new control gets `.hintCard` for the eyes and, if VoiceOver needs a text too, `.accessibilityHint`.
- The hint card never takes the mouse, the keyboard or an event, and VoiceOver doesn't find it. Tests move the pointer by calling `HintTracker.Area`, because macOS sends hovering only for the real mouse.
- Commit no development team id and no `xcuserdata`.
- The hardened runtime is turned on in `tools/release.sh`, not in the project. With an ad hoc signature it stops the app from loading Sparkle, so a local Release build would quit at launch. Don't add `disable-library-validation`.
- Never take the DMG's `DS_Store` from Finder, and add no `pBBk` record: both can hold paths and disks of the Mac they were made on. Change the numbers in `tools/make_dmg_layout.py`, run `python3 tools/make_dmg_layout.py tools/dmg/DS_Store`, make a DMG and look at it in Finder. A new picture: `tiffutil -cathidpicheck 1x.png 2x.png -out tools/dmg/background.tiff`.
- The release secrets go only into the `env` of the step that uses them. No `set -x` in `tools/release.sh`.
- The only network calls are Sparkle's update check and download. No analytics.
- The app itself never asks for admin rights. Sparkle may ask for an administrator password, only after a click to install, when it can't replace the app otherwise.
- An update never quits the app by itself, because `caffeinate` would stop with it. Sparkle installs it after the user quits, or after a click on Install and Relaunch. Don't call `immediateInstallationBlock`.
- Only a Release build has Sparkle. A Debug build has the same bundle id, feed and key, so a release would replace it, and its choice would change the released app's settings. It gets `DebugEngine` instead: "Check for Updates…" stays disabled, and "Check for updates" is forgotten on quit.
- The updater doesn't start while the unit tests run: they run inside the app, and its first check starts right after launch. Tests use `EngineStandIn`, or a `SparkleEngine` that is never started, with a bundle id of its own, so the app's saved settings stay as they are.
- To try updates for real, use a copy of the Release build with its own bundle id, feed and throwaway key, signed again ad hoc. Never use the real key for tests. It is in the login Keychain, account `dark-roast`, and never goes into a file, the output or git.
