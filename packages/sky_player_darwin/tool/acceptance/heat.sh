#!/usr/bin/env bash
# What playing costs, on a Mac that does nothing else:
#
#   bash tool/acceptance/heat.sh prepare   # before: the films (about a gigabyte), a release build, three small tools
#   bash tool/acceptance/heat.sh run SET   # the run: builds nothing, needs nobody, and ends as soon as somebody comes
#   bash tool/acceptance/heat.sh clean     # the films and the tools go
#
# SET: 1080p, 2160p or channel, ours and AVPlayer alone in turns (25 minutes each); rest, a pause and a stop (10
# minutes); 1080i, television on mpv (6 minutes, with ATTENDED=1 and somebody there). The run needs QOE_PORT, a screen
# that is on and unlocked, and the Mac on its charger. SECS=20 makes it a short try. The table is example/build/heat/SET.md.
set -euo pipefail

say() { echo "heat.sh: $*" >&2; }
here=$(cd "$(dirname "$0")" && pwd)
example=$(cd "$here/../../example" && pwd)
repo=$(cd "$example/../../.." && pwd)
media=$repo/tool/qoe/media
films=$media/heat
out=$example/build/heat

prepare() {
  mkdir -p "$films" "$out"
  make() { [ -s "$films/$1" ] || { "${@:2}" "$films/part.${1##*.}" && mv "$films/part.${1##*.}" "$films/$1"; }; }
  local quiet=(ffmpeg -hide_banner -loglevel error -y)
  make 1080p.mp4 "${quiet[@]}" -t 350 -i "$media/prog.mp4" -map 0:v:0 -map 0:a:0 -c copy -movflags +faststart
  make 2160p_hevc.mp4 "${quiet[@]}" -stream_loop 1 -t 350 -i "$media/big4k.mp4" -map 0:v:0 -map 0:a:0? \
    -c:v hevc_videotoolbox -b:v 20M -tag:v hvc1 -g 48 -c:a copy -movflags +faststart
  make 1080i.ts "${quiet[@]}" -stream_loop 5 -t 350 -i "$media/accept/tv_1080i.ts" -map 0:v:0 -map 0:a:0? -c copy
  clang -O1 -o "$out/joules" "$here/joules.c"
  swiftc -O -o "$out/plain" "$here/plain.swift"
  swiftc -O -o "$out/mac" "$here/mac.swift"
  (cd "$example" && flutter build macos --release -t lib/heat.dart)
  # The next build of the example would lie over it.
  rm -rf "$out/app"
  mkdir "$out/app"
  cp -cR "$example"/build/macos/Build/Products/Release/*.app "$out/app/"
  git -C "$repo" describe --always --dirty > "$out/app/commit"
}

case ${1:-run} in
  prepare) prepare ;;
  clean) rm -rf "$films" "$out/joules" "$out/plain" "$out/mac" "$out/app" ;;
  run)
    [ -n "${QOE_PORT:-}" ] || { say 'QOE_PORT is not set: which port may the test origin take?'; exit 2; }
    for it in "$films/1080p.mp4" "$films/2160p_hevc.mp4" "$films/1080i.ts" "$out/joules" "$out/plain" "$out/mac" "$out/app"; do
      [ -e "$it" ] || { say "there is no $it: heat.sh prepare makes it"; exit 2; }
    done
    python3 "$repo/tool/qoe/server.py" "$media" "$QOE_PORT" --bind 127.0.0.1 > "$out/origin.log" 2>&1 &
    origin=$!
    run=''
    # Python closes the player's window when it is told to end.
    trap '{ kill $run && wait $run; } 2> /dev/null || true; kill "$origin" 2> /dev/null || true' EXIT
    trap 'exit 143' INT TERM
    sleep 1
    kill -0 "$origin" 2> /dev/null || { say "the origin didn't start: $(tail -1 "$out/origin.log")"; exit 2; }
    # The screen stays on for as long as this runs, and nothing wakes it that was off. In the background, for bash hears
    # nothing while it waits for something else.
    HEAT_COMMIT=$(cat "$out/app/commit") python3 -B "$here/heat.py" "$out" "http://127.0.0.1:$QOE_PORT" "${SECS:-120}" \
      "${2:-1080p}" &
    run=$!
    caffeinate -d -w "$run" &
    code=0
    wait "$run" || code=$?
    run=''
    exit "$code"
    ;;
  *) sed -n '2,11p' "$0" >&2; exit 2 ;;
esac
