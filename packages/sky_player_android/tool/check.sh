#!/usr/bin/env bash
# This package's own checks: its JVM tests, Android's lint and the licences of
# what it brings along, through the example's Gradle build. The repo's
# tool/check.sh looks after the Dart side.
set -euo pipefail
cd "$(dirname "$0")/../example"

# Git leaves both out. This writes them, and builds nothing.
if [ ! -x android/gradlew ] || [ ! -f android/local.properties ]; then
  flutter build apk --config-only
fi

cd android
./gradlew :sky_player_android:testDebugUnitTest :sky_player_android:lintDebug
./gradlew -q :sky_player_android:dependencies --configuration releaseRuntimeClasspath |
  python3 ../../tool/check_notices.py
