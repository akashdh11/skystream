#!/usr/bin/env bash
# round.sh weston|mutter LIBMPV_SO_2 FILM OUT_DIR: starts this Ubuntu's own compositor as a window of the desktop in the
# environment (WAYLAND_DISPLAY for weston, DISPLAY for mutter), without a graphics card, and plays the film in it with
# play.py. OUT_DIR gets the pictures and the logs.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$4"
out="$(cd "$4" && pwd)"
XDG_RUNTIME_DIR="$(mktemp -d)"
export XDG_RUNTIME_DIR XDG_PICTURES_DIR="$out" LIBGL_ALWAYS_SOFTWARE=1 GSETTINGS_BACKEND=memory
play=(env -u DISPLAY -u XAUTHORITY python3 -I "$here/play.py" "$2" "$3" "$out")
case "$1" in
  weston)
    weston --backend=wayland-backend.so --use-pixman --width=1280 --height=720 --shell=kiosk-shell.so --no-config \
      --idle-time=0 --debug --socket=round --log="$out/weston.log" > "$out/weston.txt" 2>&1 &
    trap "kill $!" EXIT
    for _ in {1..50}; do
      [[ ! -S "$XDG_RUNTIME_DIR/round" ]] || break
      sleep 0.2
    done
    WAYLAND_DISPLAY=round "${play[@]}" weston-screenshooter
    ;;
  mutter)
    # It starts the player itself and ends with it.
    env -u WAYLAND_DISPLAY MUTTER_DEBUG_DUMMY_MODE_SPECS=1280x720 \
      dbus-run-session -- mutter --wayland --nested --no-x11 -- "${play[@]}" 2> "$out/mutter.log"
    ;;
  *)
    echo "usage: $0 weston|mutter LIBMPV_SO_2 FILM OUT_DIR" >&2
    exit 2
    ;;
esac
ls "$out"
