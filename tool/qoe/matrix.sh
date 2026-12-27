#!/usr/bin/env bash
# bash tool/qoe/matrix.sh macos|ios|android|androidtv NAME [--add=repeat|rerun ROWS]
#
# One target's whole QoE set for P1 Part 5's matrix (research A, 5.3-5.4), one run.sh invocation per step, and the
# manifest build/qoe/NAME-manifest.json that report.py reads (`report.py TARGET=build/qoe/NAME-manifest.json`):
#   NAME            the main run: every default row; then the two memory rows, each in a fresh process (--fresh)
#   NAME-rep1/rep2  the noisy subset twice more, for medians of three
#   NAME-torrent    the real torrent's three rows (they need the internet and a public swarm)
#   NAME-torrent-8090  the phones and the TV only: a foreign server on 8090 (P2 Part 1), in a process of its own
#   NAME-smoke      the real-world smoke: the public streams and build/qoe/smoke.json's sources
#   NAME-triggers   the real-life triggers the target can take
# The matrix stops after the main run when a watchdog stopped it or it printed no QOE line: that needs a look before
# two more copies of it run. Otherwise a failing step is recorded and the next one runs.
#
# --add runs ROWS once more into NAME's manifest, as NAME-addN: a repeat (one more reading of each row: the escalation
# to five readings when a median of three crossed its line) or a rerun (the rows again, joining the main run, whose
# rows they replace: an outage FAIL's one rerun). Android's television is androidtv (QOE_TV_AVD, Television_4K).
set -euo pipefail

[ $# -ge 2 ] || {
  echo 'usage: matrix.sh macos|ios|android|androidtv NAME [--add=repeat|rerun ROWS]' >&2
  exit 2
}
target=$1 name=$2
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
. "$here/qoe_lib.sh"
out=$root/build/qoe
manifest=$out/$name-manifest.json
mkdir -p "$out"

case $target in
  macos) platform=macos triggers=trigger-minimize ;;
  ios) platform=ios triggers=trigger-ios-background ;;
  android) platform=android triggers=$QOE_TRIGGERS_PHONE ;;
  androidtv)
    platform=android triggers=$QOE_TRIGGERS_TV
    export QOE_AVD=${QOE_TV_AVD:-Television_4K}
    ;;
  *)
    echo "unknown target $target" >&2
    exit 2
    ;;
esac

note() { # ROLE LOG STATUS
  qoe_note "$manifest" "$name" "$target" "$@"
}

# One run.sh invocation, and its logs into the manifest from its summary (one line per invocation).
step() { # ROLE STEPNAME ONLY [RUN.SH ARGS...]
  local role=$1 step=$2 only=$3 s=0 log rest
  shift 3
  rm -f "$out/$step-summary.txt"
  bash "$here/run.sh" "$platform" "$step" "$only" "$@" || s=$?
  if [ ! -f "$out/$step-summary.txt" ]; then
    note "$role" "$step.log" "$s"
    return "$s"
  fi
  while read -r log _ rest; do
    rest=${rest%%;*}
    case $log in
      *-fresh-*) note fresh "$log" "$rest" ;;
      *) note "$role" "$log" "$rest" ;;
    esac
  done < "$out/$step-summary.txt"
  return "$s"
}

if [ "${3:-}" != '' ]; then
  add=${3#--add=}
  rows=${4:?--add needs the rows}
  case $add in
    repeat | rerun) ;;
    *)
      echo '--add=repeat or --add=rerun' >&2
      exit 2
      ;;
  esac
  n=1
  while [ -e "$out/$name-add$n.log" ]; do
    n=$((n + 1))
  done
  step "$add" "$name-add$n" "$rows"
  exit $?
fi

if [ -e "$manifest" ]; then
  echo "$manifest exists: a matrix run takes a new NAME (--add puts more runs into this one)" >&2
  exit 1
fi
status=0
step main "$name" '' --fresh="$QOE_FRESH" || status=$?
if grep -q 'watchdog:' "$out/$name-summary.txt" 2> /dev/null || ! grep -q 'QOE {' "$out/$name.log" 2> /dev/null; then
  echo "the main run of $name needs a look before the rest of the matrix: $(head -1 "$out/$name-summary.txt" 2> /dev/null)" >&2
  exit 1
fi
step repeat "$name-rep1" "$QOE_NOISY" || status=$?
step repeat "$name-rep2" "$QOE_NOISY" || status=$?
step torrent "$name-torrent" "$QOE_TORRENT" || status=$?
# A foreign server on 8090 (P2 Part 1): the phones' TorrServer has no other port today, and the app may die or hang
# on it, so the row runs in a process of its own, stopped after 2 minutes of silence rather than 10.
case $target in
  ios | android | androidtv)
    QOE_SILENCE_LIMIT=120 step torrent "$name-torrent-8090" torrent-8090-taken || status=$?
    ;;
esac
if [ -f "$out/smoke.json" ] && ! python3 -I -B -m json.tool "$out/smoke.json" > /dev/null; then
  echo "build/qoe/smoke.json is not JSON: the smoke runs the public streams only" >&2
fi
step smoke "$name-smoke" smoke || status=$?
step triggers "$name-triggers" "$triggers" || status=$?
echo "matrix $name: exit $status; python3 -B tool/qoe/report.py $target=$manifest"
exit "$status"
