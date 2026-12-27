#!/usr/bin/env bash
# bash tool/qoe/macos_focus_guard.sh PATTERN LOG
#
# While a macOS QoE run goes on, keeps its test app (the newest process matching PATTERN) frontmost, so that Stage
# Manager never parks its window in the strip, where it gets no frames and every pump of the test waits for ever
# (P1 Part 5 research A, 3.11). It acts only after 60 s with no keyboard or mouse input, so it never takes the screen
# from someone using the Mac, and it raises a running process by its pid: it can't launch anything. It also logs when
# the app's window is off the screen or shrunk to a strip thumbnail, once each time that starts and ends.
# run.sh starts it on macOS and stops it on exit. QOE_GUARD_INTERVAL: seconds between looks (5).
pattern=$1 log=$2
owner=${pattern##*/}
parked=''
while true; do
  sleep "${QOE_GUARD_INTERVAL:-5}"
  pid=$(pgrep -n -f "$pattern") || continue
  bounds=$(osascript -l JavaScript -e "
ObjC.import('CoreGraphics');
const list = ObjC.deepUnwrap(ObjC.castRefToObject(\$.CGWindowListCopyWindowInfo(\$.kCGWindowListOptionAll, 0)));
const w = list.find(w => w.kCGWindowOwnerName === '$owner' && w.kCGWindowLayer === 0 && w.kCGWindowBounds.Height > 0);
w ? Math.round(w.kCGWindowBounds.X) + ' ' + Math.round(w.kCGWindowBounds.Width) : '';" 2> /dev/null)
  if [ -n "$bounds" ]; then
    x=${bounds% *} width=${bounds#* }
    if [ "$x" -lt 0 ] || [ "$width" -lt 400 ]; then
      [ -z "$parked" ] && echo "$(date '+%H:%M:%S') the window of $pid is off the screen or a thumbnail (x $x, width $width)" >> "$log"
      parked=1
    elif [ -n "$parked" ]; then
      echo "$(date '+%H:%M:%S') the window of $pid is back (x $x, width $width)" >> "$log"
      parked=''
    fi
  fi
  idle=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF / 1000000000); exit}')
  [ "${idle:-0}" -ge 60 ] || continue
  front=$(osascript -e 'tell application "System Events" to get unix id of first application process whose frontmost is true' 2> /dev/null)
  [ "$front" = "$pid" ] && continue
  osascript -e "tell application \"System Events\" to set frontmost of (first application process whose unix id is $pid) to true" > /dev/null 2>&1
  echo "$(date '+%H:%M:%S') raised $pid over $front (idle ${idle} s)" >> "$log"
done
