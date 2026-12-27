#!/usr/bin/env bash
# The one check every task's checkpoint runs (phase-1 overview §3.1).
set -euo pipefail
cd "$(dirname "$0")/.."
dart run tool/codegen.dart
mkdir -p build   # gitignored, so it may not exist yet
dart run tool/list_new_code.dart > build/new_code_files.txt
if [ -s build/new_code_files.txt ]; then
  tr '\n' '\0' < build/new_code_files.txt | xargs -0 dart format --output=none --set-exit-if-changed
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
    dart analyze --fatal-infos
  )
done
# QuickJS for the host tests: `flutter test` loads no plugin, so the bridge
# opens the host library LIBQUICKJSC_TEST_PATH names, on a Mac as on Linux.
# Rebuilt when missing or older than a source (plan 2D-1).
case "$(uname -s)" in Darwin) qjs_ext=dylib ;; *) qjs_ext=so ;; esac
qjs_lib="$PWD/build/quickjs_host/libquickjs_c_bridge_plugin.$qjs_ext"
if [ ! -f "$qjs_lib" ] || [ -n "$(find packages/flutter_js_ng/cxx tool/quickjs \
    -type f -newer "$qjs_lib" -print -quit)" ]; then
  tool/quickjs/build_host_lib.sh >/dev/null
fi
export LIBQUICKJSC_TEST_PATH="$qjs_lib"
flutter analyze
# A test tagged `alone` measures time and has failed beside others on a busy
# computer: those files run after the rest, one at a time.
run_tests() {
  "$@" --exclude-tags alone
  local alone=()
  while IFS= read -r file; do alone+=("$file"); done < <(grep -rl "^@Tags(\['alone'\])" test --include='*_test.dart' | sort)
  if [ ${#alone[@]} -gt 0 ]; then "$@" -j 1 "${alone[@]}"; fi
}
run_tests flutter test
for p in flutter_js_ng flutter_torrent_server device_levels nightfall sky_core sky_net sky_data sky_extensions sky_downloads sky_player_platform_interface sky_test sky_player_android sky_player_darwin sky_player_mpv; do
  [ -d "packages/$p/test" ] || continue
  if grep -q 'sdk: flutter' "packages/$p/pubspec.yaml"; then (cd "packages/$p" && run_tests flutter test)
  else (cd "packages/$p" && run_tests dart test); fi
done
