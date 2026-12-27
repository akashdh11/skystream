#!/bin/bash
# build_libs.sh [desktop] [android] [ios]: TorrServer's artifacts, built from go_src/ (no arguments: every target this
# host can build).
#
#   desktop  assets/torrserver/TorrServer-<os>-<arch>[.exe]                  darwin, linux, windows x amd64, arm64
#   android  android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar  the one Gradle resolves
#   ios      ios/TorrServer.xcframework                                      macOS with Xcode only
#
# None of them is committed: CI builds them (.github/workflows/go-artifacts.yml) and the app's builds fetch them, and
# a local build runs this script or scripts/fetch_go_artifacts.sh. Every build is pinned, so two runs of the same tree
# give the same bytes: the toolchain (GOTOOLCHAIN, as go.mod's toolchain line), the dependencies (desktop: go_src's
# vendor/; mobile: go_src/mobile's go.mod, which also pins gomobile and gobind as tools), the NDK, and -trimpath with
# no build IDs or VCS stamps. Each run writes build/go-artifacts/SHA256SUMS and BUILDINFO (what built it).
#
# Requirements: Go 1.26 or newer (the pinned toolchain is fetched on demand); for Android the NDK below
# (sdkmanager 'ndk;29.0.14206865') and a JDK on PATH (gomobile runs javac); for iOS, Xcode.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")" && pwd)
SRC=$ROOT/go_src
NDK_VERSION=29.0.14206865
export GOTOOLCHAIN=go1.26.10
# A caller's GOFLAGS (-mod=mod) or GOEXPERIMENT would change what is built.
unset GOFLAGS GOEXPERIMENT
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/$NDK_VERSION
RECORD=$ROOT/build/go-artifacts
AAR=$ROOT/android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar
XCF=$ROOT/ios/TorrServer.xcframework
DESKTOP_LDFLAGS='-s -w'
# max-page-size=16384 aligns libgojni.so's LOAD segments for 16 KB page-size devices (Android 15+): the Go linker
# still defaults to 4 KB, and one 4 KB-aligned library puts the whole app into page-size compatibility mode.
ANDROID_LDFLAGS='-s -w -extldflags=-Wl,-z,max-page-size=16384'
IOS_LDFLAGS='-s -w -buildid='

targets=("$@")
if [ ${#targets[@]} = 0 ]; then
  targets=(desktop)
  [ -d "$ANDROID_NDK_HOME" ] && targets+=(android)
  [[ $OSTYPE == darwin* ]] && command -v xcodebuild > /dev/null && targets+=(ios)
fi
for t in "${targets[@]}"; do
  case $t in
    desktop | android | ios) ;;
    *)
      echo 'usage: build_libs.sh [desktop] [android] [ios]' >&2
      exit 2
      ;;
  esac
done
want() { # TARGET
  local t
  for t in "${targets[@]}"; do
    [ "$t" = "$1" ] && return 0
  done
  return 1
}

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
built=()

if want desktop; then
  mkdir -p "$ROOT/assets/torrserver"
  for target in darwin/amd64 darwin/arm64 linux/amd64 linux/arm64 windows/amd64 windows/arm64; do
    os=${target%/*} arch=${target#*/} ext=''
    [ "$os" = windows ] && ext=.exe
    name=TorrServer-$os-$arch$ext
    echo "desktop: $name"
    (cd "$SRC" && CGO_ENABLED=0 GOOS=$os GOARCH=$arch go build -mod=vendor -trimpath -buildvcs=false \
      -ldflags="$DESKTOP_LDFLAGS" -o "$ROOT/assets/torrserver/$name" ./cmd/torrserver)
    built+=("assets/torrserver/$name")
  done
fi

if want android || want ios; then
  # gomobile and gobind at the version go_src/mobile/go.mod pins in its tool block, never @latest, and no
  # `gomobile init` (binding needs none since x/mobile 2019).
  (cd "$SRC/mobile" && GOBIN=$WORK/bin go install tool)
  # And a go for gomobile. gomobile generates a module for each architecture whose go.mod names go_src by its full path,
  # and Go copies that line into the library (`go version -m`), -trimpath or not: a home folder with its user's name in
  # what ships, and other bytes from every checkout. This go names it ./server, a link, before gomobile's first command
  # there. (C files need nothing: with -trimpath, Go gives the compiler -ffile-prefix-map for each module itself.)
  REAL_GO=$(command -v go)
  export REAL_GO SRC
  cat > "$WORK/bin/go" << 'EOF'
#!/bin/bash
set -e
if [ "$1 ${2:-}" = 'mod tidy' ] && grep -qsx 'module gobind' go.mod; then
  ln -sfn "$SRC" server
  "$REAL_GO" mod edit -replace=server=./server
fi
exec "$REAL_GO" "$@"
EOF
  chmod +x "$WORK/bin/go"
  export PATH=$WORK/bin:$PATH
fi

# Every ABI's libgojni.so in the .aar has only 16 KB-aligned LOAD segments, or the build fails.
check_16kb() { # AAR
  local od so abi loads
  od=$(ls "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin/llvm-objdump 2> /dev/null | head -1 || true)
  mkdir -p "$WORK/aar"
  (cd "$WORK/aar" && unzip -q -o "$1" 'jni/*')
  for so in "$WORK"/aar/jni/*/libgojni.so; do
    abi=$(basename "$(dirname "$so")")
    loads=$("${od:-objdump}" -p "$so" | grep -E '^[[:space:]]*LOAD ' || true)
    if [ -z "$loads" ] || printf '%s\n' "$loads" | grep -qv 'align 2\*\*14$'; then
      echo "$abi/libgojni.so has a LOAD segment that is not 16 KB-aligned (align 2**14):" >&2
      printf '%s\n' "$loads" >&2
      exit 1
    fi
  done
}

if want android; then
  if [ ! -d "$ANDROID_NDK_HOME" ]; then
    echo "no NDK $NDK_VERSION at $ANDROID_NDK_HOME: sdkmanager 'ndk;$NDK_VERSION'" >&2
    exit 1
  fi
  echo 'android: torrentserver-1.0.aar'
  mkdir -p "$(dirname "$AAR")"
  (cd "$SRC/mobile" && gomobile bind -target=android -androidapi 21 -trimpath -ldflags="$ANDROID_LDFLAGS" \
    -o "$AAR" server/bindings)
  check_16kb "$AAR"
  built+=("${AAR#"$ROOT"/}")
fi

if want ios; then
  echo 'ios: TorrServer.xcframework'
  rm -rf "$XCF"
  # ZERO_AR_DATE: the static archives inside carry no build time.
  (cd "$SRC/mobile" && ZERO_AR_DATE=1 gomobile bind -target=ios,iossimulator -trimpath -ldflags="$IOS_LDFLAGS" \
    -o "$XCF" server/bindings)
  python3 -I -B "$ROOT/tool/normalize_xcf.py" "$XCF"
  built+=("${XCF#"$ROOT"/}")
fi

# The record: every file built, by its path in this package, and what built it.
mkdir -p "$RECORD"
sha256() {
  if command -v sha256sum > /dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}
(cd "$ROOT" && for path in "${built[@]}"; do
  if [ -d "$path" ]; then find "$path" -type f | LC_ALL=C sort; else echo "$path"; fi
done | while read -r file; do sha256 "$file"; done) > "$RECORD/SHA256SUMS"
tree=$(git -C "$ROOT" rev-parse HEAD:./go_src 2> /dev/null || echo unknown)
if [ -n "$(git -C "$ROOT" status --porcelain -- go_src build_libs.sh 2> /dev/null)" ]; then
  tree="$tree (with local changes)"
fi
{
  echo "go: $(cd "$SRC" && go version)"
  echo "x/mobile: $(cd "$SRC/mobile" && go list -m golang.org/x/mobile 2> /dev/null || echo none)"
  echo "ndk: $(sed -n 's/^Pkg.Revision = //p' "$ANDROID_NDK_HOME/source.properties" 2> /dev/null || true)"
  echo "javac: $(javac -version 2>&1 || true)"
  echo "xcode: $(xcodebuild -version 2> /dev/null | head -1 || true)"
  echo "go_src tree: $tree"
  echo "targets: ${targets[*]}"
  echo "desktop: CGO_ENABLED=0 -mod=vendor -trimpath -buildvcs=false"
  echo "desktop ldflags: $DESKTOP_LDFLAGS"
  echo "android: -androidapi 21 -trimpath"
  echo "android ldflags: $ANDROID_LDFLAGS"
  echo "ios: ZERO_AR_DATE=1 -trimpath"
  echo "ios ldflags: $IOS_LDFLAGS"
} > "$RECORD/BUILDINFO"
echo "built ${#built[@]}; sums in build/go-artifacts/SHA256SUMS"
