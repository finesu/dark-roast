#!/bin/bash
# Clicks through the real app. Meant for CI: it runs killall caffeinate and turns the display off.
set -euo pipefail
cd "$(dirname "$0")/.."
shots="${1:?usage: smoke-test.sh <screenshot folder>}"
mkdir -p "$shots"

fail() { echo "FAIL: $1"; screencapture -x "$shots/failure.png" || true; exit 1; }
wait_for() { local what="$1"; shift; for _ in {1..40}; do "$@" >/dev/null 2>&1 && return; sleep 0.25; done; fail "$what"; }
gone() { ! pgrep -x "$1"; }
ui() { osascript -e "tell application \"System Events\" to tell process \"DarkRoast\" to $1"; }
click() { osascript - "$1" <<'AS'
on run argv
  tell application "System Events" to tell process "DarkRoast"
    set frontmost to true
    repeat with e in (entire contents of window 1)
      try
        if role of e is "AXButton" and (name of e is item 1 of argv or description of e is item 1 of argv) then
          click e
          return
        end if
      end try
    end repeat
  end tell
  error "No button " & item 1 of argv
end run
AS
}
window_open() { [ "$(ui 'count windows')" = 1 ]; }
window_closed() { [ "$(ui 'count windows')" = 0 ]; }

killall caffeinate 2>/dev/null || true
open "build/Dark Roast.app"
wait_for "the window opens" window_open
sleep 1
screencapture -x "$shots/app-idle.png"

click "Start"
wait_for "Start launches caffeinate -ims" pgrep -fx "/usr/bin/caffeinate -ims"
sleep 1
caffeinate -u -t 1   # wake the display again for the screenshot
screencapture -x "$shots/app-running.png"

ui 'click (first button of window 1 whose subrole is "AXCloseButton")'
wait_for "the window closes" window_closed
pgrep -fx "/usr/bin/caffeinate -ims" >/dev/null || fail "caffeinate survives closing the window"
open "build/Dark Roast.app"   # sends the same event as a click on the Dock icon
wait_for "the window comes back" window_open

click "Stop"
wait_for "Stop ends caffeinate" gone caffeinate

caffeinate -i -t 300 & other=$!
click "Kill all"
sleep 1
kill -0 $other || fail "Kill all asks before stopping another process"
screencapture -x "$shots/app-killall.png"
click "Kill all"
wait_for "Kill all stops every caffeinate" gone caffeinate

click "Start"
wait_for "Start works again" pgrep -x caffeinate
osascript -e 'quit app "Dark Roast"'
wait_for "the app quits" gone DarkRoast
wait_for "quitting stops caffeinate" gone caffeinate
echo "Smoke test passed"
