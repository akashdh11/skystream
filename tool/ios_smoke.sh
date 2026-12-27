#!/usr/bin/env bash
# tool/ios_smoke.sh SIMULATOR SUITE…: the smoke suites on an iOS simulator, one
# after the other.
#
# Flutter's tool learns from the simulator's log where the app is to be reached.
# On a slow computer it may begin to read after the app has said so, and then it
# waits for ever (flutter/flutter#181771, mended after 3.50). So a suite that has
# been built and says nothing for five minutes is stopped, and begins again on a
# simulator that was restarted. A build says nothing until it is over, so it has
# six times as long. Where a suite hangs twice, the computer is at fault, and the
# rest isn't tried: this has to end before the job is cut off, for GitHub keeps no
# log of such a job. A suite with a red test gets no second try.
set -euo pipefail
cd "$(dirname "$0")/.."

simulator="$1"
shift
silence="${SMOKE_SILENCE_S:-300}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

# Gives 0 for a green suite, 1 for a red one and 2 for one that hangs.
run() {
  local suite shown result=0 size=0 now since=$SECONDS limit
  : > "$log"
  tail -n +1 -f "$log" &
  shown=$!
  flutter test --no-pub --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview "$1" -d "$simulator" > "$log" 2>&1 &
  suite=$!
  while kill -0 "$suite" 2> /dev/null; do
    sleep 1
    limit=$((silence * 6))
    if grep -q 'Xcode build done' "$log"; then limit=$silence; fi
    now=$(wc -c < "$log")
    if [ "$now" -ne "$size" ]; then
      size=$now
      since=$SECONDS
    elif [ $((SECONDS - since)) -ge "$limit" ]; then
      result=2
      kill "$suite"
      for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$suite" 2> /dev/null || break
        sleep 1
      done
      kill -9 "$suite" 2> /dev/null || true
      break
    fi
  done
  wait "$suite" 2> /dev/null || [ "$result" -eq 2 ] || result=1
  sleep 1 # for the last lines
  kill "$shown"
  wait "$shown" 2> /dev/null || true
  return "$result"
}

red=()
for suite in "$@"; do
  for try in 1 2; do
    echo "== $suite"
    result=0
    run "$suite" || result=$?
    if [ "$result" -ne 2 ]; then break; fi
    echo "It says nothing any more (try $try). $(uptime)"
    if [ "$try" -eq 2 ]; then
      echo "::error::$suite hung twice, so the rest wasn't tried. Red before it: ${red[*]:-none}"
      exit 1
    fi
    xcrun simctl shutdown "$simulator" || true
    xcrun simctl boot "$simulator"
    xcrun simctl bootstatus "$simulator" -b > /dev/null
  done
  if [ "$result" -ne 0 ]; then red+=("$suite"); fi
done
if [ "${#red[@]}" -gt 0 ]; then
  echo "Red suites: ${red[*]}"
  exit 1
fi
