#!/usr/bin/env bash
# leave.sh SERIAL HOW-SECONDS-ID OUT: takes the example app off the screen and brings it back, for a device test.
# `accept.sh` calls it for each line "LEAVE home-15-1234" that a test writes (`leaveApp` in support/device.dart).
#
#   home     Home, and back as by a tap on the app's icon
#   recents  the list of apps, and back out of it
#   sleep    the screen goes dark, as with a TV's standby, and is switched on again
#   trim     Home, and Android wants the memory of what lies in the background
#   big      no way out: brings it back from picture-in-picture
#
# What the device looked like meanwhile is in OUT/away/: the memory at the end of the time away, and whether Android
# had frozen the app.
set -uo pipefail
serial=$1 trip=$2 out=$3/away
app=dev.akash.skyplayer.example
IFS=- read -r how seconds id <<< "$trip"
mkdir -p "$out"

ask() { adb -s "$serial" shell "$@" < /dev/null | tr -d '\r'; }
# What the system itself has written down. Asked about this one activity, Android would ask the app, and hold the lock that
# the app's way out needs: it stood still for five seconds then, and the film with it.
is_stopped() {
  ask dumpsys activity -a activities |
    awk -v app="$app/.MainActivity" '/ Hist +#/ { ours = index($0, app) } ours && /tate=STOPPED/ { yes = 1 } END { exit !yes }'
}
in_front() { ask dumpsys window | sed -n 's/.*mCurrentFocus=//p' | head -1; }
note() { echo "$(date +%T) $*" >> "$out/$trip.txt"; }

case $how in
  home | trim) ask input keyevent KEYCODE_HOME ;;
  recents) ask input keyevent KEYCODE_APP_SWITCH ;;
  sleep) ask input keyevent KEYCODE_SLEEP ;;
  big) ;;
  *) echo "leave.sh: $how is no way out" >&2; exit 2 ;;
esac
note "left by $how"
# A slow device needs seconds for the way out. Whoever is back before Android has stopped the app was never away.
[[ $how == recents || $how == big ]] || for _ in $(seq 30); do
  is_stopped && { note "is away"; break; }
  sleep 0.2
done
began=$SECONDS
if [ "$how" = trim ]; then
  sleep 1
  note "$(ask cmd activity send-trim-memory $app BACKGROUND)"
fi
[ "$seconds" -gt 5 ] && sleep $((seconds - 3 - (SECONDS - began)))
pid=$(ask pidof $app)
note "$(ask dumpsys power | grep -m1 mWakefulness=)"
note "frozen: $(ask cat "/sys/fs/cgroup/uid_*/pid_$pid/cgroup.freeze" 2> /dev/null | head -1)"
note "$(ask dumpsys activity processes $app | grep -m1 -o 'curProcState=[0-9]*')"
[ "$seconds" -gt 5 ] && note "$(ask dumpsys meminfo $app | grep -m1 'TOTAL PSS')"
left=$((seconds - (SECONDS - began)))
[ "$left" -gt 0 ] && sleep "$left"

note "back after $((SECONDS - began)) s"
case $how in
  sleep) ask input keyevent KEYCODE_WAKEUP; ask wm dismiss-keyguard ;;
  recents)
    # On a slow device the list takes its time. Until it is there "back" goes to the app, and closes it.
    for _ in $(seq 20); do
      [[ $(in_front) == *$app* ]] || { ask input keyevent KEYCODE_BACK; break; }
      sleep 0.5
    done ;;
  *) ask am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n $app/.MainActivity > /dev/null ;;
esac
sleep 1
front=$(in_front)
note "in front: $front"
# Out of the list of apps Android may lead somewhere else than to the last one.
[[ $front == *$app* ]] || {
  ask am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n $app/.MainActivity > /dev/null
  note "brought back by hand"
}
