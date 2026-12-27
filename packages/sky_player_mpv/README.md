# sky_player_mpv

The player engine for Windows and Linux: mpv, in a window of its own, called
through Dart FFI. It has no native code of ours.

It implements `PlayerEngine` from
[`sky_player_platform_interface`](../sky_player_platform_interface), whose README
holds the rules every engine follows. On Windows and Linux Flutter registers it as
the app starts. It resolves on its own, outside the workspace.

- `sky_player_mpv.dart` is the engine. `SkyPlayerMpv.config` holds its settings;
  the app sets them before it makes its first engine, in
  `lib/app/desktop/desktop_engine.dart`.
- `osd.dart` is the toolkit that draws controls on mpv's picture: an `OsdScene`
  says what to show, and an `OsdSurface` shows it and tells what the viewer does.
- `testing.dart` has `FakeMpvClient`, an mpv for tests. The engine knows mpv only
  as `MpvClient`, so its tests need no libmpv:
  `MpvEngineConfig(clientFactory: fake.factory)` gives it the fake.
  `MpvWithLog.keep()` is for a round on a real machine: it prints what mpv says
  of itself.

## Where libmpv comes from

The engine needs mpv 0.42 or newer, and the app brings it along: one file that has
all in it that isn't part of the system, `libmpv.so.2` on Linux and `libmpv-2.dll`
on Windows. Both are our own builds from the same sources, because both need the
changes in `tool/patches/`.

- `tool/build_libmpv_linux.sh` makes the one for Linux, in Ubuntu 22.04.
  `tool/build_libmpv_windows.sh` makes the one for Windows, on Linux or on a Mac.
  What they have in common is in `tool/libmpv_common.sh`: the sources with their
  commits, the patches, the licences.
- `.github/workflows/libmpv.yml` makes and checks both, and every workflow that
  builds the app takes them from it. `tool/fetch_libmpv.sh` fetches them for a tree
  of your own.
- `tool/check_libmpv_linux.sh`, `tool/check_libmpv_windows.sh` and
  `tool/check_libmpv.py` say whether a file is good.
- `tool/vm/turn.sh` builds, checks and shows the one for Linux from a Mac, in the
  Ubuntu VM of `tool/qoe/vm`.
- The app's build takes them from `linux/prebuilt/<arch>/` and
  `windows/prebuilt/<arch>/`. It warns when there is none or an old one, and stops
  there when `SKY_PLAYER_MPV_REQUIRE_BUNDLED` is set, as for a release.

On a Mac, where this package is only developed, it takes the library that
`SKY_MPV_LIBRARY` names, or Homebrew's if that is new enough.

## The example app

`example/` is a bench for this engine: a control for every method of the port,
what the engine says, and a log to copy. The device tests run in it too.

```sh
cd example
flutter pub get
flutter run -d linux   # or windows, or macos
```

- **macOS** is there to work on this package, never for the app:
  `SkyPlayerMpv.registerForDevelopment()` makes this the engine on a Mac, and
  throws anywhere else. On a Mac mpv draws through Vulkan, so beside the library
  it needs a driver. Homebrew's mpv brings one. For another library, put both
  paths into the environment: `SKY_MPV_LIBRARY`, and `VK_DRIVER_FILES` for a
  `MoltenVK_icd.json`. Without a driver a film is sound alone, with no window.
- **The films in its list** come from the test server
  ([`tool/qoe`](../../tool/qoe/README.md)), which it looks for at
  127.0.0.1:18981. `--dart-define=QOE_HOST=…` and `--dart-define=QOE_PORT=…` name
  another place, for one the Mac from inside a virtual machine.
- **Its tests:** `flutter test`, in `example/`. The repository's `tool/check.sh`
  doesn't run them. `flutter test integration_test/dev_mode_test.dart -d <device>`
  checks the libmpv of a Mac or a Linux machine.
  The others in that folder play the films of the test server on such a machine
  or on Windows, and print an `NP04` line for each scenario. The same scenarios
  run without a window in `test/*_on_this_mac_test.dart`, once
  `SKY_MPV_LIBRARY` names a libmpv; `-j 1` keeps one from changing the server
  under another.
- **While somebody works on the same Mac,** don't use `flutter run` and
  `flutter test -d macos`: they bring the app to the front. Build it, and start it
  behind the other windows:

  ```sh
  flutter build macos --debug
  open -g -n --env SKY_MPV_LIBRARY=… --env VK_DRIVER_FILES=… \
    build/macos/Build/Products/Debug/sky_player_mpv_example.app
  ```

## Working on it

- The tests that need a real libmpv are skipped unless `SKY_MPV_LIBRARY` holds the
  path of one. They open no window and make no sound.
  `test/ffi/real_mpv_test.dart` and `real_mpv_end_test.dart` play films that mpv
  makes itself (`av://lavfi:…`). Our own libraries leave those out
  (`--disable-avdevice`), and every such film waits there until its test ends:
  these two need a libmpv that has them, as most systems' own do.
- A hot restart ends the app's Dart code but not mpv: the old one stays, with its
  window, until the app is closed.
