# What libmpv for Linux and libmpv for Windows are made of, and how a build of either goes along.
# build_libmpv_linux.sh and build_libmpv_windows.sh read this file; it does nothing alone. They set
#   SYSTEM    linux or windows, before they read it
#   ARCH      the processor the library is for
#   LIBRARY   its file name
#   PARTS     the parts in build order
# and call `prepare OUT_DIR WORK_DIR`. Then they define part_NAME for each part that isn't here, `part_tools`,
# `part_output`, `needs` and `built_with`, and call `build_all`.
#
# Everything that ends up inside comes by commit id from the projects' own repositories, or is a file with a known
# SHA-256. curl, FFmpeg and mpv also get our changes in patches/. The licences are in ../LICENSE;
# ../THIRD_PARTY_NOTICES.md names the same commits, files and patches.
# shellcheck shell=bash disable=SC2034

# The systems a source is for, the part that uses it, its folder, version, commit and repository.
SOURCES='
linux    openssl            openssl                             4.1.1                  e6d19b7ea82019f3b12f1dc6c291e4d7bda36e39 https://github.com/openssl/openssl.git
windows  zlib               zlib                                v1.3.2                 da607da739fa6047df13e66a2af6b8bec7c2a498 https://github.com/madler/zlib.git
both     nghttp2            nghttp2                             v1.71.0                80dcb8140af050fac91a7e6af4fc6dd013404bd1 https://github.com/nghttp2/nghttp2.git
both     curl               curl                                8.24.0                 e84766b621302deca6061aa5687a24e73bfaabbe https://github.com/curl/curl.git
both     libxml2            libxml2                             v2.15.4                96498992efa48d52b0e8b83058bd88dbdaf153c1 https://github.com/GNOME/libxml2.git
both     dav1d              dav1d                               1.5.5                  6c7bee685677fd997a431302be4fea8ea4017606 https://code.videolan.org/videolan/dav1d.git
both     uchardet           uchardet                            v0.0.8                 ae6302a016088ad07177f86d417b20010053632b https://gitlab.freedesktop.org/uchardet/uchardet.git
both     nv-codec-headers   nv-codec-headers                    n13.1.15.0             0a6fba9a2820628b8103464f4c8753ee05838baa https://github.com/FFmpeg/nv-codec-headers.git
linux    libdrm             libdrm                              2.4.134                e984d448b8b17aab853369e6c203e53719f46de1 https://gitlab.freedesktop.org/mesa/drm.git
linux    wayland            wayland                             1.23.1                 a9fec8dd65977c57f4039ced34327204d9b9d779 https://gitlab.freedesktop.org/wayland/wayland.git
linux    wayland-protocols  wayland-protocols                   1.50                   3eab2dccf4bfdd85c16d312a6c8c8fbc2a6e73a8 https://gitlab.freedesktop.org/wayland/wayland-protocols.git
both     ffmpeg             ffmpeg                              n9.1                   74e4393595cf2b5857f0da925c4e0dd74ea306e5 https://github.com/FFmpeg/FFmpeg.git
windows  freetype           freetype                            VER-2-14-3             0a0221a1347e2f1e07c395263540026e9a0aa7c7 https://gitlab.freedesktop.org/freetype/freetype.git
windows  fribidi            fribidi                             v1.0.16                68162babff4f39c4e2dc164a5e825af93bda9983 https://github.com/fribidi/fribidi.git
windows  harfbuzz           harfbuzz                            14.2.0                 b0ffab42d473eb380ad0fcf42730e0f1868cbc97 https://github.com/harfbuzz/harfbuzz.git
both     libass             libass                              0.17.5                 4a05d8127f525943ebf45fdc6497c9e665947f0d https://github.com/libass/libass.git
windows  shaderc            shaderc                             v2026.5                a990be083b48bd2357fe0c2db553ca92ac125494 https://github.com/google/shaderc.git
windows  shaderc            shaderc/third_party/glslang         submodule              d1af4663be4afac702c852479b233a93272165b9 https://github.com/KhronosGroup/glslang.git
windows  shaderc            shaderc/third_party/spirv-headers   submodule              fb1379425b16e58dcbdda7be0f8604a7f5cdce78 https://github.com/KhronosGroup/SPIRV-Headers.git
windows  shaderc            shaderc/third_party/spirv-tools     submodule              bae21b0eccf2959ae63addd37723403a30eb1070 https://github.com/KhronosGroup/SPIRV-Tools.git
windows  spirv-cross        spirv-cross                         vulkan-sdk-1.4.370.0   9386697ee5848b5244ebd39009568822a9d915bb https://github.com/KhronosGroup/SPIRV-Cross.git
windows  cppwinrt           cppwinrt                            2.0.250303.1           69c78cfc7920367c4ce9cc024cf8c5b8d217fb1b https://github.com/microsoft/cppwinrt.git
windows  cppwinrt           winmd                               submodule              0f1eae3bfa63fa2ba3c2912cbfe72a01db94cc5a https://github.com/microsoft/winmd.git
both     mpv                mpv                                 v0.42.0                b0841e8c4d156b8403dc1876c4cbd9011eb583f3 https://github.com/mpv-player/mpv.git
both     mpv                libplacebo                          v7.387.0               275f7dea27924cdd34ab2e6c20e448b6bc4fab65 https://code.videolan.org/videolan/libplacebo.git
both     mpv                libplacebo/3rdparty/glad            submodule              73db193f853e2ee079bf3ca8a64aa2eaf6459043 https://github.com/Dav1dde/glad.git
both     mpv                libplacebo/3rdparty/jinja           submodule              15206881c006c79667fe5154fe80c01c65410679 https://github.com/pallets/jinja.git
both     mpv                libplacebo/3rdparty/markupsafe      submodule              297fc8e356e6836a62087949245d09a28e9f1b13 https://github.com/pallets/markupsafe.git
both     mpv                libplacebo/3rdparty/Vulkan-Headers  submodule              74d8a6cb930c68ef617b202c3ff3c59d919e086b https://github.com/KhronosGroup/Vulkan-Headers.git
both     mpv                libplacebo/3rdparty/fast_float      submodule              97b54ca9e75f5303507699d27c6b4f4efe4641a1 https://github.com/fastfloat/fast_float.git
'
# FFmpeg's own commits after n9.1 that live DASH needs, in this order.
FFMPEG_PICKS='8b46bd648737d9fcd6abd7f866bb2677e78af8d1 b9fada3b794978e287fec371c1db235081fefba5
  44178a53618ee33c2931b54b870ebc4e444efd6a 0e164cf74ada548b7e3b3359dcffe2024a989edf
  3b795725efe7af9f6be3cb19adf2219ea22dfe6f'
# The sources we change: the folder, the tree that has to come out, and its files in patches/ in the order they go in,
# FFmpeg's after its picks. The six from ffmpeg-dash-seek-after-end on are FFmpeg's own too, but they need ours before
# them. One that does not apply ends the build.
PATCHES='
curl    31f07e3899505c2ec4e6d58d182f73d6e6ac8ee6  curl-cookie-redirect.patch
ffmpeg  5b14cec5f1419486d33b3f494840d0c738b1b8a5  ffmpeg-dash-interrupt.patch ffmpeg-hls-picture.patch ffmpeg-dash-live-start.patch ffmpeg-unwanted-qualities.patch ffmpeg-hls-subtitles.patch ffmpeg-dash-seek-after-end.patch ffmpeg-hls-next-segment.patch ffmpeg-hls-kept-connection.patch ffmpeg-hls-empty-playlist.patch ffmpeg-hls-key-address.patch ffmpeg-dash-switched-on.patch ffmpeg-dash-one-file-seek.patch ffmpeg-dash-track-ends.patch ffmpeg-dash-live-subtitles.patch ffmpeg-dash-absent-subtitles.patch ffmpeg-dash-refused-segment.patch ffmpeg-http-refused-seek.patch ffmpeg-dash-silent-subtitles.patch ffmpeg-hls-first-line.patch ffmpeg-hls-list.patch ffmpeg-hls-side-by-side.patch ffmpeg-hls-refused-first.patch ffmpeg-dash-xml-cleanup.patch ffmpeg-dash-time-offset.patch ffmpeg-dash-early.patch ffmpeg-two-servers.patch ffmpeg-hls-late-key.patch ffmpeg-hls-lost-part.patch ffmpeg-dash-offset-seek.patch
mpv     ec9c47a2ff45fe1506ddf472575f515f803a5518  mpv-wayland-queue.patch mpv-revocation.patch mpv-patience.patch mpv-ffmpeg-log.patch mpv-gl-fences.patch mpv-late-change.patch mpv-x11-enter.patch mpv-stale-vsync.patch mpv-new-output.patch mpv-controls-seek.patch mpv-last-address.patch mpv-side-by-side.patch mpv-hls-list.patch mpv-margin-right.patch mpv-refresh-place.patch mpv-refusal.patch mpv-ahead.patch mpv-silence.patch mpv-busy.patch mpv-waiting.patch mpv-parts.patch mpv-line-rate.patch mpv-two-servers.patch mpv-first-line.patch mpv-late-clock.patch mpv-first-quality.patch mpv-first-picture.patch mpv-sub-room.patch mpv-reads-on.patch mpv-change-ahead.patch mpv-still-reads.patch mpv-one-connection.patch
'
# What comes as one file: the systems, the part, the name, its SHA-256 and where it is. Ubuntu 22.04's meson is too old
# for mpv. libiconv's repository lacks what its release brings along. Windows.winmd is what Windows itself says of its
# interfaces.
FILES='
both     meson              meson-1.13.0-py3-none-any.whl       7a0a42fbad2c72b18cfb78c6149e2005a8c425081380f7c6efdfd724afa389e2 https://files.pythonhosted.org/packages/c3/82/555c6632edbca6b5f76e37f1d82e9120a0bcad0f198a0180b6ed0fdcc10c/meson-1.13.0-py3-none-any.whl
windows  libiconv           libiconv-1.19.1.tar.gz              9a06844846d664d7122161700c10a64480d7c7bcead3091925a785b38c91edab https://ftp.gnu.org/pub/gnu/libiconv/libiconv-1.19.1.tar.gz
windows  cppwinrt           Windows.winmd                       e74592f1e74a77058d041f9c018bd30ffd10628bc839b451742a19680823098a https://raw.githubusercontent.com/microsoft/windows-rs/65c0c07b5b88ac031cf56acddd9f892efee1634a/crates/libs/bindgen/default/Windows.winmd
'

# The licence files whose text is in ../LICENSE. One that changed has to be taken over there first.
LICENCES='
linux    7d5450cb2d142651b8afa315b5f238efc805dad827d91ba367d8516bc9d49e7a  openssl/LICENSE.txt
windows  e32ff4e00d9d94930537635291da39e7e612703334bf6fde8c7f1686fe8a45a2  zlib/LICENSE
both     6b94f3abc1aabd0c72a7c7d92a77f79dda7c8a0cb3df839a97890b4116a2de2a  nghttp2/COPYING
both     82f2f4427d6545ee5aaac4f0b80428da6cc8ba41c2cf5da3a03680ec327b9681  curl/COPYING
both     5d4873884a890122a4b9b20ad56ac6f7da1d796a5bfcf04a427970ac96217626  libxml2/Copyright
both     dd92c3c2247c5651606fc23a5e2d6a1ebc5ace9a3e49cbde0e12f05ad1cb1ee5  dav1d/COPYING
both     107a29ccdd2d778aa2df5462f85dddfa099059abd22e064e07ec2cc9bafc37cd  uchardet/COPYING
both     144c0927b6009d5af34a3a7335b0c8c337eec287b4846dd3ac8519c06956662a  nv-codec-headers/include/ffnvcodec/dynlink_loader.h
linux    6eefcb023622a463168a5c20add95fd24a38c7482622a9254a23b99b7c153061  wayland/COPYING
linux    f1a2b233e8a9a71c40f4aa885be08a0842ac85bb8588703c1dd7e6e6502e3124  wayland-protocols/COPYING
both     e6dc72d5665a1ebd6dcc841de59278dad4ca77ecc47b03f1064a55c3e9ea8bb8  ffmpeg/LICENSE.md
both     246041b6ecf9bc32d718a62c57877c78b5eb397b6467e74ed7ae2626ab189c30  ffmpeg/COPYING.LGPLv2.1
windows  5a5ee54c5001bbad1cdc1a57cc3dd4c42199b2da09d39c7ee41fab002d02967f  freetype/docs/FTL.TXT
windows  32434afcc8666ba060e111d715bfdb6c2d5dd8a35fa4d3ab8ad67d8f850d2f2b  fribidi/COPYING
windows  ba8f810f2455c2f08e2d56bb49b72f37fcf68f1f4fade38977cfd7372050ad64  harfbuzz/COPYING
both     f7e30699d02798351e7f839e3d3bfeb29ce65e44efa7735c225464c4fd7dfe9c  libass/COPYING
windows  c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4  shaderc/LICENSE
windows  17e70c676e1521ff3e4686f04a2053d93a7e28a33be8de7ec37ab0ff72feb677  shaderc/third_party/glslang/LICENSE.txt
windows  ea43b1de38a6f90c488800d66dec1ed671e68cda530266bc96951fb5b6307613  shaderc/third_party/spirv-headers/LICENSE
windows  7d52847928f607914a1218a7afd40d8d0fe1570dcf094205c276c8aa52d5a816  shaderc/third_party/spirv-tools/LICENSE
windows  cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30  spirv-cross/LICENSE
windows  c2cfccb812fe482101a8f04597dfc5a9991a6b2748266c47ac91b6a5aae15383  cppwinrt/LICENSE
both     bfe9ee4cceabcb8ecbfadf208d04156f73d801e6a57369a5606bb8341e204a23  mpv/Copyright
both     edaef632cbb643e4e7a221717a6c441a4c1a7c918e6e4d56debc3d8739b233f6  mpv/LICENSE.GPL
both     b3aa400aca6d2ba1f0bd03bd98d03d1fe7489a3bbb26969d72016360af8a5c9d  libplacebo/LICENSE
both     cbb325cd4ac5bd06717ffa34a322b984f9d285e4c67c8ca1b7380d6ef08c2a77  libplacebo/3rdparty/glad/LICENSE
both     e562f3f974ced7e69dd1db77b820b36bcf8f30377f1aa105723fba449c53c4e6  libplacebo/3rdparty/fast_float/LICENSE-MIT
'

die() {
  echo "error: $*" >&2
  exit 1
}

# The lines of a list that this system needs, without the word that says so.
for_system() {
  awk -v name="$SYSTEM" '$1 == "both" || $1 == name { sub(/^[^ ]+ +/, ""); print }'
}
SOURCES="$(for_system <<< "$SOURCES")"
FILES="$(for_system <<< "$FILES")"
LICENCES="$(for_system <<< "$LICENCES")"

# What PATCHES has for a source: its tree, and its files in their order.
tree_of() {
  awk -v source="$1" '$1 == source { print $2 }' <<< "$PATCHES"
}
patches_of() {
  awk -v source="$1" '$1 == source { for (i = 3; i <= NF; i++) print $i }' <<< "$PATCHES"
}
# The version of a part: that of its first source, or its file's name. A source's line has one word more.
version_of() {
  awk -v part="$1" '$1 == part { print (NF == 5 ? $3 : $2); exit }' <<< "$SOURCES
$FILES"
}

# prepare OUT_DIR WORK_DIR: checks the lists against the folder and the notices, takes both folders for this build, and
# sets what every part finds in its environment.
prepare() {
  local folder name
  JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN)}"
  [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || die "JOBS must be a number, not '$JOBS'"

  TOOL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  patches="$(for folder in $(awk '{ print $2 }' <<< "$SOURCES"); do patches_of "$folder"; done)"
  [[ "$(sort <<< "$patches")" == "$(ls "$TOOL/patches" | sort)" ]] ||
    die "PATCHES has" $patches "for the sources, but the folder patches/ has" $(ls "$TOOL/patches")
  # The scripts and the patches as they are now. ../cmake/bundled_libmpv.cmake counts the same, so the app's build
  # notices a library that was built from others.
  recipe="$(cd "$TOOL" && LC_ALL=C &&
    sha256sum "build_libmpv_$SYSTEM.sh" libmpv_common.sh patches/*.patch | sha256sum | cut -d ' ' -f 1)"
  NOTICES="${TOOL%/*}/THIRD_PARTY_NOTICES.md"
  for name in $(awk '{ print $4 }' <<< "$SOURCES") $(awk '{ print $2 }' <<< "$FILES") $FFMPEG_PICKS $patches \
    $(awk '{ print $2 }' <<< "$PATCHES"); do
    grep -qsF "$name" "$NOTICES" || die "$NOTICES does not name $name"
  done

  mkdir -p "$1" "$2"
  OUT="$(cd "$1" && pwd -P)"
  WORK="$(cd "$2" && pwd -P)"
  [[ "$WORK" != *[[:space:]]* ]] || die "WORK_DIR must have no space in its path: '$WORK'"
  exec 9> "$WORK/lock"
  lock 9 || die "another build is using '$WORK'"
  exec 8< "$OUT"
  lock 8 || die "another build is writing into '$OUT'"

  SRC="$WORK/src"       # the sources; no build writes into them
  DOWNLOADS="$WORK/files"
  BUILD="$WORK/build"   # one build folder for each part, emptied when the part starts
  PREFIX="$WORK/prefix" # what mpv is linked with: static libraries and headers
  LOGS="$WORK/log"
  STAMPS="$WORK/stamp"
  mkdir -p "$SRC" "$DOWNLOADS" "$BUILD" "$PREFIX" "$LOGS" "$STAMPS" "$WORK/meson/bin"

  unset AR CC CFLAGS CPP CPPFLAGS CXX CXXFLAGS DESTDIR LD LDFLAGS MAKEFLAGS NINJA PKG_CONFIG PKG_CONFIG_LIBDIR \
    PKG_CONFIG_PATH PYTHONHOME PYTHONPATH "${!GIT_@}"
  export LC_ALL=C.UTF-8 TZ=UTC
  export SOURCE_DATE_EPOCH=1793835221 # mpv v0.42.0's
  export PATH="$WORK/meson/bin:$PATH"
  # Keeps WORK_DIR's path out of the library.
  export CFLAGS="-ffile-prefix-map=$WORK=/build" CXXFLAGS="-ffile-prefix-map=$WORK=/build"
  # The user's git settings must not reach the sources. The dates and names make the picked commits the same each time.
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_TERMINAL_PROMPT=0
  export GIT_COMMITTER_NAME=build GIT_COMMITTER_EMAIL=build@localhost GIT_COMMITTER_DATE='2026-01-01T00:00:00Z'
  printf '[safe]\n\tdirectory = *\n[gc]\n\tauto = 0\n[advice]\n\tdetachedHead = false\n[init]\n\tdefaultBranch = main\n' \
    > "$GIT_CONFIG_GLOBAL"
}

# Takes the lock of an open file for as long as this script holds it, or fails. A Mac has no flock(1), and an empty
# Ubuntu no Python yet.
lock() {
  if command -v flock > /dev/null; then
    flock -n "$1"
  else
    python3 -I -c "import fcntl; fcntl.flock($1, fcntl.LOCK_EX | fcntl.LOCK_NB)" 2> /dev/null
  fi
}

# Runs a command up to four times: servers drop connections.
retry() {
  local pause
  for pause in 5 15 30; do
    "$@" && return
    echo "failed, again in $pause s: $*"
    sleep "$pause"
  done
  "$@"
}

# Installs these packages of Ubuntu's when one is missing.
install_packages() {
  local package missing=()
  export DEBIAN_FRONTEND=noninteractive
  for package in "$@"; do
    [[ "$(dpkg-query -W -f '${db:Status-Status}' "$package" 2> /dev/null)" == installed ]] || missing+=("$package")
  done
  [[ ${#missing[@]} -gt 0 ]] || return 0
  [[ $EUID -eq 0 ]] || die "these packages are missing, and only root can install them: ${missing[*]}"
  apt-get update -o Acquire::Retries=5 -o Acquire::http::Timeout=30
  apt-get install -y --no-install-recommends -o Acquire::Retries=5 -o Acquire::http::Timeout=30 "${missing[@]}" ||
    die 'apt-get failed. If it could not locate a package: is "universe" in /etc/apt/sources.list?'
}

# Is the file there, with this sum?
is_file() {
  echo "$2  $1" | sha256sum --check --status -
}

# fetch FILE SHA256 URL
fetch() {
  if [[ -f "$1" ]] && is_file "$1" "$2"; then
    echo "${1##*/}: there"
    return
  fi
  echo "${1##*/}: $3"
  retry curl -fsSL -o "$1.part" "$3"
  is_file "$1.part" "$2" || die "$3 is not what is pinned here: $(sha256sum "$1.part")"
  mv "$1.part" "$1"
}

# Our patches for a source, one after the other, as git reads them.
changes_to() {
  (cd "$TOOL/patches" && cat $(patches_of "$1"))
}

# source_is_good FOLDER VERSION COMMIT: is this commit checked out in the folder, with nothing changed? For a source we
# change it is the tree that has to be right, and its patches are still the ones here if they could be taken out again.
source_is_good() {
  local dir="$SRC/$1" version="$2" commit="$3" tree inside
  tree="$(tree_of "$1")"
  if [[ -n "$tree" ]]; then
    [[ "$(git -C "$dir" rev-parse -q --verify 'HEAD^{tree}' 2> /dev/null)" == "$tree" ]] || return 1
    changes_to "$1" | git -C "$dir" apply --check --reverse || return 1
  else
    [[ "$(git -C "$dir" rev-parse -q --verify HEAD 2> /dev/null)" == "$commit" ]] || return 1
  fi
  [[ "$version" == submodule || "$(git -C "$dir" describe --tags 2> /dev/null)" == "$version" ]] || return 1
  # A source inside this one's folder is looked at by itself, where this one doesn't name its commit as a submodule.
  inside="$(awk -v at="$1/" 'index($2, at) == 1 { print "!! " substr($2, length(at) + 1) "/" }' <<< "$SOURCES")"
  [[ -z "$(git -C "$dir" status --porcelain --ignored | grep -vxF "$inside")" ]]
}

part_sources() {
  local part folder version commit url dir picks name sum
  while read -r part name sum url <&3; do
    fetch "$DOWNLOADS/$name" "$sum" "$url"
  done 3<<< "$FILES"
  name="$(version_of meson)"
  rm -rf "$WORK/meson/lib"
  python3 -I -m zipfile -e "$DOWNLOADS/$name" "$WORK/meson/lib"
  printf '#!/usr/bin/env python3\nimport sys\nsys.path.insert(0, "%s")\nfrom mesonbuild.mesonmain import main\nsys.exit(main())\n' \
    "$WORK/meson/lib" > "$WORK/meson/bin/meson"
  chmod 755 "$WORK/meson/bin/meson"
  [[ "$name" == "meson-$(meson --version)-"* ]] || die "meson does not run, or is not from $name"

  while read -r part folder version commit url <&3; do
    if source_is_good "$folder" "$version" "$commit"; then
      echo "$folder $version: there"
      continue
    fi
    echo "$folder $version: $url $commit"
    dir="$SRC/$folder"
    picks=
    [[ "$folder" != ffmpeg ]] || picks="$FFMPEG_PICKS"
    rm -rf "$dir"
    git init -q "$dir"
    # Two commits deep, because a cherry-pick needs the parent too.
    retry git -C "$dir" fetch -q --no-tags --depth 2 "$url" "$commit" $picks
    git -C "$dir" checkout -q --detach "$commit"
    [[ -z "$picks" ]] || git -C "$dir" cherry-pick $picks
    [[ -z "$(patches_of "$folder")" ]] || changes_to "$folder" | git -C "$dir" am
    # After our changes: FFmpeg and mpv take their versions from git describe, which would add the id of our commit.
    [[ "$version" == submodule ]] || git -C "$dir" tag "$version"
  done 3<<< "$SOURCES"
  # Once more when all are there: libplacebo is only good with the submodules it names.
  while read -r part folder version commit url <&3; do
    source_is_good "$folder" "$version" "$commit" ||
      die "$folder is not what is pinned here; its tree is $(git -C "$SRC/$folder" rev-parse 'HEAD^{tree}')"
  done 3<<< "$SOURCES"
  (cd "$SRC" && sha256sum --check --quiet - <<< "$LICENCES") ||
    die 'a licence is not the one in LICENSE: take over the new text and its hash first'
  python3 -I "$TOOL/file_notices.py" "$SRC" "${TOOL%/*}/LICENSE" ||
    die 'LICENSE lacks these licences of single files: put them at its end first'
}

# An empty build folder for the part, and into it.
fresh() {
  rm -rf "${BUILD:?}/$1"
  mkdir -p "$BUILD/$1"
  cd "$BUILD/$1"
}

# What meson and CMake are told in a build for another system than this one.
MESON_CROSS=()
CMAKE_CROSS=()

# Builds a meson project and installs it: meson_part NAME PREFIX OPTION...
meson_part() {
  local name="$1" prefix="$2"
  shift 2
  fresh "$name"
  meson setup . "$SRC/$name" --prefix="$prefix" --libdir=lib --buildtype=release --wrap-mode=nofallback \
    -Ddefault_library=static ${MESON_CROSS[@]+"${MESON_CROSS[@]}"} "$@"
  ninja -j "$JOBS"
  meson install --no-rebuild
}

# Configures a CMake project: cmake_part NAME OPTION...
cmake_part() {
  local name="$1"
  shift
  fresh "$name"
  cmake "$SRC/$name" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_SHARED_LIBS=OFF \
    ${CMAKE_CROSS[@]+"${CMAKE_CROSS[@]}"} "$@"
}

part_nghttp2() {
  cmake_part nghttp2 -DENABLE_LIB_ONLY=ON -DBUILD_STATIC_LIBS=ON -DBUILD_TESTING=OFF -DENABLE_DOC=OFF
  ninja -j "$JOBS" install
}

# HTTP and HTTPS only: curl_part OPTION..., the options for the TLS library.
curl_part() {
  local protocol options=()
  for protocol in DICT FILE FTP GOPHER IMAP IPFS LDAP LDAPS MQTT POP3 RTSP SMTP TELNET TFTP WEBSOCKETS; do
    options+=("-DCURL_DISABLE_$protocol=ON")
  done
  cmake_part curl "${options[@]}" -DBUILD_STATIC_LIBS=ON -DBUILD_CURL_EXE=OFF -DBUILD_TESTING=OFF \
    -DBUILD_EXAMPLES=OFF -DBUILD_LIBCURL_DOCS=OFF -DBUILD_MISC_DOCS=OFF -DENABLE_CURL_MANUAL=OFF \
    -DUSE_NGHTTP2=ON -DCURL_ZLIB=ON -DCURL_BROTLI=OFF -DCURL_ZSTD=OFF -DUSE_LIBIDN2=OFF -DCURL_USE_LIBPSL=OFF \
    -DCURL_USE_LIBSSH2=OFF "$@"
  ninja -j "$JOBS" install
}

# For DASH manifests.
part_libxml2() {
  meson_part libxml2 "$PREFIX" -Dminimum=true -Dthreads=enabled -Diconv=enabled -Dcatalog=disabled
}

part_dav1d() {
  meson_part dav1d "$PREFIX" -Denable_tools=false -Denable_tests=false -Denable_docs=false \
    -Denable_examples=false -Dxxhash_muxer=disabled
}

part_uchardet() {
  # It asks for the rules of CMake 3.1, which CMake 4 has no more.
  cmake_part uchardet -DBUILD_BINARY=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
  ninja -j "$JOBS" libuchardet
  cmake --install .
}

# Headers for NVIDIA's decoder; the driver's library is loaded at run time. Used on x86_64 only.
part_nv-codec-headers() {
  fresh nv-codec-headers
  cp -R "$SRC/nv-codec-headers/." .
  make PREFIX="$PREFIX" install
}

# ffmpeg_part SWITCHES OPTION...: only what is asked for is taken from the system. mpv reads https itself, through curl.
# But the readers for HLS and DASH ask FFmpeg whether it knows the word before they have mpv open a part, and without
# TLS it doesn't. SWITCHES are those of this system that have to be on in the end.
ffmpeg_part() {
  local switches="$1" switch
  shift
  fresh ffmpeg
  # dashfix: FFmpeg's version becomes n9.1-dashfix, and by that end the app knows that
  # patches/ffmpeg-dash-interrupt.patch is in. The flag goes when the patch goes.
  "$SRC/ffmpeg/configure" --prefix="$PREFIX" --extra-version=dashfix \
    --enable-static --disable-shared --enable-pic --disable-autodetect \
    --disable-programs --disable-doc --disable-debug --disable-checkasm --disable-avdevice \
    --disable-encoders --enable-encoder=png,mjpeg --disable-muxers --enable-muxer=spdif \
    --enable-iconv --enable-zlib --enable-libxml2 --enable-libdav1d "$@" \
    --extra-cflags="-I$PREFIX/include" --extra-ldflags="-L$PREFIX/lib" || {
    tail -n 30 ffbuild/config.log
    die 'configure failed; the lines above are from build/ffmpeg/ffbuild/config.log'
  }
  # configure drops these without a word when something they need is missing.
  for switch in HTTPS_PROTOCOL DASH_DEMUXER LIBDAV1D_DECODER $switches; do
    grep -qx "#define CONFIG_$switch 1" config_components.h || die "FFmpeg is configured without $switch"
  done
  # The configure line becomes part of the library.
  sed "s|$WORK|/build|g" config.h > config.h.new
  mv config.h.new config.h
  make -j "$JOBS"
  make install
}

# libass_part OPTION...: the options for where its fonts come from.
libass_part() {
  meson_part libass "$PREFIX" "$@" -Dasm=enabled -Dlibunibreak=disabled -Dtest=disabled \
    -Dcompare=disabled -Dprofile=disabled -Dfuzz=disabled -Dcheckasm=disabled -Dart-samples=disabled
}

# mpv_part ENABLED DISABLED OPTION...: mpv with libplacebo inside.
mpv_part() {
  local tree="$BUILD/mpv-tree" option options=()
  for option in $1; do options+=("-D$option=enabled"); done
  for option in $2; do options+=("-D$option=disabled"); done
  shift 2
  rm -rf "$tree"
  cp -a "$SRC/mpv" "$tree"
  mkdir "$tree/subprojects"
  cp -a "$SRC/libplacebo" "$tree/subprojects/"
  fresh mpv
  # No --prefix: mpv writes its options into the library.
  meson setup . "$tree" --buildtype=release --wrap-mode=nodownload --force-fallback-for=libplacebo \
    ${MESON_CROSS[@]+"${MESON_CROSS[@]}"} -Dlibmpv=true -Dcplayer=false -Dgpl=true -Dbuild-date=false -Db_lundef=true \
    "${options[@]}" -Dlibplacebo:dovi=enabled -Dlibplacebo:demos=false -Dlibplacebo:tests=false \
    -Dlibplacebo:bench=false -Dlibplacebo:fuzz=false -Dlibplacebo:default_library=static "$@"
  ninja -j "$JOBS"
  # Installed, not taken from the build folder: only that removes the build's library paths from it.
  meson install --no-rebuild --skip-subprojects --destdir "$PWD/image"
}

# put_out FILE: the finished library, which becomes OUT_DIR's, with BUILDINFO and SHA256SUMS.
put_out() {
  ! grep -qaF "$WORK/" "$1" || die "$LIBRARY has a path of this build in it"
  {
    echo "$LIBRARY for $ARCH, built $(date -u +%FT%TZ)"
    echo "recipe $recipe"
    awk '{ print $2, $3, $4 }' <<< "$SOURCES"
    awk '{ print $2, $3 }' <<< "$FILES"
    echo "ffmpeg's picks:" $FFMPEG_PICKS
    echo "patches:" $patches
    built_with
  } > "$OUT/BUILDINFO"
  mv "$1" "$OUT/$LIBRARY"
  (cd "$OUT" && sha256sum "$LIBRARY" BUILDINFO > SHA256SUMS)
  if [[ -n "${PACK_SOURCES:-}" ]]; then
    XZ_OPT="-T$JOBS" tar -cJf "$OUT/libmpv-$SYSTEM-sources.tar.xz" --sort=name --owner=0 --group=0 \
      --mtime="@$SOURCE_DATE_EPOCH" -C "$WORK" src files -C "${TOOL%/*}" tool LICENSE THIRD_PARTY_NOTICES.md
  fi
}

# What a part is made of: how it is built, its sources with our changes, and the parts it needs. Its stamp holds this.
key_of() {
  local need
  {
    echo "$ARCH $WORK $CFLAGS"
    built_with
    declare -f part_tools fresh meson_part cmake_part "part_$1"
    ! declare -F "$1_part" > /dev/null || declare -f "$1_part"
    grep '^meson ' <<< "$FILES"
    awk -v part="$1" '$1 == part' <<< "$FILES"
    awk -v part="$1" 'NR == FNR { tree[$1] = $2 } NR > FNR && $1 == part { print $0, tree[$2] }' \
      <(echo "$PATCHES") <(echo "$SOURCES")
    for need in $(needs "$1"); do cat "$STAMPS/$need"; done
  } | sha256sum | cut -c1-16
}

took() {
  printf '%dm%02ds' $(($1 / 60)) $(($1 % 60))
}

# Runs part_NAME with its output in a log.
run() {
  local name="$1" log="$LOGS/$1.log" start=$SECONDS status
  # Not in a condition: there, bash would ignore set -e inside the part.
  set +e
  (
    set -e
    "part_$name"
  ) > "$log" 2>&1 < /dev/null
  status=$?
  set -e
  if [[ $status -ne 0 ]]; then
    tail -n 40 "$log" >&2
    die "$name failed after $(took $((SECONDS - start))). The whole log is $log. Run the same command to go on."
  fi
  echo "    done in $(took $((SECONDS - start)))"
}

build_all() {
  local part key step=2 total
  total=$(($(wc -w <<< "$PARTS") + 3))
  echo "==> libmpv for $SYSTEM on $ARCH with $JOBS jobs; the logs are in $LOGS"
  echo "==> [1/$total] tools"
  run tools
  echo "==> [2/$total] sources"
  run sources
  for part in $PARTS; do
    step=$((step + 1))
    echo "==> [$step/$total] $part $(version_of "$part")"
    key="$(key_of "$part")"
    if [[ -f "$STAMPS/$part" && "$(< "$STAMPS/$part")" == "$key" ]]; then
      echo '    was done before'
      continue
    fi
    rm -f "$STAMPS/$part"
    run "$part"
    echo "$key" > "$STAMPS/$part"
  done
  echo "==> [$total/$total] output"
  run output
  echo "==> $OUT/$LIBRARY after $(took $SECONDS)"
}
