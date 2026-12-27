#!/usr/bin/env bash
# tool/libmpv_key.sh linux|windows: the key that CI's libmpv for this system is named by (libmpv-<system>-<arch>-<key>;
# built by .github/workflows/libmpv.yml, fetched by tool/fetch_libmpv.sh). 16 hex digits from what decides the library
# and its check at HEAD: the system's build script, libmpv_common.sh with all its pins, the patches and the system's
# check. Nothing else changes it, so a commit that leaves them alone goes on with master's artifacts.
set -euo pipefail
cd "$(dirname "$0")/../../.."
case "${1:-}" in
  linux | windows) ;;
  *)
    echo 'usage: libmpv_key.sh linux|windows' >&2
    exit 2
    ;;
esac
files=("build_libmpv_$1.sh" libmpv_common.sh patches "check_libmpv_$1.sh" check_libmpv.py)
if [ "${2:-}" = --files ]; then
  printf "packages/sky_player_mpv/tool/%s\n" "${files[@]}"
  exit
fi
# Each object first: one missing at HEAD gives no key at all, never one without it.
objects=
for file in "${files[@]}"; do
  object=$(git rev-parse "HEAD:packages/sky_player_mpv/tool/$file")
  objects+="$file $object"$'\n'
done
printf '%s' "$objects" | if command -v sha256sum > /dev/null; then sha256sum; else shasum -a 256; fi | cut -c1-16
