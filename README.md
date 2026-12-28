<div align="center">

# Dark Roast

**Let your agents cook. Go to sleep.**

Dark Roast turns your screen off and keeps your Mac awake, so the long job is done by morning.

[**Download for Mac**](https://github.com/finesu/dark-roast/releases/latest) · macOS 14 or later · free and open source

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/ready-dark.png">
  <img src="docs/images/ready-light.png" width="380" alt="The Dark Roast window before Start: the flags, the display and time choices, and a small terminal with the command">
</picture>

</div>

## What it is for

Leave a Mac alone for a while and it falls asleep. Whatever it was doing stops too.

- **Your agent is halfway through a refactor, and it's 1 a.m.** Press Start and go to bed. The screen goes dark, the agent keeps working.
- **A script is sending 3,000 emails, and the Mac dozes off at number 412.** Solved.
- **A huge download, upload or backup needs the whole night.** It gets the whole night.
- **A render or an export takes three hours.** Set the time to `5 h`. After that your Mac can sleep as usual.
- **You're reading a recipe or showing a dashboard, and the screen keeps going dark.** Set the display to `Keep on`.

No menu bar icon. No account. No analytics. No 47 settings. One tiny window, a Start button, and a little terminal that shows exactly what it runs.

It's just `caffeinate` with better manners.

## Install

1. Download the `.dmg` from the [latest release](https://github.com/finesu/dark-roast/releases/latest).
2. Open it and drag Dark Roast to Applications.
3. Open Dark Roast and press **Start**.

The app is signed and notarized by Apple. It never asks for admin rights to keep your Mac awake.

It needs macOS 14 or later. It has been tried only on newer versions, not on macOS 14 itself. If something is off there, [open an issue](https://github.com/finesu/dark-roast/issues).

## How it works

macOS already has `caffeinate`, a command that keeps the Mac awake. Dark Roast runs it for you, so you don't have to remember the flags. By default, Start does the same as this line in Terminal:

```bash
caffeinate -ims & pmset displaysleepnow
```

| You choose | It runs | What it does |
| --- | --- | --- |
| Idle sleep | `caffeinate -i` | Your Mac won't fall asleep because nobody touches it. Usually this one is enough. |
| Disk sleep | `caffeinate -m` | Idle disks won't go to sleep. |
| Sleep on AC | `caffeinate -s` | Stronger than `-i`, but works only while plugged in. |
| Display: Off now | `pmset displaysleepnow` | Turns the screen off on Start. This may lock your Mac, and the work goes on. |
| Display: Keep on | `caffeinate -d` | The screen stays on. |
| Display: Auto | nothing extra | The screen turns off on its usual schedule. |
| Time | `caffeinate -t` | No limit, 1 hour, 5 hours, or your own number from 1 to 99. |

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/running-dark.png">
  <img src="docs/images/running-light.png" width="380" alt="Dark Roast while it runs: the time so far, the process ID, and the command in the terminal">
</picture>
</div>

- **Stop** ends only the `caffeinate` that Dark Roast started.
- **Kill all** ends every `caffeinate` of yours. If other apps started any, it warns you first.
- Closing the window doesn't stop anything. Quitting the app does.
- The `-w` in the pictures ties `caffeinate` to the app, so it can't keep running if Dark Roast crashes.

## Good to know

- **Keep the lid open.** Closing it usually puts a MacBook to sleep, and Dark Roast doesn't change that.
- **Keep `-i` on.** With `-m` alone, or with `-s` alone on battery, your Mac may still fall asleep.
- **Plug it in for the night.** Dark Roast keeps the Mac awake, it doesn't charge it.
- **The only thing it uses the network for is updates.** You can switch the automatic check off in the About window.
- It speaks English and Ukrainian, and follows the language of your Mac.

## Idea? Bug? Fly in your coffee?

[Open an issue](https://github.com/finesu/dark-roast/issues) or write to [darkroast@dubenko.me](mailto:darkroast@dubenko.me). What's new is in the [changelog](CHANGELOG.md).

## Build it yourself

You need Xcode. Changes reach `main` through pull requests.

```bash
git clone https://github.com/finesu/dark-roast.git
cd dark-roast
xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
open "build/Build/Products/Debug/Dark Roast.app"
```

A copy built this way doesn't update itself.

## Credits

An idea by [Al](https://github.com/finesu), designed and built with [Claude](https://claude.com). This is not an official Anthropic app.

[MIT license](LICENSE)
