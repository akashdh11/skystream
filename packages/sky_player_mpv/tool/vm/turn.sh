#!/usr/bin/env bash
# One turn of our libmpv's rounds in the Ubuntu VM, from the Mac:
#
#   turn.sh LABEL STEP...
#   turn.sh first 'make jammy arm64' 'build arm64' 'check jammy arm64' 'fetch /srv/libmpv/jammy-arm64/out build/arm64'
#
# Each STEP is a call of linux.sh, in quotes; `make` and `update` get this package by themselves. 'fetch PATH LOCAL'
# brings a file or a folder of the VM here. The first step that fails ends the turn, unless it begins with `try`. The VM is
# started, and stopped again whatever happened, unless somebody had it running before. The step `picture` plays on the VM's
# desktop: for it the VM's user is signed in, if nobody is, by GDM's auto-login, whose configuration goes back at the end.
# The log is build/vm/LABEL.log.
set -uo pipefail
package=$(cd "$(dirname "$0")/../.." && pwd)
. "$package/../../tool/qoe/vm/vm_lib.sh"
VM='Ubuntu 26.04 ARM64' U=parallels
label=${1:?turn.sh LABEL STEP...}
shift
out=$package/build/vm
mkdir -p "$out"
log=$out/$label.log
: > "$log"
px() { vm_exec "$VM" "$@"; }

# Eight seconds, for the step `picture`.
[ -f "$out/film.mp4" ] || ffmpeg -v error -f lavfi -i testsrc2=size=1280x720:rate=30 -f lavfi -i sine=frequency=440 \
  -t 8 -c:v libx264 -pix_fmt yuv420p -c:a aac "$out/film.mp4" || exit 1

serve=$(mktemp -d "${TMPDIR:-/tmp}/libmpv-serve.XXXXXX")
cp "$package/tool/vm/linux.sh" "$serve/"
COPYFILE_DISABLE=1 tar --no-xattrs -czf "$serve/pkg.tgz" \
  -C "$package" tool lib/src/ffi/libmpv.dart LICENSE THIRD_PARTY_NOTICES.md -C "$out" film.mp4 || exit 1

# FILE, by its name in the served folder, to /srv/libmpv in the VM, and compared there. (prlctl exec takes the quotes off a
# `bash -c`: no command here may need any.)
send() {
  local try
  for try in 1 2 3 4 5; do
    px curl -sS -o "/srv/libmpv/$1" "http://$VM_BIND:8765/$1" 2>&1 | tail -1
    [ "$(px sha256sum "/srv/libmpv/$1" | cut -c1-64)" = "$(shasum -a 256 "$serve/$1" | cut -c1-64)" ] && return 0
    sleep 3
  done
  px ls -l "/srv/libmpv/$1"
  return 1
}

fetch() { # PATH LOCAL
  mkdir -p "$2"
  px tar -czf /srv/libmpv/fetch.tgz -C "$(dirname "$1")" "$(basename "$1")" || return 1
  px base64 /srv/libmpv/fetch.tgz | base64 -d | tar -xzf - -C "$2" || return 1
  px rm /srv/libmpv/fetch.tgz
}

for f in gdm-autologin gdm-restore in-session; do
  vm_guest render "$VM_HERE/ubuntu/$f.sh" "$serve/$f.sh" lf "USER=$U" || exit 1
done

# Somebody signed in to the VM's desktop, and its screen kept on: a compositor shows no pictures on one that is off.
autologin=''
sign_in() {
  local try
  if ! px pgrep -u "$U" gsd-media-keys > /dev/null 2>&1; then
    autologin=1
    for try in 1 2 3; do
      [ "$(px bash /srv/libmpv/gdm-autologin.sh 2>&1 | tail -1)" = autologin-on ] && break
      sleep 2
    done
    vm_wait 600 px pgrep -u "$U" gsd-media-keys || return 1
  fi
  # What root makes here is for root alone, /srv/libmpv too, so the user gets a copy to read. A stopped VM forgets /run.
  px install -m 644 /srv/libmpv/in-session.sh /run/libmpv-in-session.sh || return 1
  px sudo -u "$U" -H bash /run/libmpv-in-session.sh setsid -f gnome-session-inhibit --inhibit idle:suspend sleep 3607
}

python3 -I -m http.server 8765 --bind "$VM_BIND" --directory "$serve" > /dev/null 2>&1 &
server=$!
was=$(prlctl status "$VM" 2> /dev/null)
finish() {
  kill "$server" 2> /dev/null
  rm -f "$serve"/{linux,gdm-autologin,gdm-restore,in-session}.sh "$serve/pkg.tgz"
  rmdir "$serve"
  px pkill -f sleep.3607 > /dev/null 2>&1
  [ -z "$autologin" ] || vm_say "$log" "GDM's configuration is back: $(px bash /srv/libmpv/gdm-restore.sh 2>&1 | tail -1)"
  case $was in
    *running*) vm_say "$log" 'the VM ran before, so it stays on' ;;
    *)
      px fstrim / > /dev/null 2>&1
      px pkill -KILL -x prldnd > /dev/null 2>&1
      prlctl stop "$VM" < /dev/null > /dev/null 2>&1
      vm_say "$log" "$(prlctl status "$VM")"
      ;;
  esac
}
trap finish EXIT

vm_say "$log" "before: $was"
vm_start "$VM"
vm_wait 600 px true || { vm_say "$log" 'the VM did not answer'; exit 1; }
px systemctl stop apt-daily.timer apt-daily-upgrade.timer > /dev/null 2>&1
px mkdir -p /srv/libmpv || exit 1
for file in {linux,gdm-autologin,gdm-restore,in-session}.sh pkg.tgz; do
  send "$file" >> "$log" 2>&1 || { vm_say "$log" "$file did not arrive"; exit 1; }
done
for step in "$@"; do
  vm_say "$log" "== $step"
  read -r -a words <<< "$step"
  must=1
  if [ "${words[0]}" = try ]; then
    must=
    words=("${words[@]:1}")
  fi
  if [ "${words[0]}" = picture ] && ! sign_in; then
    vm_say "$log" "== $step: nobody could be signed in"
    [ -z "$must" ] && continue
    exit 1
  fi
  case ${words[0]} in
    fetch) fetch "${words[1]}" "${words[2]}" >> "$log" 2>&1 ;;
    make | update) px bash /srv/libmpv/linux.sh "${words[@]}" /srv/libmpv/pkg.tgz >> "$log" 2>&1 ;;
    *) px bash /srv/libmpv/linux.sh "${words[@]}" >> "$log" 2>&1 ;;
  esac
  rc=$?
  vm_say "$log" "== $step: exit $rc"
  [ $rc = 0 ] || [ -z "$must" ] || exit 1
done
