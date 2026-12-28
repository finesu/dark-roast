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
- `DarkRoast/AppDelegate.swift`: the About window, what the red button and the Dock icon do, and stopping `caffeinate` on quit.
- `DarkRoast/Brew.swift`: starts, stops and restarts `caffeinate`, and keeps the choices and the pane's log. Kill all is here too.
- `DarkRoast/CaffeinateProcess.swift`: the list of running `caffeinate` processes. Only reads.
- `DarkRoast/KillAllCard.swift`: the warning in place of the buttons, when Kill all would end other apps' processes too.
- `DarkRoast/AboutView.swift`: what the About window shows.
- `DarkRoast/ContentView.swift`: what the window shows.
- `DarkRoast/Controls.swift`: the flag tile, the segmented row and the button style.
- `DarkRoast/WindowDrag.swift`: moves the window when it is dragged by an empty place or by its title, and gives the controls their mouse cursors.
- `DarkRoast/HoursField.swift`: the field for the user's own number of hours.
- `DarkRoast/TerminalPane.swift`: the pane that shows what has run, and shows and copies the command.
- `DarkRoast/CommandText.swift`: the command inside the pane. Only the command can be selected, not the `$` or the cursor.
- `DarkRoast/MugView.swift`, `DarkRoast/Theme.swift`: the mug and the design's colors.
- `DarkRoast/CaffeinateSettings.swift`: the user's choices and the command they turn into. Pure, runs nothing.
- `DarkRoast/Hint.swift`: the line under the controls. Pure.
- `DarkRoast/PowerSource.swift`: tells whether the Mac is on battery.
- `DarkRoast/Lid.swift`: tells whether the Mac has a lid.
- `DarkRoastTests/`: tests. `BrewTests` and `KillAllTests` run the real `caffeinate`, `ClickTests` and `PointerTests` send real mouse events, `DockClickTests` and `RealWindowDragTests` use the app's own windows.
- `.github/workflows/ci.yml`: build and test, only for PRs that are not drafts.

Xcode picks up files added to `DarkRoast/` and `DarkRoastTests/` by itself. Don't list them in `project.pbxproj`.

## Rules

- Launch processes from `CaffeinateSettings.arguments`, never through a shell string. `shellLine` is only for showing and copying.
- Stop only our own process, through its `Process` object. Never by name.
- Kill all is the one exception: it sends SIGTERM to this user's processes whose program is `/usr/bin/caffeinate`, after a warning if other apps started any. Each PID is checked right before the signal. No `killall`, because it goes by a name that any program can use.
- Tests never signal a process they didn't start. Pass `Brew` a list and a signal of your own.
- Tests never run the real `pmset displaysleepnow`: it turns the screen off. Pass a stand-in to `Brew`.
- `-d` and `pmset displaysleepnow` never appear together.
- Commit no development team id and no `xcuserdata`.
- No network calls, no analytics, no admin rights.
