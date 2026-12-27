#!/usr/bin/env bash
# usage: tool/perf/search60.sh --serial S [--package P] [--set DIR] [--out F] [--deadline-s N]
#
# search60, the 60-extension memory run (spec §7's search budget; plan 2K, Rulings 2K-9 to 2K-11): with 60 extensions
# installed, a search's PSS peaks within 280 MB on TV-low, and a second identical search adds at most 10 MB. It drives
# integration_test/perf/search60_test.dart on the Android emulator S, samples `adb shell dumpsys meminfo P` back to
# back between the markers each search prints, and writes F (default build/perf/search60.json) for
# tool/perf/compare.dart. P is dev.akash.skystream.preview unless --package names another.
#
#   - The suite prints these lines under the flutter tag (integration_test/perf/support/search60_steps.dart), with
#     searches 1 and 2 in turn:
#       PERF_SEARCH60 mix=<pinned|offline> skystream=30 cloudstream=20 nuvio=5 stremio=5 sections=<n>
#       PERF_SEARCH60 search=<n> start
#       PERF_SEARCH60 search=<n> engine {"usedMb":…,"totalMb":…,"maxMb":…}, or `engine none`
#       PERF_SEARCH60 search=<n> end
#       PERF_SEARCH60 done
#     A PERF_SEARCH60 line out of that order, or of another kind, fails the run. Three other kinds never start with
#     PERF_SEARCH60, and none of them fails the run. It says each one as it comes:
#       - SEARCH60_NOTE: the mix came out offline though --set was given (Ruling 2K-30's M16), which F keeps in `notes`;
#       - SEARCH60_RESULT search=<n> sections=<total> failed=<f> cloudstreamFailed=<c> tmdb=<status> tmdbHits=<h>
#         maxGapMs=<ms>: right after search n's end, how many of its sections failed, CloudStream's among them; TMDB's
#         section's status (results, cutShort, none or failed, or absent when the search had none) and its hits; and
#         the largest gap of the app's UI isolate between the search's start and its end, in milliseconds, which has
#         no budget (Ruling 3G-124). F keeps them as the search's `result`. The pinned mix always has a failed
#         CloudStream section, since Invidious's default instance is down (Ruling 2K-9: a CloudStream failure is
#         counted, never put down to a copy);
#       - SEARCH60_UNDO: what the suite's clean-up could not take back, after done.
#   - The folder of F: run alone, with PERF_RUN_STARTED_MS unset, it writes a fresh run.json there before its drive,
#     in integer milliseconds, as memory_tour.sh does, so that compare.dart reads F as this run's (Ruling 2K-30, I4). A
#     new run.json makes every older results file beside it stale, so run alone it refuses a folder that holds
#     anything but run.json, F, F.partial and meminfo-search60-*.txt: give it a folder of its own, such as
#     build/perf-search60/. Under run_android.sh, which sets PERF_RUN_STARTED_MS, the folder is that run's build/perf/,
#     and its run.json is left alone. Either way it deletes F, F.partial and the meminfo-search60-*.txt there before
#     its drive, and nothing else: the memory tour's meminfo-*.txt beside them stay (M10).
#   - A fresh app: the suite refuses an app that still holds extension rows, as a run stopped by the suite's own
#     timeout leaves them. So when dev.akash.skystream.preview, the drive's own app, is installed on S, it clears it
#     with `pm clear` first, and says so: that wipes the preview app's data on S. It never clears another package, the
#     one --package names included. A clear that fails is a device it can't use.
#   - It serves packages/cs3_engine/engine/test-fixtures, the folder of CloudStream's fixture SkyStreamTest.cs3, on
#     127.0.0.1, and with --set the fetched compatibility set's folder DIR (tool/compat/fetch.dart's, which holds
#     fetched.json) beside it. Each is python3's http.server, in a process group of its own, on a free port the system
#     picks, so two runs on one Mac never meet (plan 3I, Task 3I-3). It waits up to 10 s for each to say it is serving,
#     before it calls the device at all, so that a server that can't start refuses before the clear (Ruling 2K-51,
#     M3). The drive reaches them at 10.0.2.2, an Android emulator's address for the host:
#     CS3_TEST_EXTENSION=http://10.0.2.2:<port>/SkyStreamTest.cs3 and, with --set, COMPAT_SET=http://10.0.2.2:<port>.
#     So S is an emulator: a device on a cable would need `adb reverse`, which this doesn't set up. Without --set the
#     suite's mix is offline, CloudStream's 20 all copies of the fixture, as CI's perf run has it; with it, the five
#     pinned real plugins and 15 copies, the pinned mix. It stops both servers once the drive has ended.
#   - The drive: `flutter drive --profile --flavor preview --no-dds --keep-app-running` of search60_test.dart through
#     test_driver/perf_driver.dart, with SKYSTREAM_CHANNEL=preview and SKYSTREAM_NO_BACKGROUND_UPDATES=true, in a
#     process group of its own, as memory_tour.sh drives the tour. It clears the device's logcat first (main and
#     events), and reads the suite's lines from it every 0.5 s.
#   - Between a search's start and its end it saves `dumpsys meminfo P` back to back as meminfo-search60-<n>-<k>.txt
#     beside F, the k-th dump of search n, each starting at least 2 s after the last began. Each dump is one shell call
#     that first writes a mark, `SEARCH60_DUMP <n>-<k>` under the tag search60, into the device's log, then dumps; the
#     log is read with that tag beside flutter's. It reads the log before each dump, so that no dump begins once the
#     search's end is in the log, and checks after each that the app's pid is the one it had at the mix line.
#   - The device's own log order settles each dump (Review Focus 4; Ruling 2K-51). When the search's end comes before
#     the dump's mark, the dump began after the end: it is no sample of either search. Otherwise, the end during the
#     dump, after it or not yet come, it is the search's sample, which carries the search's height, at its end (Ruling
#     2K-12). A dump waits for a read that holds its mark: a read that fails, or holds no mark yet, settles nothing,
#     and no dump begins while one waits. One still waiting after the last read never counts: it is dropped,
#     unchecked. A dropped dump keeps its raw file, and F lists it under its search's `dropped`.
#   - The run ends at PERF_SEARCH60 done, and fails when the drive ends first, a marker comes out of order, the pid
#     changes, or N seconds pass. N counts the drive's build and install too: 2400 by default, the suite's own
#     20-minute timeout and 20 minutes more for a cold runner's build and install (Ruling 2K-54: the first measured
#     run's drives took 96 and 101 s on Television_4K, and 184 s with an incremental build). After done the drive gets
#     the rest of the deadline, or 120 s if that is longer, to run the suite's clean-up and end, and the script keeps
#     saying the SEARCH60_UNDO lines it prints. Whether the drive ends or is stopped, what is left of its process group
#     is ended too: `flutter drive --keep-app-running` never stops its device-log reader, an adb logcat
#     (tool/perf/lib.sh).
#   - Kills are found as memory_tour.sh finds them, by the pid: the pid gone or changed, or an am_kill, am_proc_died,
#     lmkd Kill or killinfo line that names it, but for a force-stop's or an install's am_kill. am_low_memory lines are
#     counted, as device memory pressure.
#   - At the end it reads the logs and, on API 30+, the first 40 lines of `dumpsys activity exit-info P`, stops the
#     app (am force-stop) and writes F: {package, pid, device, mix, sections, notes, searches, killLines,
#     lowMemoryEvents, processLost, exitInfo}. Each search that started is {search, samples: [{atMs, file, totalPssKb,
#     javaHeapKb}], dropped: [{atMs, file, totalPssKb, javaHeapKb, why}], peakPssKb, peakJavaHeapKb, engine, result}.
#     atMs counts from the moment the script read the search's start, and an unreadable dump's figures are null.
#     dropped is the dumps that are no sample, each with its figures, and why: `end before its mark`, or `unchecked`.
#     peakPssKb is the samples' largest PSS, and peakJavaHeapKb the Java heap of that sample, the first on a tie.
#     engine is the engine line's object, null for `engine none`, and result the SEARCH60_RESULT line's figures, its
#     status a string and its gap a number, each null when the line lacks it or holds it malformed. A
#     field is left out when what feeds it is missing, so that compare.dart reads its metric as missing, not as a pass:
#     dropped when there is none; the peaks unless done came, both searches kept samples and every sample was read;
#     engine and result when their line never came; killLines when either log could not be read, and lowMemoryEvents
#     when the events log could not. A run that never read the app's pid, which it reads at the mix line, writes no F
#     at all.
#
# PERF_KILL_GRACE_S is how long, in whole seconds above 0, a process group gets to end after TERM before it is sent
# KILL: 10 when unset or empty. It needs python3 on PATH for its servers, and perl, which starts the drive and the
# servers in process groups of their own; python3 or perl reads the clock.
#
# It talks only to the device --serial names, and refuses one that `adb devices` lists twice. It runs from the
# repository root, wherever it is called from; a relative F or DIR is taken from the caller's folder.
#
# Exit code: 0 when both searches were sampled through to done, with no kill and the process intact; 1 for a kill, a
# lost process, a run that did not finish, a drive that failed, or a sample or log that could not be read; 2 when the
# command line, the environment, the tools or the device cannot be used.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=lib.sh disable=SC1091 # shellcheck -x checks it with this script
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
perf_setup search60 \
  'usage: tool/perf/search60.sh --serial S [--package P] [--set DIR] [--out F] [--deadline-s N]'

# The drive's own app, the preview flavor's: the only package it ever clears.
preview=dev.akash.skystream.preview
fixtures=packages/cs3_engine/engine/test-fixtures
# The least time the drive gets after done to run the suite's clean-up and end, when the deadline leaves less.
min_grace=120

print_help() {
  perf_print_usage
  cat << 'EOF'

search60, spec §7's search budget: drives integration_test/perf/search60_test.dart on the Android emulator S,
samples the app's memory between each search's markers, and writes F for tool/perf/compare.dart. The script's
header says the rest.

  --serial S      the emulator, as `adb devices` lists it: every adb call names it, and no other
  --package P     the app it samples and stops, dev.akash.skystream.preview by default. Its clear (pm clear) is
                  the preview app's alone
  --set DIR       the fetched set's folder, which tool/compat/fetch.dart writes with its fetched.json, served for
                  the pinned mix. Without it the mix is offline
  --out F         where it writes, build/perf/search60.json by default. Run alone, F's folder holds nothing but
                  run.json, F, F.partial and meminfo-search60-*.txt
  --deadline-s N  how long the drive may take, its build and install included: 2400 s by default, the suite's
                  own 20-minute timeout and 20 minutes more for a cold runner's build and install

Exit code: 0 when both searches were sampled through to done, with no kill and the process intact; 1 for a
kill, a lost process, a run that did not finish, a drive that failed, or a sample or log that could not be
read; 2 when the command line, the environment, the tools or the device cannot be used.
EOF
}

serial='' package=$preview set_dir='' out='' deadline_s=2400
while [ $# -gt 0 ]; do
  case $1 in
    --serial | --package | --set | --out | --deadline-s)
      case ${2:-} in '' | --*) usage "$1 needs a value" ;; esac
      case $1 in
        --serial) serial=$2 ;;
        --package) package=$2 ;;
        --set) set_dir=$2 ;;
        --out) out=$2 ;;
        --deadline-s) deadline_s=$2 ;;
      esac
      shift 2
      ;;
    -h | --help)
      print_help
      exit 0
      ;;
    *) usage "unknown argument: $1" ;;
  esac
done
[ -n "$serial" ] || usage 'name the device with --serial: search60 never picks one itself'
case $package in '' | *[!A-Za-z0-9._]*) usage "not a package name: $package" ;; esac
perf_check_seconds --deadline-s "$deadline_s"
case $set_dir in '' | /*) ;; *) set_dir=$PWD/$set_dir ;; esac
if [ -n "$set_dir" ]; then
  [ -d "$set_dir" ] || usage "--set needs the fetched set's folder, and $set_dir is not a folder"
  [ -f "$set_dir/fetched.json" ] ||
    usage "--set needs the fetched set's folder, and $set_dir holds no fetched.json: tool/compat/fetch.dart writes it"
fi
perf_check_grace

root=$(cd "$(dirname "$0")/../.." && pwd)
case $out in
  '') out=$root/build/perf/search60.json ;;
  /*) ;;
  *) out=$PWD/$out ;;
esac
out_dir=$(dirname "$out")
out_name=${out##*/}
# Run alone, it writes its own run.json, which makes every older results file in the folder stale, so it takes only a
# folder of its own: absent, or holding nothing but what a search60 leaves.
if [ -z "${PERF_RUN_STARTED_MS:-}" ] && [ -d "$out_dir" ]; then
  for entry in "$out_dir"/* "$out_dir"/.[!.]* "$out_dir"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    case ${entry##*/} in
      run.json | "$out_name" | "$out_name.partial" | meminfo-search60-*.txt) ;;
      *)
        refuse "$out_dir holds ${entry##*/}, which is not search60's: run alone, search60 writes a new run.json beside\
 its out file, which would make that stale, and deletes the meminfo-search60-*.txt there. Give --out a folder of its\
 own, such as build/perf-search60/"
        ;;
    esac
  done
fi
cd "$root"

for tool in adb dart flutter python3; do
  command -v "$tool" > /dev/null || refuse "needs $tool on PATH"
done
command -v perl > /dev/null ||
  refuse 'needs perl on PATH, to start the drive and the servers in process groups of their own'
[ -f "$fixtures/SkyStreamTest.cs3" ] || refuse "$fixtures holds no SkyStreamTest.cs3 to serve"
perf_now_ms > /dev/null || exit 2

# Every adb call names the device, and none reads the script's stdin.
dev_adb() { adb -s "$serial" "$@" < /dev/null; }
dev_shell() { dev_adb shell "$@" | tr -d '\r'; }

work=$(mktemp -d "${TMPDIR:-/tmp}/search60.XXXXXX")
drive_pid='' drive_status='' app_running=false servers=()
# The drive and each server run in a process group of their own, whose id is the leader's pid, so that a signal
# reaches what each started as well (tool/perf/lib.sh). reap_drive waits for the ended drive and keeps its exit status,
# then ends what it left running in its group; stop_drive stops it: TERM, then KILL if it has not ended within the
# grace.
reap_drive() {
  drive_status=0
  wait "$drive_pid" || drive_status=$?
  perf_end_group "$drive_pid"
}
stop_drive() {
  perf_stop_group "$drive_pid"
  drive_status=stopped
}
stop_servers() {
  local server
  for server in ${servers[@]+"${servers[@]}"}; do perf_stop_group "$server"; done
  servers=()
}
# shellcheck disable=SC2329 # the EXIT trap calls it
cleanup() {
  trap '' INT TERM
  set +e
  if [ -n "$drive_pid" ] && [ -z "$drive_status" ]; then stop_drive; fi
  stop_servers
  if $app_running; then dev_adb shell am force-stop "$package" > /dev/null 2>&1; fi
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# serve DIR: serves DIR on a free port of 127.0.0.1 with python3's http.server, and sets served_port to it. The system
# picks the port, as the server binds port 0, and the server prints the one it got once that is bound, unbuffered (-u).
# It refuses when the server ends first, saying what it said, or stays silent for 10 s.
serve() {
  local dir=$1 log server i=0
  log="$work/serve-${#servers[@]}"
  perf_start_group python3 -u -m http.server 0 --bind 127.0.0.1 --directory "$dir" > "$log.out" 2> "$log.err"
  server=$!
  servers+=("$server")
  served_port=''
  while :; do
    served_port=$(sed -nE 's/^Serving HTTP on .* port ([0-9]+) .*/\1/p' "$log.out")
    [ -z "$served_port" ] || break
    if ! kill -0 "$server" 2> /dev/null; then
      refuse "could not serve $dir on 127.0.0.1: $(tail -n 1 "$log.err")"
    fi
    [ "$i" -lt 20 ] || refuse "python3's http.server did not say it was serving $dir on 127.0.0.1 within 10 s"
    perf_nap
    i=$((i + 1))
  done
  say "serving $dir on 127.0.0.1:$served_port"
}
# The servers come before any device call, so that one that can't start refuses before the device is reached, its clear
# included (Ruling 2K-51, M3).
serve "$root/$fixtures"
fixture_port=$served_port set_port=''
if [ -n "$set_dir" ]; then
  serve "$set_dir"
  set_port=$served_port
fi

perf_check_device "$serial"
# The device's facts, for the record; one it cannot read is null (lib.sh).
perf_device_facts "$serial"

# A fresh app (the header). An older device's shell ends lines with CR LF, and may exit 0 whatever pm said, so only
# "Success" is a clear, as in run_android.sh. pm lists every package whose name holds the one asked for, so only an
# exact line is the preview app.
listed_status=0
listed=$(dev_shell pm list packages "$preview" 2>&1) || listed_status=$?
if [ "$listed_status" != 0 ]; then
  listed=$(printf '%s' "${listed:-no output}" | paste -sd ' ' -)
  refuse "could not list $serial's packages (pm list packages exited $listed_status: $listed)"
fi
if grep -qxF "package:$preview" <<< "$listed"; then
  cleared_status=0
  cleared=$(dev_shell pm clear "$preview" 2>&1 | paste -sd ' ' -) || cleared_status=$?
  if [ "$cleared_status" != 0 ]; then
    refuse "pm clear of $preview exited $cleared_status: ${cleared:-no output}"
  elif [ "$cleared" != Success ]; then
    refuse "pm clear of $preview said: ${cleared:-nothing}"
  fi
  say "cleared $preview's data (pm clear), so the suite starts from a fresh app"
fi

mkdir -p "$out_dir"
rm -f "$out" "$out.partial" "$out_dir"/meminfo-search60-*.txt
if [ -z "${PERF_RUN_STARTED_MS:-}" ]; then
  started_ms=$(perf_now_ms) || exit 2
  printf '{"startedAtMs": %s}\n' "$started_ms" > "$out_dir/run.json"
fi
dev_adb logcat -c || refuse "could not clear logcat, so an earlier run's PERF_SEARCH60 lines could pass for this one's"
dev_adb logcat -b events -c || say 'could not clear the events log, so lowMemoryEvents may count older events'

# The run's state. stage counts the markers so far, in their order: 0 before the mix line, 1 after it, 2 during search
# 1, 3 between the searches, 4 during search 2, 5 after its end, 6 after done. sampling is the search in progress.
# pending is the search whose dump waits for a log read that holds its mark, which settles it: pending_k is that dump's
# place in its search, pending_file its raw file and pending_at its time.
stage=0 outcome='' detail='' pid='' process_lost=false sampling='' last_began=0 read_failing=false
pending='' pending_k=0 pending_file='' pending_at=0
mix=null sections=null
# The samples, and the dumps dropped (the header), each by search, file and time; a drop by why too.
notes=() sample_search=() sample_file=() sample_at=() drop_search=() drop_file=() drop_at=() drop_why=()
# By search, at 1 and 2: when the script read its start, how many dumps it took, how many samples it kept, its engine
# line's JSON and its result's JSON.
start_ms=('' '' '') dumps=(0 0 0) count=(0 0 0) engine=('' '' '') result=('' '' '')

pid_now() { dev_shell pidof "$package" 2> /dev/null | awk 'NR == 1 { print $1 }' || true; }

# field NAME TEXT: the value of NAME=<value> among TEXT's fields, which spaces part, or nothing.
field() {
  local re=" $1=([^ ]*) "
  if [[ " $2 " =~ $re ]]; then printf '%s' "${BASH_REMATCH[1]}"; fi
}

# count_json VALUE: VALUE as a JSON number when it is a whole number, else null.
count_json() {
  case $1 in '' | *[!0-9]* | 0?*) echo null ;; *) echo "$1" ;; esac
}

# word_json VALUE: VALUE as a JSON string when it is letters alone, as a section's status is, else null.
word_json() {
  case $1 in '' | *[!a-zA-Z]*) echo null ;; *) printf '"%s"\n' "$1" ;; esac
}

# ms_json VALUE: VALUE as a JSON number when it is milliseconds as the suite prints them, a whole number with or
# without a fraction (0.0, 142.317), else null.
ms_re='^(0|[1-9][0-9]*)(\.[0-9]+)?$'
ms_json() {
  if [[ $1 =~ $ms_re ]]; then echo "$1"; else echo null; fi
}

# engine_json TEXT: an engine line's TEXT as JSON: null for `none`, the object as the suite prints it, or any other
# text as a string, so that F stays JSON whatever the line holds.
engine_re='^\{"usedMb":(null|0|-?[1-9][0-9]*),"totalMb":(null|0|-?[1-9][0-9]*),"maxMb":(null|0|-?[1-9][0-9]*)\}$'
engine_json() {
  if [ "$1" = none ]; then
    echo null
  elif [[ $1 =~ $engine_re ]]; then
    printf '%s' "$1"
  else
    perf_json_str "$1"
  fi
}

# read_pid WHERE: reads the app's pid, which every sample after must match.
read_pid() {
  pid=$(pid_now)
  if [ -z "$pid" ]; then
    outcome=nopid
    detail="$package has no process at $1: is it the app search60 runs?"
    return 1
  fi
  say "the app's process is pid $pid"
}

out_of_order() {
  local where
  case $stage in
    0) where='before the mix line' ;;
    1) where='before search 1' ;;
    2) where='during search 1' ;;
    3) where='between the searches' ;;
    4) where='during search 2' ;;
    5) where='after search 2, before done' ;;
    *) where='after done' ;;
  esac
  outcome=order
  detail="PERF_SEARCH60 $1 came out of order, $where"
}

# on_marker TEXT: one PERF_SEARCH60 line, TEXT being what follows the marker, in the order the stage expects.
on_marker() {
  local msg=$1 n word
  n=$(field search "$msg")
  case "$stage:$msg" in
    '0:mix='*)
      read_pid 'the mix line' || return 0
      word=$(field mix "$msg")
      [ -z "$word" ] || mix=$(perf_json_str "$word")
      sections=$(count_json "$(field sections "$msg")")
      stage=1
      say "the mix: ${word:-unnamed}, with $sections sections"
      ;;
    '1:search=1 start' | '3:search=2 start')
      stage=$((stage + 1))
      sampling=$n
      start_ms[n]=$(perf_now_ms)
      say "search $n: start"
      ;;
    '2:search=1 engine '* | '4:search=2 engine '*)
      engine[n]=$(engine_json "${msg#"search=$n engine "}")
      say "search $n: the engine's heap, ${msg#"search=$n engine "}"
      ;;
    '2:search=1 end' | '4:search=2 end')
      stage=$((stage + 1))
      sampling=''
      say "search $n: end, after ${count[n]} samples"
      ;;
    '5:done')
      stage=6
      outcome=complete
      ;;
    *) out_of_order "$msg" ;;
  esac
}

# on_result TEXT: a SEARCH60_RESULT line, TEXT being what follows the marker: its search's result.
on_result() {
  local text=$1 n
  local shape='{"sections": %s, "failed": %s, "cloudstreamFailed": %s, "tmdb": %s, "tmdbHits": %s, "maxGapMs": %s}'
  say "SEARCH60_RESULT $text"
  n=$(field search "$text")
  case $n in 1 | 2) ;; *) return 0 ;; esac
  # shellcheck disable=SC2059 # the shape is the script's own, never the line's
  result[n]=$(printf "$shape" \
    "$(count_json "$(field sections "$text")")" "$(count_json "$(field failed "$text")")" \
    "$(count_json "$(field cloudstreamFailed "$text")")" "$(word_json "$(field tmdb "$text")")" \
    "$(count_json "$(field tmdbHits "$text")")" "$(ms_json "$(field maxGapMs "$text")")")
}

# on_line LINE: one of the suite's lines. Once the run has an outcome, the markers are left alone, and the others still
# handled: a SEARCH60_UNDO line comes after done.
on_line() {
  local line=$1
  case $line in
    # A dump's mark, which settle_pending reads.
    *'SEARCH60_DUMP '*) ;;
    *'SEARCH60_NOTE '*)
      notes+=("${line#*SEARCH60_NOTE }")
      say "SEARCH60_NOTE ${line#*SEARCH60_NOTE }"
      ;;
    *'SEARCH60_UNDO '*) say "SEARCH60_UNDO ${line#*SEARCH60_UNDO }" ;;
    *'SEARCH60_RESULT '*) on_result "${line#*SEARCH60_RESULT }" ;;
    *'PERF_SEARCH60 '*) [ -n "$outcome" ] || on_marker "${line#*PERF_SEARCH60 }" ;;
  esac
}

# drop_dump WHY: the waiting dump is no sample, for WHY. Its raw file stays, and F lists it under its search's dropped.
drop_dump() {
  drop_search+=("$pending")
  drop_file+=("$pending_file")
  drop_at+=("$pending_at")
  drop_why+=("$1")
}

# settle_pending: settles the waiting dump by the device's own log order, in the lines just read (the header): no
# sample when its search's end comes before its mark, since the dump began after the end; its search's sample
# otherwise, the end during the dump, after it, or not yet come. Until a read holds its mark it waits.
settle_pending() {
  local mark_at end_at
  [ -n "$pending" ] || return 0
  # Each lookup finds nothing yet as often as not: grep's exit 1 is no failure here.
  mark_at=$(grep -anE "SEARCH60_DUMP $pending-$pending_k\$" "$work/lines" | sed -n '1s/:.*//p' || true)
  [ -n "$mark_at" ] || return 0
  end_at=$(grep -anE "PERF_SEARCH60 search=$pending end\$" "$work/lines" | sed -n '1s/:.*//p' || true)
  if [ -n "$end_at" ] && [ "$end_at" -lt "$mark_at" ]; then
    drop_dump 'end before its mark'
    say "search $pending: its end came before the mark of $pending_file, so that dump is no sample: it began after" \
      'the end (kept as dropped)'
  else
    count[pending]=$((count[pending] + 1))
    sample_search+=("$pending")
    sample_file+=("$pending_file")
    sample_at+=("$pending_at")
    say "search $pending: saved $pending_file"
  fi
  pending=''
}

# read_lines: reads the log, flutter's lines and the dumps' marks (tag search60), then settles the waiting dump and
# handles the suite's lines gained since the last read, in order. A read that fails settles nothing and handles
# nothing, so that a dump never counts unchecked: the next read sees all it would have (Ruling 2K-51, M2). Each line
# carries its time to the millisecond (threadtime), so a line counts once even after older lines leave logcat's ring
# buffer.
: > "$work/seen"
read_lines() {
  local line lines=() status=0
  dev_adb logcat -d -v threadtime -s flutter search60 > "$work/log" 2> "$work/log.err" || status=$?
  if [ "$status" != 0 ]; then
    $read_failing || say "could not read logcat (adb logcat exited $status: $(perf_said "$work/log.err")): nothing" \
      'is settled until a read succeeds'
    read_failing=true
    return 0
  fi
  read_failing=false
  tr -d '\r' < "$work/log" | grep -aE 'PERF_SEARCH60 |SEARCH60_(NOTE|UNDO|RESULT|DUMP) ' > "$work/lines" || true
  grep -aFxv -f "$work/seen" "$work/lines" > "$work/new" || true
  cat "$work/new" >> "$work/seen"
  settle_pending
  while IFS= read -r line; do lines+=("$line"); done < "$work/new"
  for line in ${lines[@]+"${lines[@]}"}; do on_line "$line"; done
}

# take_dump: one dump of the search in progress, as one shell call that writes the dump's mark into the device's log,
# then dumps into its raw file (the header). A later read settles it. Then the pid's check.
take_dump() {
  local now
  pending=$sampling
  pending_k=$((dumps[sampling] + 1))
  dumps[sampling]=$pending_k
  pending_file=meminfo-search60-$pending-$pending_k.txt
  last_began=$(perf_now_ms)
  pending_at=$((last_began - start_ms[sampling]))
  dev_shell "log -t search60 'SEARCH60_DUMP $pending-$pending_k'; dumpsys meminfo $package" \
    > "$out_dir/$pending_file" 2>&1 || true
  now=$(pid_now)
  if [ "$now" != "$pid" ]; then
    process_lost=true
    outcome=lost
    detail="pidof $package gave ${now:-nothing} after search $sampling's dump $pending_k, not $pid"
  fi
}

app_running=true
defines=(--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true
  --dart-define=CS3_TEST_EXTENSION="http://10.0.2.2:$fixture_port/SkyStreamTest.cs3")
[ -z "$set_dir" ] || defines+=(--dart-define=COMPAT_SET="http://10.0.2.2:$set_port")
perf_start_group flutter drive --profile --flavor preview "${defines[@]}" --no-dds --keep-app-running \
  --driver test_driver/perf_driver.dart --target integration_test/perf/search60_test.dart -d "$serial"
drive_pid=$!
deadline=$((SECONDS + deadline_s))
while :; do
  # Whether the drive was alive is taken before the read: a drive that had already ended printed all it ever will, so
  # done cannot slip in between.
  alive=true
  kill -0 "$drive_pid" 2> /dev/null || alive=false
  read_lines
  [ -z "$outcome" ] || break
  if [ "$SECONDS" -ge "$deadline" ]; then
    outcome=deadline
    break
  fi
  if ! $alive; then
    reap_drive
    outcome=ended
    break
  fi
  # During a search the next dump is due 2 s after the last began: taken at once when that has passed, and waited for
  # otherwise, the log read at least every 0.5 s meanwhile. No dump begins while one waits for a read that holds its
  # mark.
  wait_s=0.5
  if [ -n "$sampling" ] && [ -z "$pending" ]; then
    now=$(perf_now_ms)
    due=$((last_began + 2000 - now))
    if [ "$due" -le 0 ]; then
      take_dump
      continue
    fi
    [ "$due" -ge 500 ] || wait_s=0.$(printf '%03d' "$due")
  fi
  sleep "$wait_s"
done

# The drive: after done it runs the suite's clean-up, and should end by itself within the grace; on any other outcome
# it is stopped now.
drive_note='' grace=$min_grace
if [ -z "$drive_status" ]; then
  if [ "$outcome" = complete ] && kill -0 "$drive_pid" 2> /dev/null; then
    # The deadline counts the build too, so a done near it still gets the least grace.
    grace=$((deadline - SECONDS))
    [ "$grace" -ge "$min_grace" ] || grace=$min_grace
    say "PERF_SEARCH60 done: giving the drive up to $grace s to end"
    grace_end=$((SECONDS + grace))
    while kill -0 "$drive_pid" 2> /dev/null && [ "$SECONDS" -lt "$grace_end" ]; do
      read_lines
      sleep 0.5
    done
  fi
  if kill -0 "$drive_pid" 2> /dev/null; then
    stop_drive
    [ "$outcome" != complete ] || drive_note="the drive did not end within $grace s after PERF_SEARCH60 done"
  else
    reap_drive
    [ "$outcome" != complete ] || [ "$drive_status" = 0 ] ||
      drive_note="the drive failed (exit $drive_status) after PERF_SEARCH60 done"
  fi
fi
# What the drive printed last, as the clean-up's SEARCH60_UNDO lines. Then the servers have served their turn.
read_lines
stop_servers
# A dump no read settled, its mark never in the lines read, never counts unchecked.
if [ -n "$pending" ]; then
  drop_dump unchecked
  say "search $pending: no log read held the mark of $pending_file, so that dump is no sample (kept as dropped)"
  pending=''
fi

# The end: the pid's fate and the logs, then the samples, then the app is stopped.
events_read=true main_read=true exit_info=null
if [ -n "$pid" ]; then
  final=$(pid_now)
  if [ "$final" != "$pid" ]; then
    process_lost=true
    [ -n "$detail" ] || detail="pidof $package gave ${final:-nothing} at the end, not $pid"
  fi
  if ! dev_adb logcat -d -b events > "$work/events" 2> "$work/events.err"; then
    events_read=false
    say "could not read the events log (adb logcat -d -b events: $(perf_said "$work/events.err")), so killLines and" \
      'lowMemoryEvents are left out'
  fi
  if ! dev_adb logcat -d -v threadtime > "$work/main" 2> "$work/main.err"; then
    main_read=false
    say "could not read the main log (adb logcat -d -v threadtime: $(perf_said "$work/main.err")), so killLines is" \
      'left out'
  fi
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

# The parsers run as plain `dart`, not `dart run`: they import only dart: libraries, so they need no package resolution
# and no build hooks (sqlite3's hook can fetch a library from the network). By search: its samples' JSON, its dropped
# dumps' JSON, its peak and the Java heap at the peak. A dropped dump's figures are kept for the record, and no peak
# counts them, nor does one that can't be read fail anything.
samples_json=('' '' '') dropped_json=('' '' '') peak=(0 0 0) peak_java=(null null null) unreadable=false kills=''
low=''
if [ -n "$pid" ]; then
  paths=()
  for f in ${sample_file[@]+"${sample_file[@]}"} ${drop_file[@]+"${drop_file[@]}"}; do paths+=("$out_dir/$f"); done
  if [ "${#paths[@]}" -gt 0 ]; then
    parsing=0
    dart tool/perf/meminfo.dart sample "${paths[@]}" > "$work/samples" 2> "$work/samples.err" || parsing=$?
    [ "$parsing" -le 1 ] || {
      cat "$work/samples.err" >&2
      exit 1
    }
    # One line per file, in order, the samples then the dropped dumps: its JSON, or null when it has no App Summary.
    i=0 kept=${#sample_file[@]}
    while IFS= read -r sample; do
      kb=null java=null
      if [ "$sample" != null ]; then
        kb=$(printf '%s' "$sample" | sed -n 's/.*"totalPssKb":\([0-9][0-9]*\).*/\1/p')
        java=$(printf '%s' "$sample" | sed -n 's/.*"javaHeapKb":\([0-9][0-9]*\).*/\1/p')
        [ -n "$kb" ] || kb=null
        [ -n "$java" ] || java=null
      fi
      if [ "$i" -lt "$kept" ]; then
        n=${sample_search[$i]}
        if [ "$kb" = null ]; then
          unreadable=true
          say "${sample_file[$i]} could not be read"
        elif [ "$kb" -gt "${peak[n]}" ]; then
          peak[n]=$kb
          peak_java[n]=$java
        fi
        samples_json[n]="${samples_json[n]}${samples_json[n]:+,}
        {\"atMs\": ${sample_at[$i]}, \"file\": $(perf_json_str "${sample_file[$i]}"), \"totalPssKb\": $kb, \
\"javaHeapKb\": $java}"
      else
        d=$((i - kept))
        n=${drop_search[$d]}
        dropped_json[n]="${dropped_json[n]}${dropped_json[n]:+,}
        {\"atMs\": ${drop_at[$d]}, \"file\": $(perf_json_str "${drop_file[$d]}"), \"totalPssKb\": $kb, \
\"javaHeapKb\": $java, \"why\": $(perf_json_str "${drop_why[$d]}")}"
      fi
      i=$((i + 1))
    done < "$work/samples"
    if $unreadable; then sed 's/^/  /' "$work/samples.err" >&2; fi
  fi
  if $events_read && $main_read; then
    kills=$(cat "$work/events" "$work/main" |
      dart tool/perf/meminfo.dart kills "$package" "$pid" 2> "$work/dart.err") ||
      {
        cat "$work/dart.err" >&2
        exit 1
      }
  fi
  if $events_read; then
    low=$(dart tool/perf/meminfo.dart lowmem < "$work/events" 2> "$work/dart.err") ||
      {
        cat "$work/dart.err" >&2
        exit 1
      }
  fi
fi

dev_adb shell am force-stop "$package" > /dev/null || say "could not stop $package"
app_running=false

case $outcome in
  ended) say "the drive ended (exit $drive_status) before PERF_SEARCH60 done" ;;
  deadline) say "the deadline ($deadline_s s) passed before PERF_SEARCH60 done" ;;
  nopid | order) say "$detail" ;;
esac
if [ -z "$pid" ]; then
  say "the app's pid was never read, so nothing was measured and $out was not written"
  exit 1
fi

# The peaks are written only once done came, both searches have samples and every sample was read.
finished=false
if [ "$outcome" = complete ] && ! $unreadable && [ "${count[1]}" -gt 0 ] && [ "${count[2]}" -gt 0 ]; then
  finished=true
fi
# search_json N: search N's object.
search_json() {
  local n=$1 fields
  fields="      \"search\": $n,
      \"samples\": [${samples_json[n]}${samples_json[n]:+
      }]"
  [ -z "${dropped_json[n]}" ] || fields="$fields,
      \"dropped\": [${dropped_json[n]}
      ]"
  if $finished; then
    fields="$fields,
      \"peakPssKb\": ${peak[n]}"
    [ "${peak_java[n]}" = null ] || fields="$fields,
      \"peakJavaHeapKb\": ${peak_java[n]}"
  fi
  [ -z "${engine[n]}" ] || fields="$fields,
      \"engine\": ${engine[n]}"
  [ -z "${result[n]}" ] || fields="$fields,
      \"result\": ${result[n]}"
  printf '    {\n%s\n    }' "$fields"
}
searches='' notes_json=''
for n in 1 2; do
  [ -n "${start_ms[n]}" ] || continue
  searches="$searches${searches:+,}
$(search_json "$n")"
done
for note in ${notes[@]+"${notes[@]}"}; do
  notes_json="$notes_json${notes_json:+, }$(perf_json_str "$note")"
done
{
  printf '{\n'
  printf '  "package": %s,\n' "$(perf_json_str "$package")"
  printf '  "pid": %s,\n' "$pid"
  printf '  "device": %s,\n' "$perf_device"
  printf '  "mix": %s,\n' "$mix"
  printf '  "sections": %s,\n' "$sections"
  printf '  "notes": [%s],\n' "$notes_json"
  printf '  "searches": [%s%s],\n' "$searches" "${searches:+
  }"
  [ -z "$kills" ] || printf '  "killLines": %s,\n' "$kills"
  [ -z "$low" ] || printf '  "lowMemoryEvents": %s,\n' "$low"
  printf '  "processLost": %s,\n' "$process_lost"
  printf '  "exitInfo": %s\n' "$exit_info"
  printf '}\n'
} > "$out.partial"
mv "$out.partial" "$out"

status=0
[ -z "$drive_note" ] || {
  say "$drive_note"
  status=1
}
if [ -n "$kills" ] && [ "$kills" != '[]' ]; then
  say "kill lines name search60's process (pid $pid): $kills"
  status=1
fi
$events_read && $main_read || status=1
if $process_lost; then
  say "search60's process was lost: $detail"
  status=1
fi
if [ "$outcome" != complete ] || ! $finished; then status=1; fi
if $finished; then
  if [ "$status" = 0 ]; then
    say "${#sample_file[@]} samples: search 1 peaked at ${peak[1]} KB, the Java heap ${peak_java[1]} KB there, and" \
      "search 2 at ${peak[2]} KB; no kill, and pid $pid lived on; wrote $out"
  fi
elif [ "$outcome" != complete ]; then
  say "the run did not finish, so $out has no peaks"
elif $unreadable; then
  say "a sample could not be read, so $out has no peaks"
else
  # A search with no dump at all, its start and its end within one read of the log, or whose only dump is dropped.
  for n in 1 2; do
    [ "${count[n]}" -gt 0 ] || say "search $n kept no sample, so $out has no peaks"
  done
fi
exit "$status"
