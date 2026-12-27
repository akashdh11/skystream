#!/usr/bin/env bash
# Checks the files of a release and puts them into a draft of it on GitHub.
#
#   SYSTEMS="android ios macos windows linux" scripts/draft_release.sh VERSION DIR
#   SYSTEMS="android" scripts/draft_release.sh v3.0.0 release
#
# DIR has to hold every file that release_files.txt names for SYSTEMS, none of
# them empty, and nothing else. Otherwise nothing is made. SHA256SUMS is written
# beside them. The draft is seen by the repository's owners only: publishing it
# is one press on its page, and not this script's.
#
# Drafts of the same version are replaced. A release that is public is never
# touched, and nothing is made when GitHub can't say whether there is one. A
# version with a "-" (3.0.0-rc.1) is drafted as a pre-release, which the app's
# updater doesn't offer to anybody.
set -euo pipefail

tag=$1
dir=$2
: "${SYSTEMS:?names the systems that were built}"
here=$(cd "$(dirname "$0")" && pwd)
all='android ios macos windows linux'

expected=()
while read -r system name; do
  case "$system" in '' | '#'*) continue ;; esac
  case " any $SYSTEMS " in *" $system "*) expected+=("${name/\{version\}/${tag#v}}") ;; esac
done < "$here/release_files.txt"

faults=0
fault() {
  echo "::error::$1"
  faults=$((faults + 1))
}
[ "${#expected[@]}" -gt 0 ] || { fault "no file is named for \"$SYSTEMS\""; exit 1; }
for name in "${expected[@]}"; do
  if [ ! -f "$dir/$name" ]; then
    fault "$name is missing"
  elif [ ! -s "$dir/$name" ]; then
    fault "$name is empty"
  fi
done
for path in "$dir"/*; do
  name=$(basename "$path")
  known=no
  for one in "${expected[@]}"; do
    [ "$one" = "$name" ] && known=yes
  done
  [ "$known" = yes ] || [ "$name" = SHA256SUMS ] || fault "$name is not in release_files.txt"
done
[ "$faults" = 0 ] || exit 1

(cd "$dir" && sha256sum -- "${expected[@]}" > SHA256SUMS && cat SHA256SUMS)

title=$tag
for system in $all; do
  case " $SYSTEMS " in *" $system "*) ;; *) title="$tag (incomplete)" ;; esac
done
kind=()
case "$tag" in *-*) kind=(--prerelease) ;; esac

# By their ids: a draft and a public release can have the same tag, and gh takes
# either for it. An assignment of its own, so that a failure ends the script.
releases=$(gh api --paginate 'repos/{owner}/{repo}/releases?per_page=100' \
  --jq '.[] | "\(.id) \(.draft) \(.tag_name)"')
drafts=()
while read -r id draft name; do
  [ "$name" = "$tag" ] || continue
  if [ "$draft" != true ]; then
    echo "::error::$tag is public already: raise the version in pubspec.yaml"
    exit 1
  fi
  drafts+=("$id")
done <<< "$releases"
for id in ${drafts[@]+"${drafts[@]}"}; do
  gh api --method DELETE "repos/{owner}/{repo}/releases/$id"
done

# The title says it until the last file is there.
gh release create "$tag" --draft ${kind[@]+"${kind[@]}"} \
  --title "$tag (files still missing)" \
  --notes-file "$here/../CHANGELOG.md" \
  --target "${GITHUB_SHA:?}"
for name in "${expected[@]}" SHA256SUMS; do
  gh release upload "$tag" "$dir/$name"
done
gh release edit "$tag" --draft --title "$title"
