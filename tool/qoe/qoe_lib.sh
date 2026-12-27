# qoe_lib.sh: what run.sh, matrix.sh and the VM rounds share (sourced, never run). P1 Part 5
# research A, section 3.
#
# Knobs (environment, seconds unless said): QOE_MIN_FREE_GB (15), QOE_POLL (10, the watchdogs' look),
# QOE_LAUNCH_LIMIT (900), QOE_SILENCE_LIMIT (600), QOE_TEARDOWN_LIMIT (300), QOE_BOOT_POLL (2), QOE_AVD
# (SkyStream_SignIn_Phone), QOE_COLD_BOOT=1 (boot without the snapshot: the TV clock's fallback), QOE_SIM_NAME
# (iPhone 17), QOE_NO_WAIT=1 (no quiet-Mac gate), ANDROID_HOME, ANDROID_AVD_HOME.
# Beside other runs on one Mac: QOE_EMU_PORT is the run's own console port, so its emulator boots read-only beside any
# others and adb's server is left as it is; QOE_SIM_NAME, when set, is the only simulator the run takes.

QOE_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# The matrix's row sets (research A, 1.4 and 5.3; research B, 3.5), for matrix.sh and the VM rounds.
# The rows too noisy to read from one run, and the new rows of the same kinds.
QOE_NOISY=start-mp4-8M,start-mkv-8M,start-hls-8M,start-mp4-30M,live-ts-start,seeks-mp4-30M,seeks-mp4-8M,seeks-hls-8M
QOE_NOISY+=,seeks-hls-30M,storm-mp4-30M,weak-hls-3500,collapse-hls,live-hls-start,leave-during-stall-hls
QOE_NOISY+=,pick-during-stall,storm-mp4-8M
# The memory rows, each in a process of its own.
QOE_FRESH=memory-mp4-30M,memory-4k
QOE_TORRENT=torrent-sintel,torrent-sintel-again,torrent-sintel-720p
# P2 Part 1's rows (its plan, Task 5): the hostile hosts, the headers, TLS 1.3, and four of P1's outage rows.
# torrent-8090-taken is asked for by name only, in a process of its own (matrix.sh).
QOE_P2_PART1=header-cookie-hls,header-dash,php-playlist,login-hls,norange-mp4,onecon-mp4,etagflip-mp4,chunked-mp4,burst503-hls
QOE_P2_PART1+=,lostpart-hls,tls13-only,drop20-mp4,drop20-hls,drop60-hls,busy503-ra
# The rows of an engine behind the player's port (plan NP-07, Task 8; README, "The new engines' rows"), and ten opens.
QOE_NEW_ENGINE=back-seek,back-seek-2s,budget-20m,live-hls-throttle,clearkey-1,clearkey-2,mkv-cues-end,ass-heavy
QOE_NEW_ENGINE+=,pgs,next-ready,slow-2src,open-close-10
# The start rows a profile build is run for (the app part, spec 1.8).
QOE_STARTS=start-mp4-8M,start-mkv-8M,start-hls-8M,start-mp4-30M,live-ts-start
# The triggers each target takes. Frozen last: after a minute away the app is frozen (research B, finding 2).
QOE_TRIGGERS_PHONE=trigger-home,trigger-home-paused,trigger-recents,trigger-screen,trigger-call,trigger-pip
QOE_TRIGGERS_PHONE+=,trigger-pip-home,trigger-pip-drop,trigger-airplane,trigger-handover,trigger-doze-standin,trigger-frozen
QOE_TRIGGERS_TV=trigger-tv-home,trigger-standby,trigger-home-paused
QOE_TRIGGERS_VM=trigger-vm-pause,trigger-vm-pause-drop,trigger-vm-unplug,trigger-vm-blackhole,trigger-minimize
QOE_EMULATOR='' QOE_PHONE='' QOE_LOGCAT_PID='' QOE_SIM='' QOE_SIM_BOOTED='' QOE_WATCHDOG='' QOE_RETRIED='' QOE_ADB_STARTS=0
QOE_EVIDENCE='' QOE_GUARD_PID=''

# At least QOE_MIN_FREE_GB free where the run writes (P1's device rule: 15 GB).
qoe_disk_ok() { # DIR
  local need=${QOE_MIN_FREE_GB:-15} free
  free=$(df -k "$1" | awk 'NR == 2 {print int($4 / 1048576)}')
  if [ "${free:-0}" -lt "$need" ]; then
    echo "only ${free:-0} GB free on the Mac: a device run needs ${need} GB" >&2
    return 1
  fi
}

# The quiet-Mac gate (hostwatch.sh gate), unless QOE_NO_WAIT=1.
qoe_gate() { # HOSTCSV
  if [ "${QOE_NO_WAIT:-}" = 1 ]; then
    return 0
  fi
  bash "$QOE_HERE/hostwatch.sh" gate "$1"
}

# A log's first line: what report.py reads as the run's tree, target and rows.
qoe_header() { # ROOT NAME TARGET ONLY SKIP PROFILE
  local tree dirty=false
  tree=$(git -C "$1" rev-parse --short HEAD 2> /dev/null || echo unknown)
  if [ -n "$(git --no-optional-locks -C "$1" status --porcelain --untracked-files=no 2> /dev/null | head -1)" ]; then
    dirty=true
  fi
  python3 -I -B -c '
import json, sys, time
name, target, only, skip, profile, tree, dirty = sys.argv[1:8]
print("QOE-RUN " + json.dumps({"name": name, "target": target, "only": only, "skip": skip, "profile": profile == "true",
                               "tree": tree, "dirty": dirty == "true", "startedMs": round(time.time() * 1000)}))' \
    "$2" "$3" "$4" "$5" "$6" "$tree" "$dirty"
}

# One run into a manifest (report.py's MANIFEST): its role, its log (relative to the manifest) and how it ended.
qoe_note() { # MANIFEST NAME TARGET ROLE LOG STATUS
  python3 -I -B - "$@" << 'PY'
import json, os, sys
path, name, target, role, log, status = sys.argv[1:7]
manifest = {'name': name, 'target': target, 'runs': []}
if os.path.exists(path):
    with open(path) as f:
        manifest = json.load(f)
manifest['runs'].append({'role': role, 'log': log, 'exit': int(status)})
with open(path, 'w') as f:
    json.dump(manifest, f, indent=1)
    f.write('\n')
PY
}

# Whether the tool itself failed rather than a test: flutter's exit 79, no tests found, or a lost log reader
# (research A, 3.6-3.7).
qoe_tool_failed() { # LOG STATUS
  [ "$2" = 79 ] || grep -qE 'No tests were found|The log reader stopped unexpectedly' "$1"
}

# Runs CMD in a process group of its own with its output appended to LOG, and stops the group when it hangs: no test
# started in QOE_LAUNCH_LIMIT, the log silent for QOE_SILENCE_LIMIT, or (tearDownAll) for QOE_TEARDOWN_LIMIT after
# the last result. An integration test has no timeout of its own (Timeout.none), so nothing else would. Status: CMD's,
# or 3 with QOE_WATCHDOG saying why.
qoe_watched() { # LOG CMD...
  local log=$1 pid status=0 started now age why=''
  shift
  local poll=${QOE_POLL:-10} launch=${QOE_LAUNCH_LIMIT:-900} silence=${QOE_SILENCE_LIMIT:-600}
  local teardown=${QOE_TEARDOWN_LIMIT:-300}
  perl -e 'setpgrp(0, 0); exec @ARGV or die "cannot run $ARGV[0]: $!\n"' -- "$@" >> "$log" 2>&1 &
  pid=$!
  started=$(date +%s)
  while kill -0 "$pid" 2> /dev/null; do
    sleep "$poll"
    if ! kill -0 "$pid" 2> /dev/null; then
      break
    fi
    now=$(date +%s)
    age=$((now - $(stat -f %m "$log")))
    if ! grep -qE '^[0-9]+:[0-9]+ \+[0-9]+|QOE \{|All tests passed|Some tests failed' "$log"; then
      if [ $((now - started)) -ge "$launch" ]; then
        why="no test started in $((now - started)) s"
      fi
    elif tail -n 1 "$log" | grep -q '(tearDownAll)$'; then
      if [ "$age" -ge "$teardown" ]; then
        why="in (tearDownAll) for $age s after the last result"
      fi
    elif [ "$age" -ge "$silence" ]; then
      why="the log silent for $age s"
    fi
    if [ -n "$why" ]; then
      echo "QOE-WATCHDOG $why: the tool was stopped" >> "$log"
      kill -TERM -- "-$pid" 2> /dev/null || true
      for _ in $(seq 20); do
        kill -0 -- "-$pid" 2> /dev/null || break
        sleep 0.1
      done
      kill -KILL -- "-$pid" 2> /dev/null || true
      wait "$pid" 2> /dev/null || true
      QOE_WATCHDOG=$why
      return 3
    fi
  done
  wait "$pid" || status=$?
  return "$status"
}

# qoe_watched with the log's first line written first, and once more when the tool itself failed; the first try's log
# is kept as LOG-try1.log and QOE_RETRIED says why.
qoe_flutter() { # LOG HEADER CMD...
  local log=$1 header=$2 try status
  shift 2
  for try in 1 2; do
    printf '%s\n' "$header" > "$log"
    status=0
    qoe_watched "$log" "$@" || status=$?
    if [ "$try" = 1 ] && [ "$status" != 0 ] && [ "$status" != 3 ] && qoe_tool_failed "$log" "$status"; then
      mv "$log" "${log%.log}-try1.log"
      QOE_RETRIED="the tool failed (exit $status): ran it once more"
      continue
    fi
    return "$status"
  done
}

# --- Android

# The emulators adb lists: with QOE_EMU_PORT, only the run's own.
qoe_emulators() {
  adb devices | awk -v own="${QOE_EMU_PORT:+emulator-$QOE_EMU_PORT}" \
    'NR > 1 && $1 ~ /^emulator-/ && (own == "" || $1 == own) {print $1}'
}

# adb's server for a run, or status 1 when the run's emulator can't boot beside one that is up. Without QOE_EMU_PORT the
# run is alone: a fresh server, since adb's mDNS reached the owner's phone and crashed the server twice (P1 Part 2),
# started at once, or the owner's IDE, whose `flutter daemon` polls the devices, would start one without the setting,
# and that one dialled the phone and died on a kick, cutting the run off its emulator (P2 Part 1). With it the server
# stays: it may serve other runs' emulators, which a new one would not find again beyond port 5585.
qoe_android_server() {
  # A real phone (QOE_DEVICE): its server is somebody else's too, so it is never ended.
  [ -z "${QOE_DEVICE:-}" ] || return 0
  export ADB_MDNS_AUTO_CONNECT=0
  if qoe_emulators | grep -q .; then
    if [ -n "${QOE_EMU_PORT:-}" ]; then
      echo "emulator-$QOE_EMU_PORT is already running" >&2
    else
      echo 'an emulator is already running: one at a time' >&2
    fi
    return 1
  fi
  if [ -z "${QOE_EMU_PORT:-}" ]; then
    adb kill-server > /dev/null 2>&1 || true
    adb start-server > /dev/null 2>&1 || true
  fi
}

# Boots QOE_AVD from its snapshot, without saving it, and gets it ready: a phone on its cellular link, a television's
# clock set from the Mac's, logcat cleared and kept in BASE-logcat.txt, and the device's clock beside the Mac's in
# BASE-host.csv. It opens its window, for whoever wants to watch: QOE_NO_WINDOW=1 boots without one. Sets
# QOE_EMULATOR, and QOE_PHONE when it has telephony. With QOE_DEVICE nothing boots (qoe_phone_ready).
qoe_android_boot() { # BASE
  if [ -n "${QOE_DEVICE:-}" ]; then
    qoe_phone_ready "$1"
    return
  fi
  local base=$1 avd=${QOE_AVD:-SkyStream_SignIn_Phone} poll=${QOE_BOOT_POLL:-2} e='' i port=${QOE_EMU_PORT:-}
  local emulator="${ANDROID_HOME:-$HOME/Library/Android/sdk}/emulator/emulator"
  QOE_ADB_STARTS=$(qoe_adb_starts)
  # A lock an emulator left when it died stops the next boot (P1 Part 2).
  if ! pgrep -f qemu-system > /dev/null; then
    rm -f "${ANDROID_AVD_HOME:-$HOME/.android/avd}/$avd.avd/"*.lock
  fi
  "$emulator" -avd "$avd" ${port:+-port "$port" -read-only -gpu host} -no-snapshot-save ${QOE_NO_WINDOW:+-no-window} -no-audio \
    -no-metrics -crash-report-mode never \
    ${QOE_COLD_BOOT:+-no-snapshot-load} > /dev/null 2>&1 &
  for i in $(seq 90); do
    e=$(qoe_emulators | sed -n 1p)
    [ -n "$e" ] && break
    sleep "$poll"
  done
  if [ -z "$e" ]; then
    echo "the $avd emulator did not come up" >&2
    return 1
  fi
  QOE_EMULATOR=$e QOE_PHONE=''
  adb -s "$e" wait-for-device
  for i in $(seq 150); do
    [ "$(adb -s "$e" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break
    sleep "$poll"
  done
  if adb -s "$e" shell service check phone | grep -q 'not found'; then
    # Before logcat: adb root restarts the device's adbd.
    qoe_tv_clock "$e"
  else
    adb -s "$e" shell svc wifi disable
    adb -s "$e" shell svc data enable
    QOE_PHONE=$e
  fi
  qoe_clock_line "$e" "$base-host.csv"
  adb -s "$e" logcat -b all -c
  rm -f "$base-logcat.txt.stop"
  qoe_logcat "$e" "$base-logcat.txt" &
  QOE_LOGCAT_PID=$!
}

# A real phone instead of an emulator: the preview app off with all it kept, the screen on, and the Mac's servers there
# through adb reverse.
qoe_phone_ready() { # BASE
  local base=$1 e=$QOE_DEVICE p
  [ "$(adb -s "$e" get-state 2> /dev/null)" = device ] || { echo "$e doesn't answer" >&2; return 1; }
  QOE_EMULATOR=$e QOE_PHONE=$e QOE_ADB_STARTS=$(qoe_adb_starts)
  adb -s "$e" uninstall "$app_id" > /dev/null 2>&1 || true
  for p in "$port" "$port2" "$tls_port"; do adb -s "$e" reverse "tcp:$p" "tcp:$p" > /dev/null || return 1; done
  adb -s "$e" shell input keyevent KEYCODE_WAKEUP
  qoe_clock_line "$e" "$base-host.csv"
  adb -s "$e" logcat -b all -c || true
  rm -f "$base-logcat.txt.stop"
  qoe_phone_logcat "$e" "$base-logcat.txt" &
  QOE_LOGCAT_PID=$!
}

# The log of a real phone has what its owner's other apps say. FILE gets the lines of the app's own user, from when the
# run has installed it: 10404, or 10404,1010404 with a second profile.
qoe_phone_logcat() { # SERIAL FILE
  local own=''
  while [ ! -e "$2.stop" ]; do
    own=$(adb -s "$1" shell pm list packages -U "$app_id" 2> /dev/null | tr -d '\r' \
      | sed -n "s/^package:${app_id//./\\.} uid:\([0-9][0-9,]*\)\$/\1/p") || true
    [ -z "$own" ] || { qoe_logcat "$1" "$2" "$own"; return 0; }
    sleep "${QOE_BOOT_POLL:-2}"
  done
}

# Writes FILE from the emulator's logcat. A reader that ends while the emulator lives - adb's server killed under it,
# as Android Studio's own adb calls did (P2 Part 2 research E, section 5) - starts again from its last line's time.
# FILE.stop, which qoe_android_end makes, ends it. With UIDS only what these users of the device say.
qoe_logcat() { # SERIAL FILE [UIDS]
  local e=$1 file=$2 own=${3:+--uid=$3} since
  adb -s "$e" logcat -v threadtime $own > "$file" 2>&1
  while [ ! -e "$file.stop" ] && adb -s "$e" get-state > /dev/null 2>&1; do
    since=$(grep -oE '^[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}' "$file" | tail -1)
    echo "--- the logcat reader ended; started again at $(date +%H:%M:%S)" >> "$file"
    if [ -n "$since" ]; then
      adb -s "$e" logcat -v threadtime -T "$since" $own >> "$file" 2>&1
    else
      adb -s "$e" logcat -v threadtime $own >> "$file" 2>&1
    fi
    sleep 1
  done
}

# How many times adb's server has started, as its log says (`--- adb starting`): the count over an invocation is
# how often something restarted it under the run.
qoe_adb_starts() {
  local n
  n=$(grep -c -- '--- adb starting' "${TMPDIR:-/tmp}/adb.$(id -u).log" 2> /dev/null) || true
  echo "${n:-0}"
}

# A television starts every boot at its snapshot's time, days behind the Mac (research A, 3.5): set from the Mac's
# clock as root, and checked to within 2 s.
qoe_tv_clock() { # SERIAL
  local e=$1 off
  if adb -s "$e" root 2>&1 | grep -qiE 'cannot|production'; then
    echo "clock: $e has no root, so its clock stays where its snapshot left it (QOE_COLD_BOOT=1 boots it cold)" >&2
    return 0
  fi
  adb -s "$e" wait-for-device
  adb -s "$e" shell date -u "$(date -u +%m%d%H%M%Y.%S)" > /dev/null
  off=$(($(adb -s "$e" shell date +%s | tr -d '\r') - $(date +%s)))
  if [ "${off#-}" -gt 2 ]; then
    echo "clock: $e is still $off s off the Mac" >&2
  fi
  adb -s "$e" unroot > /dev/null 2>&1 || true
  adb -s "$e" wait-for-device
}

# Has an emulator trust the run's test CA until it ends: a cover over the system's certificates, with all of them and this
# one, under both names that a TLS library may look for. Status 1 on Android 14 and later, whose certificates lie
# elsewhere, and where the shell can't become root.
qoe_android_trust() { # SERIAL CA
  local old new
  old=$(openssl x509 -in "$2" -noout -subject_hash_old) new=$(openssl x509 -in "$2" -noout -subject_hash)
  adb -s "$1" shell "su 0 sh -c 'set -e; [ \$(getprop ro.build.version.sdk) -le 33 ]; \
c=/system/etc/security/cacerts t=/data/local/tmp/qoe-cacerts; rm -rf \$t; mkdir \$t; cp \$c/* \$t/; \
cat > \$t/$old.0; cp \$t/$old.0 \$t/$new.0; mount -t tmpfs tmpfs \$c; cp \$t/* \$c/; rm -r \$t; \
chmod 755 \$c; chmod 644 \$c/*; chcon -R u:object_r:system_file:s0 \$c'" < "$2" > /dev/null 2>&1
}

# The device's clock minus the Mac's, as a line of the host log (report.py prints it in the column's header).
qoe_clock_line() { # SERIAL HOSTCSV
  local host device
  host=$(date +%s)
  device=$(adb -s "$1" shell date +%s | tr -d '\r')
  echo "clock,$host,$(((device - host) * 1000))" >> "$2"
}

# After a run on the emulator: the clock again, the app's ANRs and the crashes in its logcat, what dropbox kept of
# them, how often adb's server started again under the run, and a bugreport after an ANR, a crash or a watchdog (a
# snapshot boot loses /data/anr at shutdown); then the emulator stopped. QOE_EVIDENCE says what was found. An ANR is
# APP's own ActivityManager line: WindowManager says each again, and another app's isn't the run's.
qoe_android_end() { # BASE FIRED APP
  local base=$1 fired=$2 app=$3 e=$QOE_EMULATOR anr fatal restarts i
  [ -n "$e" ] || return 0
  qoe_clock_line "$e" "$base-host.csv" || true
  if [ -n "$QOE_LOGCAT_PID" ]; then
    touch "$base-logcat.txt.stop"
    for i in 1 2 3 4 5 6 7 8 9 10; do
      pkill -P "$QOE_LOGCAT_PID" 2> /dev/null || true
      kill -0 "$QOE_LOGCAT_PID" 2> /dev/null || break
      sleep 0.2
    done
    kill "$QOE_LOGCAT_PID" 2> /dev/null || true
    rm -f "$base-logcat.txt.stop"
    QOE_LOGCAT_PID=''
  fi
  if [ -n "${QOE_DEVICE:-}" ]; then
    # The system says it, not the app: of what it says only the lines about this app.
    adb -s "$e" logcat -d -v threadtime -s ActivityManager:E < /dev/null 2> /dev/null \
      | grep -F "ANR in $app" >> "$base-logcat.txt" || true
  fi
  anr=$(grep -cE "ActivityManager: ANR in ${app//./\\.}([ (]|\$)" "$base-logcat.txt" 2> /dev/null || true)
  fatal=$(grep -c 'FATAL EXCEPTION' "$base-logcat.txt" 2> /dev/null || true)
  # A phone's dropbox has the crashes of its owner's other apps too.
  [ -n "${QOE_DEVICE:-}" ] || {
    adb -s "$e" shell dumpsys dropbox --print data_app_anr
    adb -s "$e" shell dumpsys dropbox --print data_app_native_crash
  } > "$base-anr.txt" 2>&1 || true
  QOE_EVIDENCE="ANR ${anr:-0}, FATAL ${fatal:-0}"
  restarts=$(($(qoe_adb_starts) - QOE_ADB_STARTS))
  if [ "$restarts" -gt 0 ]; then
    QOE_EVIDENCE="$QOE_EVIDENCE, adb restarted ${restarts}×"
  fi
  if [ -n "${QOE_DEVICE:-}" ]; then
    # Somebody's own phone: no bugreport, and it stays on, with its networks as they were.
    adb -s "$e" shell am force-stop "$app" || true
    for i in "$port" "$port2" "$tls_port"; do adb -s "$e" reverse --remove "tcp:$i" > /dev/null 2>&1 || true; done
    QOE_EMULATOR='' QOE_PHONE=''
    return 0
  fi
  if [ "${anr:-0}" -gt 0 ] || [ "${fatal:-0}" -gt 0 ] || [ -n "$fired" ]; then
    adb -s "$e" bugreport "$base-bugreport.zip" > /dev/null 2>&1 || true
    QOE_EVIDENCE="$QOE_EVIDENCE, $(basename "$base")-bugreport.zip"
  fi
  if [ -n "$QOE_PHONE" ]; then
    adb -s "$e" shell svc wifi enable || true
  fi
  adb -s "$e" emu kill > /dev/null 2>&1 || true
  for i in $(seq 30); do
    qoe_emulators | grep -q . || break
    sleep "${QOE_BOOT_POLL:-2}"
  done
  QOE_EMULATOR='' QOE_PHONE=''
}

# --- iOS

# The booted simulator, or QOE_SIM_NAME booted here (QOE_SIM_BOOTED then names it, for the shutdown after). With
# QOE_SIM_NAME set no other simulator is taken, booted or not: it may be another session's.
qoe_ios_device() {
  local booted name=${QOE_SIM_NAME:-iPhone 17}
  booted=$(xcrun simctl list devices booted | grep -E "^ *${QOE_SIM_NAME:+$QOE_SIM_NAME \\(}" \
    | sed -n 's/.*(\([0-9A-F-]\{36\}\)) (Booted).*/\1/p' || true)
  case $(printf '%s\n' "$booted" | grep -c .) in
    1) QOE_SIM=$booted ;;
    0)
      QOE_SIM=$(xcrun simctl list devices available | grep -m1 "^ *$name (" | grep -o '[0-9A-F-]\{36\}' || true)
      if [ -z "$QOE_SIM" ]; then
        echo "no $name simulator to boot" >&2
        return 1
      fi
      xcrun simctl boot "$QOE_SIM"
      xcrun simctl bootstatus "$QOE_SIM" -b > /dev/null
      QOE_SIM_BOOTED=$QOE_SIM
      ;;
    *)
      echo 'more than one simulator is booted: one at a time' >&2
      return 1
      ;;
  esac
}

# --- macOS

# The QoE identity's own data, gone before each invocation (research A, 3.9): only a *.qoe identity, never the owner's
# app or the CS3 work's. Its Preferences folder is what an older build's player left, its vlcrc (plan 2I, Ruling
# 2I-34); the defaults beside it, the identity's .plist, go through `defaults delete`.
qoe_macos_clean() { # ID
  local id=$1
  case $id in
    *.qoe) ;;
    *)
      echo "refusing to clear $id: only a *.qoe test identity" >&2
      return 1
      ;;
  esac
  rm -rf "$HOME/Library/Application Support/$id" "$HOME/Library/Caches/$id" "$HOME/Library/HTTPStorages/$id" \
    "$HOME/Library/WebKit/$id" "$HOME/Library/Saved Application State/$id.savedState" "$HOME/Library/Preferences/$id"
  defaults delete "$id" > /dev/null 2>&1 || true
}

qoe_guard_start() { # PATTERN LOG
  if [ "$(defaults read com.apple.WindowManager GloballyEnabled 2> /dev/null || true)" = 1 ]; then
    echo 'Stage Manager is on: the focus guard raises the test app once the Mac is idle 60 s'
  fi
  bash "$QOE_HERE/macos_focus_guard.sh" "$1" "$2" &
  QOE_GUARD_PID=$!
}

qoe_guard_stop() {
  if [ -n "$QOE_GUARD_PID" ]; then
    kill "$QOE_GUARD_PID" 2> /dev/null || true
    QOE_GUARD_PID=''
  fi
}
