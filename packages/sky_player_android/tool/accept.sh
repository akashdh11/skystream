#!/usr/bin/env bash
# Runs the device tests on one emulator or phone, with the test origin beside them:
#
#   QOE_PORT=18081 bash tool/accept.sh emulator-5554 [--file FILE] [--name TEXT]
#
#   --file FILE  one file of example/integration_test instead of the whole suite
#   --name TEXT  only the tests that have TEXT in their name
#   --groups A,B only these groups of the suite, as suite_test.dart names them
#   --apk APK    a build of one of these files, made before by `flutter build apk --debug -t integration_test/FILE`
#
# QOE_MEDIA names other test media than those in tool/qoe/media. Two runs side by side need two copies: each has its own
# live channel in there.
#
# QOE_LINKS_PORT is for tool/qoe/links.py, the links that aren't http. Without it that takes QOE_PORT + 2.
#
# It takes the device you name, up and running, and never starts or picks one.
# The servers are its own: on 127.0.0.1, which only an emulator can reach, and a
# phone through adb, with --apk only. The links that aren't http stay out of its
# reach: leave out the group "links" there. What the tests, the servers and the
# device said is in example/build/accept/SERIAL/.
set -euo pipefail

say() { echo "accept.sh: $*" >&2; }
usage() {
  sed -n '2,9p' "$0" >&2
  exit 2
}

serial='' file=suite_test.dart name='' groups='' apk=''
while [ $# -gt 0 ]; do
  case $1 in
    --file) file=${2:?--file needs a file}; shift 2 ;;
    --name) name=${2:?--name needs a text}; shift 2 ;;
    --groups) groups=${2:?--groups needs names}; shift 2 ;;
    --apk) apk=${2:?--apk needs a file}; shift 2 ;;
    -*) usage ;;
    *) [ -z "$serial" ] || usage; serial=$1; shift ;;
  esac
done
[ -n "$serial" ] || usage
[ -z "$apk" ] || { [ -f "$apk" ] && [ -z "$name" ]; } || { say "there is no $apk, or --name is given with it"; exit 2; }
# A phone has other apps. Any of them may write to the log what a test says here to have a command run, and ask the
# origin for something that a test then prints. So there only the app's own lines are read (run_built), and of these
# only what has a word that nobody but the app is told. Flutter's own way of running tests can do neither.
word=''
if [[ $serial != emulator-* ]]; then
  [ -n "$apk" ] || { say 'on a real phone only with --apk'; exit 2; }
  word="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n') "
fi

app=dev.akash.skyplayer.example
# The app's own folder on a phone's shared storage. From Android 11 on, which is asked for below, no other app can read it.
own=/sdcard/Android/data/$app/files
example=$(cd "$(dirname "$0")/../example" && pwd)
repo=$(cd "$example/../../.." && pwd)
port=${QOE_PORT:-}
[ -n "$port" ] || { say 'QOE_PORT is not set: which port may the test origin take?'; exit 2; }
links_port=${QOE_LINKS_PORT:-$((port + 2))}
[ -f "$example/integration_test/$file" ] || { say "there is no example/integration_test/$file"; exit 2; }
media=${QOE_MEDIA:-$repo/tool/qoe/media}
[ -d "$media" ] || { say "there is no test media: bash tool/qoe/mkmedia.sh \"$media\" makes it"; exit 2; }
# A file that the suite doesn't import would never run, and nobody would notice.
if [ "$file" = suite_test.dart ]; then
  for path in "$example"/integration_test/*_test.dart; do
    [ "${path##*/}" = "$file" ] || grep -q "^import '${path##*/}'" "$example/integration_test/$file" ||
      { say "integration_test/$file leaves out ${path##*/}"; exit 2; }
  done
fi

on_device() { adb -s "$serial" "$@" < /dev/null; }
ask() { on_device shell "$@" | tr -d '\r'; }
# With a name that the suite doesn't know, it would run nothing.
for group in ${groups//,/ }; do
  [ "$file" = suite_test.dart ] && grep -q "^    '$group': " "$example/integration_test/$file" ||
    { say "there is no group $group in integration_test/$file"; exit 2; }
done

state=$(on_device get-state 2>&1) || true
[ "$state" = device ] || { say "$serial isn't there: $state"; exit 2; }
# Before that, any app with the right to the storage could read what the system says there.
[ -z "$word" ] || [ "$(ask getprop ro.build.version.sdk)" -ge 30 ] || { say 'on a real phone only from Android 11 on'; exit 2; }
[ "$(ask getprop sys.boot_completed)" = 1 ] || { say "$serial hasn't finished booting"; exit 2; }
[ "$(ask settings get secure user_setup_complete)" = 1 ] || { say "$serial is still in its first-start setup"; exit 2; }

# The run hides the device's error dialogs. Whoever uses it next wants to see
# them again, however the run ends.
dialogs=$(ask settings get global hide_error_dialogs)
origin='' links='' logcat='' tests='' away=''
stop() {
  # Flutter needs a moment to end, and whoever stops a run twice must not cut this off.
  trap '' INT TERM HUP
  for pid in $tests $away $origin $links $logcat; do
    # The number of one that is over may be somebody else's by now.
    jobs -rp | grep -qx "$pid" || continue
    kill "$pid" 2> /dev/null || true
    wait "$pid" 2> /dev/null || true
  done
  if [[ $serial != emulator-* ]]; then
    on_device reverse --remove "tcp:$port" 2> /dev/null || true
    on_device shell rm -f "$own/sky-shell.txt" > /dev/null 2>&1 || true
  fi
  if [ "$dialogs" = null ]; then
    set -- delete global hide_error_dialogs
  else
    set -- put global hide_error_dialogs "$dialogs"
  fi
  # Ten seconds at most: a device that hangs may be why the run ends.
  perl -e 'alarm 10; exec @ARGV' adb -s "$serial" shell settings "$@" < /dev/null > /dev/null 2>&1 ||
    say "$serial still hides error dialogs: adb shell settings $* shows them again"
}
trap stop EXIT
trap 'exit 130' INT TERM

# A screen that sleeps draws nothing, and what lies on top of an app takes its
# focus. On a busy Mac that may be another app's "isn't responding".
on_device shell svc power stayon true
on_device shell input keyevent KEYCODE_WAKEUP
on_device shell wm dismiss-keyguard
on_device shell settings put global hide_error_dialogs 1
# Every step of Media3 in the device's log, for a test that fails once in ten rounds.
on_device shell setprop log.tag.SkyPlayer VERBOSE
# A run whose cable was pulled leaves its last answer here.
[ -z "$word" ] || on_device shell rm -f "$own/sky-shell.txt" > /dev/null 2>&1 || true
# Only an activity has a slash in its name, a dialog or the lock screen hasn't.
for _ in $(seq 30); do
  front=$(ask dumpsys window | sed -n 's/.*mCurrentFocus=//p')
  front=${front%%$'\n'*}
  [[ $front == */* ]] && break
  sleep 0.3
done
[[ $front == */* ]] || { say "$serial isn't ready, this is in front: ${front:-nothing}"; exit 2; }

out=$example/build/accept/$serial
mkdir -p "$out/shots"

# Shows what is new in tests.log. A test that says "SHOT name-number" waits for its picture, shots/name.png, and one
# that says "LEAVE how-seconds-number" to be taken off the screen and brought back, see leave.sh. One that says
# "SHELL number command LLEHS" waits for what the command says in the device's shell.
ran=' '
news() {
  local new shot trip id command
  new=$(cat <&3)
  [ -n "$new" ] || return 0
  printf '%s\n' "$new"
  for shot in $(sed -n 's/^.*SHOT '"$word"'\([a-z0-9_]*-[0-9]*\)[^0-9]*$/\1/p' <<< "$new"); do
    on_device exec-out screencap -p > "$out/shots/${shot%-*}.png" || true
    on_device shell setprop debug.sky.shot "$shot" || true
  done
  for trip in $(sed -n 's/^.*LEAVE '"$word"'\([a-z]*-[0-9]*-[0-9]*\)[^0-9]*$/\1/p' <<< "$new"); do
    # One trip after the other, but beside the rest: a test may ask for something while its app is away.
    [ -z "$away" ] || wait "$away" || true
    bash "$repo/packages/sky_player_android/tool/leave.sh" "$serial" "$trip" "$out" < /dev/null &
    away=$!
  done
  # It may ask twice, but must not get a key pressed twice.
  while read -r id command; do
    [ -n "$id" ] && [[ $ran != *" $id "* ]] || continue
    ran+="$id "
    # A phone has other apps, and they could read it there.
    if [ -z "$word" ]; then
      command="( $command ) > /data/local/tmp/sky-shell.txt 2>&1; chmod 644 /data/local/tmp/sky-shell.txt"
    else
      command="( $command ) > $own/sky-shell.txt 2>&1"
    fi
    on_device shell "$command; setprop debug.sky.shell $id" || true
  done < <(sed -n 's/^.*SHELL '"$word"'\([0-9]*\) \(.*\) LLEHS.*$/\1 \2/p' <<< "$new")
}

python3 "$repo/tool/qoe/server.py" "$media" "$port" --bind 127.0.0.1 --closed --log "$out/origin.csv" > "$out/origin.log" 2>&1 &
origin=$!
until grep -q '^serving' "$out/origin.log"; do
  kill -0 "$origin" 2> /dev/null || { say "the test origin didn't start on port $port:"; tail -3 "$out/origin.log" >&2; exit 1; }
  sleep 0.2
done
# It does nothing until a test asks for it.
python3 "$repo/tool/qoe/links.py" "$links_port" --emulator "$serial" > "$out/links.log" 2>&1 &
links=$!
until grep -q '^serving' "$out/links.log"; do
  kill -0 "$links" 2> /dev/null || { say "tool/qoe/links.py didn't start on port $links_port:"; tail -3 "$out/links.log" >&2; exit 1; }
  sleep 0.2
done

on_device logcat -c || true
# Not through on_device: $! would be the shell around adb, and adb would stay.
adb -s "$serial" logcat > "$out/logcat.txt" 2>&1 < /dev/null &
logcat=$!

# An emulator may come up without any network, and then every test says "connection failed" for half an hour. Its shell
# may reach the Mac while its apps have no network, so Android is asked as well. (Android 9 has no nc.) The one of Android
# 12's TV sees the emulator's Wi-Fi and doesn't join it by itself: it is told to.
if [[ $serial == emulator-* ]]; then
  for try in $(seq 20); do
    [ "$(ask 'ping -c 1 -W 2 10.0.2.2 > /dev/null 2>&1 && dumpsys connectivity 2> /dev/null | grep -q "Active default network: [0-9]" && echo reached')" != reached ] || break
    [ "$try" -lt 20 ] || { say "$serial has no network, so no test would reach the origin"; exit 2; }
    [ $((try % 5)) != 0 ] || on_device shell cmd wifi connect-network AndroidWifi open > /dev/null 2>&1 || true
    sleep "${ACCEPT_NET_WAIT_S:-2}"
  done
fi

# The tests ask for them (support/origin.dart, suite_test.dart).
on_device shell setprop debug.sky.port "$port"
case $serial in
  emulator-*) ;;
  # Not 127.0.0.1: the engine asks no DNS over HTTPS for that, and gets no next film ready from it.
  *) on_device reverse "tcp:$port" "tcp:$port" > /dev/null; on_device shell setprop debug.sky.host 0.0.0.0 ;;
esac
on_device shell setprop debug.sky.links "$links_port"
on_device shell setprop debug.sky.groups "'$groups'"

# What a build says is in the device's log only. It ends with its tests' last word, or when the app is gone.
run_built() {
  pipe=$out/flutter.pipe said='' alive='' heard='' gone=0
  # Not on EXIT: the bash of a Mac forgets that one in the background.
  trap 'put_away; exit 143' TERM
  on_device install -r "$apk" || return 1
  local ours=''
  if [[ $serial != emulator-* ]]; then
    ours=$(ask pm list packages -U "$app" | sed -n "s/^package:$app uid:\([0-9][0-9]*\).*/--uid=\1/p")
    [ -n "$ours" ] || { say "whose log lines are the app's? $serial doesn't say"; return 1; }
  fi
  rm -f "$pipe"
  mkfifo "$pipe"
  awk '{ print; fflush() } /All tests passed|Some tests failed/ { exit }' < "$pipe" &
  heard=$!
  adb -s "$serial" logcat -v raw -s flutter $ours < /dev/null > "$pipe" 2> /dev/null &
  said=$!
  on_device shell am start -W -n "$app/.MainActivity" ${word:+--es word "${word% }"}
  # Three times in a row: a slow device may fail to answer.
  while [ "$gone" -lt 3 ]; do
    sleep 4
    if [ -n "$(ask pidof "$app")" ]; then gone=0; else gone=$((gone + 1)); fi
  done && echo 'The app is gone. Some tests failed.' > "$pipe" &
  alive=$!
  wait "$heard"
  put_away
}
put_away() {
  kill $said $alive $heard 2> /dev/null
  rm -f "$pipe"
}

cd "$example"
: > "$out/tests.log"
exec 3< "$out/tests.log"
if [ -n "$apk" ]; then
  run_built > "$out/tests.log" 2>&1 &
else
  flutter test "integration_test/$file" -d "$serial" --reporter expanded \
    ${name:+--plain-name "$name"} > "$out/tests.log" 2>&1 &
fi
tests=$!
# Flutter finds the app through the device's log. When the connection breaks,
# that log ends, and Flutter would wait for ever.
while kill -0 "$tests" 2> /dev/null; do
  news
  kill -0 "$logcat" 2> /dev/null || { say "the connection to $serial broke. The logs are in $out"; exit 1; }
  sleep 1
done
status=0
wait "$tests" || status=$?
news
# Flutter ends with 0 too when something else stops it before the end.
if [ "$status" = 0 ] && ! grep -q 'All tests passed' "$out/tests.log"; then status=1; fi
[ "$status" = 0 ] || say "failed. The logs are in $out"
exit "$status"
