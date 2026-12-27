#!/bin/bash
# Builds SkyStream's own test extensions (packages/cs3_engine/test_extension) into test_extension/build:
# SkyStreamTest.cs3 is its code (Kotlin via Gradle, then d8), its compiled resources (aapt2) and
# CloudStream's manifest.json, as a CloudStream extension is laid out. SkyStreamTestCompose.cs3, the one
# whose settings screen is drawn with Compose, has no resources.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools="$sdk/build-tools/$(ls "$sdk/build-tools" | sort -V | tail -1)"
platform="$sdk/platforms/android-36/android.jar"
ext="$here/test_extension"
work="$ext/build/cs3"

[ -f "$ext/local.properties" ] || echo "sdk.dir=$sdk" > "$ext/local.properties"
(cd "$here/engine" && ./gradlew -q :app-shims:jar)
(cd "$ext" && ./gradlew -q :extension:bundleDebugAar :compose:bundleDebugAar)

rm -rf "$work" && mkdir -p "$work/pkg" "$work/compose"
# The code of the module $1 as classes.dex, and its manifest, into the folder $2.
code() {
  unzip -q -o "$ext/$1/build/outputs/aar/$1-debug.aar" classes.jar -d "$work/aar-$1"
  "$tools/d8" --min-api 24 --lib "$platform" --output "$2" "$work/aar-$1/classes.jar"
  cp "$ext/cs3/$1.json" "$2/manifest.json"
}
code extension "$work/pkg"
code compose "$work/compose"
"$tools/aapt2" compile --dir "$ext/extension/src/main/res" -o "$work/res.zip"
"$tools/aapt2" link -I "$platform" --manifest "$ext/cs3/AndroidManifest.xml" --min-sdk-version 24 \
  -o "$work/res.apk" "$work/res.zip"
(cd "$work/pkg" && unzip -q -o ../res.apk resources.arsc 'res/*')
rm -f "$ext/build/SkyStreamTest.cs3" "$ext/build/SkyStreamTestCompose.cs3"
(cd "$work/pkg" && zip -q -r ../../SkyStreamTest.cs3 .)
(cd "$work/compose" && zip -q -r ../../SkyStreamTestCompose.cs3 .)
# Its pages (sign-in, promotion, check), served beside it by the tests' server.
cp -R "$ext/site/." "$ext/build/"
# The engine's tests read copies: the extensions themselves, and the first one's resources as newer extensions ship them
# (sparse entries need min-sdk 32; compact entries).
"$tools/aapt2" link -I "$platform" --manifest "$ext/cs3/AndroidManifest.xml" --min-sdk-version 32 \
  --enable-sparse-encoding --enable-compact-entries -o "$work/res-compact.apk" "$work/res.zip"
fixtures="$here/engine/test-fixtures"
mkdir -p "$fixtures"
cp "$ext/build/SkyStreamTest.cs3" "$ext/build/SkyStreamTestCompose.cs3" "$fixtures/"
unzip -p "$work/res-compact.apk" resources.arsc > "$fixtures/compact.arsc"
echo "$ext/build/SkyStreamTest.cs3 $ext/build/SkyStreamTestCompose.cs3"
