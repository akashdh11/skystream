#!/usr/bin/env bash
# bash tool/qoe/run.sh macos|ios|android NAME ONLY [--profile] [--fresh=ROW,ROW] [--skip=ROW,ROW] [--test=FILE]
#                      [--no-wait] [--app=APK] [--dart-define=...]...
#
# Runs the QoE suite on one device, with the scenario servers up for each invocation, then stops what it started
# (P1 Part 5 research A, section 3). ONLY is a QOE_ONLY list ('' runs every default row). --skip leaves rows out
# (QOE_SKIP). --fresh runs each named row in a process of its own after the main run, which skips it (the memory
# rows: A 2.4). --test runs one other integration test file instead of the suite. --profile runs `flutter drive
# --profile`, for the start rows' app part. --no-wait skips the quiet-Mac gate. Other arguments go to flutter.
# --app (Android) builds nothing: it runs the rows in an app built beforehand from this target with QOE_ONLY=ask and
# this run's ports, which asks the server for them. README.md has the build command.
#
# In build/qoe: NAME.log (and NAME-fresh-ROW.log), each beginning with a QOE-RUN line (the tree, the target, the rows)
# and beside its servers' request logs (-server.csv, -server2.csv), the Mac's load (-host.csv, from hostwatch.sh) and
# on Android its logcat (-logcat.txt), what dropbox kept of an ANR or a native crash (-anr.txt), and a bugreport
# (-bugreport.zip) after an ANR, a crash or a watchdog. NAME-summary.txt gets a line per invocation.
#
# It refuses to start with under 15 GB free or with something serving its ports, and waits (up to 45 minutes) until
# other work on the Mac takes under one core. Three watchdogs stop a hung tool (exit 3): no test started in
# QOE_LAUNCH_LIMIT s (900), a log silent for QOE_SILENCE_LIMIT s (600), (tearDownAll) for QOE_TEARDOWN_LIMIT s (300).
# A tool that failed itself (exit 79, no tests found, a lost log reader) runs once more. Every app is built with
# SKYSTREAM_NO_BACKGROUND_UPDATES=true: no extension update starts in the middle of a row.
#
# Every app is the preview flavor (--flavor preview, SKYSTREAM_CHANNEL=preview), and flutter is told to leave it
# installed (--no-uninstall, --keep-app-running): flutter works out the app id it uninstalls before the build, and
# on a fresh tree that is the production app's (Phase 1 Ruling F4).
#
#   macos    in the scratch mirror $QOE_MIRROR, refreshed from this tree first, as the test identity
#            dev.akash.skystream.qoe (QOE_MACOS_ID), which the mirror's production and preview AppInfo xcconfigs
#            both carry; its data folders are cleared before each invocation. The focus guard keeps the app
#            frontmost once the Mac is idle. The owner's apps (dev.akash.skystream, dev.akash.skystream.preview)
#            and the CS3 work's identity (.cs3mvp) are never touched.
#   ios      on the booted simulator, or QOE_SIM_NAME (iPhone 17) booted here, then shut down after; the preview
#            app (QOE_APP_ID, dev.akash.skystream.preview) is uninstalled before each invocation.
#   android  boots the QOE_AVD emulator (SkyStream_SignIn_Phone) for each invocation, after restarting adb's server
#            with mDNS off: a phone on its cellular link (the virtual Wi-Fi drops connections every 30-60 s), a
#            television with its clock set from the Mac's. Its window opens, unless QOE_NO_WINDOW=1. A device already
#            on adb (the owner's phone) is never used, unless QOE_DEVICE names its serial: then it stands for the
#            emulator, adb's server is left as it is, and it reaches the servers at 0.0.0.0, through adb reverse.
#            Not at 127.0.0.1: the Android engine gets no next film ready that comes from the device itself.
#
# The servers drive the real-life triggers (triggers.py): every emulator's serial (QOE_ADB_SERIAL), telephony for the
# phone (QOE_ADB_TELEPHONY=1), the simulator's UDID (QOE_SIM_UDID) and the app under test (QOE_APP_ID). QOE_PORT and
# QOE_PORT2 move the servers.
set -euo pipefail

usage() {
  echo 'usage: run.sh macos|ios|android NAME ONLY [--profile] [--fresh=ROW,ROW] [--skip=ROW,ROW] [--test=FILE]' \
    '[--no-wait] [--app=APK] [--dart-define=...]...' >&2
  exit 2
}
[ $# -ge 3 ] || usage
platform=$1 name=$2 only=$3
shift 3
profile=false target=integration_test/player/qoe_test.dart fresh='' skip='' app=''
extra=()
for arg in "$@"; do
  case $arg in
    --profile) profile=true ;;
    --fresh=*) fresh=${arg#--fresh=} ;;
    --skip=*) skip=${arg#--skip=} ;;
    --test=*) target=${arg#--test=} ;;
    --no-wait) export QOE_NO_WAIT=1 ;;
    --app=*) app=${arg#--app=} ;;
    *) extra+=("$arg") ;;
  esac
done
case $platform in
  macos | ios | android) ;;
  *) usage ;;
esac
case $target in
  *,* | *' '*)
    echo '--test takes one file: two in one invocation lost the second app (research A, 3.6)' >&2
    exit 2
    ;;
esac

if [ -n "$app" ]; then
  if [ "$platform" != android ]; then
    echo '--app is for Android' >&2
    exit 2
  fi
  if [ ! -f "$app" ]; then
    echo "$app: no such app" >&2
    exit 2
  fi
fi

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
. "$here/qoe_lib.sh"
# On a real phone every app reaches the servers, so they take orders only from who knows this run's word.
word=''
if [ -n "${QOE_DEVICE:-}" ]; then
  word=${QOE_WORD:-}
  if [ -z "$word" ] && [ -n "$app" ]; then
    echo '--app on a real phone needs QOE_WORD, the word that the app was built with (--dart-define=QOE_WORD=...)' >&2
    exit 2
  fi
  [ -n "$word" ] || word=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
fi
out=$root/build/qoe
port=${QOE_PORT:-18081} port2=${QOE_PORT2:-18082} tls_port=${QOE_TLS_PORT:-18443}
app_id=${QOE_APP_ID:-dev.akash.skystream.preview}
macos_id=${QOE_MACOS_ID:-dev.akash.skystream.qoe}
mkdir -p "$out"
qoe_disk_ok "$root" || exit 1
[ -f "$root/tool/qoe/media/big4k.mp4" ] || bash "$root/tool/qoe/mkmedia.sh" "$root/tool/qoe/media"
# A server left running from elsewhere would answer in this run's place, and this run's would fail to start unseen.
for p in "$port" "$port2" "$tls_port"; do
  if lsof -nP -iTCP:"$p" -sTCP:LISTEN > /dev/null; then
    echo "port $p is taken: stop what serves it first" >&2
    exit 1
  fi
done

# The app's own TorrServer takes 8090 when it is free and another port when it isn't (P1 Part 5, Task 10), so on the
# Mac the torrent rows' read-back of 8090 would read someone else's server.
if [ "$platform" = macos ] && [ "${only#*torrent-}" != "$only" ] && lsof -nP -iTCP:8090 -sTCP:LISTEN > /dev/null; then
  echo "port 8090 is taken on the Mac: the app's TorrServer starts on another port there, and the torrent rows" \
    'read back whatever serves 8090' >&2
fi

servers='' watch='' current=$name
# Waits for them too: until they are gone the next run finds their ports taken.
end_servers() {
  local pid
  for pid in $servers; do
    kill "$pid" 2> /dev/null || true
  done
  for pid in $servers; do
    wait "$pid" 2> /dev/null || true
  done
  servers=''
}
finish() {
  [ -z "$watch" ] || kill "$watch" 2> /dev/null || true
  end_servers
  qoe_android_end "$out/$current" "${QOE_WATCHDOG:-}" "$app_id"
  qoe_guard_stop
  if [ -n "$QOE_SIM_BOOTED" ]; then
    xcrun simctl shutdown "$QOE_SIM_BOOTED" || true
  fi
}
trap finish EXIT

# The tls13-only row's CA, fresh for each run (P2 Part 1, R9). The iOS simulator trusts it, in its own keychain, and
# an Android emulator, until it ends (qoe_android_trust). macOS and a real phone would need the owner's trust stores, so
# the row is skipped there (QOE_TLS_TRUST=none). On Android the app's proxy reads it with Dart's TLS, as in the VMs.
rm -rf "$out/tls"
bash "$here/mkca.sh" "$out/tls" $([ "$platform" != android ] || echo vm) > /dev/null
# On macOS the app gets it (QOE_TLS_CA): Dart's own TLS trusts it then, in that process alone (the row inline-dns).
tls_ca=''
[ "$platform" = macos ] && tls_ca=$(base64 < "$out/tls/ca.pem" | tr -d '\n')
workdir=$root device='' host=127.0.0.1 tls_trust=none
case $platform in
  macos)
    : "${QOE_MIRROR:?set QOE_MIRROR to the scratch mirror}"
    case $macos_id in
      *.qoe) ;;
      *)
        echo 'QOE_MACOS_ID must be a *.qoe test identity' >&2
        exit 2
        ;;
    esac
    mkdir -p "$QOE_MIRROR/macos/Runner/Configs"
    rsync -a --delete --exclude .git --exclude build --exclude .dart_tool --exclude .superpowers \
      --exclude dart-defines.json --exclude tool/qoe/media --exclude macos/Runner/Configs/AppInfo.xcconfig \
      --exclude macos/Runner/Configs/AppInfo-preview.xcconfig "$root/" "$QOE_MIRROR/"
    for config in AppInfo AppInfo-preview; do
      sed -E "s/^PRODUCT_BUNDLE_IDENTIFIER = dev\.akash\.skystream(\.preview)?$/PRODUCT_BUNDLE_IDENTIFIER = $macos_id/" \
        "$root/macos/Runner/Configs/$config.xcconfig" > "$QOE_MIRROR/macos/Runner/Configs/$config.xcconfig"
      grep -q "^PRODUCT_BUNDLE_IDENTIFIER = $macos_id\$" "$QOE_MIRROR/macos/Runner/Configs/$config.xcconfig"
    done
    workdir=$QOE_MIRROR device=macos
    mode=Debug
    $profile && mode=Profile
    qoe_guard_start "$QOE_MIRROR/build/macos/Build/Products/$mode-preview/SkyStream Preview.app/Contents/MacOS/SkyStream Preview" \
      "$out/$name-focus.log"
    ;;
  ios)
    # The simulator boots before the gate: its disk image's I/O loads the Mac for minutes (P1 Part 2).
    qoe_ios_device
    device=$QOE_SIM
    xcrun simctl keychain "$device" add-root-cert "$out/tls/ca.pem"
    tls_trust=simulator
    ;;
  android)
    qoe_android_server || exit 1
    host=10.0.2.2
    [ -z "${QOE_DEVICE:-}" ] || host=0.0.0.0 # not 127.0.0.1, see above
    ;;
esac
qoe_gate "$out/$name-host.csv"

# One flutter invocation, with its own servers, host log and, on Android, its own boot.
invoke() { # BASE ONLY SKIP
  local base=$1 only=$2 skip=$3 log="$out/$1.log" status=0 t defines lines summary
  current=$base QOE_WATCHDOG='' QOE_RETRIED='' QOE_EVIDENCE=''
  # The iOS simulator's runtime is a compressed disk image, and diskimagesiod decompresses its every read: in the
  # rows, 3.2-3.7 cores of the run's own work, and never the top other process on the phone, the TV or macOS (P1
  # Part 5). The gate above still waits its boot out.
  local own=''
  [ "$platform" = ios ] && own='diskimagesiod|simdiskimaged'
  QOE_HOST_OWN=$own bash "$here/hostwatch.sh" watch "$out/$base-host.csv" &
  watch=$!
  case $platform in
    android)
      if ! qoe_android_boot "$out/$base"; then
        echo "$base.log exit 1; the emulator did not boot" | tee -a "$out/$name-summary.txt"
        return 1
      fi
      device=$QOE_EMULATOR tls_trust=none
      [ -n "${QOE_DEVICE:-}" ] || ! qoe_android_trust "$device" "$out/tls/ca.pem" || tls_trust=emulator
      ;;
    ios) xcrun simctl uninstall "$device" "$app_id" > /dev/null 2>&1 || true ;;
    macos) qoe_macos_clean "$macos_id" ;;
  esac
  t=$platform
  if [ "$platform" = android ] && [ -z "$QOE_PHONE" ]; then
    t=androidtv
  fi
  # The servers start once the device is known, so that they can drive its triggers. The second is the two-source
  # rows' other host: the same media on another port, with its own link and log.
  export QOE_ROWS=$only QOE_ROWS_SKIP=$skip QOE_ADB_REAL=${QOE_DEVICE:+1} QOE_WORD=$word
  QOE_ADB_SERIAL=$QOE_EMULATOR QOE_ADB_TELEPHONY=${QOE_PHONE:+1} QOE_SIM_UDID=$QOE_SIM QOE_APP_ID=$app_id \
    python3 "$root/tool/qoe/server.py" "$root/tool/qoe/media" "$port" --bind 127.0.0.1 \
    --tls-port "$tls_port" --tls-cert "$out/tls/leaf.pem" --tls-key "$out/tls/leaf.key" \
    --log "$out/$base-server.csv" > /dev/null 2>&1 &
  servers=$!
  QOE_ADB_SERIAL=$QOE_EMULATOR QOE_ADB_TELEPHONY=${QOE_PHONE:+1} QOE_SIM_UDID=$QOE_SIM QOE_APP_ID=$app_id \
    python3 "$root/tool/qoe/server.py" "$root/tool/qoe/media" "$port2" --bind 127.0.0.1 \
    --log "$out/$base-server2.csv" > /dev/null 2>&1 &
  servers="$servers $!"
  defines=(--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true "--dart-define=QOE_HOST=$host" "--dart-define=QOE_PORT=$port"
    "--dart-define=QOE_PORT2=$port2" "--dart-define=QOE_ONLY=$only" "--dart-define=QOE_SKIP=$skip"
    --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true "--dart-define=QOE_TLS_PORT=$tls_port"
    "--dart-define=QOE_TLS_TRUST=$tls_trust"
    "--dart-define=CS3_TEST_EXTENSION=http://$host:$port/_fixture/SkyStreamTest.cs3")
  [ -z "$word" ] || defines+=("--dart-define=QOE_WORD=$word")
  cd "$workdir"
  if [ -n "$tls_ca" ]; then
    defines+=("--dart-define=QOE_TLS_CA=$tls_ca")
  fi
  if [ -n "$app" ]; then
    local mode=--debug
    $profile && mode=--profile
    qoe_flutter "$log" "$(qoe_header "$root" "$base" "$t" "$only" "$skip" "$profile")" \
      flutter drive "$mode" --no-pub --keep-app-running --use-application-binary "$app" \
      --driver test_driver/integration_test.dart --target "$target" -d "$device" || status=$?
  elif $profile; then
    qoe_flutter "$log" "$(qoe_header "$root" "$base" "$t" "$only" "$skip" true)" \
      flutter drive --profile --keep-app-running --driver test_driver/integration_test.dart --target "$target" -d "$device" \
      "${defines[@]}" ${extra[@]+"${extra[@]}"} || status=$?
  else
    qoe_flutter "$log" "$(qoe_header "$root" "$base" "$t" "$only" "$skip" false)" \
      flutter test "$target" -d "$device" --no-uninstall "${defines[@]}" ${extra[@]+"${extra[@]}"} || status=$?
  fi
  cd "$root"
  end_servers
  if [ "$platform" = android ]; then
    qoe_android_end "$out/$base" "$QOE_WATCHDOG" "$app_id"
  fi
  kill "$watch" 2> /dev/null || true
  watch=''
  lines=$(grep -c 'QOE {' "$log" || true)
  summary="$base.log exit $status; $lines QOE lines"
  summary+="${QOE_RETRIED:+; $QOE_RETRIED}${QOE_WATCHDOG:+; watchdog: $QOE_WATCHDOG}${QOE_EVIDENCE:+; $QOE_EVIDENCE}"
  echo "$summary" | tee -a "$out/$name-summary.txt"
  return "$status"
}

status=0
main_skip=$(printf '%s\n%s\n' "$skip" "$fresh" | grep . | paste -sd, - || true)
invoke "$name" "$only" "$main_skip" || status=$?
for row in ${fresh//,/ }; do
  invoke "$name-fresh-$row" "$row" "$skip" || {
    s=$?
    [ "$status" = 0 ] && status=$s
  }
done
exit "$status"
