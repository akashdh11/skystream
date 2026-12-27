#!/usr/bin/env bash
# build.sh ARCHIVE WORK_DIR: makes libskyold.so for the package's ABIs, and BUILD-INFO.txt.
# broken.sh, in this folder, tries the same code with broken films.
#
# ARCHIVE is FFmpeg's own release, https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz. Its files are those of the commit that
# the player of the desktops is built from (sky_player_mpv/tool/libmpv_common.sh). WORK_DIR is a new folder outside the
# repository and takes 300 MB. The NDK comes from ANDROID_HOME. Nothing is fetched and nothing is installed. JOBS says how
# many compilers run at once, else 6. Built again, anywhere, it gives the same bytes.
set -euo pipefail

VERSION=9.1
COMMIT=74e4393595cf2b5857f0da925c4e0dd74ea306e5
SHA256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
NDK=28.2.13676358
# As in the package's build.gradle.kts.
API=24
ABIS='arm64-v8a armeabi-v7a x86_64'
NAME=libskyold.so
# The last four are sound that lies beside such pictures in an AVI.
DECODERS=mpeg4,msmpeg4v1,msmpeg4v2,msmpeg4v3,wmv1,wmv2,wmv3,vc1,mpeg1video,mpeg2video,h263,adpcm_ms,adpcm_ima_wav,wmav1,wmav2
# Decoders and nothing else: no way to a file or a network, no container, nothing under the GPL. Of the filters only the
# lines of the deinterlacer are taken, further down.
CONFIGURE=(
  --disable-everything --enable-decoder="$DECODERS"
  --disable-autodetect --disable-network --disable-programs --disable-doc --disable-debug
  --disable-avdevice --disable-avfilter --disable-avformat --disable-swresample --disable-swscale
  --disable-hwaccels --disable-iamf --disable-symver
  --enable-pthreads --enable-pic
)
# These films come from strangers. A write beyond an array ends the app instead of going on, and no variable begins with
# what was in memory before.
SAFE=(-fstack-protector-strong -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -ftrivial-auto-var-init=zero)
CFLAGS=(-fPIC -fvisibility=hidden -ffunction-sections -fdata-sections "${SAFE[@]}")
LDFLAGS=(
  -Wl,-z,relro -Wl,-z,now -Wl,-z,noexecstack -Wl,-z,text -Wl,-z,max-page-size=16384
  -Wl,-Bsymbolic -Wl,--gc-sections -Wl,--no-undefined -Wl,--exclude-libs,ALL -Wl,--build-id=none
)
SOURCES='decoder.c sound.c deinterlace.c paint.c jni.c'

die() {
  echo "error: $*" >&2
  exit 1
}

[ $# = 2 ] || die "usage: $0 ARCHIVE WORK_DIR"
here=$(cd "$(dirname "$0")" && pwd -P)
package=${here%/tool/old_formats}
libraries=$package/android/src/main/jniLibs
ndk=${ANDROID_HOME:?}/ndk/$NDK
grep -q "^Pkg.Revision = $NDK\$" "$ndk/source.properties" || die "no NDK $NDK in $ANDROID_HOME/ndk"
[ "$(shasum -a 256 "$1" | cut -d ' ' -f 1)" = "$SHA256" ] || die "$1 is not FFmpeg $VERSION as it was released"
[ -z "$(ls -A "$2" 2> /dev/null)" ] || die "WORK_DIR has something in it: $2"
mkdir -p "$2"
work=$(cd "$2" && pwd -P)
case $work in *[[:space:]]*) die "WORK_DIR has a space in its path, which FFmpeg can't take" ;; esac
JOBS=${JOBS:-6}

tar -xJf "$1" -C "$work"
source=$work/ffmpeg-$VERSION
# With their bare names no path of this computer gets into FFmpeg's configuration, which it writes into its libraries.
export PATH="$(echo "$ndk"/toolchains/llvm/prebuilt/*/bin):/usr/bin:/bin"

compiler_of() {
  case $1 in
    arm64-v8a) echo aarch64-linux-android$API-clang ;;
    armeabi-v7a) echo armv7a-linux-androideabi$API-clang ;;
    x86_64) echo x86_64-linux-android$API-clang ;;
  esac
}

for abi in $ABIS; do
  # Without NASM there is no fast code for x86_64. It is there for Chromebooks and emulators, which don't need it.
  case $abi in
    arm64-v8a) own=(--arch=aarch64) guard=(-mbranch-protection=standard) ;;
    armeabi-v7a) own=(--arch=arm --cpu=armv7-a) guard=() ;;
    x86_64) own=(--arch=x86_64 --disable-asm) guard=() ;;
  esac
  cc=$(compiler_of "$abi")
  flags=("${CFLAGS[@]}" ${guard[@]+"${guard[@]}"} "-ffile-prefix-map=$work=." "-ffile-prefix-map=$here=old_formats")
  mkdir "$work/$abi"
  cd "$work/$abi"
  echo "$abi: configure"
  "../ffmpeg-$VERSION/configure" --enable-cross-compile --target-os=android "${own[@]}" --cc="$cc" --host-cc=/usr/bin/cc \
    --cross-prefix=llvm- --pkg-config=false "${CONFIGURE[@]}" --extra-cflags="${CFLAGS[*]} ${guard[*]-}" > configure.txt ||
    { tail -20 configure.txt ffbuild/config.log; die "$abi: configure"; }
  # What configure has switched on besides, for the decoders that were asked for.
  for list in codec parser bsf; do
    echo "$abi: $list: $(sed -n 's/^ *&ff_\([a-z0-9_]*\),$/\1/p' "libavcodec/${list}_list.c" | tr '\n' ' ')"
  done
  echo "$abi: make"
  # The two or three files of FFmpeg's "bwdif" that calculate, without the filters around them.
  smooth=(libavfilter/bwdifdsp.o)
  [ "$abi" != arm64-v8a ] || smooth+=(libavfilter/aarch64/vf_bwdif_init_aarch64.o libavfilter/aarch64/vf_bwdif_neon.o)
  mkdir -p libavfilter/aarch64
  make -j "$JOBS" libavcodec/libavcodec.a libavutil/libavutil.a "${smooth[@]}" > make.txt 2>&1 ||
    { tail -30 make.txt; die "$abi: make"; }
  objects=()
  for file in $SOURCES; do
    "$cc" -std=c17 -O2 -Wall -Wextra -Wno-unused-parameter -Werror "${flags[@]}" -I. "-I$source" -c "$here/$file" -o "${file%.c}.o"
    objects+=("${file%.c}.o")
  done
  "$cc" -shared -o "$NAME" "-Wl,-soname,$NAME" "-Wl,--version-script=$here/exports.map" "${LDFLAGS[@]}" "${objects[@]}" \
    "${smooth[@]}" libavcodec/libavcodec.a libavutil/libavutil.a -landroid -ldl -lm -lc
  llvm-strip --strip-all "$NAME"
  # The path of a computer has no business in there.
  if strings "$NAME" | grep -F -e "$HOME" -e "$work" -e "$here"; then die "$abi: $NAME names this computer's folders"; fi
  if [ "$abi" = arm64-v8a ]; then
    llvm-readelf -n "$NAME" | grep -q 'BTI, PAC' || die "$abi: some of it has no branch protection"
  fi
  mkdir -p "$libraries/$abi"
  cp "$NAME" "$libraries/$abi/$NAME"
done

cd "$libraries"
# OldFormatsLibraryTest compares this with what is there, so that nobody changes one and forgets the other.
{
  echo "$NAME, made by build.sh in this folder: FFmpeg's decoders for old formats of pictures and sound."
  echo
  echo "FFmpeg $VERSION, commit $COMMIT, LGPL-2.1-or-later as built here"
  echo "https://ffmpeg.org/releases/ffmpeg-$VERSION.tar.xz"
  echo "sha256 $SHA256"
  echo "decoders: ${DECODERS//,/ }"
  echo "and the lines that calculate in its deinterlacer: bwdif"
  echo "NDK $NDK, Android API $API"
  echo
  echo "configure: ${CONFIGURE[*]}"
  echo "compiler: ${CFLAGS[*]}, and on arm64-v8a -mbranch-protection=standard"
  echo "linker: ${LDFLAGS[*]}"
  echo
  echo "made from:"
  (cd "$here" && shasum -a 256 build.sh exports.map old_formats.h $SOURCES)
  echo
  echo "bytes, sha256 and name:"
  for abi in $ABIS; do
    echo "$(wc -c < "$abi/$NAME" | tr -d ' ') $(shasum -a 256 "$abi/$NAME" | cut -d ' ' -f 1) $abi/$NAME"
  done
} > "$here/BUILD-INFO.txt"
cat "$here/BUILD-INFO.txt"
