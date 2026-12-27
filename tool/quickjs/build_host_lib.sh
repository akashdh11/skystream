#!/usr/bin/env bash
# Builds the QuickJS bridge as a host library for `flutter test`, which loads
# no plugin: it is the only QuickJS a Mac's or a Linux machine's host tests
# can open (under FLUTTER_TEST the bridge opens the library
# LIBQUICKJSC_TEST_PATH names). Same sources and flags as CI's Linux build; it
# bypasses the plugin CMake files so it needs no Flutter artifacts.
#
#   tool/quickjs/build_host_lib.sh [out_dir]    (default: build/quickjs_host)
#
# Prints the library's absolute path. The caller exports it as
# LIBQUICKJSC_TEST_PATH.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
pkg="$root/packages/flutter_js_ng"
out="${1:-$root/build/quickjs_host}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"

case "$(uname -s)" in
  Darwin) lib="$out/libquickjs_c_bridge_plugin.dylib"; sym=_jsNewRuntime ;;
  Linux)  lib="$out/libquickjs_c_bridge_plugin.so";    sym=jsNewRuntime ;;
  *) echo "build_host_lib.sh: unsupported host $(uname -s)" >&2; exit 1 ;;
esac

cd "$pkg"
# No CONFIG_BIGNUM and no cutils/libbf: quickjs-ng dropped libbf and made
# cutils header-only; dtoa.c took over the number formatting. No NDEBUG, so
# QuickJS's asserts stay live in tests. $defs is split on purpose: each -D is
# an argument of its own, and the quotes in the version are part of its value.
defs='-DCONFIG_VERSION="2024-01-01" -DQUICKJS -D_GNU_SOURCE'
objs=()
# shellcheck disable=SC2086
for f in dtoa libregexp libunicode quickjs; do
  cc -c -fPIC -O1 -std=gnu17 -funsigned-char -Wno-unused-but-set-variable $defs -Icxx/quickjs \
    -o "$out/$f.o" "cxx/quickjs/$f.c"
  objs+=("$out/$f.o")
done
# shellcheck disable=SC2086
# On a Mac the bridge is also built with the two warnings that the Apple pods turn off for QuickJS's sake, as errors:
# the pods' settings cover our bridge too, so this is where a truncation in our own code is caught.
bridge_guard=''
[ "$(uname -s)" = Darwin ] && bridge_guard='-Werror=shorten-64-to-32 -Werror=comma'
c++ -c -fPIC -O1 -std=c++17 $defs $bridge_guard -Icxx/quickjs -Icxx \
  -o "$out/bridge.o" cxx/libfastdev_quickjs_runtime.cpp
objs+=("$out/bridge.o")

# Linked under a temporary name and moved into place only once the symbol is there: a library that failed the check
# never sits at "$lib" with a fresh time, where check.sh would take it as up to date and not build it again.
tmp="$lib.tmp"
rm -f "$tmp"
if [ "$(uname -s)" = Darwin ]; then
  # arm64 only: the Dart SDK and flutter_tester are arm64 on this machine.
  c++ -dynamiclib -o "$tmp" "${objs[@]}" -lm -lpthread
  nm -gU "$tmp" | grep -q " $sym\$" || { echo "$sym is not exported by the library" >&2; rm -f "$tmp"; exit 1; }
else
  c++ -shared -o "$tmp" "${objs[@]}" -lm -ldl -lpthread
  nm -D --defined-only "$tmp" | grep -q " $sym\$" || { echo "$sym is not exported by the library" >&2; rm -f "$tmp"; exit 1; }
fi
mv -f "$tmp" "$lib"
echo "$lib"
