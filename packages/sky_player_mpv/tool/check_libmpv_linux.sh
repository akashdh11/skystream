#!/usr/bin/env bash
# Checks a libmpv.so.2 from build_libmpv_linux.sh before it goes into the app's bundle. One line for each rule,
# with what it found; the first broken rule ends it.
#
#   tool/check_libmpv_linux.sh LIBMPV_SO_2
#
# It runs on the library's own architecture, on Ubuntu 22.04 or anything newer. check_libmpv.py then loads the library
# and plays with it, so the system has to have the libraries in NEEDS, and binutils, python3 and openssl.
set -euo pipefail

# What Ubuntu 22.04 has, the oldest system the app runs on.
MAX_VERSIONS='GLIBC_2.35 GLIBCXX_3.4.30 CXXABI_1.3.13'
# The system's libraries it has to link with. When one is missing, its feature is gone or it was linked in.
NEEDS='libEGL.so.1 libX11.so.6 libXext.so.6 libXfixes.so.3 libXpresent.so.1 libXrandr.so.2 libXss.so.1
  libasound.so.2 libc.so.6 libfontconfig.so.1 libfreetype.so.6 libfribidi.so.0 libharfbuzz.so.0 libm.so.6
  libpulse.so.0 libva-drm.so.2 libva-wayland.so.2 libva-x11.so.2 libva.so.2 libwayland-client.so.0
  libwayland-cursor.so.0 libwayland-egl.so.1 libxkbcommon.so.0 libz.so.1'
# Up to the compiler. Any other library is wrong: it is not on every system, or belongs inside.
MAY_NEED='ld-linux-aarch64.so.1 ld-linux-x86-64.so.2 libgcc_s.so.1 libstdc++.so.6'
# The app's bindings. What they look up, the library has to export.
BINDINGS="$(dirname "${BASH_SOURCE[0]}")/../lib/src/ffi/libmpv.dart"

die() {
  echo "error: $*" >&2
  exit 1
}

ok() {
  echo "ok: $*"
}

# The words of $1 that are not in $2, on one line.
not_in() {
  local word others=()
  for word in $1; do
    [[ " $(echo $2) " == *" $word "* ]] || others+=("$word")
  done
  echo "${others[*]:-}"
}

[[ $# -eq 1 ]] || die "usage: $0 LIBMPV_SO_2"
[[ -f "$1" ]] || die "no file '$1'"
lib="$(realpath "$1")"
arch="$(uname -m)"

header="$(readelf -hW "$lib" 2>&1)" || die "not an ELF file: '$lib'"
case "$arch" in
  x86_64) machine='Advanced Micro Devices X86-64' ;;
  aarch64) machine=AArch64 ;;
  *) die "this machine is $arch; the library is for x86_64 or aarch64" ;;
esac
grep -qE '^ *Type: +DYN' <<< "$header" || die 'not a shared library'
grep -qE "^ *Machine: +$machine\$" <<< "$header" ||
  die "not for $arch:$(sed -n 's/^ *Machine: */ /p' <<< "$header")"
[[ "$(readelf -SW "$lib")" != *.debug_info* ]] || die 'not stripped: it has debug information'
ok "a stripped shared library for $arch, $(($(wc -c < "$lib") / 1000000)) MB"

dynamic="$(readelf -dW "$lib")"
soname="$(sed -n 's/.*(SONAME).*\[\(.*\)\].*/\1/p' <<< "$dynamic")"
[[ "$soname" == libmpv.so.2 ]] || die "its name is '$soname', not libmpv.so.2"
ok "its name is $soname"

needed="$(sed -n 's/.*(NEEDED).*\[\(.*\)\].*/\1/p' <<< "$dynamic")"
wrong="$(not_in "$needed" "$NEEDS $MAY_NEED")"
[[ -z "$wrong" ]] || die "it links with $wrong, which the app can't count on"
wrong="$(not_in "$NEEDS" "$needed")"
[[ -z "$wrong" ]] || die "it does not link with $wrong: the feature is gone, or it was linked in"
ok "links only with the system's:" $(sort <<< "$needed")

paths="$(sed -nE 's/.*\((RPATH|RUNPATH)\).*\[(.*)\].*/\1 \2/p' <<< "$dynamic")"
# shellcheck disable=SC2016 # The loader's word, not the shell's.
[[ "$paths" == 'RUNPATH $ORIGIN' ]] || die "it has to look beside itself first, and nowhere else: '$paths'"
wrong="$(grep -E '\(TEXTREL\)|\(FLAGS\).*TEXTREL' <<< "$dynamic" || true)"
[[ -z "$wrong" ]] || die "it has relocations in its code:" $wrong
stack="$(readelf -lW "$lib" | awk '$1 == "GNU_STACK" { print $7 }')"
[[ "$stack" == RW ]] || die "it asks for an executable stack (GNU_STACK is '$stack'), which new systems refuse"
ok 'looks for what it needs beside itself and in the system, no relocations in its code, no executable stack'

found="$(ldd "$lib" 2>&1)" || die "ldd failed: $found"
wrong="$(grep 'not found' <<< "$found" || true)"
[[ -z "$wrong" ]] || die "this system lacks something it links with:" $wrong
ok "all $(grep -c '=>' <<< "$found") libraries behind it are found"

versions="$(objdump -T "$lib" | grep -oE '\b(GLIBC|GLIBCXX|CXXABI)_[0-9A-Za-z_.]+' | sort -Vu)"
newest=()
for max in $MAX_VERSIONS; do
  version="$(grep "^${max%%_*}_" <<< "$versions" | tail -n 1 || true)"
  [[ "$(printf '%s\n' "$version" "$max" | sort -V | tail -n 1)" == "$max" ]] ||
    die "it needs $version; $max is the limit"
  newest+=("${version:-no ${max%%_*}}")
done
ok "needs at most ${newest[*]}"

# Besides them there may be the linker's own marks, such as _end. They come along because libXpresent exports them.
exported="$(nm -D --defined-only "$lib" | awk '{ sub(/@.*/, "", $NF); print $NF }' |
  grep -vxE '_edata|_end|__end__|__bss_start(__)?|__?bss_end__' || true)"
wrong="$(grep -v '^mpv_' <<< "$exported" | head -n 20 || true)"
[[ -z "$wrong" ]] || die "it exports more than mpv's functions, and could get in the way of other libraries:" $wrong
called="$(grep -oE "'mpv_[a-z0-9_]+'" "$BINDINGS" | tr -d "'" || true)"
[[ -n "$called" ]] || die "no names of mpv's functions in $BINDINGS"
wrong="$(not_in "$called" "$exported")"
[[ -z "$wrong" ]] || die "it does not export $wrong, which the app calls"
ok exports $(wc -l <<< "$exported") 'functions, all of them mpv_*, with the' $(wc -l <<< "$called") 'the app calls'

# mpv is compiled against a newer Wayland than Ubuntu 22.04 and 24.04 have. It may use nothing that they lack.
wrong="$({ ldd -r "$lib" 2>&1 || true; } | grep -E '^(undefined )?symbol' || true)"
[[ -z "$wrong" ]] || die "this system's libraries lack something it uses:"$'\n'"$wrong"
ok "this system's libraries have everything it uses"

wrong="$(LC_ALL=C grep -aoE '(/home|/root|/Users|/__w|/github)/[[:print:]]{1,80}' "$lib" | sort -u | head -n 5 || true)"
[[ -z "$wrong" ]] || die "it has a path of the machine that built it: $wrong"
ok 'has no path of the machine that built it'

if [[ "$arch" == x86_64 ]]; then
  grep -qaF libnvcuvid.so.1 "$lib" || die "it can't load NVIDIA's decoder, libnvcuvid.so.1"
  ok "loads NVIDIA's decoder where there is one"
fi

python3 -I "$(dirname "${BASH_SOURCE[0]}")/check_libmpv.py" "$lib"
echo "ok: $1 is good"
