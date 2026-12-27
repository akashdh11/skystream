#!/usr/bin/env bash
# bash tool/qoe/vm/windows-round.sh NAME SET
#
# A QoE round on the Windows VM (P1 Part 5 research A, 3.16 and 5.3), from the Mac: the test tree as a tarball (which
# stops the round when a dart-defines.json is in it), the round's servers on 10.211.55.2 only, the VM started, the
# guest scripts fetched, the test copy set up under an identity of its own, the steps of SET run hidden in the user's
# session (vm_steps.py), the logs collected into build/qoe with a manifest for report.py; then, whatever happened, any
# trigger state undone, the test copy deleted with cmd's rmdir (never Remove-Item), the pub cache scanned, the
# identity's data and the fetched scripts deleted, the VM stopped, the servers stopped and the disk compacted.
#
# SET: all, or steps joined with commas (main, fresh, repeats, torrent, smoke, triggers, profile; and these, which all
# leaves out: extensions, cloudstream, coreloop, compat and library, the JS pool's, the CloudStream runtime's, the core
# loop's, the compatibility suite's and Library's device tests, and downloads, catalog and apptests, the real app's
# downloads, the catalogs' host tests and the app's that need the guest's own system; the golden steps are Ubuntu's, and
# this script refuses them), or rows:ROW+ROW, those rows once more. A step named again is numbered, as rows are:
# coreloop2. Each step a part expands to counts as one of SET's steps. SkyStream's own test fixture, which the
# cloudstream, coreloop and compat steps' suites install, is served beside the guest's files; for compat, the fetched
# set too, build/compat whole, as compat/, and a tree with no build/compat/fetched.json starts no compat round (dart run
# tool/compat/fetch.dart fetch writes it). For coreloop the set is served too, and passed as COMPAT_SET, only when the
# tree holds build/compat/fetched.json (vm_lib.sh's vm_compat_set): its seventh case plays the set's real title, and
# without it the core loop runs as before and prints that case's skip. In build/qoe: NAME.log (the main run) and
# NAME-STEP.log, NAME-manifest.json (report.py windows=build/qoe/NAME-manifest.json), NAME-round.txt, this script's own
# lines, and NAME-diag-app.1.log, NAME-diag-app.log and NAME-diag-crashes.jsonl, the app's own diagnostics, fetched
# before the cleanup. The run clears the identity's support folder before a coreloop or library step and before the
# first app step after a coreloop, keeping what its diagnostics held first (vm_steps.py, Ruling 2I-52 (2)): those come
# back beside them, as NAME-POSITION-STEP-diag-FILE, POSITION the kept step's 1-based place among SET's steps, each step
# that all, fresh, repeats or mpv expands to counted. After each clear the run notes in clears.txt whether the folder
# went, and NAME-round.txt says each note, one that left it as "the clear before STEP left its folder", and how many
# came when fewer than SET's clears.
#
# Defaults: QOE_WIN_VM ("Windows 11"), QOE_WIN_HOME (C:\Users\akash), QOE_WIN_FLUTTER (its flutter-x64), QOE_WIN_JAVA
# (its jdk21-x64), QOE_WIN_EXE (skystream_qoetest), QOE_WIN_COMPANY (dev.akash.skystream.cs3qoe), QOE_WIN_DISK
# (~/Parallels/Windows 11.pvm/harddisk.hdd); vm_lib.sh's limits. An EXE other than skystream_<a-z0-9>, or a COMPANY
# other than dev.akash.skystream.<a-z0-9>, or one the tree's windows/CMakeLists.txt or windows/runner/Runner.rc holds,
# starts nothing (exit 2): the clears and the cleanup stop that exe and delete that company's folders.
set -uo pipefail

[ $# = 2 ] || {
  echo 'usage: windows-round.sh NAME SET' >&2
  exit 2
}
name=$1 set=$2
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
. "$here/vm_lib.sh"
# This VM's own ports on the Mac, so a round on the Ubuntu VM can run beside it (vm_lib.sh).
vm_ports 8767 18083 18084 18444
# The Mac needs room for the tarball, the logs and the compaction (P1's rule: 15 GB before any device step).
qoe_disk_ok "$root" || exit 1
VM=${QOE_WIN_VM:-Windows 11}
W=${QOE_WIN_HOME:-'C:\Users\akash'}
FLUTTER=${QOE_WIN_FLUTTER:-$W'\flutter-x64'} JAVA=${QOE_WIN_JAVA:-$W'\jdk21-x64'}
EXE=${QOE_WIN_EXE:-skystream_qoetest} COMPANY=${QOE_WIN_COMPANY:-dev.akash.skystream.cs3qoe}
DISK=${QOE_WIN_DISK:-$HOME/Parallels/Windows 11.pvm/harddisk.hdd}
T=$W'\skyqoe'
# The clears and the cleanup delete %APPDATA%\COMPANY's folders and stop EXE.exe, and the run's guards look for each in
# a file the setup rewrites: each must be a test name the tree's own file never holds (Ruling 2K-42, I1).
vm_test_name "$COMPANY" '^dev\.akash\.skystream\.[a-z0-9]+$' QOE_WIN_COMPANY "$root" windows/runner/Runner.rc || exit 2
vm_test_name "$EXE" '^skystream_[a-z0-9]+$' QOE_WIN_EXE "$root" windows/CMakeLists.txt || exit 2
out=$root/build/qoe serve=$root/build/qoe/$name-serve
log=$out/$name-round.txt
GUEST=(qoe-setup.cmd qoe-run.cmd qoe-cleanup.cmd qoe-final.cmd qoe-cache-scan.ps1 qoe-ca.pem)
mkdir -p "$out"
rm -rf "$serve"
mkdir -p "$serve"

px() { # a command on the VM as SYSTEM, never reading this script's stdin
  vm_exec "$VM" "$@"
}

# Whether a coreloop step takes the fetched set, before anything asks the steps: what the round serves and what the
# guest's run passes both read it (vm_lib.sh).
vm_compat_set "$root"
steps=$(vm_guest steps "$set") || exit 2
kept=$(vm_guest kept "$set") || exit 2
cleared=$(vm_guest clears "$set") || exit 2
vm_tarball "$root" "$serve/qoe.tgz" 2>&1 | tee -a "$log"
[ -f "$serve/qoe.tgz" ] || exit 1
params=("T=$T" "HOME=$W" "FLUTTER=$FLUTTER" "JAVA=$JAVA" "EXE=$EXE" "COMPANY=$COMPANY" "FILES=$VM_BIND:$VM_FILES")
vm_guest windows-run "$set" "$serve/qoe-run.cmd" "${params[@]}" || exit 2
for f in setup cleanup final; do
  vm_guest render "$here/windows/$f.cmd" "$serve/qoe-$f.cmd" crlf "${params[@]}" || exit 2
done
vm_guest render "$here/windows/cache-scan.ps1" "$serve/qoe-cache-scan.ps1" crlf "${params[@]}" || exit 2

started=''
cleanup() {
  if [ -n "$started" ]; then
    vm_undo_triggers "$VM"
    px cmd /c taskkill /F /T /IM dart.exe > /dev/null 2>&1 || true
    # The app's own diagnostics, before the identity's data goes: its log and its crash store say how a run ended
    # (plan 2A: a round lost its app after the warm-up, and nothing kept why).
    for f in app.1.log app.log crashes.jsonl; do
      px cmd /c type "$W\\AppData\\Roaming\\$COMPANY\\SkyStream Preview\\diagnostics\\$f" > "$out/$name-diag-$f" 2> /dev/null
      [ -s "$out/$name-diag-$f" ] || rm -f "$out/$name-diag-$f"
    done
    # Each cleared step's, which the run kept under the round's folder before its clear (Ruling 2I-52 (2)), in a folder
    # named POSITION-STEP, the kept step's 1-based place among SET's steps, each step a part expands to counted, so a
    # set naming a step twice fetches each (Ruling 2K-21, M5).
    for k in $kept; do
      for f in app.1.log app.log crashes.jsonl; do
        px cmd /c type "$T\\diag\\$k\\$f" > "$out/$name-$k-diag-$f" 2> /dev/null
        [ -s "$out/$name-$k-diag-$f" ] || rm -f "$out/$name-$k-diag-$f"
      done
    done
    # The round's test CA out of the machine's roots, by its name: any a stopped round left goes with it.
    vm_say "$log" "test CA removed: $(px certutil -delstore Root "SkyStream QoE test CA" > /dev/null 2>&1 && echo yes || echo no)"
    px --current-user cmd /c "$W\\qoe-cleanup.cmd" > /dev/null 2>&1
    vm_say "$log" "cleanup: $(px cmd /c type "$W\\qoe-cleanup.txt" 2> /dev/null | LC_ALL=C tr -d '\r')"
    vm_say "$log" "pub cache: $(px powershell -NoProfile -ExecutionPolicy Bypass -File "$W\\qoe-cache-scan.ps1" \
      2> /dev/null | LC_ALL=C tr -d '\r' | head -3 | tr '\n' ' ')"
    px --current-user cmd /c "$W\\qoe-final.cmd" > /dev/null 2>&1
    # One file a call: chained deletes over prlctl did nothing (2026-10-10).
    for f in "${GUEST[@]}" qoe-cleanup.txt; do
      px cmd /c del /q "$W\\$f" > /dev/null 2>&1
    done
    left=$(px cmd /c dir /b "$W" 2> /dev/null | LC_ALL=C tr -d '\r' | LC_ALL=C grep -i qoe)
    # A delete that didn't take (qoe-cache-scan.ps1, 2026-10-21) gets one more; only the round's own files.
    for f in $left; do
      case " ${GUEST[*]} qoe-cleanup.txt " in *" $f "*) px cmd /c del /q "$W\\$f" > /dev/null 2>&1 ;; esac
    done
    [ -z "$left" ] || left=$(px cmd /c dir /b "$W" 2> /dev/null | LC_ALL=C tr -d '\r' | LC_ALL=C grep -i qoe)
    vm_say "$log" "left named qoe in the home: $(printf '%s' "$left" | LC_ALL=C grep -c .)${left:+ ($(echo $left))}"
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
if ! vm_wait "${QOE_VM_BOOT_LIMIT:-600}" px cmd /c ver; then
  vm_say "$log" 'the VM did not answer'
  exit 1
fi
vm_say "$log" 'VM up'
# Windows' own updates and the Store's and Edge's are held by the VM's settings (README.md), not by the round, as
# Ubuntu's are: they start at the sign-in, before a round could stop them. A VM without the settings is only named.
case $(px reg query 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' /v NoAutoUpdate 2> /dev/null) in
  *0x1*) ;;
  *) vm_say "$log" 'this Windows updates itself: it may be slow, or restart, in the middle of the round (README.md)' ;;
esac
# The user's session first: right after a boot a launch as the user can do nothing, silently (the setup's, P2 Part 1's
# re-read: a 29-minute wait on setup.txt; the run's, 2026-10-16).
if ! vm_wait "${QOE_VM_BOOT_LIMIT:-600}" px --current-user cmd /c echo ok; then
  vm_say "$log" 'no user session'
  exit 1
fi
for f in "${GUEST[@]}"; do
  for try in 1 2 3; do
    px --current-user curl.exe -s -o "$W\\$f" "http://$VM_BIND:$VM_FILES/$f" > /dev/null 2>&1
    px cmd /c if exist "$W\\$f" echo ok 2> /dev/null | grep -q ok && break
    sleep "$VM_POLL"
  done
done
# prlctl's jobs into the guest sometimes do nothing (P2 Part 1's re-reads and A/B: no skyqoe folder, the round waiting
# on setup.txt): the setup's launch is tried again, three times at most, until its folder appears, as the run's is. The
# setup makes that folder first, so a launch that did start is never launched again.
for try in 1 2 3; do
  px --current-user cmd /c "$W\\qoe-setup.cmd" > /dev/null 2>&1
  sleep "$VM_POLL"
  px cmd /c if exist "$T" echo ok 2> /dev/null | grep -q ok && break
  vm_say "$log" "setup launch $try left no $T; launching again"
done
if ! vm_wait "${QOE_VM_SETUP_LIMIT:-3600}" px cmd /c type "$T\\setup.txt"; then
  vm_say "$log" 'the setup did not finish'
  exit 1
fi
vm_say "$log" "setup: $(px cmd /c type "$T\\setup.txt" "$T\\ident.txt" "$T\\hash.txt" 2> /dev/null |
  LC_ALL=C tr -d '\r' | grep -v -e '^$' -e CertUtil | tr '\n' ' ')"
# The tls13-only row's test CA (P2 Part 1, R9), in the machine's roots for this round only: the cleanup removes it.
vm_say "$log" "test CA added: $(px certutil -addstore -f Root "$W\\qoe-ca.pem" > /dev/null 2>&1 && echo yes || echo no)"
# Right after a boot the user's session may not be there yet, and a launch then does nothing, silently (a 95-minute
# wait for nothing, 2026-10-16): wait for the session, then for the run's own started.txt, before waiting on it.
if ! vm_wait "${QOE_VM_BOOT_LIMIT:-600}" px --current-user cmd /c echo ok; then
  vm_say "$log" 'no user session'
  exit 1
fi
launched='' refused=''
for try in 1 2 3; do
  px --current-user powershell -NoProfile -Command \
    "Start-Process -WindowStyle Hidden -FilePath cmd.exe -ArgumentList '/c $W\\qoe-run.cmd'" > /dev/null 2>&1
  for _ in $(seq 12); do
    case $(px cmd /c type "$T\\started.txt" 2> /dev/null) in
      *'not the test identity'*) refused=1 && break 2 ;;
      *started*) launched=1 && break 2 ;;
    esac
    sleep "$VM_POLL"
  done
  vm_say "$log" "launch $try left no started.txt; launching again"
done
# The run stopped at one of its identity guards (vm_steps.py), which writes started only once both let it: no launch
# gets further (Ruling 2K-42, m4).
if [ -n "$refused" ]; then
  vm_say "$log" 'the run stopped at its guard: not the test identity'
  exit 1
fi
if [ -z "$launched" ]; then
  vm_say "$log" 'the run never started'
  exit 1
fi
vm_say "$log" 'run started'
began=$(date +%s) step='' since=$began
until px cmd /c type "$T\\done.txt" > /dev/null 2>&1; do
  sleep "$VM_POLL"
  now=$(date +%s)
  current=$(px cmd /c type "$T\\progress.txt" 2> /dev/null | LC_ALL=C tr -d '\r ' | head -1)
  if [ "$current" != "$step" ]; then
    step=$current since=$now
  fi
  if [ $((now - since)) -ge "${QOE_VM_STEP_LIMIT:-5400}" ] || [ $((now - began)) -ge "${QOE_VM_LIMIT:-28800}" ]; then
    vm_say "$log" "stopped: $step ran $((now - since)) s, the round $((now - began)) s"
    break
  fi
done
vm_say "$log" "run done after $((($(date +%s) - began) / 60)) min"
# What each clear of the identity's support folder came to, a line each, a folder left said as such, read again while
# short of SET's clears, and a read still short said too (vm_steps.py; Rulings 2K-21, M1, and 2K-42, m2). A set with no
# clear has no clears.txt, and reads none.
want=$(printf '%s' "$cleared" | LC_ALL=C grep -c .)
[ "$want" = 0 ] || vm_clears "$log" "$want" px cmd /c type "$T\\clears.txt"
status=0
while IFS='|' read -r s dir file kind only skip; do
  rc=$(vm_read_log px cmd /c type "$T\\$s.log" |
    vm_collect "$root" "$name" windows "$s" "$only" "$skip" "$kind")
  [ "$rc" = 0 ] || status=1
  vm_say "$log" "$s: exit $rc, $(LC_ALL=C grep -c 'QOE {' "$out/$(vm_log_name "$name" "$s")") QOE lines"
done <<< "$steps"
python3 -B "$root/tool/qoe/report.py" "windows=$out/$name-manifest.json" 2> /dev/null | grep -E '^\| ' |
  grep -v -e 'not run' -e '| — |$' | head -60
exit "$status"
