#!/usr/bin/env bash
# Compares the golden pictures with their masters, or draws the masters: the
# app's goldens and each package's. CI's golden job and our VM run it.
#
#   tool/goldens.sh                    compares them
#   tool/goldens.sh --update-goldens   draws them
#   tool/goldens.sh --list             names their test files, on any machine
#
# It needs the generated code (dart run tool/codegen.dart). A picture that
# differs leaves its images in failures/ beside its test file. Exit code: 0,
# 1 when a golden test failed, 2 when nothing could run.
set -euo pipefail
cd "$(dirname "$0")/.."

# The test files of the package in the current folder that draw goldens, found
# by what they call, so that no list has to be kept. The player's pictures (tag
# `golden`, alone or beside others) are drawn for review by eye and are not
# among them.
golden_files() {
  { grep -rlE --include='*_test.dart' '(matchesGoldenFile|kitGolden)\(' test || true; } |
    while IFS= read -r file; do
      grep -qE "^@Tags\(.*'golden'" "$file" || printf '%s\n' "$file"
    done | LC_ALL=C sort
}

mode=${1:-}
case $mode in
  '' | --update-goldens | --list) ;;
  *) echo "goldens.sh: unknown argument $mode" >&2; exit 2 ;;
esac

# Goldens are drawn and compared on ARM Linux alone (skipGoldens in sky_test).
# Anywhere else every golden test skips, which would look like a pass.
platform="$(uname -s) $(uname -m)"
if [ "$mode" != --list ] && [ "$platform" != 'Linux aarch64' ]; then
  echo "goldens.sh: goldens run on ARM Linux only, and this is $platform" >&2
  exit 2
fi

found=0 failed=0
for package in . packages/*; do
  [ -d "$package/test" ] || continue
  files=()
  while IFS= read -r file; do files+=("$file"); done < <(cd "$package" && golden_files)
  [ ${#files[@]} -gt 0 ] || continue
  found=1
  if [ "$mode" = --list ]; then
    for file in "${files[@]}"; do file=$package/$file; echo "${file#./}"; done
    continue
  fi
  # Every golden test has `golden:` in its name, and the files' other tests are
  # tool/check.sh's. One package's failure doesn't hide the next one's.
  (cd "$package" && flutter test ${mode:+"$mode"} --plain-name 'golden:' "${files[@]}") || failed=1
done
if [ "$found" = 0 ]; then
  echo 'goldens.sh: found no golden tests' >&2
  exit 2
fi
exit "$failed"
