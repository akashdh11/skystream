#!/bin/bash
# Runs a command in @USER@'s GNOME session, with the session's environment: gsd-media-keys has DISPLAY and
# WAYLAND_DISPLAY, gnome-shell's own environment lacks them.
pid=$(pgrep -u @USER@ -f gsd-media-keys | head -1)
while IFS= read -r -d '' kv; do
  case "$kv" in
    DISPLAY=* | WAYLAND_DISPLAY=* | XDG_RUNTIME_DIR=* | DBUS_SESSION_BUS_ADDRESS=* | XDG_SESSION_TYPE=* | \
      XDG_CURRENT_DESKTOP=* | XAUTHORITY=* | XDG_DATA_DIRS=* | PATH=* | HOME=* | USER=* | LANG=* | \
      XDG_SESSION_DESKTOP=* | DESKTOP_SESSION=* | GNOME_SHELL_SESSION_MODE=*) export "$kv" ;;
  esac
done < "/proc/$pid/environ"
exec "$@"
