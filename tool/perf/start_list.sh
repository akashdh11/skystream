#!/usr/bin/env bash
# usage: tool/perf/start_list.sh record --serial S
#        tool/perf/start_list.sh check
#
# The list of the classes and methods the Android app's start uses, android/app/src/main/baselineProfiles/startup-prof.txt.
# R8 lays what it names together at the front of a release's code, so a start touches fewer pages of it: about 5 MB less
# at rest on a television (28 December 2026: 141.8 MB with it, 146.7 without). An old list breaks nothing. A name that is
# gone is passed over, and what the start has used since lies where it would lie without a list: what an old list costs
# is memory, up to those 5 MB.
#
# record makes the list anew, on the Android device S (Android 14 or later; the runs of 2026 used the 4K television's
# emulator at 1080p):
#   - It builds the preview app's release with every name left as it is (android/app/plain-names.pro): in a list recorded
#     from a real release, what R8 has renamed would stand under names the next build doesn't know. The profiles that
#     libraries bring along stay out of it too, or Android would count what they name as used.
#   - It installs it, clears its data and starts it twice, each kept up START_LIST_SETTLE_S, and has the app and Android
#     write down what the starts used. Then it writes the list and clears the app's data again.
#   - The clearing is why S must be a device for tests. The step talks to no other, and to the preview app alone.
#
# check says whether anything the start is made of has changed since the list was: the app's own Android part and its
# Gradle files, the versions in pubspec.lock, and those of our Kotlin files whose classes the list names. It names the
# commits, newest first. It needs the repository's history, so a shallow clone can't be asked.
#
# START_LIST_SETTLE_S is how long, in whole seconds above 0, each start gets: 25 when unset or empty.
#
# Exit code: 0 when the list was written, or is as new as the start; 1 when a step failed, or the list is older; 2 when
# the command line, the environment, the tools or the device cannot be used.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=lib.sh disable=SC1091 # shellcheck -x checks it with this script
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
perf_setup start_list 'usage: tool/perf/start_list.sh record --serial S
       tool/perf/start_list.sh check'
cd "$(dirname "$0")/../.."

list=android/app/src/main/baselineProfiles/startup-prof.txt
package=dev.akash.skystream.preview

# what_it_is_made_of: the files whose change makes the list old, one a line.
what_it_is_made_of() {
  printf '%s\n' android/app/src/main android/app/build.gradle.kts android/app/proguard-rules.pro \
    android/settings.gradle.kts pubspec.lock
  # Ldev/akash/x/Foo$Bar; and Ldev/akash/x/FooKt; both come from a file dev/akash/x/Foo.kt.
  local ours
  ours=$(sed -n 's/^[HSP]*L\(dev\/akash\/[^;$]*\).*/\1/p' "$list" | sed 's/Kt$//' | sort -u | sed 's/.*/\/&.kt/')
  [ -z "$ours" ] || git ls-files -- '*.kt' | grep -F -e "$ours" || true
}

check() {
  local recorded paths=() path newer
  [ -f "$list" ] || refuse "there is no $list"
  [ "$(git rev-parse --is-shallow-repository)" = false ] || refuse 'this clone has no history to look at'
  if [ -n "$(git status --porcelain -- "$list")" ]; then
    say "$list is changed and not committed yet: commit it, then ask again"
    exit 1
  fi
  recorded=$(git log -1 --format=%H -- "$list")
  while IFS= read -r path; do paths+=("$path"); done < <(what_it_is_made_of)
  newer=$(git log --no-merges --format='  %h %ad %s' --date=short "$recorded..HEAD" -- "${paths[@]}" ":(exclude)$list")
  if [ -z "$newer" ]; then
    say 'the list is as new as the start'
    return
  fi
  say "the list is older than the start. Changed since $(git log -1 --format='%h, %ad' --date=short "$recorded"):"
  printf '%s\n' "$newer" >&2
  say 'record it anew: tool/perf/start_list.sh record --serial S'
  exit 1
}

record() {
  local serial=$1 settle=${START_LIST_SETTLE_S:-25} new kept tool
  perf_check_seconds START_LIST_SETTLE_S "$settle"
  for tool in adb flutter; do command -v "$tool" > /dev/null || refuse "needs $tool on PATH"; done
  perf_check_device "$serial"
  on() { adb -s "$serial" "$@" < /dev/null | tr -d '\r'; }
  fail() {
    say "FAILED: $1"
    exit 1
  }
  say 'building the release with every name left as it is'
  ORG_GRADLE_PROJECT_plainNames=true flutter build apk --release --flavor preview --split-debug-info=build/start-list \
    --dart-define=SKYSTREAM_CHANNEL=preview < /dev/null || fail 'the build failed'
  on install -r build/app/outputs/flutter-apk/app-preview-release.apk | grep -x Success > /dev/null || fail 'the app could not be installed'
  on shell pm clear "$package" | grep -x Success > /dev/null || fail "the app's data could not be cleared"
  for _ in 1 2; do
    on shell am force-stop "$package"
    on shell am start -W -n "$package/dev.akash.skystream.MainActivity" | grep '^Status: ok' > /dev/null || fail 'the app did not start'
    sleep "$settle"
    # Without it Android writes the profile down whenever it sees fit.
    on shell am broadcast -a androidx.profileinstaller.action.SAVE_PROFILE \
      "$package/androidx.profileinstaller.ProfileInstallReceiver" > /dev/null
    sleep 3
  done
  on shell cmd package dump-profiles --dump-classes-and-methods "$package" > /dev/null
  new=$(mktemp "${TMPDIR:-/tmp}/start_list.XXXXXX")
  on shell "cat /data/misc/profman/$package-primary.prof.txt 2> /dev/null || cat /data/misc/profman/$package.txt" > "$new"
  on shell am force-stop "$package"
  on shell pm clear "$package" > /dev/null
  # Only what a build knows by its name: a class in no package is one R8 made. The profile's own writer isn't the start.
  mkdir -p "$(dirname "$list")"
  kept=$(sed -n '/^[HSP]*L[^;]*\//p' "$new" | grep -v '^[HSP]*Landroidx/profileinstaller/' | LC_ALL=C sort -u || true)
  rm -f "$new"
  [ "$(printf '%s\n' "$kept" | wc -l)" -ge "${START_LIST_LEAST:-3000}" ] ||
    fail "the device named only $(printf '%s\n' "$kept" | wc -l | tr -d ' ') classes and methods, so $list stays as it was"
  printf '%s\n' "$kept" > "$list"
  say "wrote $(wc -l < "$list" | tr -d ' ') classes and methods to $list: commit it"
}

case ${1:-} in
  check)
    [ $# = 1 ] || usage "unknown argument: $2"
    check
    ;;
  record)
    [ "${2:-}" = --serial ] && [ -n "${3:-}" ] && [ $# = 3 ] || usage 'record needs --serial S, and nothing else'
    case $3 in -*) usage "not a serial: $3" ;; esac
    record "$3"
    ;;
  -h | --help) perf_print_usage ;;
  '') usage 'say record or check' ;;
  *) usage "unknown argument: $1" ;;
esac
