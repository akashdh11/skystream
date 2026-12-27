#!/bin/bash
# Builds android/src/main/assets/older_java.jar from older_java/: classes of Java that Android 8 brought and that extensions
# use on Android 7 (OlderAndroid.kt). A DEX of its own, not a part of the app: there the build renames whatever is called
# java.util.Base64 or java.time, and Android 8 and later would carry it for nothing.
# The sources stand in the packages older.java.*, so that the tests can set them beside Java's own; here they get their real names.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools="$sdk/build-tools/$(ls "$sdk/build-tools" | sort -V | tail -1)"
platform="$sdk/platforms/android-36/android.jar"
out="$here/android/src/main/assets/older_java.jar"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$here/older_java"
find older -name '*.java' | LC_ALL=C sort | while read -r file; do
  mkdir -p "$work/src/$(dirname "${file#older/}")"
  sed 's/older\.java\./java./g' "$file" > "$work/src/${file#older/}"
  cat "$file"
done | shasum -a 256 | cut -d' ' -f1 > "$work/sources"
mkdir "$work/classes" "$work/pkg"
# Java 8's rules: with modules, javac allows nobody a class in java.util.
find "$work/src" -name '*.java' -print0 | xargs -0 javac -source 8 -target 8 -Xlint:-options -bootclasspath "$platform" -d "$work/classes"
find "$work/classes" -name '*.class' -print0 | xargs -0 "$tools/d8" --release --min-api 24 --lib "$platform" --output "$work/pkg"
cp "$work/sources" "$work/pkg/"
mkdir -p "$(dirname "$out")"
rm -f "$out"
touch -t 198001010000 "$work/pkg/"*
(cd "$work/pkg" && zip -q -X "$out" classes.dex sources)
echo "$out"
