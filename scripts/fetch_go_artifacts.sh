#!/bin/bash
# scripts/fetch_go_artifacts.sh [desktop] [android] [ios]: TorrServer's artifacts as CI built them for this tree, into
# packages/flutter_torrent_server (no arguments: all three). The alternative to building them with build_libs.sh.
#
# Only from a run of .github/workflows/go-artifacts.yml on master of this repository: a pull request's artifacts,
# a fork's above all, are never taken. The artifacts are found by HEAD's key (go_artifacts_key.sh), so a tree with
# local changes to what they are built from is refused: build that one. Each artifact's files are checked against
# the SHA256SUMS it carries before anything is put in place. Needs `gh auth login`.
set -euo pipefail
cd "$(dirname "$0")/.."
PKG=packages/flutter_torrent_server

parts=("$@")
[ ${#parts[@]} -gt 0 ] || parts=(desktop android ios)
names=()
for part in "${parts[@]}"; do
  case $part in
    desktop) names+=(torrserver-darwin-amd64 torrserver-darwin-arm64 torrserver-linux-amd64 torrserver-linux-arm64
      torrserver-windows-amd64 torrserver-windows-arm64) ;;
    android | ios) names+=("torrserver-$part") ;;
    *)
      echo 'usage: fetch_go_artifacts.sh [desktop] [android] [ios]' >&2
      exit 2
      ;;
  esac
done

if [ -n "$(git status --porcelain -- "$PKG/go_src" "$PKG/build_libs.sh" "$PKG/tool/normalize_xcf.py")" ]; then
  echo "local changes under $PKG/go_src, build_libs.sh or normalize_xcf.py: no CI artifact was built from them;" \
    "build them with $PKG/build_libs.sh" >&2
  exit 1
fi
gh auth status > /dev/null 2>&1 || {
  echo 'gh is not signed in: gh auth login' >&2
  exit 1
}
key=$(bash scripts/go_artifacts_key.sh)
repo_id=$(gh api 'repos/{owner}/{repo}' --jq .id)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
sha256_check() {
  if command -v sha256sum > /dev/null; then sha256sum -c --quiet "$@"; else shasum -a 256 -c --quiet "$@"; fi
}

# Every artifact downloaded and checked first; nothing is put in place unless all of them are good.
for name in "${names[@]}"; do
  full=$name-$key
  id=$(gh api "repos/{owner}/{repo}/actions/artifacts?name=$full&per_page=100" | python3 -I -c '
import json, sys
repo = int(sys.argv[1])
for a in json.load(sys.stdin).get("artifacts", []):
    run = a.get("workflow_run") or {}
    if not a.get("expired") and run.get("head_branch") == "master" and run.get("repository_id") == repo \
            and run.get("head_repository_id") == repo:
        print(a["id"])
        break
' "$repo_id")
  if [ -z "$id" ]; then
    echo "no $full from a master run of this repository (a new key or an expired artifact):" \
      "build it with $PKG/build_libs.sh" >&2
    exit 1
  fi
  gh api "repos/{owner}/{repo}/actions/artifacts/$id/zip" > "$WORK/$full.zip"
  mkdir -p "$WORK/$full/files"
  (cd "$WORK/$full" && unzip -q ../"$full.zip" && tar -xf "$full.tar" -C files)
  if ! (cd "$WORK/$full/files" && sha256_check ../SHA256SUMS); then
    echo "$full: a file does not match its checksum; nothing was put in place" >&2
    exit 1
  fi
  echo "$full: artifact $id, checksums good"
done

for name in "${names[@]}"; do
  [ "$name" = torrserver-ios ] && rm -rf "$PKG/ios/TorrServer.xcframework"
  (cd "$WORK/$name-$key/files" && tar -cf - .) | (cd "$PKG" && tar -xf -)
done
echo "in place: ${names[*]}"
