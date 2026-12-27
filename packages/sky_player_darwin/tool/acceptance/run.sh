#!/usr/bin/env bash
# Runs the device tests, with the test origin beside them, and prints one line
# for each of NP-00's scenarios:
#
#   QOE_PORT=18881 bash tool/acceptance/run.sh DEVICE [--build | --built] [--only NAMES]
#
#   DEVICE        macos, macos-intel (the same app under Rosetta), or the number
#                 of a simulator that is up
#   --build       only builds the app; --built only runs the one that is there.
#                 The two Macs share one build, and so do all simulators
#   --only NAMES  `live`, or `live,hls`: these files of tests and not all of them
#
# Every file of tests runs in a fresh start of the app. What the tests and the
# origin said, the table and the pictures of the screen are in
# example/build/acceptance/DEVICE/.
set -euo pipefail

say() { echo "run.sh: $*" >&2; }
usage() {
  sed -n '2,15p' "$0" >&2
  exit 2
}

device='' only='' builds=1 runs=1
while [ $# -gt 0 ]; do
  case $1 in
    --build) runs=0; shift ;;
    --built) builds=0; shift ;;
    --only) only=${2:?--only needs names}; shift 2 ;;
    -*) usage ;;
    *) [ -z "$device" ] || usage; device=$1; shift ;;
  esac
done
[ -n "$device" ] && [ "$builds$runs" != 00 ] || usage

here=$(cd "$(dirname "$0")" && pwd)
example=$(cd "$here/../../example" && pwd)
repo=$(cd "$example/../../.." && pwd)
port=${QOE_PORT:-}
media=$repo/tool/qoe/media
suite=integration_test/suite_test.dart
[ -n "$port" ] || { say 'QOE_PORT is not set: which port may the test origin take?'; exit 2; }
[ -d "$media/accept" ] || { say 'there is no test media: tool/qoe/mkmedia.sh and tool/qoe/mkaccept.sh make it'; exit 2; }
[ -d "$media/formats" ] || { say 'there are no films for formats_test.dart: tool/acceptance/formats.sh makes them'; exit 2; }
cd "$example"
# A file that the suite doesn't import would never run, and nobody would notice.
for path in integration_test/*_test.dart; do
  [ "$path" = "$suite" ] || grep -q "^import '${path##*/}'" "$suite" || { say "$suite leaves out ${path##*/}"; exit 2; }
done

# An app that is asked for a name it doesn't know says nothing, and is waited for.
known=$(sed -n "s/^  '\(.*\)': .*\.main,$/\1/p" "$suite" | paste -sd, -)
IFS=, read -ra names <<< "$only"
for name in ${names[@]+"${names[@]}"}; do
  [[ ",$known," == *",$name,"* ]] || { say "there is no \"$name\" among the tests: $known"; exit 2; }
done

defines=(--dart-define=QOE_PORT="$port")
case $device in
  macos | macos-intel)
    # Flutter builds for the Mac's own processor alone unless it is told.
    build=(env FLUTTER_XCODE_ARCHS='arm64 x86_64' FLUTTER_XCODE_ONLY_ACTIVE_ARCH=NO flutter build macos)
    app=build/macos/Build/Products/Debug/sky_player_darwin_example.app
    ;;
  *)
    build=(env FLUTTER_XCODE_ARCHS=arm64 flutter build ios --simulator)
    app=build/ios/iphonesimulator/Runner.app
    defines+=(--dart-define=HOST=true)
    ;;
esac
if [ $builds = 1 ]; then
  "${build[@]}" --debug -t "$suite" "${defines[@]}"
  [ $runs = 1 ] || exit 0
fi
[ -d "$app" ] || { say "there is no $app: build it first"; exit 2; }

out=$example/build/acceptance/$device
rm -rf "$out"
mkdir -p "$out"
python3 "$repo/tool/qoe/server.py" "$media" "$port" --bind 127.0.0.1 > "$out/origin.log" 2>&1 &
origin=$!
run=''
# table.py closes the app when it is told to end.
trap '{ kill $run && wait $run; } 2> /dev/null || true; kill "$origin" 2> /dev/null || true' EXIT
trap 'exit 130' INT TERM
sleep 1
kill -0 "$origin" 2> /dev/null || { say "the origin didn't start: $(tail -1 "$out/origin.log")"; exit 2; }

[ -n "$only" ] || only=$known
# In the background, for bash hears nothing while it waits for something else.
python3 "$here/table.py" "$device" "$example/$app" "$out" "$only" &
run=$!
code=0
wait "$run" || code=$?
run=''
exit "$code"
