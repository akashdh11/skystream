#!/usr/bin/env bash
# Packs the symbol files of a release's builds into one archive.
#
#   SYSTEMS="android ios macos windows linux" scripts/pack_symbols.sh VERSION FROM ARCHIVE
#   SYSTEMS="android" scripts/pack_symbols.sh v3.0.0 symbols release/skystream-symbols-v3.0.0.tar.xz
#
# Every build is made with --split-debug-info: its stack traces are addresses,
# and without these files nobody can read them any more
# (docs/reading-a-crash.md). FROM has to hold one for each system of SYSTEMS and
# each processor it is built for, none of them empty, and nothing else.
# Otherwise nothing is packed.
set -euo pipefail

version=$1
from=$2
archive=$3
: "${SYSTEMS:?names the systems that were built}"

expected=()
for system in $SYSTEMS; do
  case "$system" in
    android) builds='android-arm android-arm64 android-x64' ;;
    ios) builds='ios-arm64' ;;
    macos) builds='darwin-arm64 darwin-x86_64' ;;
    windows) builds='windows-x64' ;;
    linux) builds='linux-x64 linux-arm64' ;;
    *) echo "::error::no system is called $system"; exit 1 ;;
  esac
  for build in $builds; do expected+=("app.$build.symbols"); done
done

faults=0
fault() {
  echo "::error::$1"
  faults=$((faults + 1))
}
[ "${#expected[@]}" -gt 0 ] || { fault "no symbols are named for \"$SYSTEMS\""; exit 1; }
for name in "${expected[@]}"; do
  [ -s "$from/$name" ] || fault "$name is missing or empty"
done
for path in "$from"/*; do
  name=$(basename "$path")
  case " ${expected[*]} " in *" $name "*) ;; *) fault "$name belongs to no build" ;; esac
done
[ "$faults" = 0 ] || exit 1

folder=skystream-symbols-$version
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/$folder"
for name in "${expected[@]}"; do cp "$from/$name" "$scratch/$folder/"; done
tar -cJf "$archive" -C "$scratch" "$folder"
