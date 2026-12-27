# Dark Roast

A tiny macOS app for `caffeinate`. Swift and SwiftUI, macOS 14 or later, no third-party dependencies.

## Commands

Build:

```bash
xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
```

Test (opens the app for a moment, because the tests run inside it):

```bash
xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build test
```

Open the built app:

```bash
open "build/Build/Products/Debug/Dark Roast.app"
```

## Layout

- `DarkRoast/DarkRoastApp.swift`: entry point and the window.
- `DarkRoast/AppDelegate.swift`: the About window, and what the red button and the Dock icon do.
- `DarkRoast/AboutView.swift`: what the About window shows.
- `DarkRoast/ContentView.swift`: what the window shows.
- `DarkRoast/Controls.swift`: the flag tile, the segmented row and the button style.
- `DarkRoast/TerminalPane.swift`: the pane that shows and copies the command.
- `DarkRoast/CommandText.swift`: the command inside the pane. Only the command can be selected, not the `$` or the cursor.
- `DarkRoast/MugView.swift`, `DarkRoast/Theme.swift`: the mug and the design's colors.
- `DarkRoast/CaffeinateSettings.swift`: the user's choices and the command they turn into. Pure, runs nothing.
- `DarkRoast/Hint.swift`: the line under the controls. Pure.
- `DarkRoast/PowerSource.swift`: tells whether the Mac is on battery.
- `DarkRoastTests/`: unit tests.
- `.github/workflows/ci.yml`: build and test, only for PRs that are not drafts.

Xcode picks up files added to `DarkRoast/` and `DarkRoastTests/` by itself. Don't list them in `project.pbxproj`.

## Rules

- Launch processes from `CaffeinateSettings.arguments`, never through a shell string. `shellLine` is only for showing and copying.
- `-d` and `pmset displaysleepnow` never appear together.
- Commit no development team id and no `xcuserdata`.
- No network calls, no analytics, no admin rights.
