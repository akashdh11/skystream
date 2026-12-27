#!/bin/bash
# build.sh WORK_DIR [STEP...]: makes Frameworks/SkyMpv.xcframework from nothing.
#
# It holds mpv 0.41.0 with the changes of https://github.com/edde746/mpv-build (the video output for AVFoundation is one
# of them) on FFmpeg n8.1.4. The program of that project's earlier form, MPVKit, compiles these two. What they need
# besides comes as the project uses it, already built: inputs.tsv. patches/ has what we change: recipe.patch in that
# program, ffmpeg-*.patch in FFmpeg and mpv-*.patch in mpv. Each says why.
#
# WORK_DIR is a new folder outside the repository and takes up to 5 GB. The steps, in their order:
#   fetch                                            tools, sources and libraries: the only step that uses the network
#   FFmpeg-ios    FFmpeg-isimulator    FFmpeg-macos  compile, with 8 jobs at once or as many as JOBS says
#   libmpv-ios    libmpv-isimulator    libmpv-macos
#   framework                                        links it all with merge_dylib.py, checks it, puts it in the package
# Without a step it goes through all of them. To go on after a failure, name the steps that are left.
#
# It needs Xcode and a python3 from 3.10 on. It installs nothing: all it makes is in WORK_DIR, and it compiles in a
# sandbox without network, which can write nowhere else but in macOS's folder for unfinished files.
set -euo pipefail

RECIPE=https://github.com/edde746/MPVKit
RECIPE_COMMIT=b9e88e80657ec20ced3993c490d9e08b858d9bff
# What the project changes in mpv. Never go back behind 2026-10-27: with the video output from before that, closing a
# video or a seek could freeze the whole display of a Mac with macOS 27 (edde746/plezy#2823).
CHANGES=https://github.com/edde746/mpv-build
CHANGES_COMMIT=a788e5899c3ca14189d3dadbc3377becc0d0b590
# The program clones these two by their tags. A tag can be moved, so this is what must be behind it.
FFMPEG_TAG=n8.1.4
FFMPEG_COMMIT=b591b1fc0f69af869a2462963b96ef8aeeb456b6
MPV_TAG=v0.41.0
MPV_COMMIT=41f6a645068483470267271e1d09966ca3b9f413
STEPS='fetch FFmpeg-ios FFmpeg-isimulator FFmpeg-macos libmpv-ios libmpv-isimulator libmpv-macos framework'
SANDBOX='(version 1) (allow default) (deny network*) (deny file-write*)
(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/dtracehelper") (literal "/dev/tty")
  (regex #"^/private/var/folders/[^/]+/[^/]+/T/(xcrun_db|TemporaryItems)"))'

die() {
  echo "error: $*" >&2
  exit 1
}

[ $# -ge 1 ] || die "usage: $0 WORK_DIR [STEP...], with the steps $STEPS"
here=$(cd "$(dirname "$0")" && pwd -P)
package=${here%/tool/libmpv}
python=$(command -v python3) || die 'no python3'
"$python" -I -c 'import sys; sys.exit(sys.version_info < (3, 10))' || die "$python is older than 3.10"
work=$("$python" -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1")
shift
[ $# -gt 0 ] || set -- $STEPS
JOBS=${JOBS:-8}
case $JOBS in *[!0-9]* | 0*) die "JOBS is not a number: '$JOBS'" ;; esac
for step; do
  case " $STEPS " in *" $step "*) ;; *) die "there is no step '$step', only $STEPS" ;; esac
done

case $work in *[[:space:]]*) die "WORK_DIR has a space in its path, which the build can't take: '$work'" ;; esac
case $work/ in "$(git -C "$here" rev-parse --show-toplevel 2> /dev/null || echo "$package")"/*)
  die "WORK_DIR is inside the repository: '$work'" ;;
esac
# Some of what is in WORK_DIR is deleted on the way, so it has to be ours.
if [ ! -f "$work/made-by-build.sh" ]; then
  [ -z "$(ls -A "$work" 2> /dev/null)" ] || die "WORK_DIR has something else in it: '$work'"
  mkdir -p "$work"
  touch "$work/made-by-build.sh"
fi
recipe=$work/recipe
dist=$recipe/dist
mkdir -p "$work/home" "$work/tmp" "$work/zips"

# Nothing of the caller's settings, of Homebrew or of the home folder reaches a tool.
clean() {
  env -i HOME="$work/home" TMPDIR="$work/tmp" PATH="$work/tools/bin:/usr/bin:/bin:/usr/sbin:/sbin" LC_ALL=en_US.UTF-8 \
    DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}" GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 JOBS="$JOBS" "$@"
}

sealed() {
  clean sandbox-exec -D WORK="$work" -p "$SANDBOX" "$@"
}

# Runs the recipe's program in its folder. What it would like to install ends in a stub, and ends the build here.
program() {
  rm -f "$work/asked"
  (cd "$recipe" && "$1" "$work/tools/program" "${@:2}")
  [ ! -f "$work/asked" ] || die "the program wanted to install something: $(cat "$work/asked")"
}

has_sum() {
  [ "$(shasum -a 256 "$1" 2> /dev/null | cut -d ' ' -f 1)" = "$2" ]
}

commit_is() {
  local commit
  commit=$(clean git -C "$1" rev-parse HEAD)
  [ "$commit" = "$2" ] || die "$1 is at $commit, not at $2"
}

checkout() { # FOLDER REPOSITORY COMMIT
  clean git init --quiet "$1"
  clean git -C "$1" fetch --quiet --depth 1 "$2" "$3"
  clean git -C "$1" -c advice.detachedHead=false checkout --quiet FETCH_HEAD
  commit_is "$1" "$3"
}

changes_of_mpv() { # FROM TO
  local name number=100
  rm -f "$2"/*.patch
  # 0241 counts on two changes in the project's own FFmpeg, which ours doesn't have.
  for name in $(sed -e 's/#.*//' "$1/series.common" "$1/series.apple"); do
    number=$((number + 1))
    case $name in 0241-*) ;; *) cp "$1/pool/$name" "$2/$number-$name" ;; esac
  done
}

fetch() {
  local folder file url sum zip name
  rm -rf "$work/tools" "$recipe" "$work/mpv-build" "$work/out"

  "$python" -I -m venv "$work/tools"
  clean python3 -I -m pip install --quiet --disable-pip-version-check --no-cache-dir --no-deps --only-binary :all: \
    --require-hashes --requirement "$here/requirements.txt"
  for name in brew wget; do
    printf '#!/bin/bash\necho "%s $*" | tee -a "%s/asked" >&2\nexit 1\n' "$name" "$work" > "$work/tools/bin/$name"
    chmod 755 "$work/tools/bin/$name"
  done

  checkout "$recipe" "$RECIPE" "$RECIPE_COMMIT"
  checkout "$work/mpv-build" "$CHANGES" "$CHANGES_COMMIT"
  clean git -C "$recipe" apply "$here/patches/recipe.patch"
  # The program applies all that is in these two folders, in the order of the names.
  cp "$here"/patches/ffmpeg-*.patch "$recipe/Sources/BuildScripts/patch/FFmpeg/"
  changes_of_mpv "$work/mpv-build/patches/mpv" "$recipe/Sources/BuildScripts/patch/libmpv"
  # Ours change what those have made: a letter comes after their numbers.
  cp "$here"/patches/mpv-*.patch "$recipe/Sources/BuildScripts/patch/libmpv/"

  # The last line may have no line break.
  while IFS=$'\t' read -r folder file url sum || [ -n "$folder" ]; do
    case $folder in '' | '#'*) continue ;; esac
    zip=$work/zips/${url##*/}
    if ! has_sum "$zip" "$sum"; then
      clean curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 3 \
        --output "$zip" "$url"
      has_sum "$zip" "$sum" || { rm -f "$zip"; die "$url doesn't have the sha256 $sum"; }
    fi
    mkdir -p "$dist/$folder"
    cp "$zip" "$dist/$folder/$file"
    clean unzip -q -o "$zip" -d "$dist/$folder"
  done < "$here/inputs.tsv"

  clean xcrun swiftc -O -suppress-warnings -module-cache-path "$work/tmp/modules" \
    "$recipe/Sources/BuildScripts/XCFrameworkBuild/base.swift" \
    "$recipe/Sources/BuildScripts/XCFrameworkBuild/main.swift" -o "$work/tools/program"
  program clean platform=ios-device,isimulator,macos use-prebuilt
  commit_is "$dist/FFmpeg-$FFMPEG_TAG" "$FFMPEG_COMMIT"
  commit_is "$dist/libmpv-$MPV_TAG" "$MPV_COMMIT"
}

compile() { # LIBRARY PLATFORM
  # The program takes "ios" for the iPhone and the simulator.
  program sealed "libs=$1" "platform=${2/#ios/ios-device}"
  rm -rf "${dist:?}/$1/$2/scratch"
}

framework() {
  local out=$work/out target=darwin/sky_player_darwin/Frameworks/SkyMpv.xcframework big slice
  rm -rf "$out"
  sealed python3 -I "$here/merge_dylib.py" "$dist" "$out" "$FFMPEG_TAG" "mpv $MPV_TAG" cenc_decryption_keys acompressor
  big=$(find "$out/SkyMpv.xcframework" -size +100000000c)
  [ -z "$big" ] || die "too big for a git server: $big"
  # PrivacyInfo.xcprivacy says nothing of it.
  for slice in ios-arm64 ios-arm64-simulator; do
    if clean nm -u "$out/SkyMpv.xcframework/$slice/SkyMpv.framework/SkyMpv" | grep '^_f*statfs' > /dev/null; then
      die "the framework for $slice asks for the file system"
    fi
  done
  clean python3 -I "$here/check_redirects.py" "$out/SkyMpv.xcframework/macos-arm64_x86_64/SkyMpv.framework/SkyMpv"

  {
    echo 'SkyMpv.xcframework, made by build.sh in this folder. SHA256SUMS has the sums of its files and of what we'
    echo 'put into the build.'
    echo
    echo "mpv ${MPV_TAG#v}, commit $MPV_COMMIT"
    echo "FFmpeg ${FFMPEG_TAG#n}, commit $FFMPEG_COMMIT"
    echo "MPVKit, commit $RECIPE_COMMIT of $RECIPE, with its patches for FFmpeg,"
    echo "those for mpv of $CHANGES, commit $CHANGES_COMMIT, and ours:"
    (cd "$recipe/Sources/BuildScripts/patch" && find . -name '*.patch' | LC_ALL=C sort | sed 's|^\./|  |')
    echo 'The libraries of inputs.tsv:'
    grep -v '^#' "$here/inputs.tsv" | cut -f 1 | uniq | sed 's/^/  /'
    echo "$(clean xcodebuild -version | paste -s -d ' ' -), with the SDKs of iOS $(clean xcrun --sdk iphoneos \
      --show-sdk-version) and macOS $(clean xcrun --sdk macosx --show-sdk-version)"
    echo
    cat "$out/contents.txt"
  } > "$out/BUILD-INFO.txt"

  cd "$package"
  rm -rf "$target"
  mkdir -p "$(dirname "$target")"
  cp -R "$out/SkyMpv.xcframework" "$target"
  cp "$out/BUILD-INFO.txt" tool/libmpv/BUILD-INFO.txt
  {
    find "$target" tool/libmpv/patches -type f
    # All that is in this folder. test/libmpv_sums_test.dart finds a file that is left out here.
    printf 'tool/libmpv/%s\n' BUILD-INFO.txt PrivacyInfo.xcprivacy SkyMpv.h build.sh check_redirects.py inputs.tsv \
      merge_dylib.py module.modulemap mpv.exports requirements.txt
  } | LC_ALL=C sort | xargs shasum -a 256 > tool/libmpv/SHA256SUMS
}

mkdir -p "$work/log"
for step; do
  log=$work/log/$step.log
  echo "$(date +%T) $step, log: $log"
  # In a shell of its own, or `set -e` would be off in there.
  set +e
  (
    set -e
    case $step in
      *-*) compile "${step%-*}" "${step#*-}" ;;
      *) "$step" ;;
    esac
  ) > "$log" 2>&1
  result=$?
  set -e
  [ $result = 0 ] || { tail -n 40 "$log" >&2; die "$step failed"; }
done
echo "$(date +%T) done"
