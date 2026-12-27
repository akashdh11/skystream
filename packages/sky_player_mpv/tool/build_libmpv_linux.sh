#!/usr/bin/env bash
# Builds libmpv.so.2 for the app's Linux bundle: mpv with FFmpeg, libass, libplacebo, dav1d, curl, nghttp2,
# OpenSSL, libxml2 and uchardet inside one file. X11, Wayland, EGL, VA-API, ALSA, PulseAudio, fontconfig,
# FreeType, HarfBuzz, FriBidi and zlib stay the system's.
#
#   tool/build_libmpv_linux.sh OUT_DIR WORK_DIR
#   JOBS=6 tool/build_libmpv_linux.sh /out /work
#
# The library is for the machine's own processor, x86_64 or aarch64. It runs in Ubuntu 22.04 only: the library needs at
# least the glibc it was built with, here 2.35. An empty container or a debootstrap chroot is enough; the packages it
# lacks are installed, which needs root and the component "universe".
#
# OUT_DIR gets libmpv.so.2, SHA256SUMS and BUILDINFO. WORK_DIR (about 1 GB) keeps the sources, a log for each
# part, and the finished parts: after a failure the same command goes on where it stopped, and after a change
# in the scripts it builds again only the parts the change touches. Each of the JOBS (default: one for each
# processor) needs less than 500 MB of memory. With PACK_SOURCES=1 in the environment OUT_DIR also gets
# libmpv-linux-sources.tar.xz, all that the library is built from, for a release to offer beside the app. Unpacked, it
# is a WORK_DIR: the script in it finds every source there and fetches none.
#
# What it is made of, and all that the build for Windows does the same way, is in libmpv_common.sh.
set -euo pipefail

SYSTEM=linux
ARCH="$(uname -m)"
LIBRARY=libmpv.so.2
PARTS='openssl nghttp2 curl libxml2 dav1d uchardet nv-codec-headers libdrm wayland wayland-protocols ffmpeg libass mpv'
# shellcheck source=libmpv_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/libmpv_common.sh"

PACKAGES=(
  build-essential ca-certificates cmake curl git nasm ninja-build perl pkg-config python3
  libasound2-dev libegl-dev libexpat1-dev libffi-dev libfontconfig-dev libfreetype-dev libfribidi-dev
  libharfbuzz-dev libpulse-dev libva-dev libx11-dev libxext-dev libxfixes-dev libxkbcommon-dev libxpresent-dev
  libxrandr-dev libxss-dev zlib1g-dev
)

[[ $# -eq 2 ]] || die "usage: $0 OUT_DIR WORK_DIR"
[[ "$ARCH" == x86_64 || "$ARCH" == aarch64 ]] || die "this machine is $ARCH, not x86_64 or aarch64"
[[ "$(. /etc/os-release 2> /dev/null && echo "$ID $VERSION_ID")" == 'ubuntu 22.04' ]] || die 'this is not Ubuntu 22.04'

prepare "$1" "$2"
STUB="$WORK/stub" # Wayland 1.23.1, the oldest that mpv takes: only to link against, never shipped
mkdir -p "$STUB"
export PATH="$STUB/bin:$PATH"
export PKG_CONFIG_PATH="$STUB/lib/pkgconfig:$STUB/share/pkgconfig:$PREFIX/lib/pkgconfig"

part_tools() {
  install_packages "${PACKAGES[@]}"
}

built_with() {
  (. /etc/os-release && echo "$PRETTY_NAME, gcc $(gcc -dumpfullversion)")
  dpkg-query -W -f '${Package} ${Version}\n' "${PACKAGES[@]}"
}

part_openssl() {
  local image="$BUILD/openssl/image" pc
  fresh openssl
  # It writes its compiler flags and folders into the library, so they must be the final ones.
  unset CFLAGS CXXFLAGS
  perl "$SRC/openssl/Configure" "linux-$ARCH" --prefix=/usr/local --libdir=lib --openssldir=/etc/ssl \
    no-shared no-module no-legacy no-autoload-config no-apps no-tests no-docs
  make -j "$JOBS" build_libs
  make install_dev DESTDIR="$image"
  mkdir -p "$PREFIX/include" "$PREFIX/lib/pkgconfig"
  rm -rf "$PREFIX/include/openssl"
  cp -R "$image/usr/local/include/openssl" "$PREFIX/include/"
  cp "$image/usr/local/lib/libssl.a" "$image/usr/local/lib/libcrypto.a" "$PREFIX/lib/"
  for pc in libssl libcrypto openssl; do
    sed "s|^prefix=.*|prefix=$PREFIX|" "$image/usr/local/lib/pkgconfig/$pc.pc" > "$PREFIX/lib/pkgconfig/$pc.pc"
  done
}

# The player says where the system's certificates are; OpenSSL's own places are the second choice.
part_curl() {
  curl_part -DCURL_USE_OPENSSL=ON -DOPENSSL_ROOT_DIR="$PREFIX" -DOPENSSL_USE_STATIC_LIBS=ON \
    -DCURL_DISABLE_OPENSSL_AUTO_LOAD_CONFIG=ON -DCURL_CA_BUNDLE=none -DCURL_CA_PATH=none -DCURL_CA_FALLBACK=ON
}

# mpv takes its headers for the frames VA-API exports; Ubuntu 22.04's are too old. Nothing is linked.
part_libdrm() {
  meson_part libdrm "$PREFIX" -Dauto_features=disabled -Dtests=false -Dudev=false -Dman-pages=disabled \
    -Dcairo-tests=disabled -Dvalgrind=disabled
}

part_wayland() {
  meson_part wayland "$STUB" -Ddefault_library=shared -Ddocumentation=false -Dtests=false -Ddtd_validation=false
}

part_wayland-protocols() {
  meson_part wayland-protocols "$STUB" -Dtests=false
}

part_ffmpeg() {
  local options=(--enable-openssl --enable-vaapi)
  local switches='H264_VAAPI_HWACCEL HEVC_VAAPI_HWACCEL VP9_VAAPI_HWACCEL AV1_VAAPI_HWACCEL'
  if [[ "$ARCH" == x86_64 ]]; then
    options+=(--enable-ffnvcodec --enable-cuda --enable-nvdec)
    switches+=' H264_NVDEC_HWACCEL HEVC_NVDEC_HWACCEL VP9_NVDEC_HWACCEL AV1_NVDEC_HWACCEL'
  else
    options+=(--enable-v4l2-m2m)
    switches+=' H264_V4L2M2M_DECODER HEVC_V4L2M2M_DECODER'
  fi
  ffmpeg_part "$switches" "${options[@]}"
}

part_libass() {
  libass_part -Dfontconfig=enabled
}

part_mpv() {
  local cuda=disabled
  [[ "$ARCH" != x86_64 ]] || cuda=enabled
  # What is inside is nobody else's to use. And what it needs from the system may lie beside it: the AppImage brings
  # along two libraries that many systems lack. The program's own search path doesn't count for them.
  # shellcheck disable=SC2016 # The loader's word, not the shell's.
  export LDFLAGS='-Wl,--exclude-libs,ALL -Wl,-rpath,$ORIGIN'
  # drm stays on auto: it is what finds libdrm's headers.
  mpv_part 'alsa dmabuf-wayland egl egl-wayland egl-x11 gl iconv libcurl plain-gl pulse uchardet vaapi
      vaapi-wayland vaapi-x11 wayland x11 x11-clipboard zlib libplacebo:opengl' \
    'caca cdda cplugins dvbin dvda dvdnav egl-drm gbm gl-x11 html-build jack javascript jpeg lcms2 libarchive
      libavdevice libbluray lua manpage-build openal oss-audio pdf-build pipewire rubberband sdl2-audio sdl2-gamepad
      sdl2-video shaderc sixel sndio spirv-cross subrandr vaapi-drm vapoursynth vdpau vdpau-gl-x11 vulkan xv zimg
      libplacebo:d3d11 libplacebo:glslang libplacebo:lcms libplacebo:libdovi libplacebo:shaderc libplacebo:unwind
      libplacebo:vulkan libplacebo:xxhash' \
    "-Dcuda-hwaccel=$cuda" "-Dcuda-interop=$cuda"
}

part_output() {
  local lib
  lib="$(find "$BUILD/mpv/image" -type f -name 'libmpv.so.2.*')"
  [[ -f "$lib" ]] || die "no single libmpv.so.2.* in $BUILD/mpv/image: '$lib'"
  strip --strip-unneeded -o "$OUT/$LIBRARY.part" "$lib"
  # Meson writes the search path that stays over the beginning of the build's own and leaves the end of that behind it. Only
  # there: a path of the build anywhere else still stops us.
  # shellcheck disable=SC2016 # Perl's words, not the shell's.
  WORK="$WORK" perl -0777 -pi -e 's|(?<=\$ORIGIN\0)[^\0]*\Q$ENV{WORK}\E/[^\0]*|"X" x length $&|e' "$OUT/$LIBRARY.part"
  put_out "$OUT/$LIBRARY.part"
}

# The parts that have to be there before this one.
needs() {
  case "$1" in
    curl) echo openssl nghttp2 ;;
    wayland-protocols) echo wayland ;;
    ffmpeg) echo openssl libxml2 dav1d nv-codec-headers ;;
    mpv) echo curl uchardet libdrm wayland wayland-protocols ffmpeg libass ;;
  esac
}

build_all
echo '==> Now check it with tool/check_libmpv_linux.sh.'
