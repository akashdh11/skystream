#!/usr/bin/env bash
# bash tool/qoe/hostwatch.sh sample | watch FILE | gate FILE
#
# The Mac's own load beside a QoE run (P1 Part 5 research A, 3.1). An emulator on a loaded Mac measures the Mac, and
# a gate on the load average waits out the run's own last emulator too, so this counts other work directly: the CPU
# of every process but the run's own (the emulator, flutter and dart, Gradle's java, adb, xcodebuild, the simulator,
# the app, the scenario servers and their ffmpeg feed), as a percentage of one core.
#
#   sample      prints other work's CPU and its busiest process
#   watch FILE  appends `load,EPOCH,LOAD1,LOAD5,LOAD15,OTHER_PCT,TOP` every QOE_HOST_INTERVAL s (30) until stopped
#   gate FILE   waits until other work takes under one core at two looks QOE_GATE_INTERVAL s (30) apart, for at most
#               QOE_GATE_LIMIT s (2700), then appends `gate,EPOCH,WAITED_S,quiet|loaded` and prints the verdict
set -uo pipefail

OWN='qemu-system|/emulator( |$)|flutter|bin/dart|java|gradle|(^|/)adb( |$)|xcodebuild|CoreSimulator|launchd_sim|SkyStream|tool/qoe/server.py|http.server|ffmpeg|hostwatch|^ps '
# More of the run's own, as the run says (QOE_HOST_OWN, an extended regex): run.sh's iOS rows add the simulator's
# disk image services.
if [ -n "${QOE_HOST_OWN:-}" ]; then
  OWN="$OWN|$QOE_HOST_OWN"
fi

# Prints "PCT TOP": other work's CPU summed, and the busiest such process's name.
other() {
  ps -A -o %cpu=,args= | awk -v own="$OWN" '
    {
      cpu = $1 + 0
      $1 = ""
      cmd = substr($0, 2)
      if (cmd ~ own) next
      total += cpu
      if (cpu > best) { best = cpu; split(cmd, words, " "); top = words[1]; sub(".*/", "", top) }
    }
    END { printf "%.1f %s\n", total, top }'
}

loads() {
  sysctl -n vm.loadavg | awk '{print $2 "," $3 "," $4}'
}

case ${1:-} in
  sample)
    other
    ;;
  watch)
    file=$2
    while :; do
      read -r pct top <<< "$(other)"
      echo "load,$(date +%s),$(loads),$pct,${top:-}" >> "$file"
      sleep "${QOE_HOST_INTERVAL:-30}"
    done
    ;;
  gate)
    file=$2
    start=$(date +%s)
    quiet=0
    verdict=loaded
    while :; do
      read -r pct top <<< "$(other)"
      if awk -v p="$pct" 'BEGIN { exit !(p < 100) }'; then
        quiet=$((quiet + 1))
      else
        quiet=0
      fi
      waited=$(($(date +%s) - start))
      if [ "$quiet" -ge 2 ]; then
        verdict=quiet
        break
      fi
      [ "$waited" -ge "${QOE_GATE_LIMIT:-2700}" ] && break
      sleep "${QOE_GATE_INTERVAL:-30}"
    done
    echo "gate,$(date +%s),$waited,$verdict" >> "$file"
    if [ "$verdict" = quiet ]; then
      echo "the Mac is quiet (waited $waited s)"
    else
      echo "the Mac is still busy after $waited s (other work: ${pct}% of a core, ${top:-?}): the run goes on, loaded"
    fi
    ;;
  *)
    echo 'usage: hostwatch.sh sample | watch FILE | gate FILE' >&2
    exit 2
    ;;
esac
