#!/usr/bin/env bash
# usage: tool/perf/at_1080p.sh --serial S -- COMMAND [ARG...]
#
# Runs COMMAND with the display of the Android device S at 1080p, the TV-low class's screen (D7): 1920 x 1080 at 320
# dpi, a pixel ratio of 2, at which the app lays out at the same 960 x 540 dp as at 4K (1D-13). It is for the TV
# emulator, Television_4K, whose own display is 3840 x 2160 at 640 dpi (plan 3B, Ruling 3B-26; tool/perf/README.md,
# "At 1080p").
#
#   - It sets `wm size 1920x1080` and `wm density 320`, then reads both back, and runs nothing, exiting 2, unless
#     `wm size` prints the line `Override size: 1920x1080` and `wm density` the line `Override density: 320`, each
#     matched whole once the CR that an older device's shell ends a line with is taken off. A display that is
#     1920 x 1080 at 320 dpi already prints no override line, and needs no wrapper.
#   - It runs COMMAND in the folder it is called from, with its stdin from /dev/null, as a background job that leads a
#     process group of its own (tool/perf/lib.sh), and exits with COMMAND's exit code. Once COMMAND has ended, what is
#     left of its group is ended too, as the device-log reader, an adb logcat, that `flutter drive` leaves running.
#   - The settings outlast the session, a reboot included, so an EXIT trap force-stops dev.akash.skystream.preview and
#     resets both, `wm size reset` then `wm density reset`, whatever ends the script once it has set the first: COMMAND's
#     end, a read-back that failed, Ctrl-C or a TERM. A signal stops COMMAND first, with its group: TERM, then KILL once
#     COMMAND has not ended within the grace. The trap begins with `set +e`: under `set -e`, macOS's bash 3.2 abandons
#     an EXIT trap at its first failing command, so a failed force-stop would skip both resets, and the next run, at
#     4K, would measure at 1080p (plan 3C, Ruling 3C-65). A call of the trap's that fails is said, with how to make it
#     by hand. A reset that fails after COMMAND succeeded makes the exit 3, since the display left at 1080p would have
#     the next run measure there (plan 3B, Ruling 3B-61); otherwise the exit code stays as it was.
#
# PERF_KILL_GRACE_S is how long, in whole seconds above 0, COMMAND's process group gets to end after TERM before it is
# sent KILL: 10 when unset or empty. It needs adb on PATH, and perl, which starts COMMAND in a process group of its own.
#
# It talks only to the device --serial names, and refuses one that `adb devices` does not list exactly once, ready.
#
# Exit code: COMMAND's once it has run, 128 and the signal's number when a signal ended it, or 130 after Ctrl-C and 143
# after a TERM sent to this script; 3 when COMMAND succeeded but a reset failed; 2, before COMMAND, when the command
# line, the environment, the tools or the device cannot be used, or the display did not read back at 1080p.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=lib.sh disable=SC1091 # shellcheck -x checks it with this script
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
perf_setup at_1080p 'usage: tool/perf/at_1080p.sh --serial S -- COMMAND [ARG...]'

serial=''
while [ $# -gt 0 ]; do
  case $1 in
    --serial)
      case ${2:-} in '' | -*) usage '--serial needs a value' ;; esac
      serial=$2
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -h | --help)
      perf_print_usage
      exit 0
      ;;
    *) usage "unknown argument: $1 (the command to run comes after --)" ;;
  esac
done
[ -n "$serial" ] || usage 'name the device with --serial: it never picks one itself'
[ $# -gt 0 ] || usage 'name the command to run after --'
perf_check_grace
for tool in adb perl; do
  command -v "$tool" > /dev/null || refuse "needs $tool on PATH"
done
# A search of PATH alone, as perl's exec makes: a shell function or builtin of this script's is no command to run.
type -P "$1" > /dev/null || usage "cannot find the command $1"

package=dev.akash.skystream.preview
# Every adb call names the device, and none reads the script's stdin.
dev_adb() { adb -s "$serial" "$@" < /dev/null; }
dev_shell() { dev_adb shell "$@" | tr -d '\r'; }
# TEXT's lines on one line, apart by " | ", each kept whole, for a message: a space at a line's end shows too.
one_line() { printf '%s\n' "${1:-nothing}" | awk 'NR > 1 { printf " | " } { printf "%s", $0 }'; }

perf_check_device "$serial"

command_pid=''
# cleanup CODE: CODE is the one the script is exiting with, which the trap hands in, since $? reads 0 once set +e
# has run, and a global status would be unset before COMMAND, under set -u, and still 0 after a TERM.
# shellcheck disable=SC2329 # the EXIT trap calls it
cleanup() {
  set +e
  trap '' INT TERM
  # Never unset, even were the trap to hand in nothing: set -u would end the trap here, before the resets.
  local code=${1:-} stopped size_reset density_reset
  if [ -n "$command_pid" ]; then perf_stop_group "$command_pid"; fi
  dev_adb shell am force-stop "$package" > /dev/null
  stopped=$?
  dev_adb shell wm size reset > /dev/null
  size_reset=$?
  dev_adb shell wm density reset > /dev/null
  density_reset=$?
  [ "$stopped" = 0 ] || say "could not stop $package"
  [ "$size_reset" = 0 ] || say "could not reset the display's size: run adb -s $serial shell wm size reset"
  [ "$density_reset" = 0 ] || say "could not reset its density: run adb -s $serial shell wm density reset"
  # A run that succeeded fails when it leaves the display at 1080p: the next run, at 4K, would measure at 1080p.
  if [ "$code" = 0 ] && { [ "$size_reset" != 0 ] || [ "$density_reset" != 0 ]; }; then exit 3; fi
}
trap 'cleanup "$?"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

dev_shell wm size 1920x1080 > /dev/null || refuse 'could not set the display to 1920x1080 (wm size)'
dev_shell wm density 320 > /dev/null || refuse 'could not set its density to 320 (wm density)'
size_said=$(dev_shell wm size) || size_said=''
density_said=$(dev_shell wm density) || density_said=''
wrong=''
grep -qxF 'Override size: 1920x1080' <<< "$size_said" ||
  wrong="wm size read \"$(one_line "$size_said")\", with no line \"Override size: 1920x1080\""
grep -qxF 'Override density: 320' <<< "$density_said" ||
  wrong="${wrong:+$wrong; }wm density read \"$(one_line "$density_said")\", with no line \"Override density: 320\""
[ -z "$wrong" ] || refuse "the display did not take the override, so nothing was run: $wrong"
say "the display reads back at 1920x1080 and density 320; running $1"

status=0
perf_start_group "$@"
command_pid=$!
wait "$command_pid" || status=$?
perf_end_group "$command_pid"
command_pid=''
exit "$status"
