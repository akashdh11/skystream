# Building the Native Torrent Server

The Go source under `go_src/` is what ships, built by CI: `.github/workflows/go-artifacts.yml` builds every
artifact below from the commit being built, and the app's builds download them. Nothing built is committed. A local
tree gets them by building (`build_libs.sh`) or by fetching what CI built for master
(`scripts/fetch_go_artifacts.sh`).

## Prerequisites

1. **Go 1.26+** — [download](https://go.dev/dl/). `go_src/go.mod` pins
   `toolchain go1.26.12`, which the go command fetches on demand, so a slightly
   older local Go is fine as long as it understands the directive.
2. **A JDK on `PATH`** (Android) — `gomobile bind` shells out to `javac`, and fails with
   "Unable to locate a Java Runtime" without one. Android Studio's bundled
   runtime works:
   ```bash
   export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
   export PATH="$JAVA_HOME/bin:$PATH"
   ```
3. **gomobile and gobind** need no install: `build_libs.sh` builds them from `go_src/mobile/go.mod`'s `tool` block,
   at the version pinned there, into a temporary folder.
4. **Android NDK 29.0.14206865** (`sdkmanager 'ndk;29.0.14206865'`) — the script uses exactly this one.
5. **Xcode** — only for the iOS xcframework, which the script builds on macOS only.

## Build script

```bash
cd packages/flutter_torrent_server
./build_libs.sh                    # every target this host can build
./build_libs.sh desktop android    # or some of them
```

| Artifact | Path |
| --- | --- |
| Desktop executables (6 targets) | `assets/torrserver/TorrServer-*` |
| Android AAR, the one Gradle resolves | `android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar` |
| iOS xcframework | `ios/TorrServer.xcframework` |

Desktop binaries build from `go_src` with its vendored dependencies (`-mod=vendor`). The mobile libraries build in
the nested module `go_src/mobile`, which requires `server` through `replace server => ../` and pins
`golang.org/x/mobile` and the rest of what gomobile links; its `replace` of the engine must stay equal to
`go_src/go.mod`'s (CI compares the two dependency sets). Every build is pinned and stripped of build times, paths and
IDs (`-trimpath`, `-buildvcs=false`, `-buildid=`, `ZERO_AR_DATE=1`, and `tool/normalize_xcf.py` for the
xcframework's plists), so two builds of the same tree give the same bytes, from whichever folder. `-trimpath` misses
one path, the `replace` that gomobile writes for `server`; the script makes it relative. `tool/test_build_libs.py`
fails when a built file holds a home folder. Each run writes
`build/go-artifacts/SHA256SUMS` and `build/go-artifacts/BUILDINFO` (the toolchain, x/mobile, NDK, javac and Xcode
versions, the flags and the `go_src` tree).

## 16 KB page size (Android)

The Android bind passes `-extldflags=-Wl,-z,max-page-size=16384`, which aligns
`libgojni.so`'s LOAD segments for 16 KB page-size devices (Android 15+). The Go
linker still defaults to 4 KB, and a single 4 KB-aligned library puts the whole
app into page-size compatibility mode. `build_libs.sh` checks every LOAD segment of every ABI's library after the
bind and fails the build on one below `2**14`. By hand:

```bash
OBJD=$(ls $ANDROID_HOME/ndk/29.0.14206865/toolchains/llvm/prebuilt/*/bin/llvm-objdump)
unzip -o android/repo/com/local/torrentserver/1.0/torrentserver-1.0.aar 'jni/*' -d /tmp/aar
for abi in armeabi-v7a arm64-v8a x86 x86_64; do
  echo "$abi"; $OBJD -p /tmp/aar/jni/$abi/libgojni.so | grep -E '^\s*LOAD '
done
```

Every LOAD line must end in `align 2**14`.

## Engine version

`go_src/go.mod` pins the BitTorrent engine through a replace directive:

```
replace github.com/anacrolix/torrent v1.59.1 => github.com/tsynik/torrent v1.2.34
```

`tsynik/torrent` is the fork upstream TorrServer ships; keeping the same version
as the current TorrServer release is the cheapest way to pick up its crash and
deadlock fixes. To move it, change the `replace` in both `go_src/go.mod` and `go_src/mobile/go.mod`, then:

```bash
cd go_src && GOFLAGS=-mod=mod go mod tidy && go mod vendor
go build ./... && go test ./...
cd mobile && GOFLAGS=-mod=mod go mod tidy
```

## Checking for vulnerable dependencies

```bash
cd go_src && go run golang.org/x/vuln/cmd/govulncheck@v1.9.0 ./...
```

This reports only advisories your code actually reaches, and CI fails on any. Standard-library
findings are fixed by raising the `toolchain` line in both `go.mod` files and `GOTOOLCHAIN` in `build_libs.sh` and
`.github/workflows/go-artifacts.yml`; module findings by bumping the dependency and re-vendoring.
