#!/usr/bin/env bash
# The unit tests of the Android code: the app's, the device levels' and the
# player's (packages/sky_player_android).
#
# The player's hold a film's fast clock against a server that keeps real time, so
# on a busy computer one of them can miss its moment. The few files that were red
# run once more, by themselves. What is red twice fails, and so does all that is
# no test's doing, a build that breaks among it.
set -euo pipefail
cd "$(dirname "$0")/../android"

./gradlew :app:testPreviewDebugUnitTest :device_levels:testDebugUnitTest --console=plain

results=../build/sky_player_android/test-results/testDebugUnitTest
rm -rf "$results"
if ./gradlew :sky_player_android:testDebugUnitTest --console=plain; then exit 0; fi

again=()
while IFS= read -r file; do
  name="${file##*/TEST-}"
  again+=(--tests "${name%.xml}")
done < <(grep -lE '<(failure|error)' "$results"/TEST-*.xml 2> /dev/null | sort)
files=$((${#again[@]} / 2))
if [ "$files" -eq 0 ] || [ "$files" -gt 5 ]; then
  echo "The player's tests failed ($files files with a red test): no second try"
  exit 1
fi
echo "Once more, by themselves: ${again[*]//--tests/}"
./gradlew :sky_player_android:testDebugUnitTest "${again[@]}" --console=plain
