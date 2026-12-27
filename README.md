<img src="Resources/AppIcon.png" width="128" alt="Dark Roast icon: a coffee mug with a terminal prompt on it">

# Dark Roast

Tiny Mac app for `caffeinate`. Screen off, Mac awake.

Pick what to keep awake, press Start, and the app runs the real command for you. A small terminal in the window shows exactly what it runs.

| In the app | Command |
| --- | --- |
| Idle sleep, Disk sleep, Sleep on AC | `caffeinate -i -m -s` |
| Display: Off now | `pmset displaysleepnow` |
| Display: Keep on | `caffeinate -d` |
| Time: 1, 4 or 8 hours | `caffeinate -t <seconds>` |
| Stop | `kill <pid>` |
| Kill all | `killall caffeinate` |

## Good to know

- `-s` works only on AC power.
- "Off now" turns the display off. Whether the Mac also locks depends on your password setting in System Settings › Lock Screen.
- Closing the window keeps `caffeinate` running. Click the Dock icon to get the window back. Quitting the app stops it.
- Kill all asks first if it would stop a `caffeinate` that another app started.

## Build

You need macOS 14 or later and Xcode 15.3 or later.

```sh
git clone https://github.com/finesu/dark-roast.git
cd dark-roast
scripts/build-app.sh
open "build/Dark Roast.app"
```

To work on the code, open `Package.swift` in Xcode. `swift test` runs the tests.

## Credits

An idea by [Al](https://github.com/finesu), designed and built with [Claude](https://claude.com). This is not an official Anthropic app.

[MIT License](LICENSE)
