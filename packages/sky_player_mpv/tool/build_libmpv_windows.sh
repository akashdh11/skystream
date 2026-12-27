#!/usr/bin/env bash
# Builds libmpv-2.dll for the app's Windows bundle, for x86_64: mpv with FFmpeg, libass, libplacebo, dav1d, curl,
# nghttp2, libxml2, uchardet, FreeType, FriBidi, HarfBuzz, shaderc, SPIRV-Cross, zlib and libiconv inside one file. The
# rest is part of Windows 10.
#
#   tool/build_libmpv_windows.sh OUT_DIR WORK_DIR
#   JOBS=6 tool/build_libmpv_windows.sh /out /work
#
# It runs on Linux (Ubuntu 22.04 or later) or on a Mac, not on Windows. On Linux the packages it lacks are installed,
# which needs root. A Mac needs Apple's command line tools, and cmake, ninja, nasm and pkg-config.
#
# OUT_DIR gets libmpv-2.dll, SHA256SUMS and BUILDINFO. WORK_DIR (about 3 GB) keeps the compiler, the sources, a log for
# each part, and the finished parts: after a failure the same command goes on where it stopped, and after a change in
# the scripts it builds again only the parts the change touches. Each of the JOBS (default: one for each processor)
# needs less than 1 GB of memory. With PACK_SOURCES=1 in the environment, which needs GNU tar, OUT_DIR also gets
# libmpv-windows-sources.tar.xz, all that the library is built from, for a release to offer beside the app. Unpacked, it
# is a WORK_DIR: the script in it finds every source there and fetches none.
#
# What it is made of, and all that the build for Linux does the same way, is in libmpv_common.sh.
set -euo pipefail

SYSTEM=windows
ARCH=x86_64
LIBRARY=libmpv-2.dll
PARTS='zlib libiconv nghttp2 curl libxml2 dav1d uchardet nv-codec-headers ffmpeg freetype fribidi harfbuzz libass
  shaderc spirv-cross cppwinrt mpv'
# shellcheck source=libmpv_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/libmpv_common.sh"

# The compiler: clang and lld with mingw-w64's headers and runtime, the one that Windows 10 has a C library for. For
# each machine this can run on, the build for it and its SHA-256.
MINGW=llvm-mingw-20261215-ucrt
MINGW_BUILDS='
Darwin-arm64   macos-universal       b4351e7d29b9b0a706802a29e9006b0c617e06608d8d781d521d463c783bf46c
Darwin-x86_64  macos-universal       b4351e7d29b9b0a706802a29e9006b0c617e06608d8d781d521d463c783bf46c
Linux-x86_64   ubuntu-22.04-x86_64   7f4e94c4c3a22644d55d161c15c3c0cb4aae2373a83af87e460bb8c0af7058be
Linux-aarch64  ubuntu-22.04-aarch64  8285046ceb5fb848bcdb8db2bdaef075725453b128ab339f8d4498140dd62eb5
'
TARGET=x86_64-w64-mingw32

[[ $# -eq 2 ]] || die "usage: $0 OUT_DIR WORK_DIR"
prepare "$1" "$2"
TOOLCHAIN="$WORK/toolchain"
# At the end, or its clang would be taken for this machine's own compiler.
export PATH="$PATH:$TOOLCHAIN/bin"
# Nothing of this machine's own libraries.
export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
export CFLAGS="$CFLAGS -fstack-protector-strong -I$PREFIX/include"
export CXXFLAGS="$CXXFLAGS -fstack-protector-strong -I$PREFIX/include"
export LDFLAGS="-static -L$PREFIX/lib -Wl,--no-insert-timestamp"
# Seen from a part's folder: mpv writes its options into the library, and no path of this computer belongs there.
MESON_CROSS=(--cross-file ../../windows.ini)
CMAKE_CROSS=("-DCMAKE_TOOLCHAIN_FILE=$WORK/windows.cmake")

part_tools() {
  local tool name sum archive
  [[ "$(uname -s)" != Linux ]] ||
    install_packages build-essential ca-certificates cmake curl git nasm ninja-build pkg-config python3 xz-utils
  for tool in c++ cmake git make nasm ninja pkg-config python3; do
    command -v "$tool" || die "$tool is missing"
  done
  read -r name sum <<< \
    "$(awk -v machine="$(uname -s)-$(uname -m)" '$1 == machine { print $2, $3 }' <<< "$MINGW_BUILDS")"
  [[ -n "$sum" ]] || die "there is no llvm-mingw for $(uname -s) on $(uname -m)"
  if [[ "$(cat "$TOOLCHAIN/sum" 2> /dev/null)" != "$sum" ]]; then
    archive="$WORK/$MINGW-$name.tar.xz"
    fetch "$archive" "$sum" \
      "https://github.com/mstorsjo/llvm-mingw/releases/download/$(cut -d - -f 3 <<< "$MINGW")/$MINGW-$name.tar.xz"
    rm -rf "$TOOLCHAIN"
    mkdir "$TOOLCHAIN"
    tar -xJf "$archive" -C "$TOOLCHAIN" --strip-components=1
    rm "$archive"
    echo "$sum" > "$TOOLCHAIN/sum"
  fi
  cat > "$WORK/windows.ini" << INI
[binaries]
c = '$TARGET-clang'
cpp = '$TARGET-clang++'
ar = '$TARGET-ar'
strip = '$TARGET-strip'
windres = '$TARGET-windres'
pkg-config = 'pkg-config'
[properties]
needs_exe_wrapper = true
pkg_config_libdir = '$PKG_CONFIG_LIBDIR'
[host_machine]
system = 'windows'
cpu_family = '$ARCH'
cpu = '$ARCH'
endian = 'little'
INI
  cat > "$WORK/windows.cmake" << CMAKE
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR AMD64)
set(CMAKE_C_COMPILER $TOOLCHAIN/bin/$TARGET-clang)
set(CMAKE_CXX_COMPILER $TOOLCHAIN/bin/$TARGET-clang++)
set(CMAKE_RC_COMPILER $TOOLCHAIN/bin/$TARGET-windres)
set(CMAKE_FIND_ROOT_PATH $PREFIX)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
CMAKE
}

built_with() {
  echo "$MINGW, $(nasm -v | cut -d ' ' -f 1-3)"
}

# A .pc file for a library that brings none, or not under the name mpv asks for: package NAME VERSION CFLAGS LIBS
package() {
  mkdir -p "$PKG_CONFIG_LIBDIR"
  printf 'Name: %s\nDescription: %s\nVersion: %s\nCflags: -I%s/include %s\nLibs: -L%s/lib %s\n' \
    "$1" "$1" "$2" "$PREFIX" "$3" "$PREFIX" "$4" > "$PKG_CONFIG_LIBDIR/$1.pc"
}

part_zlib() {
  local version
  version="$(version_of zlib)"
  fresh zlib
  cp -R "$SRC/zlib/." .
  make -f win32/Makefile.gcc PREFIX="$TARGET-" LOC="$CFLAGS" libz.a
  mkdir -p "$PREFIX/include" "$PREFIX/lib"
  cp zlib.h zconf.h "$PREFIX/include/"
  cp libz.a "$PREFIX/lib/"
  package zlib "${version#v}" '' -lz
}

part_libiconv() {
  fresh libiconv
  tar -xzf "$DOWNLOADS/$(version_of libiconv)" --strip-components=1
  ./configure --host="$TARGET" CC="$TARGET-clang" --prefix="$PREFIX" --enable-static --disable-shared --disable-nls \
    --disable-dependency-tracking
  make -j "$JOBS"
  make install-lib libdir="$PREFIX/lib" includedir="$PREFIX/include"
}

# Windows' own TLS, with the certificates that Windows trusts.
part_curl() {
  curl_part -DCURL_USE_SCHANNEL=ON -DCURL_TARGET_WINDOWS_VERSION=0x0A00 -DNGHTTP2_USE_STATIC_LIBS=ON
}

# libxml2 doesn't say itself that it is a static library here.
part_ffmpeg() {
  ffmpeg_part 'H264_D3D11VA2_HWACCEL HEVC_D3D11VA2_HWACCEL VP9_D3D11VA2_HWACCEL AV1_D3D11VA2_HWACCEL
      H264_NVDEC_HWACCEL HEVC_NVDEC_HWACCEL VP9_NVDEC_HWACCEL AV1_NVDEC_HWACCEL' \
    --enable-cross-compile --target-os=mingw32 --arch="$ARCH" --cross-prefix="$TARGET-" --cc="$TARGET-clang" \
    --cxx="$TARGET-clang++" --pkg-config=pkg-config --pkg-config-flags=--static \
    --extra-cflags=-DLIBXML_STATIC \
    --enable-schannel --enable-d3d11va --enable-ffnvcodec --enable-cuda --enable-nvdec
}

# For libass alone, so without the image formats and packed fonts it could read.
part_freetype() {
  meson_part freetype "$PREFIX" -Dauto_features=disabled -Dbrotli=disabled -Dbzip2=disabled -Dharfbuzz=disabled \
    -Dpng=disabled -Dtests=disabled -Dzlib=disabled
}

part_fribidi() {
  meson_part fribidi "$PREFIX" -Dbin=false -Ddocs=false -Dtests=false
}

part_harfbuzz() {
  meson_part harfbuzz "$PREFIX" -Dauto_features=disabled -Dgpu=disabled -Draster=disabled -Dsubset=disabled \
    -Dtests=disabled -Dutilities=disabled -Dvector=disabled
}

part_libass() {
  libass_part -Dfontconfig=disabled -Ddirectwrite=enabled
}

# Direct3D gets its shaders by way of SPIR-V: shaderc makes that of mpv's, and SPIRV-Cross makes HLSL of it.
part_shaderc() {
  local version
  version="$(version_of shaderc)"
  cmake_part shaderc -DSHADERC_ENABLE_WERROR_COMPILE=OFF -DSHADERC_SKIP_COPYRIGHT_CHECK=ON \
    -DSHADERC_SKIP_EXAMPLES=ON -DSHADERC_SKIP_EXECUTABLES=ON -DSHADERC_SKIP_TESTS=ON -DENABLE_GLSLANG_BINARIES=OFF \
    -DSPIRV_SKIP_EXECUTABLES=ON -DSPIRV_SKIP_TESTS=ON -DSPIRV_WERROR=OFF
  ninja -j "$JOBS" libshaderc/libshaderc_combined.a
  cp -R "$SRC/shaderc/libshaderc/include/shaderc" "$PREFIX/include/"
  cp libshaderc/libshaderc_combined.a "$PREFIX/lib/"
  package shaderc "${version#v}" '' '-lshaderc_combined -lc++'
}

part_spirv-cross() {
  local version
  version="$(version_of spirv-cross)"
  cmake_part spirv-cross -DSPIRV_CROSS_CLI=OFF -DSPIRV_CROSS_ENABLE_TESTS=OFF -DSPIRV_CROSS_ENABLE_CPP=OFF \
    -DSPIRV_CROSS_ENABLE_MSL=OFF -DSPIRV_CROSS_ENABLE_REFLECT=OFF -DSPIRV_CROSS_ENABLE_UTIL=OFF
  ninja -j "$JOBS" install
  package spirv-cross-c-shared "${version#vulkan-sdk-}" "-I$PREFIX/include/spirv_cross" \
    '-lspirv-cross-c -lspirv-cross-hlsl -lspirv-cross-glsl -lspirv-cross-core -lc++'
}

# The headers through which mpv speaks to Windows' media controls. The program that writes them is one for this machine.
part_cppwinrt() {
  unset CFLAGS CXXFLAGS LDFLAGS
  CMAKE_CROSS=()
  cmake_part cppwinrt -DCPPWINRT_BUILD_VERSION="$(version_of cppwinrt)" "-DEXTERNAL_WINMD_INCLUDE_DIR=$SRC/winmd/src"
  ninja -j "$JOBS" cppwinrt
  ./cppwinrt -input "$DOWNLOADS/Windows.winmd" -output "$PREFIX/include"
}

part_mpv() {
  # meson finds iconv without telling the linker of it: its issue 10172.
  export LDFLAGS="$LDFLAGS -liconv"
  mpv_part 'cuda-hwaccel d3d-hwaccel d3d11 iconv libcurl shaderc spirv-cross uchardet vector wasapi win32-smtc
      win32-threads zlib libplacebo:d3d11 libplacebo:shaderc' \
    'gl lua plain-gl' -Dauto_features=disabled -Dprefer_static=true
}

part_output() {
  local lib
  lib="$(find "$BUILD/mpv/image" -type f -name "$LIBRARY")"
  [[ -f "$lib" ]] || die "no single $LIBRARY in $BUILD/mpv/image: '$lib'"
  "$TARGET-strip" -o "$OUT/$LIBRARY.part" "$lib"
  put_out "$OUT/$LIBRARY.part"
}

# The parts that have to be there before this one.
needs() {
  case "$1" in
    curl) echo zlib nghttp2 ;;
    libxml2) echo libiconv ;;
    ffmpeg) echo zlib libiconv libxml2 dav1d nv-codec-headers ;;
    libass) echo freetype fribidi harfbuzz ;;
    mpv) echo curl uchardet ffmpeg libass shaderc spirv-cross cppwinrt ;;
  esac
}

build_all
echo '==> Now check it with tool/check_libmpv_windows.sh, and on Windows with tool/check_libmpv.py.'
