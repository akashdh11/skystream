#!/usr/bin/env bash
# Checks a libmpv-2.dll from build_libmpv_windows.sh before it goes beside the app's program. One line for each rule,
# with what it found; the first broken rule ends it.
#
#   tool/check_libmpv_windows.sh LIBMPV_2_DLL
#
# It only reads the file, so it runs where the library was built. It needs llvm-objdump, from the PATH or as OBJDUMP:
# the compiler brings one, in WORK_DIR/toolchain/bin. What the library does is for check_libmpv.py, on Windows.
set -euo pipefail

# The parts of Windows 10 it links with, all of them. Any other DLL is one the app would have to bring along, and one
# that is missing means that its feature is gone.
WINDOWS='
  advapi32.dll avrt.dll bcrypt.dll crypt32.dll dwmapi.dll gdi32.dll imm32.dll iphlpapi.dll kernel32.dll ncrypt.dll
  ntdll.dll ole32.dll oleaut32.dll secur32.dll shcore.dll shell32.dll shlwapi.dll user32.dll uxtheme.dll version.dll
  ws2_32.dll
  api-ms-win-core-path-l1-1-0.dll api-ms-win-core-winrt-error-l1-1-1.dll api-ms-win-core-winrt-l1-1-0.dll
  api-ms-win-crt-convert-l1-1-0.dll api-ms-win-crt-environment-l1-1-0.dll api-ms-win-crt-filesystem-l1-1-0.dll
  api-ms-win-crt-heap-l1-1-0.dll api-ms-win-crt-locale-l1-1-0.dll api-ms-win-crt-math-l1-1-0.dll
  api-ms-win-crt-multibyte-l1-1-0.dll api-ms-win-crt-private-l1-1-0.dll api-ms-win-crt-runtime-l1-1-0.dll
  api-ms-win-crt-stdio-l1-1-0.dll api-ms-win-crt-string-l1-1-0.dll api-ms-win-crt-time-l1-1-0.dll
  api-ms-win-crt-utility-l1-1-0.dll
'
# The app's bindings. What they look up, the library has to export.
BINDINGS="$(dirname "${BASH_SOURCE[0]}")/../lib/src/ffi/libmpv.dart"

die() {
  echo "error: $*" >&2
  exit 1
}

ok() {
  echo "ok: $*"
}

# The lines of $1 that are not in $2, on one line.
not_in() {
  echo $(grep -vxF -f <(tr -s '[:space:]' '\n' <<< "$2") <<< "$1" || true)
}

[[ $# -eq 1 ]] || die "usage: $0 LIBMPV_2_DLL"
[[ -f "$1" ]] || die "no file '$1'"
dump="$("${OBJDUMP:-llvm-objdump}" -h -p "$1" 2>&1)" || die "llvm-objdump can't read it: $dump"

grep -q 'file format coff-x86-64$' <<< "$dump" || die 'not for x86_64'
grep -qxF $'\tDLL' <<< "$dump" || die 'not a DLL'
! grep -qE '^ *[0-9]+ \.debug' <<< "$dump" || die 'not stripped: it has debug information'
ok "a stripped DLL for x86_64, $(($(wc -c < "$1") / 1000000)) MB"

name="$(sed -n 's/^ DLL name: //p' <<< "$dump")"
[[ "$name" == libmpv-2.dll ]] || die "its name is '$name', not libmpv-2.dll"
ok "its name is $name"

for flag in DYNAMIC_BASE HIGH_ENTROPY_VA NX_COMPAT; do
  grep -qE "^\s+$flag\$" <<< "$dump" || die "$flag is off"
done
ok 'Windows can load it anywhere (DYNAMIC_BASE, HIGH_ENTROPY_VA) and runs no data in it (NX_COMPAT)'

needed="$(sed -n 's/^ *DLL Name: //p' <<< "$dump" | tr '[:upper:]' '[:lower:]' | sort -u)"
wrong="$(not_in "$needed" "$WINDOWS")"
[[ -z "$wrong" ]] || die "it links with $wrong, which the app can't count on"
wrong="$(not_in "$(tr -s '[:space:]' '\n' <<< "$WINDOWS")" "$needed")"
[[ -z "$wrong" ]] || die "it does not link with $wrong: the feature is gone"
ok "links only with Windows' own:" $needed

exported="$(sed -n '/^Export Table:/,$ s/^ *[0-9]* *0x[0-9a-f]*  //p' <<< "$dump")"
wrong="$(grep -v '^mpv_' <<< "$exported" | head -n 20 || true)"
[[ -z "$wrong" ]] || die "it exports more than mpv's functions:" $wrong
called="$(grep -oE "'mpv_[a-z0-9_]+'" "$BINDINGS" | tr -d "'" || true)"
[[ -n "$called" ]] || die "no names of mpv's functions in $BINDINGS"
wrong="$(not_in "$called" "$exported")"
[[ -z "$wrong" ]] || die "it does not export $wrong, which the app calls"
ok exports $(wc -l <<< "$exported") 'functions, all of them mpv_*, with the' $(wc -l <<< "$called") 'the app calls'

# The compiler's makers left theirs in its C++ runtime, which is the same in everybody's build.
wrong="$(LC_ALL=C grep -aoE '(/home|/root|/Users|/__w|/github)/[[:print:]]{1,80}' "$1" |
  grep -vE '^/(home|Users)/runner/work/llvm-mingw/' | sort -u | head -n 5 || true)"
[[ -z "$wrong" ]] || die "it has a path of the machine that built it: $wrong"
ok 'has no path of the machine that built it'

# It loads these itself, where there are any: Direct3D, and NVIDIA's decoder. Some names are in 16-bit letters.
for name in d3d11.dll dxgi.dll nvcuvid.dll; do
  [[ "$(LC_ALL=C tr -d '\0' < "$1" | LC_ALL=C grep -acF "$name")" != 0 ]] || die "it can't load $name"
done
ok 'loads Direct3D 11, and NVIDIA'"'"'s decoder where there is one'
echo "ok: $1 is good, as far as reading it can say"
