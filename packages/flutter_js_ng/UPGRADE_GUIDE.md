# QuickJS-NG Upgrade Guide for flutter_js_ng

## Architecture

| Platform | JS engine | How it is built |
| :--- | :--- | :--- |
| Android | **QuickJS-NG** | Compiled from `cxx/quickjs/` by `android/CMakeLists.txt` during the app build |
| Windows | **QuickJS-NG** | Compiled from `cxx/quickjs/` by `windows/CMakeLists.txt` |
| Linux | **QuickJS-NG** | Compiled from `cxx/quickjs/` by `linux/CMakeLists.txt` |
| iOS | **QuickJS-NG** | Compiled from `cxx/quickjs/` through the pod's include wrappers (`ios/Classes/qjs_*.c`, `.cpp`); the pod still links the system's JavaScriptCore, which nothing picks |
| macOS | **QuickJS-NG** | The same, through `macos/Classes/qjs_*` |

Nothing is prebuilt and nothing is downloaded: every platform compiles the same
vendored C in `cxx/quickjs/`, alongside the bridge in
`cxx/libfastdev_quickjs_runtime.cpp` (since plan 2D's spike, 2026-11-11, Apple
too). `getJavascriptRuntime` picks QuickJS on Apple too, since plan 2I retired
the app's v2 engine: only Android with `forceJavascriptCoreOnAndroid` still gets
JavaScriptCore. Host tests get a QuickJS library from
`tool/quickjs/build_host_lib.sh`, which `tool/check.sh` builds and passes in
`LIBQUICKJSC_TEST_PATH`, on macOS as on Linux.

Currently vendored: **quickjs-ng v0.17.0**, with one change of ours, marked
`SkyStream` in `quickjs.c` (`js_async_function_resume`): an async function that
fails frees its frame before its promise is rejected. Without it a script that
ran out of memory after an `await` could hang until its deadline. A sync
overwrites it: put it back unless the new release does the same. The test "M1
with nothing left" (`packages/sky_extensions/test/nuvio/nuvio_memory_test.dart`)
is red without it.

## Upgrading the engine

1. Run the **Sync QuickJS-NG Source** workflow
   (`.github/workflows/build_quickjs_ng.yml`) with the target tag, e.g.
   `v0.18.0`. It copies every root `.c`/`.h` except upstream's own entrypoints
   and test harnesses into `cxx/quickjs/`, then commits.
   **Update that workflow's `default:` input to the new tag in the same change**,
   or a later default run silently downgrades the engine.
2. Reconcile the source list. These places name the `.c` files to compile, and
   a sync that adds or removes one breaks them all:
   - `android/CMakeLists.txt`
   - `windows/CMakeLists.txt`
   - `linux/CMakeLists.txt`
   - `ios/Classes/qjs_*` and `macos/Classes/qjs_*`, one include wrapper per
     source
   - `tool/quickjs/build_host_lib.sh`, which CI's "Build QuickJS Test Bridge"
     step and `tool/check.sh` both run

   The set moves between releases. v0.9.0 built `cutils.c libregexp.c
   libunicode.c libbf.c quickjs.c`; v0.17.0 builds `dtoa.c libregexp.c
   libunicode.c quickjs.c` — `cutils` became header-only, `libbf` was dropped
   (so `-DCONFIG_BIGNUM` no longer selects anything), and `dtoa.c` arrived.
3. Fix the bridge against the new headers. The fastest signal is compiling it
   directly rather than through Gradle:

   ```bash
   cd packages/flutter_js_ng
   defs='-DCONFIG_VERSION="2024-01-01" -DQUICKJS -D_GNU_SOURCE'
   for f in dtoa libregexp libunicode quickjs; do
     clang -c -fPIC -O0 -std=gnu17 -w $defs -Icxx/quickjs -o /tmp/$f.o cxx/quickjs/$f.c
   done
   clang++ -c -fPIC -O0 -std=c++17 $defs -Icxx/quickjs -Icxx \
     -o /tmp/bridge.o cxx/libfastdev_quickjs_runtime.cpp
   ```

   The v0.9.0 → v0.17.0 jump needed exactly one change: `JS_IsError` lost its
   `JSContext*`.
4. **Check the tag enum**, which is where this bites silently. `lib/quickjs/ffi.dart`
   (`JSTag`) and `lib/quickjs/qjs_typedefs.dart` (`JS_TAG_*`) both mirror the
   `JS_TAG_*` enum in `cxx/quickjs/quickjs.h`, and a stale copy does not crash —
   it returns the wrong Dart type. v0.17.0 moved `FLOAT64` from 7 to 8 (7 is now
   `SHORT_BIG_INT`) and added `STRING_ROPE` at -6; both files had been carrying
   Bellard's original layout, which quickjs-ng never used. A rope is a string,
   so every `case JS_TAG_STRING` needs `JS_TAG_STRING_ROPE` beside it.
5. **Know what the bytecode cache keys on.** SkyStream's plugin runtime
   (`packages/sky_extensions`, `JsBytecodeCache`) caches compiled plugin
   scripts in `<support>/extensions/cache/js/<key>.qbc`. The key is the sha256
   of the wrapped script text, the wrapper version, the namespace, QuickJS's
   `BC_VERSION` (the first byte of a compile) and the engine's own version
   string, from `jsEngineVersion()` over `JS_GetVersion()`. So after an engine
   upgrade no old file is ever read: the key changes, each plugin compiles once
   more, and the old files are left for the idle sweep (Ruling 2D-38). Keep
   that string in the key. An upgrade can change opcodes and keep
   `BC_VERSION`, and old bytecode would then run in the new interpreter, which
   crashes on launch. If you move `JS_GetVersion` or rename `jsEngineVersion`,
   change both ends.

   A file also opens with its own key, which is checked before `evalBytes`
   sees it, and quickjs-ng checks a checksum over the body, so a damaged file
   falls back to the text and is rewritten. Bytecode is trusted input: only the
   worker's own compile writes it, and a compile must keep debug info, since
   the last four bytes, the top-level line table, may fall outside the
   checksum (they do when the body's length is a multiple of four).
   v2's `.qbc` files in plugin folders (`<namespace>_v<n>.qbc`, which v2's
   `JsBasedProvider` compiled beside each script) are not read by the new
   cache. SkyStream's catalog deletes them from the top of each installed
   plugin's folder at a launch's first update pass (Ruling 2I-17); a folder
   with no installed row keeps them until v3.1 retires the v2 import (Ruling
   2I-43).
6. Verify on a device, not just on the host. Build the Android app and run it.
   After the first launch, `<support>/extensions/cache/js/` should hold one
   `.qbc` file for each plugin that loaded. After a second launch, those files
   should be the same files with the same modified times: a plugin that
   compiled again wrote a new one.

## Checking alignment

`android/CMakeLists.txt` passes `-Wl,-z,max-page-size=16384` so the library
loads on 16 KB page-size devices. After any change, confirm with:

```bash
$ANDROID_HOME/ndk/<version>/toolchains/llvm/prebuilt/darwin-x86_64/bin/llvm-objdump -p \
  build/app/intermediates/merged_native_libs/debug/out/lib/arm64-v8a/libfastdev_quickjs_runtime.so \
  | grep LOAD
```

Every LOAD segment must report `align 2**14` or higher.
