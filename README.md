# Dark Roast

Tiny Mac app for `caffeinate`. Screen off, Mac awake.

> **Status:** in development. There is no release to download yet.

## What it will do

macOS already has `caffeinate`, a command that keeps the Mac from going to sleep. Dark Roast puts it in a small window, so you don't have to remember the flags:

| You choose | It runs |
| --- | --- |
| No idle sleep | `caffeinate -i` |
| No disk sleep | `caffeinate -m` |
| No system sleep on AC power | `caffeinate -s` |
| Keep the display on | `caffeinate -d` |
| Turn the display off now | `pmset displaysleepnow` |
| Stop every `caffeinate` of yours | `kill` with their process IDs |

A small terminal in the window shows the exact commands. The app lives in the Dock, with no menu bar icon.

## Contributing

Changes reach `main` through pull requests. For a bug or an idea, [open an issue](https://github.com/finesu/dark-roast/issues).

## Credits

An idea by [Al](https://github.com/finesu), designed and built with [Claude](https://claude.com). This is not an official Anthropic app.

## License

[MIT](LICENSE)
