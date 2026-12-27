#!/usr/bin/env bash
# usage: tool/perf/memory_tour.sh --serial S [--target integration_test/perf/memory_<name>_test.dart] [--package P] [--out F] [--deadline-s N]
#        tool/perf/memory_tour.sh --serial S --manual [--steps "NAMES"] [--package P] [--out F]
# F is build/perf/memory_tour.json by default, and build/perf/memory_<name>.memory_tour.json with --target.
#
# The memory tour (spec §7): after every tab, five title pages and a search, PSS stays within 220 MB and the
# low-memory killer never kills the app. It runs the tour on the Android device S, samples
# `adb shell dumpsys meminfo P` at each step, and writes F (default build/perf/memory_tour.json) for
# tool/perf/compare.dart. P is dev.akash.skystream.preview unless --package names another.
#
#   - The folder of F is the tour's: it writes a fresh run.json there, in integer milliseconds, unless
#     PERF_RUN_STARTED_MS is set (then run_android.sh owns the folder and its run.json), and it deletes every
#     meminfo-*.txt there and replaces F. A new run.json makes every older results file beside it stale, so a tour
#     that writes its own refuses a folder that holds anything but run.json, F, F.partial and meminfo-*.txt: give
#     it a folder of its own. An old run.json is never kept, since it would make every later file look fresh. It
#     clears the device's logcat (main and events).
#   - Without --manual it runs integration_test/perf/memory_tour_test.dart, or the memory suite --target names (below),
#     under `flutter drive --profile --no-dds --keep-app-running`, in a process group of its own, and reads its
#     `PERF_TOUR step=<name>` lines from logcat every 0.5 s. 1.5 s after each step it saves the raw dumpsys
#     output to meminfo-<step>.txt beside F (meminfo-<step>-2.txt for a second visit), then checks that the app's
#     pid is the one it had at the first step. A step line with `budget=no` is a step outside the spec's tour, as the
#     developer page and the player are: it is sampled the same way, but kept out of the budget's peak. Any other
#     field on a step line, as play-template's `v2js=`, is left alone. The tour test prints
#     `PERF_TOUR budget=done` once every step the budget counts is behind it, which keeps the peaks (below). A step
#     line after it is never budgeted, whatever it says: a process that restarted runs the tour test from the top, and
#     its new `home` must not reach the peaks.
#   - A step line with `action=background` instead presses Home, saves `background`, and trims the app as the system
#     does before it kills it: it sends `am send-trim-memory P COMPLETE`, again every 0.5 s while the system refuses it
#     (it does while the process is still in the foreground, which it can be for seconds after Home), and gives up only
#     after at least 10 s. Then it waits at least 10 s for the tour test's `PERF_TOUR pressure=critical` line, the level
#     TRIM_MEMORY_COMPLETE maps to on the app's memory-pressure bus: one after the send the system took, not one heard
#     while it refused. It saves `trimmed` 1.5 s later and starts the app again. A trim never
#     taken, or never reported, ends the tour there, with the reason, and no `trimmed` sample is saved. Neither sample
#     is budgeted. The tour ends at `PERF_TOUR done`, and fails when the drive ends first or N seconds (default 1320)
#     pass. After `done` the drive
#     must end within the rest of the deadline, or within MEMORY_TOUR_DONE_GRACE_S seconds (default 60) if that is
#     longer, since the deadline counts the build too. Whether the drive ends or is stopped, what is left of its
#     process group is ended too: `flutter drive --keep-app-running` never stops its device-log reader, an adb
#     logcat, which then outlives the drive (1J-7's rehearsal, tool/perf/lib.sh).
#   - --target FILE drives another memory suite in place of the tour test, as plan 3B's calibration and trim's proof
#     are driven (Ruling 3B-26), with the same drive, and samples its step lines the same way. FILE must be an existing
#     integration_test/perf/memory_<name>_test.dart, named from the repository root, whose <name> keeps to A-Z, a-z, 0-9
#     and _, and which is no link: anything else is refused, and so is --target with --manual, before any device call.
#     No budget judges such a suite, so its step lines all say budget=no: a suite other than the tour that samples no
#     step of the spec's tour writes F without the peaks, and passes on the rest, where the tour fails then. Without
#     --out, F is build/perf/memory_<name>.memory_tour.json, a name of its own: it never replaces the tour's
#     memory_tour.json, and compare.dart, which reads that file by its name, never reads it as the tour's.
#   - With --manual there is no drive, for a release-like build without the test harness: it asks the
#     operator to open each step of the spec's tour (each tab, five title pages, then the results of one
#     search) and press Enter, and samples it the same way. The operator sets the pace, so --deadline-s is
#     refused there. --steps, with --manual only, names the steps to ask for in place of the spec's tour, one
#     argument of names apart by spaces, each of A-Z, a-z, 0-9, ., _ and -, and none starting with --, which would
#     read as an option: Phase 1 has no title page and no search, so its tour is
#     "home search explore library settings home". It is checked before any device call.
#   - Kills are found by the pid (pre-flight Ruling 2): the pid gone or changed before the end, or an am_kill,
#     am_proc_died, lmkd Kill (Killing on Android 9 and 10) or killinfo line that names it. A force-stop's or an
#     install's am_kill (`stop …`) is the harness's own, not a kill. am_low_memory lines are counted as device memory
#     pressure, a late signal: the system logs one only once no cached process is left to kill. The low-memory
#     killer's kills of other processes between the first step line and `done` (the whole log with --manual) are
#     counted as pressureKills.
#     Android 9's in-kernel killer logs outside logcat, which the pid check covers.
#   - At the end it reads the logs and, on API 30+, the first 40 lines of `dumpsys activity exit-info P`, then
#     stops the app (am force-stop) and writes F: {package, pid, device, steps, peakPssKb, swapPssPeakKb,
#     pssSwapPeakKb, killLines, lowMemoryEvents, pressureKills, processLost, exitInfo}. Each step holds its sample
#     and `budgeted`. peakPssKb is the largest PSS of the budgeted samples, the spec's tour; swapPssPeakKb the
#     largest swap PSS (what zram holds of the app), and pssSwapPeakKb the largest PSS plus swap PSS, of the same
#     samples. A field is left out when what feeds it could not be read, so that compare.dart reads its metric as
#     missing, not as a pass: the three peaks when the tour did not finish, a sample could not be read or no step
#     was budgeted, and the two swap peaks when a budgeted dump had no swap total; killLines when either log could not
#     be read, lowMemoryEvents when the events log could not, and pressureKills when the main log could not or the
#     drive's tour did not finish. But once the drive's `PERF_TOUR budget=done` came, the three peaks need only every
#     budgeted sample read, whatever ended the tour after it, even an uncaught async error raised in the tour test,
#     which ends it, and the drive with it, before `done` (Ruling 2J-61). The tour still fails then. A tour that
#     sampled no step writes no F at all.
#
# PERF_KILL_GRACE_S is how long, in whole seconds above 0, the drive's process group gets to end after TERM before it
# is sent KILL: 10 when unset or empty. Without --manual it needs perl on PATH, which starts the drive in a process
# group of its own, and run alone it needs python3 or perl for the clock.
#
# It talks only to the device --serial names, and refuses one that `adb devices` lists twice. It runs from the
# repository root, wherever it is called from; a relative F is taken from the caller's folder.
#
# Exit code: 0 when the tour finished with no kill and its process intact; 1 for a kill, a lost process, a
# tour that did not finish, a drive that failed, a sample or log that could not be read, or a tour, not another
# memory suite, that sampled no step of the spec's tour; 2 when the command line, the environment, the tools or the
# device cannot be used.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=lib.sh disable=SC1091 # shellcheck -x checks it with this script
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
perf_setup memory_tour "usage: tool/perf/memory_tour.sh --serial S [--target \
integration_test/perf/memory_<name>_test.dart] [--package P] [--out F] [--deadline-s N]
       tool/perf/memory_tour.sh --serial S --manual [--steps \"NAMES\"] [--package P] [--out F]
F is build/perf/memory_tour.json by default, and build/perf/memory_<name>.memory_tour.json with --target."

serial='' package=dev.akash.skystream.preview manual=false out='' deadline_s=1320 deadline_given=false
steps_given=false steps_text=''
# The suite the drive runs: the tour's, unless --target names another memory suite.
tour_test=integration_test/perf/memory_tour_test.dart
target=$tour_test target_given=false
while [ $# -gt 0 ]; do
  case $1 in
    --steps)
      # Its own case, since an empty list is refused below, by what is wrong with it.
      [ $# -ge 2 ] || usage '--steps needs a value'
      case $2 in
        --*)
          usage "--steps needs its step names in one argument, and $2 is an option: quote them, as\
 --steps \"home search\""
          ;;
      esac
      steps_given=true
      steps_text=$2
      shift 2
      ;;
    --serial | --package | --out | --deadline-s | --target)
      case ${2:-} in '' | --*) usage "$1 needs a value" ;; esac
      case $1 in
        --serial) serial=$2 ;;
        --package) package=$2 ;;
        --out) out=$2 ;;
        --deadline-s)
          deadline_s=$2
          deadline_given=true
          ;;
        --target)
          target=$2
          target_given=true
          ;;
      esac
      shift 2
      ;;
    --manual)
      manual=true
      shift
      ;;
    -h | --help)
      perf_print_usage
      exit 0
      ;;
    *) usage "unknown argument: $1" ;;
  esac
done
[ -n "$serial" ] || usage 'name the device with --serial: the tour never picks one itself'
case $package in '' | *[!A-Za-z0-9._]*) usage "not a package name: $package" ;; esac
case $deadline_s in
  '' | *[!0-9]* | 0*) usage "--deadline-s needs a whole number of seconds above 0, not $deadline_s" ;;
esac
if $manual && $deadline_given; then
  usage '--deadline-s has no meaning with --manual: the operator sets the pace'
fi
if $target_given; then
  if $manual; then usage '--target names the suite the drive runs, and --manual has no drive'; fi
  # Its <name>, empty unless FILE has the form: `*` in a case pattern matches a slash too, so a path through
  # integration_test/perf/memory_x/ to anywhere would.
  suite_name=''
  case $target in
    integration_test/perf/memory_*_test.dart)
      suite_name=${target#integration_test/perf/memory_}
      suite_name=${suite_name%_test.dart}
      ;;
  esac
  case $suite_name in
    '' | *[!A-Za-z0-9_]*)
      usage "--target needs a memory suite, integration_test/perf/memory_<name>_test.dart named from the repository\
 root, not $target"
      ;;
  esac
fi
# The steps --manual asks for: the spec's tour, unless --steps names others.
manual_steps=(home search explore library settings title-1 title-2 title-3 title-4 title-5 search-results)
if $steps_given; then
  $manual || usage '--steps names the steps that --manual asks for, so it needs --manual'
  manual_steps=()
  # read returns 1 at the end of its input, which a list always reaches: -d '' reads to a NUL that never comes.
  IFS=$' \t\n' read -r -d '' -a manual_steps <<< "$steps_text" || true
  [ "${#manual_steps[@]}" -gt 0 ] || usage '--steps needs at least one step name'
  for step in "${manual_steps[@]}"; do
    case $step in
      --*) usage "not a step name: $step, which reads as an option: a name never starts with --" ;;
      *[!A-Za-z0-9._-]*) usage "not a step name: $step (a name keeps to A-Z, a-z, 0-9, ., _ and -)" ;;
    esac
  done
fi
min_grace=${MEMORY_TOUR_DONE_GRACE_S:-60}
case $min_grace in
  '' | *[!0-9]* | 0*) usage "MEMORY_TOUR_DONE_GRACE_S needs a whole number of seconds above 0, not $min_grace" ;;
esac
perf_check_grace

root=$(cd "$(dirname "$0")/../.." && pwd)
if $target_given; then
  # A link could lead the drive to a suite anywhere.
  if [ -L "$root/$target" ]; then
    usage "--target names a link, not a suite's own file: $target"
  elif [ ! -f "$root/$target" ]; then
    usage "--target names a memory suite that is not there: $target"
  fi
fi
case $out in
  '')
    # Another suite's file takes the suite's name, memory_<name>.memory_tour.json: it never replaces the tour's, and
    # compare.dart, which reads memory_tour.json by its name, never reads it as the tour's.
    if $target_given; then
      out=$root/build/perf/memory_$suite_name.memory_tour.json
    else
      out=$root/build/perf/memory_tour.json
    fi
    ;;
  /*) ;;
  *) out=$PWD/$out ;;
esac
out_dir=$(dirname "$out")
# A tour that writes its own run.json makes every older results file in the folder stale, and deletes the
# meminfo-*.txt there, so it takes only a folder of its own: absent, or holding nothing but what a tour leaves.
if [ -z "${PERF_RUN_STARTED_MS:-}" ] && [ -d "$out_dir" ]; then
  for entry in "$out_dir"/* "$out_dir"/.[!.]* "$out_dir"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    case ${entry##*/} in
      run.json | "${out##*/}" | "${out##*/}.partial" | meminfo-*.txt) ;;
      *)
        refuse "$out_dir holds ${entry##*/}, which is not this run's: the run writes a new run.json beside its out\
 file, which would make that stale, and deletes the meminfo-*.txt there. Give --out a folder of its own, such as\
 build/perf-manual/"
        ;;
    esac
  done
fi
cd "$root"

for tool in adb dart; do
  command -v "$tool" > /dev/null || refuse "needs $tool on PATH"
done
$manual || command -v flutter > /dev/null || refuse 'needs flutter on PATH'
$manual || command -v perl > /dev/null || refuse 'needs perl on PATH, to start the drive in a process group of its own'

# Every adb call names the device, and none reads the script's stdin (the operator's, with --manual).
dev_adb() { adb -s "$serial" "$@" < /dev/null; }
dev_shell() { dev_adb shell "$@" | tr -d '\r'; }

perf_check_device "$serial"

# The device's facts, for the record; one it cannot read is null (lib.sh).
perf_device_facts "$serial"

work=$(mktemp -d "${TMPDIR:-/tmp}/memory_tour.XXXXXX")
drive_pid='' drive_status='' app_running=false
# The drive runs in a process group of its own, whose id is its pid, so that a signal reaches what the drive
# started as well as the drive: the flutter tool's driver and its device-log reader (tool/perf/lib.sh).
# Waits for the ended drive and keeps its exit status, then ends what it left running in its group.
reap_drive() {
  drive_status=0
  wait "$drive_pid" || drive_status=$?
  perf_end_group "$drive_pid"
}
# Stops the drive and what it started: TERM, then KILL if the drive has not ended within the grace.
stop_drive() {
  perf_stop_group "$drive_pid"
  drive_status=stopped
}
# shellcheck disable=SC2329 # the EXIT trap calls it
cleanup() {
  trap '' INT TERM
  set +e
  if [ -n "$drive_pid" ] && [ -z "$drive_status" ]; then stop_drive; fi
  if $app_running; then dev_adb shell am force-stop "$package" > /dev/null 2>&1; fi
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$out_dir"
rm -f "$out" "$out_dir"/meminfo-*.txt
if [ -z "${PERF_RUN_STARTED_MS:-}" ]; then
  started_ms=$(perf_now_ms) || exit 2
  printf '{"startedAtMs": %s}\n' "$started_ms" > "$out_dir/run.json"
fi
dev_adb logcat -c || refuse "could not clear logcat, so an earlier run's PERF_TOUR lines could pass for this one's"
dev_adb logcat -b events -c || say 'could not clear the events log, so lowMemoryEvents may count older events'

pid='' process_lost=false outcome='' detail='' budget_done=false
names=() files=() budgets=()
pid_now() { dev_shell pidof "$package" 2> /dev/null | awk 'NR == 1 { print $1 }' || true; }
used() {
  local f
  for f in ${files[@]+"${files[@]}"}; do [ "$f" != "$1" ] || return 0; done
  return 1
}
# Saves one dumpsys sample as LABEL, budgeted or not (BUDGETED is true or false), then checks that the tour's
# process lives on under its pid.
take_sample() {
  local label=$1 budgeted=$2 safe file k=1 now
  safe=$(printf '%s' "$label" | tr -c 'A-Za-z0-9._-' _)
  file=meminfo-$safe.txt
  while used "$file"; do
    k=$((k + 1))
    file=meminfo-$safe-$k.txt
  done
  dev_shell dumpsys meminfo "$package" > "$out_dir/$file" 2>&1 || true
  names+=("$label")
  files+=("$file")
  budgets+=("$budgeted")
  say "$label: saved $file"
  now=$(pid_now)
  if [ "$now" != "$pid" ]; then
    process_lost=true
    outcome=lost
    detail="pidof $package gave ${now:-nothing} after $label, not $pid"
  fi
}
# The PERF_TOUR pressure lines that logcat holds now.
pressure_lines() {
  dev_adb logcat -d -v threadtime -s flutter 2> /dev/null | tr -d '\r' | grep -aF 'PERF_TOUR pressure=' || true
}
# Trims the app with TRIM_MEMORY_COMPLETE, as the system does before it kills it, and returns once the app has had
# it. The system refuses a background trim level while the process is still a foreground one, so a refused trim is
# sent again every 0.5 s, and given up only after at least 10 s. The tour test prints `PERF_TOUR pressure=critical`
# when the app's memory-pressure bus hears the level the trim maps to: a new such line after the send the system took,
# waited for at least 10 s more, is the trim's. Either one missing sets outcome trim, with the reason, and returns 1.
#
# Bash's SECONDS counts whole seconds of the wall clock, so SECONDS + 11 comes 10 to 11 s after it is read: each bound
# lasts at least 10 s.
trim_reported() {
  local tries=1 status tries_end report_end said
  tries_end=$((SECONDS + 11))
  while :; do
    # The pressure lines logcat holds just before this send: a critical one heard while the trim was refused, a
    # TRIM_MEMORY_RUNNING_CRITICAL that the system sent, is not the trim's.
    pressure_lines > "$work/pressure.before"
    status=0
    dev_adb shell am send-trim-memory "$package" COMPLETE > "$work/trim" 2>&1 || status=$?
    said=$(tr -d '\r' < "$work/trim" | grep -a -m1 -E 'Exception:|Error|[A-Za-z]Exception' || true)
    if [ "$status" = 0 ] && [ -z "$said" ]; then break; fi
    [ -n "$said" ] || said="adb exited $status"
    if [ "$SECONDS" -ge "$tries_end" ]; then
      outcome=trim
      detail="the system refused trim-memory for at least 10 s, $tries tries: ${said#"${said%%[![:space:]]*}"}"
      return 1
    fi
    [ "$tries" != 1 ] || say 'trim-memory was refused, as it is while the app is still a foreground process:' \
      'trying again every 0.5 s'
    tries=$((tries + 1))
    sleep 0.5
  done
  say "trim-memory taken on try $tries; waiting for the app's PERF_TOUR pressure=critical"
  report_end=$((SECONDS + 11))
  while :; do
    pressure_lines > "$work/pressure.now"
    if grep -aF 'PERF_TOUR pressure=critical' "$work/pressure.now" |
      grep -aFxv -f "$work/pressure.before" > /dev/null; then
      return 0
    fi
    if [ "$SECONDS" -ge "$report_end" ]; then
      outcome=trim
      detail='the app reported no pressure=critical in at least 10 s after the trim-memory COMPLETE it was sent'
      return 1
    fi
    sleep 0.5
  done
}
# One step of the tour: NAME, whether it is the background step, and whether the budget counts its sample.
on_step() {
  local name=$1 background=$2 budgeted=$3
  if [ -z "$pid" ]; then
    pid=$(pid_now)
    if [ -z "$pid" ]; then
      outcome=nopid
      detail="$package has no process at step $name: is it the app the tour runs?"
      return 0
    fi
    say "the tour's process is pid $pid"
  fi
  if $background; then
    dev_adb shell input keyevent KEYCODE_HOME > /dev/null || say 'could not press Home'
    sleep 1.5
    take_sample background false
    [ -z "$outcome" ] || return 0
    trim_reported || return 0
    sleep 1.5
    take_sample trimmed false
    [ -z "$outcome" ] || return 0
    dev_adb shell am start -n "$package/dev.akash.skystream.MainActivity" > /dev/null ||
      say 'could not start the app again'
  else
    sleep 1.5
    take_sample "$name" "$budgeted"
  fi
}
# Handles the PERF_TOUR lines that logcat has gained since the last read, in order. Each line carries its
# time to the millisecond (threadtime), so a step visited twice prints two distinct lines, and a line counts
# once even after older lines leave logcat's ring buffer. `PERF_TOUR budget=done` says every step the budget
# counts is behind it, each sampled by then, since the lines are handled in order (Ruling 2K-22), so no step
# after it is budgeted (Ruling 2K-47).
: > "$work/seen"
poll_tour() {
  local line rest background budgeted lines=()
  dev_adb logcat -d -v threadtime -s flutter 2> /dev/null | tr -d '\r' | grep -aF 'PERF_TOUR ' > "$work/tour" || true
  grep -aFxv -f "$work/seen" "$work/tour" > "$work/new" || true
  cat "$work/new" >> "$work/seen"
  while IFS= read -r line; do lines+=("$line"); done < "$work/new"
  for line in ${lines[@]+"${lines[@]}"}; do
    case $line in
      *'PERF_TOUR done'*)
        outcome=complete
        return 0
        ;;
      *'PERF_TOUR budget=done'*) budget_done=true ;;
      *'PERF_TOUR step='*)
        rest=${line#*PERF_TOUR step=}
        background=false budgeted=true
        case " $rest " in *' action=background '*) background=true ;; esac
        case " $rest " in *' budget=no '*) budgeted=false ;; esac
        if $budget_done; then budgeted=false; fi
        on_step "${rest%% *}" "$background" "$budgeted"
        [ -z "$outcome" ] || return 0
        ;;
    esac
  done
}

app_running=true
if $manual; then
  for step in "${manual_steps[@]}"; do
    printf 'Now open %s, then press Enter\n' "$step" >&2
    if ! IFS= read -r _; then
      outcome=operator
      detail="the operator ended the tour before $step"
      break
    fi
    on_step "$step" false true
    [ -z "$outcome" ] || break
  done
  [ -n "$outcome" ] || outcome=complete
else
  perf_start_group \
    flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
    --driver test_driver/perf_driver.dart --target "$target" -d "$serial"
  drive_pid=$!
  deadline=$((SECONDS + deadline_s))
  while :; do
    # Whether the drive was alive is taken before the read: a drive that had already ended printed all it
    # ever will, so `done` cannot slip in between.
    alive=true
    kill -0 "$drive_pid" 2> /dev/null || alive=false
    poll_tour
    [ -z "$outcome" ] || break
    if ! $alive; then
      reap_drive
      outcome=ended
      break
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      outcome=deadline
      break
    fi
    sleep 0.5
  done
fi

# The end: the pid's fate and the logs first, while the drive is still as it was, then the drive, then the
# samples, then the app is stopped.
if [ -n "$pid" ]; then
  final=$(pid_now)
  if [ "$final" != "$pid" ]; then
    process_lost=true
    [ -n "$detail" ] || detail="pidof $package gave ${final:-nothing} at the end, not $pid"
  fi
  events_read=true main_read=true
  if ! dev_adb logcat -d -b events > "$work/events" 2> "$work/events.err"; then
    events_read=false
    say "could not read the events log (adb logcat -d -b events: $(perf_said "$work/events.err")), so killLines and" \
      'lowMemoryEvents are left out'
  fi
  # With each line's time, which the pressure kills' window reads: a logcat's default format can have none.
  if ! dev_adb logcat -d -v threadtime > "$work/main" 2> "$work/main.err"; then
    main_read=false
    say "could not read the main log (adb logcat -d -v threadtime: $(perf_said "$work/main.err")), so killLines and" \
      'pressureKills are left out'
  fi
  exit_info=null
  if [ "$perf_sdk" != null ] && [ "$perf_sdk" -ge 30 ]; then
    dev_shell dumpsys activity exit-info "$package" 2> /dev/null | sed -n '1,40p' > "$work/exit-info" || true
    exit_info='[' sep=''
    while IFS= read -r line; do
      exit_info="$exit_info$sep
    $(perf_json_str "$line")"
      sep=,
    done < "$work/exit-info"
    exit_info="$exit_info${sep:+
  }]"
  fi
fi

drive_note=''
if [ -n "$drive_pid" ] && [ -z "$drive_status" ]; then
  if [ "$outcome" = complete ] && kill -0 "$drive_pid" 2> /dev/null; then
    # The deadline counts the build too, so a done near it still gets the least grace.
    grace=$((deadline - SECONDS))
    [ "$grace" -ge "$min_grace" ] || grace=$min_grace
    say "PERF_TOUR done: giving the drive up to $grace s to end"
    grace_end=$((SECONDS + grace))
    while kill -0 "$drive_pid" 2> /dev/null && [ "$SECONDS" -lt "$grace_end" ]; do sleep 0.5; done
  fi
  if kill -0 "$drive_pid" 2> /dev/null; then
    stop_drive
    [ "$outcome" != complete ] || drive_note="the drive did not end within $grace s after PERF_TOUR done"
  else
    reap_drive
    [ "$outcome" != complete ] || [ "$drive_status" = 0 ] ||
      drive_note="the drive failed (exit $drive_status) after PERF_TOUR done"
  fi
fi

# The parsers run as plain `dart`, not `dart run`: they import only dart: libraries, so they need no package
# resolution and no build hooks (sqlite3's hook can fetch a library from the network).
steps='' peak=0 swap_peak=0 sum_peak=0 swap_known=true parsed=0 budgeted_parsed=0 unreadable=false
budgeted_unreadable=false kills='' low='' pressure=''
if [ -n "$pid" ]; then
  if [ "${#files[@]}" -gt 0 ]; then
    paths=()
    for f in "${files[@]}"; do paths+=("$out_dir/$f"); done
    parsing=0
    dart tool/perf/meminfo.dart sample "${paths[@]}" > "$work/samples" 2> "$work/samples.err" || parsing=$?
    [ "$parsing" -le 1 ] || { cat "$work/samples.err" >&2; exit 1; }
    # One line per sample, in order: its JSON, or null when it has no App Summary.
    i=0
    while IFS= read -r sample; do
      if [ "$sample" = null ]; then
        unreadable=true
        if ${budgets[$i]}; then budgeted_unreadable=true; fi
        say "${files[$i]} could not be read"
      else
        budgeted=${budgets[$i]}
        if $budgeted; then
          kb=$(printf '%s' "$sample" | sed -n 's/.*"totalPssKb":\([0-9][0-9]*\).*/\1/p')
          swap=$(printf '%s' "$sample" | sed -n 's/.*"swapPssKb":\([0-9][0-9]*\).*/\1/p')
          [ -z "$kb" ] || [ "$kb" -le "$peak" ] || peak=$kb
          if [ -n "$kb" ] && [ -n "$swap" ]; then
            [ "$swap" -le "$swap_peak" ] || swap_peak=$swap
            [ $((kb + swap)) -le "$sum_peak" ] || sum_peak=$((kb + swap))
          else
            swap_known=false
          fi
          budgeted_parsed=$((budgeted_parsed + 1))
        fi
        steps="$steps${steps:+,}
    {\"name\":$(perf_json_str "${names[$i]}"),\"budgeted\":$budgeted,${sample#\{}"
        parsed=$((parsed + 1))
      fi
      i=$((i + 1))
    done < "$work/samples"
    if $unreadable; then sed 's/^/  /' "$work/samples.err" >&2; fi
  fi
  if $events_read && $main_read; then
    kills=$(cat "$work/events" "$work/main" |
      dart tool/perf/meminfo.dart kills "$package" "$pid" 2> "$work/dart.err") ||
      { cat "$work/dart.err" >&2; exit 1; }
  fi
  if $events_read; then
    low=$(dart tool/perf/meminfo.dart lowmem < "$work/events" 2> "$work/dart.err") ||
      { cat "$work/dart.err" >&2; exit 1; }
  fi
  # The other processes the low-memory killer killed during the tour: from the first step line to done, by the
  # device's clock, so that the drive's build and install, which can cost a small device a dozen of them, are
  # left out. An operator's tour has no such lines, and its log began as it started.
  if $main_read && [ "$outcome" = complete ]; then
    window=()
    if ! $manual; then
      from=$(awk '/PERF_TOUR step=/ { print substr($0, 1, 18); exit }' "$work/seen")
      to=$(awk '/PERF_TOUR done/ { print substr($0, 1, 18); exit }' "$work/seen")
      window=("$from" "$to")
    fi
    pressure=$(dart tool/perf/meminfo.dart pressure "$pid" ${window[@]+"${window[@]}"} < "$work/main" \
      2> "$work/dart.err") || { cat "$work/dart.err" >&2; exit 1; }
  fi
fi

dev_adb shell am force-stop "$package" > /dev/null || say "could not stop $package"
app_running=false

case $outcome in
  ended) say "the drive ended (exit $drive_status) before PERF_TOUR done" ;;
  deadline) say "the deadline ($deadline_s s) passed before PERF_TOUR done" ;;
  nopid | operator | trim) say "$detail" ;;
esac
if [ -z "$pid" ]; then
  say "no step was sampled, so nothing was measured and $out was not written"
  exit 1
fi

# The three peaks are written once the tour finished with every sample read, or once the drive's
# PERF_TOUR budget=done came with every budgeted sample read, whatever ended the tour after it (Ruling 2K-22),
# even an uncaught async error, which ends the tour test, and the drive with it, before done. Either needs a
# budgeted sample.
finished=false
if [ "$budgeted_parsed" -gt 0 ]; then
  if [ "$outcome" = complete ] && ! $unreadable; then finished=true; fi
  if $budget_done && ! $budgeted_unreadable; then finished=true; fi
fi
{
  printf '{\n'
  printf '  "package": %s,\n' "$(perf_json_str "$package")"
  printf '  "pid": %s,\n' "$pid"
  printf '  "device": %s,\n' "$perf_device"
  printf '  "steps": [%s%s],\n' "$steps" "${steps:+
  }"
  if $finished; then
    printf '  "peakPssKb": %s,\n' "$peak"
    if $swap_known; then
      printf '  "swapPssPeakKb": %s,\n' "$swap_peak"
      printf '  "pssSwapPeakKb": %s,\n' "$sum_peak"
    fi
  fi
  [ -z "$kills" ] || printf '  "killLines": %s,\n' "$kills"
  [ -z "$low" ] || printf '  "lowMemoryEvents": %s,\n' "$low"
  [ -z "$pressure" ] || printf '  "pressureKills": %s,\n' "$pressure"
  printf '  "processLost": %s,\n' "$process_lost"
  printf '  "exitInfo": %s\n' "$exit_info"
  printf '}\n'
} > "$out.partial"
mv "$out.partial" "$out"

status=0
[ -z "$drive_note" ] || { say "$drive_note"; status=1; }
if [ -n "$kills" ] && [ "$kills" != '[]' ]; then
  say "kill lines name the tour's process (pid $pid): $kills"
  status=1
fi
$events_read && $main_read || status=1
if $process_lost; then
  say "the tour's process was lost: $detail"
  status=1
fi
if [ "$outcome" != complete ] || $unreadable; then status=1; fi
if $finished; then
  if [ "$status" = 0 ]; then
    say "$parsed samples, peak PSS $peak KB over the $budgeted_parsed of the spec's tour; no kill, and pid $pid" \
      "lived on; wrote $out"
  elif [ "$outcome" != complete ]; then
    say "the tour did not finish, but it had sampled the spec's tour (PERF_TOUR budget=done), so $out keeps the peaks"
  fi
elif [ "$outcome" != complete ] && ! $budget_done; then
  say "the tour did not finish, so $out has no peakPssKb"
elif $unreadable; then
  say "a sample could not be read, so $out has no peakPssKb"
elif [ "$target" = "$tour_test" ]; then
  say "no step of the spec's tour was sampled, every one was budget=no, so $out has no peakPssKb"
  status=1
elif [ "$status" = 0 ]; then
  # Another memory suite: no budget judges it, so its steps are all budget=no.
  say "$parsed samples of $target, each budget=no, so no peak; no kill, and pid $pid lived on; wrote $out"
fi
exit "$status"
