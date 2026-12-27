#!/usr/bin/env bash
# cs3_engine's checkpoint (plan 2F, Ruling 2F-14): what tool/check.sh leaves out, for a task that
# touches packages/cs3_engine. Runs from the repository root, in three stages, and stops at the
# first that fails:
#   1. the engine's Gradle tests (JDK 17+, and Android SDK platform 36 for framework-gen);
#   2. the Android plugin's JVM tests, in the app's Gradle build;
#   3. the Dart package's analysis and tests.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== cs3_engine 1/3: the engine's tests (Gradle)"
packages/cs3_engine/engine/gradlew -p packages/cs3_engine/engine test

echo "== cs3_engine 2/3: the Android plugin's JVM tests"
# The app's Gradle wrapper and local.properties are gitignored, and a Flutter Android build writes
# them. On a fresh clone (CI's), --config-only writes them without building anything.
if [ ! -x android/gradlew ] || [ ! -f android/local.properties ]; then
  flutter build apk --config-only
fi
(cd android && ./gradlew :cs3_engine:testDebugUnitTest)

echo "== cs3_engine 3/3: the Dart package's analysis and tests"
(cd packages/cs3_engine && flutter analyze && flutter test)
