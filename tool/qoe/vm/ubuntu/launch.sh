#!/bin/bash
# Starts the round's run.sh detached in @USER@'s GNOME session (run as root), and returns at once. The session is kept
# from going idle while it runs: GNOME blanks and locks the screen after five idle minutes, and on the Mac's battery
# suspends the VM after fifteen.
#
# Before it the screen gets the size of a small laptop's. Parallels' helper in the session keeps it as large as the VM's
# window on the Mac: 1024 x 768 in one that nobody has touched, and there the player rightly takes no picture larger
# than 480 lines, so that every row that waits for a better quality fails (2026-12-27). Without the helper it stays.
session() { sudo -u @USER@ -H @H@/in-session.sh "$@" 2> /dev/null; }
pkill -u @USER@ -x prlcc
modes=$(session gdctl show --modes)
monitor=$(grep -om1 'Monitor [^ ]*' <<< "$modes") mode=$(grep -om1 '1920x1200@[0-9.]*' <<< "$modes")
[ -z "$mode" ] || session gdctl set --logical-monitor --primary --monitor "${monitor#Monitor }" --mode "$mode" > /dev/null
sudo -u @USER@ -H @H@/in-session.sh setsid -f gnome-session-inhibit --inhibit idle:suspend \
  --reason 'a test round runs' @H@/run.sh > /dev/null 2>&1 < /dev/null
echo "launched, screen ${mode:-as it was}"
