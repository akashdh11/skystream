#!/usr/bin/env bash
# The one check every task's checkpoint runs (phase-1 overview §3.1).
#
#   tool/check.sh                all of it
#   tool/check.sh code           codegen, the format check and the analysis
#   tool/check.sh app K/N        the app's tests, the Kth of N parts of them
#   tool/check.sh packages K/N   the packages' tests, likewise
#
# CI runs the parts side by side: on one of its machines the app's tests alone
# take an hour and a half.
set -euo pipefail
cd "$(dirname "$0")/.."
what="${1:-all}" part="${2:-1/1}"
if ! [[ "$what" =~ ^(all|code|app|packages)$ && "$part" =~ ^[1-9][0-9]?/[1-9][0-9]?$ ]] ||
    [ "${part%/*}" -gt "${part#*/}" ]; then
  echo "tool/check.sh [code | app K/N | packages K/N], not '$*'" >&2
  exit 2
fi
wants() { [ "$what" = all ] || [ "$what" = "$1" ]; }
# Every Nth line of a list, from the Kth on: what stands together in it, such as
# the long tests of one screen, goes to different parts.
of_part() { awk -v k="${part%/*}" -v n="${part#*/}" 'NR % n == k % n'; }

dart run tool/codegen.dart
if wants code; then
  mkdir -p build   # gitignored, so it may not exist yet
  dart run tool/list_new_code.dart > build/new_code_files.txt
  if [ -s build/new_code_files.txt ]; then
    tr '\n' '\0' < build/new_code_files.txt | xargs -0 dart format --output=none --set-exit-if-changed
  fi
fi
# The player's engines resolve on their own, so `flutter analyze` below leaves
# them out.
for engine in sky_player_android sky_player_darwin sky_player_mpv; do
  (
    cd "packages/$engine"
    if [ ! -f .dart_tool/package_config.json ] || [ -n "$(find pubspec.yaml \
        ../sky_player_platform_interface/pubspec.yaml \
        -newer .dart_tool/package_config.json)" ] ||
        { [ -f example/pubspec.yaml ] &&
          { [ ! -f example/.dart_tool/package_config.json ] ||
            [ example/pubspec.yaml -nt example/.dart_tool/package_config.json ]; }; }; then
      # Resolves the example too, which may be newer than the packages here.
      flutter pub get >/dev/null
    fi
    if wants code; then dart analyze --fatal-infos; fi
  )
done
# QuickJS for the host tests: `flutter test` loads no plugin, so the bridge
# opens the host library LIBQUICKJSC_TEST_PATH names, on a Mac as on Linux.
# Rebuilt when missing or older than a source (plan 2D-1).
if [ "$what" != code ]; then
  case "$(uname -s)" in Darwin) qjs_ext=dylib ;; *) qjs_ext=so ;; esac
  qjs_lib="$PWD/build/quickjs_host/libquickjs_c_bridge_plugin.$qjs_ext"
  if [ ! -f "$qjs_lib" ] || [ -n "$(find packages/flutter_js_ng/cxx tool/quickjs \
      -type f -newer "$qjs_lib" -print -quit)" ]; then
    tool/quickjs/build_host_lib.sh >/dev/null
  fi
  export LIBQUICKJSC_TEST_PATH="$qjs_lib"
fi
if wants code; then flutter analyze; fi
# Many tests measure time, and on a busy computer one of them can miss its
# moment: a few red files run once more, one at a time. What is red twice fails.
root="$PWD"
two_tries() {
  local report red=() file
  report="$(mktemp)"
  if "$@" --file-reporter "json:$report"; then rm -f "$report"; return 0; fi
  while IFS= read -r file; do red+=("$file"); done < <(dart "$root/tool/red_files.dart" "$report")
  rm -f "$report"
  if [ ${#red[@]} -eq 0 ] || [ ${#red[@]} -gt 5 ]; then return 1; fi
  echo "Once more, by themselves: ${red[*]}"
  "$1" "$2" -j 1 "${red[@]}"
}
# A test tagged `alone` measures time and has failed beside others on a busy
# computer: those files run after the rest, one at a time. Red files stop
# nothing: one round names all of them.
run_tests() {
  local alone=() bad=0
  two_tries "$@" --exclude-tags alone || bad=1
  while IFS= read -r file; do alone+=("$file"); done < <(grep -rl "^@Tags(\['alone'\])" test --include='*_test.dart' | sort)
  if [ ${#alone[@]} -gt 0 ]; then two_tries "$@" -j 1 "${alone[@]}" || bad=1; fi
  return $bad
}
# The same for one part of the app's.
run_part() {
  local rest=() alone=() bad=0
  while IFS= read -r file; do
    if grep -q "^@Tags(\['alone'\])" "$file"; then alone+=("$file"); else rest+=("$file"); fi
  done < <(find test -name '*_test.dart' | sort | of_part)
  echo "Part $part: ${#rest[@]} files, then ${#alone[@]} alone"
  two_tries "$@" "${rest[@]}" || bad=1
  if [ ${#alone[@]} -gt 0 ]; then two_tries "$@" -j 1 "${alone[@]}" || bad=1; fi
  return $bad
}
if wants app; then
  if [ "$part" = 1/1 ]; then run_tests flutter test; else run_part flutter test; fi
fi
if wants packages; then
  packages=() bad=()
  for p in flutter_js_ng flutter_torrent_server device_levels nightfall sky_core sky_net sky_data sky_extensions sky_downloads sky_player_platform_interface sky_test sky_player_android sky_player_darwin sky_player_mpv; do
    if [ -d "packages/$p/test" ]; then packages+=("$p"); fi
  done
  while IFS= read -r p; do
    echo "packages/$p"
    tester=dart
    if grep -q 'sdk: flutter' "packages/$p/pubspec.yaml"; then tester=flutter; fi
    (cd "packages/$p" && run_tests "$tester" test < /dev/null) || bad+=("$p")
  done < <(printf '%s\n' "${packages[@]}" | of_part)
  if [ ${#bad[@]} -gt 0 ]; then echo "Red packages: ${bad[*]}" >&2; exit 1; fi
fi
