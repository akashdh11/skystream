#!/usr/bin/env bash
# usage: tool/perf/home_cached.sh --serial S [--out F] [--trace]
# F is build/perf/home_cached.perf.json unless --out names another.
#
# startup.home_cached_ms (spec §7, Home showing cached content; plan 3E, Ruling 3E-22): from the process's start, as
# Android records it, to the rasterized frame that first shows Home's saved rows, the median of five cold launches of
# the app itself on the Android device S. A step of its own, as `memory_tour.sh --target` is: run_android.sh's suites'
# loop leaves its suite out, and that run never calls this (I7). Its folder is judged with
# tool/perf/require/home_cached.txt.
#
#   - The folder of F is the step's: it writes a fresh run.json there, in integer milliseconds, unless
#     PERF_RUN_STARTED_MS is set (then another script owns the folder and its run.json), and it deletes F and the trace
#     there first. A new run.json makes every older results file beside it stale, so a step that writes its own refuses
#     a folder that holds anything but run.json, F and the trace: give it a folder of its own.
#   - It clears the preview app's data (pm clear) when the app is installed, then drives
#     integration_test/perf/home_cached_test.dart once, as
#     a profile build of the preview flavor through test_driver/perf_driver.dart, with --no-dds and
#     --keep-app-running, in a process group of its own. The suite installs HomeSteps' package, chooses it for Home,
#     loads Home's feed, checks the snapshot the feed saves of it, and leaves the package, the choice and the snapshot
#     in place. The flag keeps the install: without it flutter drive uninstalls the app as the drive ends, and the
#     second of two such drives emptied the install (Ruling 3D-45; 1J Ruling F4). Then it stops the app the drive
#     left running.
#   - Then it builds the app's own profile build of the preview flavor, after the drive, whose build of the suite goes
#     to the same APK, and installs it over the suite's with `adb install -r`, which keeps the app's data: the same
#     build type, made from debug and signed with the debug key (android/app/build.gradle.kts).
#   - Then the cold start's warm-up launch, kept up 10 s after its lines so that ART can record a profile, and the
#     speed-profile compile, as run_android.sh's cold start makes them.
#   - Then five launches, each from a force-stop after PERF_COLD_SETTLE_S, with `am start -W`, logcat cleared first,
#     each waited for until the app has logged its `Home cached: +<n> ms` line and its `Startup:` line, looking every
#     half second for up to 30 s, then 1 s more. The median of their n goes into F as
#     {"name": "startup", "metrics": {"home_cached_ms": <median>}}, which compare.dart reads as
#     startup.home_cached_ms. A launch with no Home cached line or no Startup: line within 30 s fails the step, and no
#     F is written; so does an `am start` that exits non-zero, says `Error:`, or answers a `Status:` other than ok, at
#     once.
#   - With --trace, one more cold launch, under a Perfetto system trace (sched, freq, gfx, view, am and dalvik, 20 s),
#     which starts 2 s before the launch. The trace is pulled beside F as home_cached_launch.perfetto-trace, then
#     removed from the device. Perfetto's service runs by default from Android 11; on 9 and 10, run
#     `adb shell setprop persist.traced.enable 1` first.
#   - However it ends, once it has touched the app it stops it and clears its data again (pm clear), so a later step
#     starts with no provider chosen. Every adb call names the preview package alone, dev.akash.skystream.preview.
#   - Whether the app is installed is asked of `pm list packages` before each clear, never read from what pm clear says:
#     on a fresh boot it isn't, and pm clear of it says Failed (plan 3E, Ruling 3E-69). A package that isn't installed
#     has no data to clear, at the start or at the end. A device whose answer holds a line that names no package can't
#     say, and that fails the clear as a pm clear that fails does.
#   - Each drive, build and trace runs as a background job that leads a process group of its own (tool/perf/lib.sh), and
#     what is left of the group is ended once the step has ended.
#
# Ctrl-C, or a TERM, ends the step at once: the drive, build or trace in progress is stopped with its process group,
# then the app is stopped and its data cleared.
#
# PERF_KILL_GRACE_S is how long, in whole seconds above 0, a process group gets to end after TERM before it is sent
# KILL: 10 when unset or empty. PERF_COLD_SETTLE_S is how long, in whole seconds above 0, the device gets to settle
# before each launch: 5 when unset or empty. Both are checked before the device is called. It needs perl on PATH, which
# starts each step in a process group of its own, and python3 or perl for the clock.
#
# It talks only to the device --serial names. It runs from the repository root, wherever it is called from; a relative
# F is taken from the caller's folder.
#
# Exit code: 0 when F was written, with --trace the trace pulled, and the app's data cleared at the end, or the app
# found not installed then; 1 when a step failed, or the app's data could not be cleared at the end; 2 when the command
# line, the environment, the tools or the device cannot be used.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=lib.sh disable=SC1091 # shellcheck -x checks it with this script
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
perf_setup home_cached 'usage: tool/perf/home_cached.sh --serial S [--out F] [--trace]
F is build/perf/home_cached.perf.json unless --out names another.'

serial='' out='' trace=false
while [ $# -gt 0 ]; do
  case $1 in
    --serial | --out)
      case ${2:-} in '' | --*) usage "$1 needs a value" ;; esac
      case $1 in
        --serial) serial=$2 ;;
        --out) out=$2 ;;
      esac
      shift 2
      ;;
    --trace)
      trace=true
      shift
      ;;
    -h | --help)
      perf_print_usage
      exit 0
      ;;
    *) usage "unknown argument: $1" ;;
  esac
done
[ -n "$serial" ] || usage 'name the device with --serial: the step never picks one itself'
case $serial in -*) usage "not a serial: $serial" ;; esac
perf_check_grace
cold_settle_s=${PERF_COLD_SETTLE_S:-5}
perf_check_seconds PERF_COLD_SETTLE_S "$cold_settle_s"

package=dev.akash.skystream.preview
activity=$package/dev.akash.skystream.MainActivity
suite=integration_test/perf/home_cached_test.dart
apk=build/app/outputs/flutter-apk/app-preview-profile.apk
on_device=/data/misc/perfetto-traces/home_cached_launch.perfetto-trace
trace_name=home_cached_launch.perfetto-trace

root=$(cd "$(dirname "$0")/../.." && pwd)
case $out in
  '') out=$root/build/perf/home_cached.perf.json ;;
  /*) ;;
  *) out=$PWD/$out ;;
esac
out_dir=$(dirname "$out")
# A step that writes its own run.json makes every older results file in the folder stale, so it takes only a folder of
# its own: absent, or holding nothing but what a run of it leaves.
if [ -z "${PERF_RUN_STARTED_MS:-}" ] && [ -d "$out_dir" ]; then
  for entry in "$out_dir"/* "$out_dir"/.[!.]* "$out_dir"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    case ${entry##*/} in
      run.json | "${out##*/}" | "$trace_name") ;;
      *)
        refuse "$out_dir holds ${entry##*/}, which is not this run's: the step writes a new run.json beside its out\
 file, which would make that stale. Give --out a folder of its own, such as build/perf-home-cached/"
        ;;
    esac
  done
fi
cd "$root"

for tool in adb flutter; do
  command -v "$tool" > /dev/null || refuse "needs $tool on PATH"
done
command -v perl > /dev/null || refuse 'needs perl on PATH, to start each step in a process group of its own'
perf_check_device "$serial"

mkdir -p "$out_dir"
rm -f "$out" "$out_dir/$trace_name"
if [ -z "${PERF_RUN_STARTED_MS:-}" ]; then
  started_ms=$(perf_now_ms) || exit 2
  printf '{"startedAtMs": %s}\n' "$started_ms" > "$out_dir/run.json"
fi

stop_app() { adb -s "$serial" shell am force-stop "$package" < /dev/null > /dev/null; }

# clear_data: pm clear of the preview app, when it is installed. It asks `pm list packages` first (Ruling 3E-69): its
# filter lists every package whose name holds the preview's, so only a line that is package:<package> exactly is the
# app, and an answer with a line that names no package can't say, which fails the clear. A package that isn't installed
# has no data, and pm clear of it says Failed, as on a fresh boot: clear_skipped says it was not installed. An older
# device's shell ends lines with CR LF, and may exit 0 whatever pm said, so only "Success" is a clear; clear_failure
# says why it was not.
clear_skipped=false
clear_data() {
  local listed line said status=0 installed=false
  clear_skipped=false
  listed=$(adb -s "$serial" shell pm list packages "$package" < /dev/null 2>&1 | tr -d '\r') || status=$?
  if [ "$status" != 0 ]; then
    clear_failure="pm list packages $package exited $status: $(printf '%s' "${listed:-no output}" | paste -sd ' ' -)"
    return 1
  fi
  while IFS= read -r line; do
    case $line in
      "package:$package") installed=true ;;
      package:* | '') ;;
      *)
        clear_failure="pm list packages $package said: $(printf '%s' "$listed" | paste -sd ' ' -)"
        return 1
        ;;
    esac
  done <<< "$listed"
  if ! $installed; then
    clear_skipped=true
    return 0
  fi
  said=$(adb -s "$serial" shell pm clear "$package" < /dev/null 2>&1 | tr -d '\r' | paste -sd ' ' -) || status=$?
  [ "$status" = 0 ] && [ "$said" = Success ] && return 0
  if [ "$status" = 0 ]; then
    clear_failure="pm clear of $package said: ${said:-nothing}"
  else
    clear_failure="pm clear of $package exited $status: ${said:-no output}"
  fi
  return 1
}

# The step in progress, when it is a drive, a build or the trace, is a background job, so a trap runs as soon as a
# signal interrupts the `wait` for it: bash runs a trap only once a foreground command has ended. The way out stops the
# step's process group, then, once the app's data has been touched, the app, and clears its data.
touched=false step_group=''
# shellcheck disable=SC2329 # the EXIT trap calls it
cleanup() {
  local status=$?
  trap '' INT TERM
  set +e
  if [ -n "$step_group" ]; then perf_stop_group "$step_group"; fi
  if $touched; then
    stop_app 2> /dev/null
    if clear_data; then
      if $clear_skipped; then
        say "$package isn't installed, so it has no data to clear"
      else
        say "cleared $package's data, so no later step starts with a provider chosen"
      fi
    else
      say "FAILED: $clear_failure, so a later step would start with HomeSteps' provider chosen"
      [ "$status" != 0 ] || status=1
    fi
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# fail REASON: the step failed. The way out stops the app and clears its data.
fail() {
  say "FAILED: $1"
  exit 1
}

# run_step CMD...: runs CMD as a background job that leads a process group of its own, waits for it, then ends what it
# left in its group. step_status is CMD's exit status.
run_step() {
  step_status=0
  perf_start_group "$@"
  step_group=$!
  wait "$step_group" || step_status=$?
  perf_end_group "$step_group"
  step_group=''
}

# clear_log: clears the device's logcat before a launch, so that an earlier launch's lines can't pass for this one's.
clear_log() { adb -s "$serial" logcat -c < /dev/null; }

# wait_for_lines AFTER: waits for the launch's `Home cached:` line and its `Startup:` line, looking every half second
# for up to 30 s, then waits AFTER seconds more; launch_log holds the log both were found in. Fails, with
# missing_lines naming what never came, when either has not come.
wait_for_lines() {
  local after=$1 looks=0 deadline=$((SECONDS + 30)) log
  while :; do
    log=$(adb -s "$serial" logcat -d -s flutter < /dev/null 2> /dev/null | tr -d '\r') || log=''
    missing_lines=''
    case $log in *'Home cached: +'*) ;; *) missing_lines='Home cached:' ;; esac
    case $log in *'Startup: '*) ;; *) missing_lines="${missing_lines:+$missing_lines and }Startup:" ;; esac
    [ -n "$missing_lines" ] || break
    [ "$looks" -lt 60 ] && [ "$SECONDS" -lt "$deadline" ] || return 1
    sleep 0.5
    looks=$((looks + 1))
  done
  launch_log=$log
  sleep "$after"
}

# missing_said: what the wait that failed says of the lines that never came.
missing_said() {
  case $missing_lines in
    'Home cached:') echo 'the app logged no Home cached: line within 30 s' ;;
    'Startup:') echo 'the app logged no Startup: line within 30 s, so its start-up did not complete' ;;
    *) echo 'the app logged neither its Home cached: line nor its Startup: line within 30 s' ;;
  esac
}

# launch WHAT AFTER: one launch of the app as a person makes it: logcat cleared, the app force-stopped, `am start -W`,
# and the wait for its lines, then AFTER seconds more (wait_for_lines). launch_failure says why it failed, after WHAT,
# or is empty. An `am start` that exits non-zero, says `Error:`, or answers a `Status:` other than ok fails the launch
# at once: `am start` exits 0 whatever it said, and an activity that never started would otherwise read, 30 s later, as
# a launch with no lines.
launch() {
  local what=$1 after=$2 said said_status=0 line error='' status=''
  launch_failure=''
  if ! clear_log; then
    launch_failure="$what: logcat could not be cleared, so an earlier launch's lines could pass for this one's"
  elif ! stop_app; then
    launch_failure="$what: $package could not be stopped before it"
  else
    said=$(adb -s "$serial" shell am start -W -n "$activity" < /dev/null 2>&1 | tr -d '\r') || said_status=$?
    while IFS= read -r line; do
      case $line in
        Error:*) [ -n "$error" ] || error=$line ;;
        Status:*) [ -n "$status" ] || status=$line ;;
      esac
    done <<< "$said"
    if [ "$said_status" != 0 ]; then
      launch_failure="$what: am start exited $said_status: $(printf '%s' "${said:-no output}" | paste -sd ' ' -)"
    elif [ -n "$error" ]; then
      launch_failure="$what: am start said: $error"
    elif [ "$status" != 'Status: ok' ]; then
      launch_failure="$what: am start said: $(printf '%s' "${status:-${said:-nothing}}" | paste -sd ' ' -)"
    elif ! wait_for_lines "$after"; then
      launch_failure="$what: $(missing_said)"
    fi
  fi
}

# home_cached_ms: the n of the launch's `Home cached: +<n> ms` line, in the log its wait found it in.
home_cached_ms() {
  local found
  found=$(printf '%s\n' "$launch_log" | sed -n 's/.*Home cached: +\([0-9][0-9]*\) ms.*/\1/p')
  printf '%s' "${found%%$'\n'*}"
}

touched=true
say "clearing $package's data, then driving $suite once"
clear_data || fail "$clear_failure"
if $clear_skipped; then say "$package isn't installed, so it has no data to clear"; fi
run_step flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
  -d "$serial" --driver test_driver/perf_driver.dart --target "$suite"
[ "$step_status" = 0 ] || fail "the drive of $suite exited $step_status"
stop_app || fail "$package could not be stopped after the drive"

say "building the app's own profile build, and installing it over the suite's, its data kept"
run_step flutter build apk --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
[ "$step_status" = 0 ] || fail "the build exited $step_status"
installed_status=0
installed=$(adb -s "$serial" install -r "$apk" < /dev/null 2>&1 | tr -d '\r') || installed_status=$?
if [ "$installed_status" != 0 ] || ! printf '%s\n' "$installed" | grep -qx Success; then
  fail "adb install -r $apk exited $installed_status: $(printf '%s' "${installed:-no output}" | paste -sd ' ' -)"
fi

say 'the warm-up launch, kept up 10 s after its lines, and the speed-profile compile'
launch 'the warm-up launch' 10
[ -z "$launch_failure" ] || fail "$launch_failure"
stop_app || true
compiled=$(adb -s "$serial" shell cmd package compile -m speed-profile -f "$package" < /dev/null 2>&1 |
  tr -d '\r' | paste -sd ' ' -) || true
[ "$compiled" = Success ] || fail "the speed-profile compile said: ${compiled:-nothing}"

values=()
for k in 1 2 3 4 5; do
  # A person's cold start begins on a settled device, not in the previous launch's teardown.
  stop_app || true
  sleep "$cold_settle_s"
  launch "launch $k of 5" 1
  [ -z "$launch_failure" ] || fail "$launch_failure"
  ms=$(home_cached_ms)
  [ -n "$ms" ] || fail "launch $k of 5: its Home cached line held no time in milliseconds"
  say "launch $k of 5: Home cached after $ms ms"
  values+=("$ms")
done
median=$(printf '%s\n' "${values[@]}" | sort -n | sed -n 3p)
say "the median: $median ms, of ${values[*]} ms"
printf '{"name": "startup", "metrics": {"home_cached_ms": %s}}\n' "$median" > "$out"
say "wrote $out"

if $trace; then
  say "one more launch, under a Perfetto trace pulled to $out_dir/$trace_name"
  stop_app || true
  sleep "$cold_settle_s"
  perf_start_group adb -s "$serial" shell perfetto -o "$on_device" -t 20s sched freq gfx view am dalvik
  step_group=$!
  # Perfetto starts its data sources in about a second: the launch comes 2 s into the trace's 20.
  sleep 2
  launch 'the traced launch' 1
  [ -z "$launch_failure" ] || fail "$launch_failure"
  traced_status=0
  wait "$step_group" || traced_status=$?
  perf_end_group "$step_group"
  step_group=''
  [ "$traced_status" = 0 ] || fail "perfetto exited $traced_status"
  adb -s "$serial" pull "$on_device" "$out_dir/$trace_name" < /dev/null > /dev/null 2>&1 ||
    fail "the trace could not be pulled from $on_device"
  adb -s "$serial" shell rm -f "$on_device" < /dev/null > /dev/null 2>&1 ||
    say "could not remove $on_device from the device"
fi
exit 0
