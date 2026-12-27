#!/usr/bin/env bash
# PASSWORD | bash tool/qoe/vm/ubuntu-round.sh NAME SET
#
# A QoE round on the Ubuntu VM (P1 Part 5 research A, 3.16 and 5.3), from the Mac: the test tree as a tarball (which
# stops the round when a dart-defines.json is in it), the round's servers on 10.211.55.2 only, the VM started, the
# guest scripts fetched, the user signed in by GDM's auto-login when no session is up, the login keyring unlocked, the
# test copy set up under the test identity, the steps of SET run detached in the GNOME session (vm_steps.py), and the
# logs collected into build/qoe with a manifest for report.py; then, whatever happened, any trigger state undone, GDM's
# config put back, the test copy and the tools deleted, the disk trimmed, the VM stopped, the servers stopped and the
# disk compacted.
#
# The keyring's password comes on this script's stdin, piped in by the person running it, for example
#   security find-generic-password -w -s skystream-ubuntu-vm | bash tool/qoe/vm/ubuntu-round.sh NAME SET
# or typed at the prompt when stdin is a terminal. It is held in memory only, never written to a file, a log or a
# command's arguments, and reaches the VM on unlock-keyring.py's stdin. Without it the round doesn't start.
#
# SET: as windows-round.sh's, a step named again numbered as there, with the fixture and the fetched set served as
# there, and a tree with no build/compat/fetched.json starting no compat round; a coreloop step takes the set, served
# and passed as COMPAT_SET, only when the tree holds build/compat/fetched.json, as there. In build/qoe: NAME.log and
# NAME-STEP.log, NAME-manifest.json (report.py linux=build/qoe/NAME-manifest.json), NAME-round.txt, the app's own
# diagnostics as on Windows (NAME-diag-*, and NAME-POSITION-STEP-diag-* for each step whose diagnostics a clear of the
# identity kept, POSITION its 1-based place among SET's steps, each step that all, fresh, repeats or mpv expands to
# counted, Ruling 2I-52 (2); each clear's note in clears.txt said in NAME-round.txt, as on Windows), and under
# NAME-goldens/ what the golden steps left, each image at its path below the repository root: the masters that goldens
# drew, in goldens/ folders, and the images of each picture that differed in goldencheck, in failures/ folders.
#
# Defaults: QOE_UBU_VM ("Ubuntu 26.04 ARM64"), QOE_UBU_USER (parallels), QOE_UBU_UID (1000), QOE_UBU_FLUTTER
# (/home/parallels/flutter), QOE_UBU_APP_ID (dev.akash.skystream.cs3mvp), QOE_UBU_DISK
# (~/Parallels/Ubuntu 26.04 ARM64.pvm/harddisk1.hdd); vm_lib.sh's limits. An APP_ID other than
# dev.akash.skystream.<a-z0-9> starts nothing (exit 2): the run's clear deletes "$T/xdg/APP_ID".
set -uo pipefail

[ $# = 2 ] || {
  echo 'usage: PASSWORD | ubuntu-round.sh NAME SET' >&2
  exit 2
}
name=$1 set=$2
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
. "$here/vm_lib.sh"
# The Mac needs room for the tarball, the logs and the compaction (P1's rule: 15 GB before any device step).
qoe_disk_ok "$root" || exit 1
VM=${QOE_UBU_VM:-Ubuntu 26.04 ARM64}
U=${QOE_UBU_USER:-parallels} UID_=${QOE_UBU_UID:-1000}
# The SDK folder is a shallow clone of the Flutter tag the repository builds with (there is no linux-arm64 archive). Its
# name holds no version, so a move to another tag, in place, changes nothing here.
FLUTTER=${QOE_UBU_FLUTTER:-/home/$U/flutter} APPID=${QOE_UBU_APP_ID:-dev.akash.skystream.cs3mvp}
DISK=${QOE_UBU_DISK:-$HOME/Parallels/Ubuntu 26.04 ARM64.pvm/harddisk1.hdd}
T=/home/$U/skyqoe H=/home/$U/skyqoe-tools
# The run's clear deletes "$T/xdg/APPID" and the setup's sed writes it into linux/CMakeLists.txt: a test name, which
# leaves $T nowhere (Ruling 2K-42, I1).
vm_test_name "$APPID" '^dev\.akash\.skystream\.[a-z0-9]+$' QOE_UBU_APP_ID || exit 2
out=$root/build/qoe serve=$root/build/qoe/$name-serve
log=$out/$name-round.txt
GUEST=(setup.sh run.sh launch.sh in-session.sh gdm-autologin.sh gdm-restore.sh unlock-keyring.py qoe-ca.pem)

password=''
if [ -t 0 ]; then
  IFS= read -r -s -p 'Ubuntu keyring password: ' password
  echo
else
  IFS= read -r password || true
fi
if [ -z "$password" ]; then
  echo 'pipe the Ubuntu keyring password in (see the header): nothing was started' >&2
  exit 2
fi

mkdir -p "$out"
rm -rf "$serve"
mkdir -p "$serve"

px() { # a command on the VM as root, never reading this script's stdin
  vm_exec "$VM" "$@"
}

# Whether a coreloop step takes the fetched set, before anything asks the steps, as on Windows (vm_lib.sh).
vm_compat_set "$root"
steps=$(vm_guest steps "$set") || exit 2
kept=$(vm_guest kept "$set") || exit 2
cleared=$(vm_guest clears "$set") || exit 2
vm_tarball "$root" "$serve/qoe.tgz" 2>&1 | tee -a "$log"
[ -f "$serve/qoe.tgz" ] || exit 1
params=("T=$T" "H=$H" "USER=$U" "FLUTTER=$FLUTTER" "APPID=$APPID" "FILES=$VM_BIND:$VM_FILES")
vm_guest ubuntu-run "$set" "$serve/run.sh" "${params[@]}" || exit 2
for f in setup launch in-session gdm-autologin gdm-restore; do
  vm_guest render "$here/ubuntu/$f.sh" "$serve/$f.sh" lf "${params[@]}" || exit 2
done
cp "$here/ubuntu/unlock-keyring.py" "$serve/unlock-keyring.py"

started='' autologin=''
cleanup() {
  if [ -n "$started" ]; then
    vm_undo_triggers "$VM"
    px pkill -f "$T/skystream" > /dev/null 2>&1 || true
    # The app's own diagnostics, before the test copy goes: its log and its crash store say how a run ended
    # (plan 2A). The run's XDG_DATA_HOME holds the app's support folder, named by its application id.
    for f in app.1.log app.log crashes.jsonl; do
      px cat "$T/xdg/$APPID/diagnostics/$f" > "$out/$name-diag-$f" 2> /dev/null
      [ -s "$out/$name-diag-$f" ] || rm -f "$out/$name-diag-$f"
    done
    # Each cleared step's, which the run kept under the test copy before its clear (Ruling 2I-52 (2)), in a folder
    # named POSITION-STEP, the kept step's 1-based place among SET's steps, each step a part expands to counted, so a
    # set naming a step twice fetches each (Ruling 2K-21, M5).
    for k in $kept; do
      for f in app.1.log app.log crashes.jsonl; do
        px cat "$T/diag/$k/$f" > "$out/$name-$k-diag-$f" 2> /dev/null
        [ -s "$out/$name-$k-diag-$f" ] || rm -f "$out/$name-$k-diag-$f"
      done
    done
    # GDM's config goes back first: a VM stopped with auto-login on keeps it (2026-10-11). prlctl's job into the
    # guest failed here once (2026-10-23: "PrlJob_GetRetCode: Invalid argument"): tried three times at most, until
    # the script prints the auto-login lines left.
    if [ -n "$autologin" ]; then
      for try in 1 2 3; do
        said=$(px bash "$H/gdm-restore.sh" 2>&1 | tail -1)
        case "$said" in
          '' | *[!0-9]*) vm_say "$log" "gdm-restore, try $try: ${said:-nothing}" ;;
          *) break ;;
        esac
        sleep 2
      done
      vm_say "$log" "gdm-restore: $said"
    fi
    # The round's test CA out of the system's trust store again, and the store rebuilt without it.
    px rm -f /usr/local/share/ca-certificates/skystream-qoe.crt > /dev/null 2>&1
    vm_say "$log" "test CA removed: $(px update-ca-certificates --fresh 2>&1 | tail -1)"
    px rm -rf "$T" "$H" > /dev/null 2>&1
    vm_say "$log" "left: $(px ls "/home/$U" 2> /dev/null | grep -c skyqoe)"
    # Without a trim in the guest, the compaction gives nothing back. Of the guest's own disks alone (fstab's): -a asks
    # the Mac's shared folders too, and one that doesn't answer (its iCloud) held a round here for good (2026-12-23).
    vm_say "$log" "fstrim: $(px fstrim -Av 2>&1 | tail -2 | tr '\n' ' ')"
    # At the stop, Parallels' drag-and-drop helper outlives its SIGTERM, and GNOME 50's session waits 90 s for it.
    # Killed first, it is started again outside the session's unit, and the stop takes under 10 s (2026-12-21), not 95.
    px pkill -KILL -x prldnd > /dev/null 2>&1
    prlctl stop "$VM" < /dev/null > /dev/null 2>&1
  fi
  vm_stop_servers
  sleep 1
  vm_listening "$log"
  if [ -n "$started" ]; then
    vm_compact "$log" "$DISK"
  fi
  rm -rf "$serve" "$out/$name-tls"
}
trap cleanup EXIT

vm_serve_files "$root" "$serve" "$set" || exit 1
vm_serve "$root" "$serve" "$name" "$VM" || exit 1
vm_start "$VM"
started=1
if ! vm_wait "${QOE_VM_BOOT_LIMIT:-600}" px true; then
  vm_say "$log" 'the VM did not answer'
  exit 1
fi
vm_say "$log" 'VM up'
# Ubuntu's own updates wait for the next start: one in the middle of a round takes the processor and changes the
# libraries the steps run on. An update already running is left to end.
px systemctl stop apt-daily.timer apt-daily-upgrade.timer > /dev/null 2>&1
px sudo -u "$U" -H mkdir -p "$H"
for f in "${GUEST[@]}"; do
  for try in 1 2 3; do
    px sudo -u "$U" -H curl -s -o "$H/$f" "http://$VM_BIND:$VM_FILES/$f" > /dev/null 2>&1
    px test -s "$H/$f" && break
    sleep "$VM_POLL"
  done
done
px chmod 755 "$H/setup.sh" "$H/run.sh" "$H/launch.sh" "$H/in-session.sh" "$H/gdm-autologin.sh" "$H/gdm-restore.sh"
# GDM's auto-login only when nobody is signed in: a restart would end the owner's own session (2026-10-04).
if px pgrep -u "$U" gsd-media-keys > /dev/null 2>&1; then
  vm_say "$log" "a session of $U is up: GDM is left alone"
else
  # prlctl's job into the guest failed here once (2026-10-24: "PrlJob_GetResult: Invalid argument", then no
  # session): tried three times at most, until GDM says it signs the user in.
  for try in 1 2 3; do
    said=$(px bash "$H/gdm-autologin.sh" 2>&1 | tail -1)
    [ "$said" = autologin-on ] && break
    vm_say "$log" "auto-login, try $try: ${said:-nothing}"
    sleep 2
  done
  vm_say "$log" "auto-login: $said"
  autologin=1
  if ! vm_wait "${QOE_VM_BOOT_LIMIT:-600}" px pgrep -u "$U" gsd-media-keys; then
    vm_say "$log" "no session of $U"
    exit 1
  fi
fi
# The password, on stdin alone (vm_exec_in).
unlocked=$(vm_exec_in "$password"$'\n' "$VM" sudo -u "$U" -H \
  env "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$UID_/bus" python3 "$H/unlock-keyring.py" 2>&1 | tail -1)
password=''
vm_say "$log" "keyring: $unlocked"
px sudo -u "$U" -H bash "$H/setup.sh" > /dev/null 2>&1
if ! vm_wait "${QOE_VM_SETUP_LIMIT:-3600}" px test -f "$T/setup.txt"; then
  vm_say "$log" 'the setup did not finish'
  exit 1
fi
vm_say "$log" "setup: $(px cat "$T/setup.txt" "$T/appid.txt" "$T/hash.txt" 2> /dev/null | tr '\n' ' ')"
# The tls13-only row's test CA (P2 Part 1, R9), in the system's trust store for this round only: the cleanup removes it.
px cp "$H/qoe-ca.pem" /usr/local/share/ca-certificates/skystream-qoe.crt > /dev/null 2>&1
vm_say "$log" "test CA added: $(px update-ca-certificates 2>&1 | tail -1)"
# prlctl's job into the guest can do nothing (P2 Part 2's before, 2026-10-23: no row run): the launch is tried again,
# three times at most, until the run's started.txt appears, as Windows' is. The run writes it first, so a launch
# that did start is never launched again.
launched='' refused=''
for try in 1 2 3; do
  screen=$(px bash "$H/launch.sh" 2> /dev/null | sed -n 's/^launched, //p')
  for _ in $(seq 12); do
    case $(px cat "$T/started.txt" 2> /dev/null) in
      *'not the test identity'*) refused=1 && break 2 ;;
      *started*) launched=1 && break 2 ;;
    esac
    sleep "$VM_POLL"
  done
  vm_say "$log" "launch $try left no started.txt; launching again"
done
# The run stopped at its identity guard (vm_steps.py), as Windows' does: no launch gets further (Ruling 2K-42, m4).
if [ -n "$refused" ]; then
  vm_say "$log" 'the run stopped at its guard: not the test identity'
  exit 1
fi
if [ -z "$launched" ]; then
  vm_say "$log" 'the run never started'
  exit 1
fi
vm_say "$log" "run started${screen:+, $screen}"
began=$(date +%s) step='' since=$began
until px test -f "$T/done.txt" > /dev/null 2>&1; do
  sleep "$VM_POLL"
  now=$(date +%s)
  current=$(px cat "$T/progress.txt" 2> /dev/null | tr -d ' ' | head -1)
  if [ "$current" != "$step" ]; then
    step=$current since=$now
  fi
  if [ $((now - since)) -ge "${QOE_VM_STEP_LIMIT:-5400}" ] || [ $((now - began)) -ge "${QOE_VM_LIMIT:-28800}" ]; then
    vm_say "$log" "stopped: $step ran $((now - since)) s, the round $((now - began)) s"
    break
  fi
done
vm_say "$log" "run done after $((($(date +%s) - began) / 60)) min"
# What each clear of the identity's support folder came to, as on Windows (vm_steps.py; Rulings 2K-21, M1, and 2K-42,
# m2).
want=$(printf '%s' "$cleared" | LC_ALL=C grep -c .)
[ "$want" = 0 ] || vm_clears "$log" "$want" px cat "$T/clears.txt"
status=0
while IFS='|' read -r s dir file kind only skip; do
  rc=$(vm_read_log px cat "$T/$s.log" | vm_collect "$root" "$name" linux "$s" "$only" "$skip" "$kind")
  [ "$rc" = 0 ] || status=1
  vm_say "$log" "$s: exit $rc, $(grep -c 'QOE {' "$out/$(vm_log_name "$name" "$s")") QOE lines"
done <<< "$steps"
# What the golden steps left, back for review, when SET names one: found by the step's kind, which a numbered repeat
# keeps (Ruling 2K-42, m6). prlctl's cat is a text path, so the guest's run packed it after each such step
# (vm_steps.py), from the test copy's root, every package's folders into one transfer: a tar in base64 in
# $T/goldens.b64, their PNG count in $T/goldens.count, and the tar's byte size and sha256 in $T/goldens.sum. All three
# are read, three reads at most, as vm_read_log reads a log again, until the decoded tar has the guest's size and
# sha256, tar lists it with no error, and it names the guest's count of PNGs: tar names a member from its header before
# it reads its data, so a read cut inside the last image still names every image (Ruling 2J-55). Then it is unpacked
# under build/qoe/NAME-goldens/, an earlier round's images cleared first, each image at its path below the repository
# root (git ignores build/), and an unpack that fails keeps nothing. Nothing goes into the tree: copying drawn masters
# there is a step of its own, after a look at them (README.md). Still not the guest's after three reads, nothing is kept, the line says what was off, and the
# round fails.
if printf '%s\n' "$steps" | cut -d '|' -f 4 | grep -qx goldens; then
  shots=$out/$name-goldens part=$out/$name-goldens.b64 arch=$out/$name-goldens.tar
  want='' sum='' size=0 hash='' listed=1 got=0
  rm -rf "$shots"
  for try in 1 2 3; do
    want=$(px cat "$T/goldens.count" 2> /dev/null | LC_ALL=C tr -dc '0-9')
    sum=$(px cat "$T/goldens.sum" 2> /dev/null | LC_ALL=C tr -s ' \t\r\n' ' ' | sed 's/^ //; s/ $//')
    px cat "$T/goldens.b64" > "$part" 2> /dev/null
    base64 --decode < "$part" > "$arch" 2> /dev/null
    size=$(LC_ALL=C wc -c < "$arch" | LC_ALL=C tr -dc '0-9')
    hash=$(shasum -a 256 < "$arch" | cut -d ' ' -f 1)
    # An empty tar is the guest's nothing drawn, which tar has nothing to list in.
    if [ "$size" = 0 ]; then names='' listed=0; else names=$(tar -tf "$arch" 2> /dev/null); listed=$?; fi
    got=$(printf '%s' "$names" | LC_ALL=C grep -c '\.png$')
    [ -n "$want" ] && [ "$sum" = "$size $hash" ] && [ "$listed" = 0 ] && [ "$got" = "$want" ] && break
    [ "$try" = 3 ] || sleep "$VM_POLL"
  done
  if [ -n "$want" ] && [ "$sum" = "$size $hash" ] && [ "$listed" = 0 ] && [ "$got" = "$want" ]; then
    mkdir -p "$shots"
    if [ "$got" = 0 ] || tar -xf "$arch" -C "$shots" 2> /dev/null; then
      vm_say "$log" "goldens: $got images in build/qoe/$name-goldens"
    else
      rm -rf "$shots"
      vm_say "$log" 'goldens: tar could not unpack the transfer; none kept'
      status=1
    fi
  else
    # What was off: the PNGs named, the bytes, the sha256 and tar's listing, each against the guest's.
    expected=${sum%% *} matched=differs listing=failed
    [ "${sum#* }" = "$hash" ] && matched=matches
    [ "$listed" = 0 ] && listing=ok
    vm_say "$log" "goldens: after 3 reads the transfer is not the guest's: $got of ${want:-?} images, $size of \
${expected:-?} bytes, sha256 $matched, tar $listing; none kept"
    status=1
  fi
  rm -f "$part" "$arch"
fi
python3 -B "$root/tool/qoe/report.py" "linux=$out/$name-manifest.json" 2> /dev/null | grep -E '^\| ' |
  grep -v -e 'not run' -e '| — |$' | head -60
exit "$status"
