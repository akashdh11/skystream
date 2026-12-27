# shellcheck shell=bash
# What tool/perf/run_android.sh, tool/perf/memory_tour.sh and tool/perf/search60.sh share (backlog j8). Each script
# sources this from its own folder, then names itself with perf_setup. Nothing here talks to a device until a script
# calls it, and nothing reads the script's stdin.
#
#   - say writes a message to stderr after the script's name. usage writes it and the usage line, and refuse writes it
#     alone; both exit 2. perf_print_usage prints the usage line, for --help.
#   - perf_check_seconds NAME VALUE is a usage error unless VALUE, which the variable NAME gave, is a whole number of
#     seconds above 0, written with no leading zero.
#   - perf_check_grace reads PERF_KILL_GRACE_S into perf_kill_grace_s, through perf_check_seconds: how long a process
#     group gets to end after TERM before it is sent KILL. Unset or empty, it is 10.
#   - perf_check_device SERIAL refuses unless exactly one line of `adb devices` names SERIAL, and it is ready: with
#     two, -s could reach either.
#   - perf_now_ms prints the clock in integer milliseconds since 1970, through python3, else perl (not
#     `date +%s%3N`: macOS's date has no %N), or refuses. A value below 1e11 is seconds, which compare.dart can't use.
#     It runs in a command substitution, so the caller exits too when it refuses: `ms=$(perf_now_ms) || exit 2`.
#   - perf_start_group CMD... starts CMD, with its stdin from /dev/null, as a background job that leads a process
#     group of its own, so its pid, which the caller reads from $!, is the group's id. perl makes the group: macOS has
#     no setsid command. A signal to the group reaches what CMD started as well as CMD: a drive's driver, and its
#     device-log reader, an adb logcat that `flutter drive --keep-app-running` never stops, which then outlives the
#     drive, since it inherits SIGPIPE ignored from the Dart VM (1J-7's rehearsal, backlog j4).
#   - perf_signal_group SIG PGID sends SIG to the group, or to its leader alone in the moment before perl has made it.
#   - perf_stop_group PGID stops a group whose leader is still running: TERM to the group, KILL to it once the leader
#     has not ended within the grace, then waits for the leader.
#   - perf_end_group PGID ends what is left of a group whose leader has ended: TERM, then KILL if anything in it has not
#     ended within the grace.
#   - perf_json_str TEXT prints TEXT as a JSON string: control characters but the tab are dropped, and \ " and the tab
#     are escaped.
#   - perf_said FILE prints the text of FILE, a command's stderr, on one line, or "no message" when it has none.
#   - perf_shell SERIAL CMD... prints what CMD prints in the shell of the device SERIAL, with the CR that an older
#     device's shell ends each line with taken off.
#   - perf_device_facts SERIAL reads the device's facts for a results file's record, each through perf_shell:
#     perf_device is them as the file keeps them, {"model": …, "sdk": …, "abi": …, "lowRam": …, "totalRamMb": …}, and
#     perf_sdk the API level alone. A fact it cannot read is null, and lowRam false.

perf_name=perf perf_usage='' perf_kill_grace_s=10 perf_device='' perf_sdk=null

# perf_setup NAME USAGE_LINE
perf_setup() { perf_name=$1 perf_usage=$2; }
say() { printf '%s: %s\n' "$perf_name" "$*" >&2; }
usage() {
  say "$1"
  echo "$perf_usage" >&2
  exit 2
}
refuse() {
  say "$1"
  exit 2
}
perf_print_usage() { echo "$perf_usage"; }

perf_check_seconds() {
  case $2 in
    '' | *[!0-9]* | 0*) usage "$1 needs a whole number of seconds above 0, not $2" ;;
  esac
}

perf_check_grace() {
  perf_kill_grace_s=${PERF_KILL_GRACE_S:-10}
  perf_check_seconds PERF_KILL_GRACE_S "$perf_kill_grace_s"
}

perf_check_device() {
  local serial=$1 listed count
  listed=$(adb -s "$serial" devices < /dev/null | tr -d '\r' |
    awk -v s="$serial" '($1 "") == s && NF >= 2 { print $2 }') || refuse 'adb devices failed'
  count=$(printf '%s' "$listed" | awk 'END { print NR }')
  case $count in
    0) refuse "$serial is not attached (adb devices)" ;;
    1) [ "$listed" = device ] || refuse "$serial is $listed, not ready (adb devices)" ;;
    *) refuse "adb devices lists $serial $count times, so -s could reach either: refusing it" ;;
  esac
}

perf_now_ms() {
  local ms
  ms=$(python3 -c 'import time; print(int(time.time() * 1000))' 2> /dev/null ||
    perl -MTime::HiRes=time -e 'printf "%d\n", time() * 1000' 2> /dev/null) || ms=''
  case $ms in '' | *[!0-9]*) refuse 'could not read the clock in milliseconds: it needs python3 or perl' ;; esac
  [ "$ms" -ge 100000000000 ] || refuse "the clock read $ms, which is not milliseconds since 1970"
  echo "$ms"
}

perf_start_group() {
  perl -e 'setpgrp(0, 0); exec { $ARGV[0] } @ARGV or die "cannot run $ARGV[0]: $!\n"' "$@" < /dev/null &
}

perf_signal_group() { kill "-$1" -- "-$2" 2> /dev/null || kill "-$1" "$2" 2> /dev/null || true; }

# Half a second, not through `sleep`: a host test's fake sleep returns at once, and the grace must be real.
perf_nap() { perl -e 'select(undef, undef, undef, 0.5)'; }

perf_stop_group() {
  local pgid=$1 i=0
  perf_signal_group TERM "$pgid"
  while kill -0 "$pgid" 2> /dev/null && [ "$i" -lt $((perf_kill_grace_s * 2)) ]; do
    perf_nap
    i=$((i + 1))
  done
  perf_signal_group KILL "$pgid"
  wait "$pgid" 2> /dev/null || true
}

perf_end_group() {
  local pgid=$1 i=0
  kill -TERM -- "-$pgid" 2> /dev/null || return 0
  while kill -0 -- "-$pgid" 2> /dev/null && [ "$i" -lt $((perf_kill_grace_s * 2)) ]; do
    perf_nap
    i=$((i + 1))
  done
  kill -KILL -- "-$pgid" 2> /dev/null || true
}

perf_json_str() {
  local s
  s=$(printf '%s' "$1" | tr -d '\000-\010\013-\037')
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}
  printf '"%s"' "$s"
}

perf_said() {
  local text
  text=$(tr '\n' ' ' < "$1" | sed 's/  *$//')
  printf '%s' "${text:-no message}"
}

perf_shell() {
  local serial=$1
  shift
  adb -s "$serial" shell "$@" < /dev/null | tr -d '\r'
}

# shellcheck disable=SC2034 # perf_sdk and perf_device are what the scripts that source this read
perf_device_facts() {
  local serial=$1 model sdk abi low_ram total_ram_mb
  model=$(perf_shell "$serial" getprop ro.product.model 2> /dev/null || true)
  sdk=$(perf_shell "$serial" getprop ro.build.version.sdk 2> /dev/null || true)
  abi=$(perf_shell "$serial" getprop ro.product.cpu.abi 2> /dev/null || true)
  low_ram=$(perf_shell "$serial" getprop ro.config.low_ram 2> /dev/null || true)
  total_ram_mb=$(perf_shell "$serial" cat /proc/meminfo 2> /dev/null |
    awk '$1 == "MemTotal:" { print int($2 / 1024) }' || true)
  case $sdk in '' | *[!0-9]*) sdk=null ;; esac
  case $total_ram_mb in '' | *[!0-9]*) total_ram_mb=null ;; esac
  [ "$low_ram" = true ] || low_ram=false
  perf_sdk=$sdk
  perf_device=$(printf '{"model": %s, "sdk": %s, "abi": %s, "lowRam": %s, "totalRamMb": %s}' \
    "$(perf_json_str "$model")" "$sdk" "$(perf_json_str "$abi")" "$low_ram" "$total_ram_mb")
}
