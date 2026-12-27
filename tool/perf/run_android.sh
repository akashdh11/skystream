#!/usr/bin/env bash
# usage: tool/perf/run_android.sh SERIAL
#
# Runs the perf suites, the start-up traces, the cold start, the memory tour and search60 on the Android device SERIAL,
# and leaves their results in build/perf/ for tool/perf/compare.dart. The perf workflow (.github/workflows/perf.yml)
# and the device procedure (tool/perf/README.md) both use it.
#
#   - It clears build/perf/, then writes build/perf/run.json, {"startedAtMs": <ms>}, once, before the first suite,
#     and exports the same value as PERF_RUN_STARTED_MS, so that memory_tour.sh and search60.sh leave run.json alone.
#     compare.dart takes a results file last modified before that time for stale, so a run.json written again
#     between suites would make every earlier suite stale.
#   - It drives each integration_test/perf/*_test.dart but every memory_*_test.dart, which memory_tour.sh drives (the
#     tour, and with --target the other memory suites, which this run leaves out; plan 3B, Ruling 3B-26),
#     search60_test.dart, which search60.sh drives (plan 2K, Task 2K-13), and home_cached_test.dart, which
#     home_cached.sh drives, a step of its own that this run never takes (plan 3E, I7), as a profile build of the
#     preview flavor through test_driver/perf_driver.dart. Every drive passes --no-dds, since
#     an Android device can't reach DDS on the host (1J Ruling F2), and --keep-app-running: without it the drive
#     uninstalls, as it ends, an app id it worked out before the build, which on a fresh tree or after
#     `flutter clean` is the production dev.akash.skystream (1J Ruling F4). A suite that calls traceAction( gets
#     --endless-trace-buffer too (1J Ruling F5), which takes effect on the desktop only: on Android, MainActivity's
#     FlutterFragment never applies the engine flags flutter_tools sends in the launch intent. There the hold's trace
#     stays whole because the suite records only the streams its summary reads (tool/perf/README.md, "The suites").
#     After each drive it force-stops dev.akash.skystream.preview.
#   - Then it takes three start-up traces of the app itself, each a `flutter run --trace-startup` of a profile build
#     of the preview flavor. flutter run installs the APK before every run, even an unchanged one. Each trace's
#     build/start_up_info.json, removed before the trace so that an older one can't pass for it, is copied into
#     build/perf/:
#       1. as start_up_info_after_update.json: the first launch after the app is installed over the suites' data;
#       2. as start_up_info_first_install.json: the first launch after `pm clear` of the preview app on SERIAL, which
#          wipes its data. A pm clear that fails skips this trace;
#       3. as start_up_info.json: once more. It is engine entry to the first frame after a same-build reinstall: hot
#          files, uncompiled code, not comparable with the cold start.
#   - Then the cold start that spec §7's budget means: a person's launch of the installed app, to the first frame on
#     screen. One warm-up launch, kept up 10 s after its `Startup:` line so that ART can record a profile, is
#     followed by a speed-profile compile, which gives the app the compiled code a long-installed app has. It applies
#     because the profile build is not debuggable (android/app/build.gradle.kts, 1J-7 Ruling C3): a debuggable
#     build's compile ends at verify (1J-7 fix round 2), and this one's at speed-profile (fix round 3, Television_4K).
#     Then come
#     five launches, each from a force-stop with `am start -W`, and each one's `Fully drawn` time, which MainActivity
#     reports on the first Flutter frame on every Android version the app supports (FullyDrawnOnce.kt). The line is
#     found by its text, since API 29 and above log it under ActivityTaskManager and older versions under
#     ActivityManager. Before each launch the app is stopped and the device gets PERF_COLD_SETTLE_S to settle: a
#     launch made right after the previous one's force-stop also measured that process's teardown and the launcher's
#     return (1J-7 fix round 1, Television_4K: 2.2–2.4 s against 1.30–1.35 s after 5 s, and up to 6 s during a run).
#     Their median goes into build/perf/cold_start.perf.json (cold_start.fully_drawn_ms). A launch that logs no
#     Fully drawn line fails the step, and no file is written. It comes before the tour, whose drive installs the
#     test build.
#   - Every launch it makes is stopped only after the app has logged its `Startup:` line, which it logs once start-up
#     is complete (first idle, and the data layer ready), and 1 s more: safe start counts a launch stopped before
#     first idle as unfinished, and after two such launches in a row the next one starts in safe-start mode. Logcat
#     is cleared before each launch, and a launch with no `Startup:` line within 30 s fails its step. So does an
#     `am start` that exits non-zero, says `Error:`, or answers a `Status:` other than ok, and at once.
#   - Then it runs the memory tour, `memory_tour.sh --serial SERIAL`, which writes build/perf/memory_tour.json, and
#     last search60 (plan 2K, Task 2K-13), `search60.sh --serial SERIAL`, which writes build/perf/search60.json, each
#     a step of its own. Both run in the foreground, since a script started with & ignores SIGINT, and
#     PERF_RUN_STARTED_MS keeps each from writing a run.json of its own. search60.sh serves the CloudStream fixture
#     itself, and without --set its mix is offline (tool/perf/README.md, "Memory"). It clears the preview app's data
#     (pm clear) before its drive.
#   - Each drive and each trace runs as a background job that leads a process group of its own (tool/perf/lib.sh),
#     and what is left of the group is ended once the step has ended: flutter leaves its device-log reader, an adb
#     logcat, running after it. The tour and search60 end their own drives' groups.
#   - Each suite, each trace, the cold start, the tour and search60 is a step. It carries on past a failed step, and
#     lists every step's result at the end.
#
# Ctrl-C, or a TERM, ends the run at once: the drive or trace in progress is stopped with its process group, then the
# app. During the tour and search60, which run in the foreground, Ctrl-C reaches them as well, and a TERM sent to this
# script alone ends the run once the one in progress has ended.
#
# PERF_KILL_GRACE_S is how long, in whole seconds above 0, a step's process group gets to end after TERM before it is
# sent KILL: 10 when unset or empty. PERF_COLD_SETTLE_S is how long, in whole seconds above 0, the device gets to
# settle before each of the cold start's five launches: 5 when unset or empty. Raise it on a slow device whose first
# launches read slower than the rest (tool/perf/README.md, "Start-up"). Both are checked before the device is called.
# It needs perl on PATH, which starts each step in a process group of its own, and python3 or perl for the clock.
#
# It talks only to the device SERIAL names. It runs from the repository root, wherever it is called from.
#
# Exit code: 0 when every step passed; 1 when one failed, or the app could not be stopped after it; 2 when the command
# line, the environment, the tools or the device cannot be used.
set -euo pipefail

# shellcheck source=lib.sh disable=SC1091 # shellcheck -x checks it with this script
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
perf_setup run_android 'usage: tool/perf/run_android.sh SERIAL'

if [ $# -eq 1 ] && { [ "$1" = -h ] || [ "$1" = --help ]; }; then
  perf_print_usage
  exit 0
fi
[ $# -eq 1 ] || usage 'name one device by its serial (adb devices): the run never picks one itself'
case $1 in '' | -*) usage "not a serial: $1" ;; esac
serial=$1
package=dev.akash.skystream.preview
activity=$package/dev.akash.skystream.MainActivity
perf_check_grace
cold_settle_s=${PERF_COLD_SETTLE_S:-5}
perf_check_seconds PERF_COLD_SETTLE_S "$cold_settle_s"

cd "$(dirname "$0")/../.."

for tool in adb flutter; do
  command -v "$tool" > /dev/null || refuse "needs $tool on PATH"
done
command -v perl > /dev/null || refuse 'needs perl on PATH, to start each step in a process group of its own'
perf_check_device "$serial"

suites=()
for target in integration_test/perf/*_test.dart; do
  [ -e "$target" ] || continue
  # Their own scripts drive them: memory_tour.sh every memory suite, the tour and with --target the rest,
  # search60.sh search60, and home_cached.sh home_cached, a step of its own that this run never takes.
  case $target in
    integration_test/perf/memory_*_test.dart | integration_test/perf/search60_test.dart) ;;
    integration_test/perf/home_cached_test.dart) ;;
    *) suites+=("$target") ;;
  esac
done
[ "${#suites[@]}" -gt 0 ] || refuse 'there is no suite in integration_test/perf/'

started_ms=$(perf_now_ms) || exit 2

rm -rf build/perf
mkdir -p build/perf
printf '{"startedAtMs": %s}\n' "$started_ms" > build/perf/run.json
export PERF_RUN_STARTED_MS=$started_ms

# The step in progress, when it is a drive or a trace, is a background job, so a trap runs as soon as a signal
# interrupts the `wait` for it: bash runs a trap only once a foreground command has ended. The way out stops the
# step's process group, then the app.
app_running=false step_group=''
stop_app() { adb -s "$serial" shell am force-stop "$package" < /dev/null > /dev/null; }
# shellcheck disable=SC2329 # the EXIT trap calls it
cleanup() {
  trap '' INT TERM
  set +e
  if [ -n "$step_group" ]; then perf_stop_group "$step_group"; fi
  if $app_running; then stop_app 2> /dev/null; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

results=() failed=0
# fail REASON WHAT: notes a failed step.
fail() {
  results+=("FAILED ($1): $2")
  failed=$((failed + 1))
}

# finish_step WHAT FAILURE: stops the app after the step WHAT, and notes its result: FAILED with FAILURE when that is
# not empty, FAILED when the app could not be stopped, and passed otherwise.
finish_step() {
  if stop_app; then
    app_running=false
  else
    say "could not stop $package after $1"
  fi
  if [ -n "$2" ]; then
    fail "$2" "$1"
  elif $app_running; then
    fail "$package could not be stopped after it" "$1"
  else
    results+=("passed: $1")
  fi
}

# run_step CMD...: runs CMD as a background job that leads a process group of its own, waits for it, then ends what
# it left in its group. step_status is CMD's exit status.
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

# wait_for_startup [AFTER]: waits for the app's `Startup:` line, which it logs once start-up is complete, looking every
# half second for up to 30 s, then waits AFTER seconds more, 1 by default. Fails when the line has not come.
no_startup='the app logged no Startup: line within 30 s, so its start-up did not complete'
wait_for_startup() {
  local after=${1:-1} looks=0 deadline=$((SECONDS + 30)) log
  while :; do
    log=$(adb -s "$serial" logcat -d -s flutter < /dev/null 2> /dev/null) || log=''
    case $log in *'Startup: '*) break ;; esac
    [ "$looks" -lt 60 ] && [ "$SECONDS" -lt "$deadline" ] || return 1
    sleep 0.5
    looks=$((looks + 1))
  done
  sleep "$after"
}

for target in "${suites[@]}"; do
  endless=''
  # A comment that names traceAction( calls nothing.
  if grep -v '^[[:space:]]*//' "$target" | grep -F 'traceAction(' > /dev/null; then
    endless=--endless-trace-buffer
  fi
  say "$target${endless:+, with $endless}"
  app_running=true
  run_step flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
    --no-dds --keep-app-running ${endless:+"$endless"} -d "$serial" --driver test_driver/perf_driver.dart \
    --target "$target"
  failure=''
  [ "$step_status" = 0 ] || failure="the drive exited $step_status"
  finish_step "$target" "$failure"
done

# trace_startup WHAT FILE: one start-up trace, copied to build/perf/FILE once the launch has completed its start-up.
# The launch is waited for even when flutter run failed, since it may have started the app.
trace_startup() {
  local what="$1 (build/perf/$2)" failure='' started=true
  say "$what"
  rm -f build/start_up_info.json
  app_running=true
  if ! clear_log; then
    finish_step "$what" "logcat could not be cleared, so an earlier launch's lines could pass for this one's"
    return
  fi
  run_step flutter run --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview -d "$serial" \
    --trace-startup
  wait_for_startup || started=false
  if [ "$step_status" != 0 ]; then
    failure="flutter run exited $step_status"
  elif ! $started; then
    failure=$no_startup
  elif [ ! -f build/start_up_info.json ]; then
    failure='it wrote no build/start_up_info.json'
  elif ! cp build/start_up_info.json "build/perf/$2"; then
    failure='its build/start_up_info.json could not be copied'
  fi
  finish_step "$what" "$failure"
}

trace_startup 'the start-up trace after the update' start_up_info_after_update.json
# An older device's shell ends lines with CR LF, and may exit 0 whatever pm said, so only "Success" is a clear.
cleared_status=0
cleared=$(adb -s "$serial" shell pm clear "$package" < /dev/null 2>&1 | tr -d '\r' | paste -sd ' ' -) ||
  cleared_status=$?
if [ "$cleared_status" = 0 ] && [ "$cleared" = Success ]; then
  trace_startup 'the start-up trace after pm clear' start_up_info_first_install.json
else
  say "pm clear of $package did not succeed, so the first-install trace is skipped"
  if [ "$cleared_status" != 0 ]; then
    fail "pm clear exited $cleared_status: ${cleared:-no output}" \
      'the start-up trace after pm clear (build/perf/start_up_info_first_install.json)'
  else
    fail "pm clear said: ${cleared:-nothing}" \
      'the start-up trace after pm clear (build/perf/start_up_info_first_install.json)'
  fi
fi
trace_startup 'the cold start-up trace' start_up_info.json

# launch [AFTER]: one launch of the app as a person makes it: logcat cleared, the app force-stopped, `am start -W`, and
# the wait for its start-up, and AFTER seconds more (wait_for_startup). launch_failure says why it failed, or is empty.
# An `am start` that exits non-zero, says `Error:`, or answers a `Status:` other than ok fails the launch at once:
# `am start` exits 0 whatever it said, and an activity that never started would otherwise read, 30 s later, as a
# start-up that did not complete.
launch() {
  local said said_status=0 line error='' status=''
  launch_failure=''
  if ! clear_log; then
    launch_failure="logcat could not be cleared, so an earlier launch's lines could pass for this one's"
  elif ! stop_app; then
    launch_failure="$package could not be stopped before the launch"
  else
    said=$(adb -s "$serial" shell am start -W -n "$activity" < /dev/null 2>&1 | tr -d '\r') || said_status=$?
    while IFS= read -r line; do
      case $line in
        Error:*) [ -n "$error" ] || error=$line ;;
        Status:*) [ -n "$status" ] || status=$line ;;
      esac
    done <<< "$said"
    if [ "$said_status" != 0 ]; then
      launch_failure="am start exited $said_status: $(printf '%s' "${said:-no output}" | paste -sd ' ' -)"
    elif [ -n "$error" ]; then
      launch_failure="am start said: $error"
    elif [ "$status" != 'Status: ok' ]; then
      launch_failure="am start said: $(printf '%s' "${status:-${said:-nothing}}" | paste -sd ' ' -)"
    else
      wait_for_startup "${1:-1}" || launch_failure=$no_startup
    fi
  fi
}

# fully_drawn_ms: the time in the launch's `Fully drawn <activity>: +…` line, whose form is Android's
# TimeUtils.formatDuration (`+850ms`, `+1s234ms`), in whole milliseconds; nothing when there is no such line. The line
# is found by its text, which is the same under the tag API 29 and above log it with, ActivityTaskManager, and the one
# before, ActivityManager.
fully_drawn_ms() {
  adb -s "$serial" logcat -d < /dev/null 2> /dev/null | tr -d '\r' | ACTIVITY=$activity perl -ne '
    if (/Fully drawn \Q$ENV{ACTIVITY}\E: \+(?:(\d+)m)?(?:(\d+)s)?(\d+)ms/) {
      print +($1 // 0) * 60000 + ($2 // 0) * 1000 + $3, "\n";
      exit;
    }' || true
}

# cold_start: the warm-up launch, the compile, then five launches from a settled device, whose median it writes.
cold_start() {
  local what='the cold start (build/perf/cold_start.perf.json)' compiled failure='' values=() k ms median
  say "$what"
  app_running=true
  # The warm-up stays up 10 s after its Startup: line, so that ART can record the profile the compile reads: one
  # stopped about 4 s in could leave speed-profile an empty profile to compile from.
  launch 10
  failure=$launch_failure
  if [ -z "$failure" ]; then
    stop_app || true
    compiled=$(adb -s "$serial" shell cmd package compile -m speed-profile -f "$package" < /dev/null 2>&1 |
      tr -d '\r' | paste -sd ' ' -) || true
    [ "$compiled" = Success ] || failure="the speed-profile compile said: ${compiled:-nothing}"
  fi
  k=0
  while [ -z "$failure" ] && [ "$k" -lt 5 ]; do
    k=$((k + 1))
    # A person's cold start begins on a settled device, not in the previous launch's teardown.
    stop_app || true
    sleep "$cold_settle_s"
    launch
    failure=$launch_failure
    [ -z "$failure" ] || break
    ms=$(fully_drawn_ms)
    if [ -z "$ms" ]; then
      failure="launch $k of 5 logged no Fully drawn line"
      break
    fi
    say "cold start $k of 5: fully drawn after $ms ms"
    values+=("$ms")
  done
  if [ -z "$failure" ]; then
    median=$(printf '%s\n' "${values[@]}" | sort -n | sed -n 3p)
    say "the cold start's median: $median ms, of $(printf '%s ' "${values[@]}")ms"
    printf '{"name": "cold_start", "metrics": {"fully_drawn_ms": %s}}\n' "$median" > build/perf/cold_start.perf.json
  fi
  finish_step "$what" "$failure"
}
cold_start

what='the memory tour (build/perf/memory_tour.json)'
say "$what"
app_running=true
status=0
bash tool/perf/memory_tour.sh --serial "$serial" < /dev/null || status=$?
failure=''
[ "$status" = 0 ] || failure="memory_tour.sh exited $status"
finish_step "$what" "$failure"

what='search60 (build/perf/search60.json)'
say "$what"
app_running=true
status=0
bash tool/perf/search60.sh --serial "$serial" < /dev/null || status=$?
failure=''
[ "$status" = 0 ] || failure="search60.sh exited $status"
finish_step "$what" "$failure"

say "the results are in build/perf/:"
for result in "${results[@]}"; do say "  $result"; done
if [ "$failed" -gt 0 ]; then
  say "$failed of ${#results[@]} steps failed"
  exit 1
fi
say "all ${#results[@]} steps passed"
