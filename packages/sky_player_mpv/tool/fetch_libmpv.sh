#!/usr/bin/env bash
# tool/fetch_libmpv.sh [linux-x86_64] [linux-aarch64] [windows-x86_64]: libmpv as CI built it for this tree, into
# <system>/prebuilt/<arch>/ (no arguments: this machine's; on Windows run it in Git Bash). The alternative to building
# it with tool/build_libmpv_<system>.sh.
#
# Only from a run on master of this repository: a pull request's artifacts, a fork's above all, are never taken.
# .github/workflows/libmpv.yml gives a file its name only after it has been loaded where users are, so the rest of that
# run may have failed. The artifacts are found by HEAD's key (libmpv_key.sh), so a tree with local changes to what they
# are built from is refused: build that one. Each artifact's files are checked against the SHA256SUMS it carries before
# anything is put in place. Needs `gh auth login`.
set -euo pipefail
cd "$(dirname "$0")/../../.."
PKG=packages/sky_player_mpv

targets=("$@")
if [ ${#targets[@]} -eq 0 ]; then
  case "$(uname -s)" in
    Linux) targets=("linux-$(uname -m)") ;;
    MINGW* | MSYS*) targets=("windows-$(uname -m)") ;;
    *) targets=('this machine') ;;
  esac
fi
for target in "${targets[@]}"; do
  case "$target" in
    linux-x86_64 | linux-aarch64 | windows-x86_64) ;;
    *)
      echo "usage: fetch_libmpv.sh [linux-x86_64] [linux-aarch64] [windows-x86_64] (there is none for $target)" >&2
      exit 2
      ;;
  esac
  system=${target%%-*}
  if [ -n "$(bash "$PKG/tool/libmpv_key.sh" "$system" --files | xargs git status --porcelain --)" ]; then
    echo "local changes to what libmpv for $system is built from, in $PKG/tool: no CI artifact was built from them;" \
      "build it with $PKG/tool/build_libmpv_$system.sh" >&2
    exit 1
  fi
done
gh auth status > /dev/null 2>&1 || {
  echo 'gh is not signed in: gh auth login' >&2
  exit 1
}
repo_id=$(gh api 'repos/{owner}/{repo}' --jq .id)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
sha256_check() {
  if command -v sha256sum > /dev/null; then sha256sum -c --quiet "$@"; else shasum -a 256 -c --quiet "$@"; fi
}

# Every artifact downloaded and checked first; nothing is put in place unless all of them are good.
for target in "${targets[@]}"; do
  system=${target%%-*}
  library=libmpv.so.2
  [ "$system" = linux ] || library=libmpv-2.dll
  full=libmpv-$target-$(bash "$PKG/tool/libmpv_key.sh" "$system")
  id=$(gh api "repos/{owner}/{repo}/actions/artifacts?name=$full&per_page=100" --jq "
    [.artifacts[] | select((.expired | not) and .workflow_run.head_branch == \"master\"
      and .workflow_run.repository_id == $repo_id and .workflow_run.head_repository_id == $repo_id)][0].id // empty")
  if [ -z "$id" ]; then
    echo "no $full from a master run of this repository (a new key or an expired artifact):" \
      "build it with $PKG/tool/build_libmpv_$system.sh" >&2
    exit 1
  fi
  gh api "repos/{owner}/{repo}/actions/artifacts/$id/zip" > "$WORK/$full.zip"
  mkdir "$WORK/$target"
  unzip -q "$WORK/$full.zip" "$library" SHA256SUMS BUILDINFO -d "$WORK/$target"
  if ! (cd "$WORK/$target" && grep -q " $library\$" SHA256SUMS && sha256_check SHA256SUMS); then
    echo "$full: a file does not match its checksum; nothing was put in place" >&2
    exit 1
  fi
  echo "$full: artifact $id, checksums good"
done

for target in "${targets[@]}"; do
  dir=$PKG/${target%%-*}/prebuilt/${target#*-}
  rm -rf "$dir" "$dir.part"
  cp -R "$WORK/$target" "$dir.part"
  mv "$dir.part" "$dir"
done
echo "in place: ${targets[*]}"
