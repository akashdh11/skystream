# The perf harness

The spec §7 budgets (`docs/superpowers/redesign/revamp-design.md`) are judged on real devices: one TV-low stick and one
phone-low phone at the end of every phase. This is the procedure for them. The emulator run on GitHub, started by hand
(`.github/workflows/perf.yml`) uses the same suites as a regression signal, and never as a budget measurement.

| File | What it does |
|---|---|
| `budgets.yaml` | The budgets per device class, and the tolerances a baseline comparison allows |
| `compare.dart` | Judges a results folder against the budgets and, with `--baseline`, against an earlier run (`--help`) |
| `run_android.sh` | Runs every perf suite but the memory suites and `home_cached_test`, each start-up trace, the cold start, the tour and search60 on an Android device |
| `home_cached.sh` | `startup.home_cached_ms`, Home with cached content: five cold launches, a step of its own (Start-up) |
| `memory_tour.sh`, `meminfo.dart` | The memory tour, or with `--target` another memory suite, and the parsers it and search60 call |
| `search60.sh` | search60, the 60-extension search's memory run (Memory) |
| `at_1080p.sh` | Runs a command on the TV emulator at 1080p, and resets the display however it ends (At 1080p) |
| `start_list.sh` | Records which classes and methods the Android app's start uses, so that a release lays them together, and says when that list is older than the start |
| `require/` | Per kind of run, the metrics it must produce, for `compare.dart --require` (Judging, Desktop) |
| `baselines/` | Recorded emulator baselines |

The suites are in `integration_test/perf/`, and their driver, `test_driver/perf_driver.dart`, writes what they report to
`build/perf/`.

**Run everything from the repository root.** `compare.dart` reads the relative `tool/perf/budgets.yaml` unless
`--budgets` names another file.

**A run's results sit beside its `run.json`**, `{"startedAtMs": <ms>}`, the time the run started in integer
milliseconds. `compare.dart` takes a results file last modified before that time for stale, and a stale file fails.
`run_android.sh` writes `run.json` once, before its first suite, and a standalone `memory_tour.sh` or `search60.sh`
writes its own. A bare `flutter drive` writes none, so a run made of bare drives starts with a clear folder and a
`run.json` of its own:

```bash
rm -rf build/perf
mkdir -p build/perf
python3 -c 'import json, time; print(json.dumps({"startedAtMs": int(time.time() * 1000)}))' > build/perf/run.json
```

A drive added to a run that has started keeps that run's `run.json`: a new one would make the earlier results stale.

On each device, at 1J-8, take these steps in this order. With more than one device attached, add `-s <serial>` to every
`adb` command.
1. Device facts.
2. The build: the app's own profile build, installed.
3. The suites: `run_android.sh`, which ends with search60's test build installed.
4. Memory: the app's own build again, and the tour by hand. Its peak is the memory verdict.
5. Start-up: the five launches by hand, a check of the script's cold start.
6. The rail hold with a real remote, and idle on a plain profile build.
7. Judging: one cold-start verdict and one memory verdict.
8. The UI isolate's after-start gap: one traced run, to attribute it.
9. Recording.

## Device facts

```bash
adb shell getprop ro.product.model
adb shell getprop ro.build.version.release    # the Android version; ro.build.version.sdk is the API level
adb shell getprop ro.soc.model                # the SoC, from API 31; before that, ro.board.platform
adb shell getprop ro.product.cpu.abilist      # a 32-bit userland lists only armeabi-v7a
adb shell getprop ro.config.low_ram
adb shell getprop dalvik.vm.heapgrowthlimit   # the Java heap's ceiling
adb shell cat /proc/meminfo | head -3
adb shell wm size
adb shell wm density
```

The renderer: at launch, `adb logcat | grep -i "rendering backend"`. Impeller logs "Using the Impeller rendering backend
(Vulkan)" or "(OpenGLES)". No line means Skia, which the engine picks below API 29 and on a Vivante GPU
(`engine/src/flutter/shell/platform/android/flutter_main.cc:294-299` in the Flutter SDK).

These come from `docs/superpowers/redesign/audit/perf-04-startup-cpu-stability.md:768-776` and
`perf-01-animations-effects.md:602-610`. They fill the facts table of the run's `perf-log.md` entry.

## The build

```bash
flutter build apk --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
adb install -r build/app/outputs/flutter-apk/app-preview-profile.apk
```

On a 32-bit userland, add `--target-platform android-arm` to the build. The package is `dev.akash.skystream.preview`, so
a tester's v2.9 (`dev.akash.skystream`) stays untouched.

**The profile build is not debuggable, and is profileable** (`android/app/build.gradle.kts`, 1J-7 Ruling C3). So every
Android number here comes from a build that ART compiles as it does an installed release build.
- Flutter creates the profile build type from debug. While it was debuggable, ART ran the app's Java and Kotlin
  uncompiled: every compile of it ended at `verify`, even `-m speed` and `-m everything` (1J-7 fix round 2).
- Not debuggable, the same compiles end at `speed-profile`, `speed` and `everything`. On Television_4K the cold start's
  median fell from 1388 to 819 ms, and the tour's peak from 196.6 to 157.1 MB (1J-7 fix round 3).
- Profileable keeps Android Studio's CPU and memory profilers, from API 29. `run-as`, the Java debugger and Android
  Studio's inspectors don't work on it. Dart DevTools does, through the VM service.
- It is still a profile build: its Dart is compiled in profile mode, and its Java and Kotlin are not shrunk by R8 as a
  release build's are.
- To check a build, `aapt2 dump badging build/app/outputs/flutter-apk/app-preview-profile.apk | grep debuggable` prints
  nothing, and on the device `adb shell dumpsys package dev.akash.skystream.preview | grep pkgFlags` holds no
  `DEBUGGABLE`.

> **Warning (1J Ruling F4).** Never run `flutter drive` without `--keep-app-running`, nor `flutter test -d <device>`
> without `--no-uninstall`, on a device that holds the production app.
> - Both stop and uninstall an app id worked out before the build. On a fresh tree or after `flutter clean`, that is the
>   production id `dev.akash.skystream`, so v2.9 and its data would be removed.
> - Otherwise they remove the preview app and its data.
> - `run_android.sh`, `memory_tour.sh` and `search60.sh` pass the flag, and stop the preview app themselves.
> - Any install of flutter's that fails makes it uninstall the preview app, and its data, before it tries again: a
>   signature that differs from the installed preview build's, a full disk, or any other failure
>   (`packages/flutter_tools/lib/src/android/android_device.dart:406-427` in the Flutter SDK).
> - Every `flutter run` and `flutter build` here names `--flavor preview`. A run with no flavor can install a leftover
>   pre-flavor APK under the production id, and on a signature mismatch with a tester's v2.9 flutter uninstalls v2.9,
>   and its data, first.

## Start-up

The budget's cold start is a person's launch of the installed app, to its first frame on screen. `run_android.sh` (next
section) measures it, and judges it by `cold_start.fully_drawn_ms`:
- one warm-up launch, kept up 10 s after its `Startup:` line, so that ART can record the profile the compile uses;
- `adb shell cmd package compile -m speed-profile -f dev.akash.skystream.preview`, so the app has the compiled code a
  long-installed one has. Afterwards `adb shell dumpsys package dexopt` shows `[status=speed-profile]
  [reason=cmdline]` for the preview app (1J-7 fix round 3, Television_4K). On a debuggable build it showed `verify`
  (The build, above);
- five launches, each from a force-stop with `am start -W`, and the median of their `Fully drawn` times. MainActivity
  reports the time on the first Flutter frame (`FullyDrawnOnce`), once per launch, on every Android version the app
  supports (minSdk 24). Android 10 and above log the line under `ActivityTaskManager`, older versions under
  `ActivityManager`, with the same text, which is what the script reads.
- Before each launch the app is stopped and the device gets 5 s to settle. A launch made right after the previous one's
  force-stop also measures that process's teardown and the launcher's return: on Television_4K, 2.2–2.4 s against
  1.30–1.35 s after the 5 s, and up to 6 s during a run (1J-7 fix round 1).
- Read the spread of the five launches, which the script prints (`cold start 1 of 5: fully drawn after … ms`). When the
  first launches stand out above the rest, the device had not settled: raise the settle with `PERF_COLD_SETTLE_S`, in
  whole seconds (for example `PERF_COLD_SETTLE_S=10 bash tool/perf/run_android.sh <serial>`), and run again.
- A launch whose `am start` fails (an `Error:`, or a `Status:` other than ok), or that logs no `Fully drawn` line, fails
  the step, and no `cold_start.perf.json` is written.

It also takes three start-up traces, whose `startup.engine_first_frame_ms` is engine entry to the first rasterized frame.
`flutter run` installs the APK before every run, so a trace is engine entry to first frame after a same-build
reinstall: hot files, uncompiled code, not comparable with the cold start.
- **On Android it is reported, and judged by no budget.** It reads above the true cold start: 1000.6 against 725 ms on
  Television_4K, and 970.6 against 848 ms on the phone AVD (1J-9). Judged by the cold start's limits, it could fail spec
  §7's first budget on a stick whose cold start passes it. So the cold-start verdict is `cold_start.fully_drawn_ms`
  alone, and a baseline (`perf.yml`) still compares the trace's number for regressions.
- On the desktop it is the start-up's only measure, and judged there: at most 1000 ms.

Every launch is waited for until the app logs its `Startup:` line (`adb logcat -s flutter`), which it logs once start-up
is complete, before it is stopped: safe start counts a launch stopped earlier as unfinished, and after two such
launches in a row the next one starts in safe-start mode.

A standalone trace:

```bash
flutter run --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --trace-startup -d <serial>
```

- It writes `build/start_up_info.json` and leaves the app running. Wait for the `Startup:` line, then stop it
  (`adb shell am force-stop dev.akash.skystream.preview`).
- Copy the file into a folder of its own, whose `run.json` was written before the trace as the top of this file shows,
  for example `cp build/start_up_info.json build/perf-startup/start_up_info.json`, and judge that folder with
  `--require startup.engine_first_frame_ms`. Never copy it into `build/perf/`, where it would overwrite the trace
  `run_android.sh` took.

The script's five launches, by hand, only as a check of its number. Never run them straight after the script: it ends
with search60, whose test build stays installed, so the loop would time the test harness. Install the app's own profile
build first, then make a warm-up launch and the compile above:

```bash
flutter build apk --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
adb install -r build/app/outputs/flutter-apk/app-preview-profile.apk
adb logcat -c
adb shell am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity
until adb logcat -d -s flutter | grep -q 'Startup: '; do sleep 0.5; done
sleep 10   # so that ART records the profile the compile reads
adb shell am force-stop dev.akash.skystream.preview
adb shell cmd package compile -m speed-profile -f dev.akash.skystream.preview
```

Then the five launches:

```bash
for i in 1 2 3 4 5; do
  adb shell am force-stop dev.akash.skystream.preview
  sleep 5
  adb logcat -c
  adb shell am start -W -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity | grep TotalTime
  until adb logcat -d -s flutter | grep -q 'Startup: '; do sleep 0.5; done
  sleep 1
  adb logcat -d | grep 'Fully drawn dev.akash.skystream.preview'
done
```

- `TotalTime` is the native window's first draw, a lower bound, since MainActivity hosts a `FlutterFragment`.
- The `Fully drawn dev.akash.skystream.preview/dev.akash.skystream.MainActivity: +…` time reads like `+850ms` or
  `+1s234ms`. The median of the five should be within 10 % of the script's: on the AVDs they were 765 against 725 ms
  and 839 against 848 ms (1J-9). Further apart, one of the two did not start from a settled, compiled app. Check that
  `adb shell dumpsys package dexopt` shows `[status=speed-profile]` for the preview app, run the script again with a
  longer settle (`PERF_COLD_SETTLE_S`), and record both medians in the perf log. The script's is the verdict.
- The activity class keeps the `dev.akash.skystream` namespace, hence the `-n` above.

### Home with cached content

`startup.home_cached_ms`, spec §7's Home with cached content (3.5 s on TV-low), is a launch's time from the process's
start, as Android records it, to the rasterized frame that first shows Home's saved rows: the median of five cold
launches. It is a step of its own, as `memory_tour.sh --target` is (plan 3E, Ruling 3E-22): `run_android.sh` leaves its
suite out and never runs it, since inside that run its ten minutes would be about an hour of the workflow's job, past the
180 minutes `perf.yml` gives it. So `android.txt` doesn't require it, and its own list does. Run it alone, on a fresh
boot, into a folder of its own, then judge that folder:

```bash
bash tool/perf/home_cached.sh --serial <serial> --out build/perf-home-cached/home_cached.perf.json --trace
dart run tool/perf/compare.dart --results build/perf-home-cached --class tv_low \
  --require "$(paste -sd, tool/perf/require/home_cached.txt)"
```

On the TV emulator at 1080p the first command goes under the wrapper (At 1080p):

```bash
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/home_cached.sh --serial SERIAL \
  --out build/perf-home-cached/home_cached.perf.json --trace
```

- **The install it starts from.** It clears the preview app's data, then drives
  `integration_test/perf/home_cached_test.dart` once, with `--keep-app-running`. The suite installs `HomeSteps`'
  package, chooses it for Home, loads Home's feed and checks the snapshot the feed saves of it, and leaves all of it in
  place, the `finally` rule's one exception (N6). Without the flag, flutter drive uninstalls the app as the drive ends,
  and the second of two such drives emptied the install (Ruling 3D-45). Then it builds the app's own profile build and
  installs it over the suite's with `adb install -r`, which keeps the data.
- **The launches.** The cold start's warm-up launch and speed-profile compile, as above, then five launches, each from
  a force-stop and `PERF_COLD_SETTLE_S` to settle. Each waits up to 30 s for the app's `Home cached: +<n> ms` line and
  its `Startup:` line (`adb logcat -s flutter`), then 1 s more. A launch without either line fails the step, and no
  file is written. The median goes into `home_cached.perf.json`, under the name `startup` and the metric
  `home_cached_ms`, which `compare.dart` reads as `startup.home_cached_ms`.
- **The time.** The app logs its line once both its readings are known, and n is their sum. One is Home's mark on the
  start-up timeline: the raster end of the frame that first built a rail of the snapshot, read from that frame's
  timing. The other is the time from the process's start to the timeline's: the process's age as Android records it
  (`Process.getStartElapsedRealtime`, the fork, a little after the launch intent `am start -W` counts from), less the
  timeline's time when that age arrived. A launch whose first rails land live logs no line. Record the device's API
  level beside the reading.
- **Its folder** is its own. It writes a fresh `run.json` beside its out file, unless `PERF_RUN_STARTED_MS` is set, and
  refuses a folder that holds anything but `run.json`, its out file and its trace. Without `--out` it writes
  `build/perf/home_cached.perf.json`, and refuses that folder while `run_android.sh`'s results are in it.
- **`--trace`** adds one more cold launch under a Perfetto system trace (`sched`, `freq`, `gfx`, `view`, `am` and
  `dalvik`, 20 s), pulled beside the out file as `home_cached_launch.perfetto-trace`. Perfetto's service runs by
  default from Android 11; on 9 and 10, run `adb shell setprop persist.traced.enable 1` first.
- **It clears the preview app's data again at its end**, however it ends, so a later step starts with no provider
  chosen. Like every `pm clear` here, it names the preview package alone.

## The suites

```bash
bash tool/perf/run_android.sh <serial>
```

- It clears `build/perf/` and writes the run's `run.json`, then drives each `integration_test/perf/*_test.dart` but
  every `memory_*_test.dart`, search60 and `home_cached_test.dart`, which their own scripts drive, as a profile build
  of the preview flavor, and force-stops the app after each. `memory_tour.sh` drives the memory suites: the tour, which
  this run takes later, and with `--target` the others, which it leaves out (Memory). `search60.sh` drives search60.
  `home_cached.sh` drives `home_cached_test.dart`, a step of its own that this run never takes (Start-up).
- Every drive passes `--no-dds`, since the device can't reach DDS on the host (1J Ruling F2), and `--keep-app-running`
  (the warning above). A suite that calls `traceAction` is also driven with `--endless-trace-buffer` (1J Ruling F5).
- **On Android, `--endless-trace-buffer` never reaches the engine.**
  - flutter_tools sends engine flags in the launch intent. `MainActivity` builds its `FlutterFragment` without them
    (`MainActivity.kt:412-434`), and the fragment reads flags only from its own arguments. The intent's `trace-startup`
    and `start-paused` flags are dropped the same way.
  - The flag stays on the drives: it is harmless on Android, and takes effect on the desktop.
  - The rail hold's timeline stays whole on Android only because the suite records just the `Dart`, `Embedder` and `GC`
    streams (Ruling F5). The start-up traces work because the default streams hold the start-up events.
  - The activity is left as it is. Flutter is deprecating intent engine flags (flutter/flutter#180686), and passing
    them through an exported release activity would widen what 1G-15's link guard closes.
  - **Check it on the stick (1J-8).** `frame_count` in `build/perf/rail_hold_timeline.timeline_summary.json` must be
    at least 90 % of `frames` in `build/perf/rail_hold_frames.perf.json`, the recorder's count. On Television_4K they
    were 36 against 37 in 1J-7 fix round 2, and 39 against 42 (93 %) in fix round 3. Below 90 %, the trace buffer cut
    the hold's timeline short, and its `rail_hold.*` percentiles cover only the end of the hold: report `rail_hold.*`
    as not measured on that device, whatever Judging says of them, and say so in the run's perf-log entry.
- **The decode suite on a slow device.** It fails unless the audit saw all 50 posters (`decode.urls`). Under 50, a card
  scrolled out before its picture showed: lengthen the hold's 200 ms interval in `decode_audit_test.dart`, which only
  sets how long each card stays on screen, and run the suite again. Never loosen the assertion: every poster is
  checked. Its hero-and-rails test reads the same way, at 22 (`decode_hero_rails.urls`).
- **The kit's hero-and-rails screen** (plan 3C, Ruling 3C-25): `KitHeroRailsPerfScreen`, the kit's hero of two
  backdrops over a rail of 20 posters, on the TV shell the kit's rail runs in (`kitPerfApp`). The poster server writes
  each backdrop in Dart as it starts, a one-colour PNG of 4,096 × 2,304, past the 4K TV band's 3,923 px decode
  (Ruling 3C-39). Five tests run it: three as below; `cache_cap_test.dart` at three slides, through a walk along its
  rail and back that holds the image cache's cap (The cache's cap); and the calibration at two slides, as its `art` step
  (The memory suites):
  - **`kit_idle_test.dart`, the hero rotating** (`idle_kit_hero`), with the rail focused. A slide change runs from its
    start to its settled, the frame after its fade's last, which the hero's debug hook reports (`HeroChanges`), and
    `PerfBinding.excluding` leaves its frame requests out. The test waits for the first change, up to 20 s, then
    counts over 10 s: `requests_5s`, the requests outside a change, and `transitions_per_5s`, the changes started,
    each per 5 s. It fails when no change starts in its window, when a change that started in it never settles, or
    when one settles in any frame but the one after its fade's last (Ruling 3C-65). So it never passes on a hero at
    rest, nor leaves out the frames after a change that settled late or never. The hero pauses once a minute passes
    with no key or pointer event, counted from its mount, and the window ends about 16 s after the screen is pumped,
    30 s at the most: on a device whose first backdrop takes seconds to come, the margin is what is left of the
    minute.
  - **`kit_idle_test.dart`, the hero paused** (`idle_kit_hero_paused`), with the hero focused at launch, as TV Home
    is. Its requests over 5 s from the first idle, and `backdrop_fetches`, the backdrops the server served: 1, the
    hero's own, since nothing is armed before first focus lands (Ruling 3C-31).
  - **`decode_audit_test.dart`** (`decode_hero_rails`): both backdrops and every poster, held to its drawn size plus
    5 %, a backdrop's box the hero's art as laid out. `decoded_mb` is the bytes of the latest decode of each URL,
    width × height × 4 ÷ 2^20, summed, for 3B's calibration beside PSS (D7). Skia decodes a PNG at full size before
    it resizes it, so each backdrop's decode holds its 36 MB source for a moment: read PSS at rest.
- **Home's suites** (plan 3E, Ruling 3E-18) run on the real app, started through `startApp`, over `HomeSteps`
  (`support/home_steps.dart`): a synthetic SkyStream package served from the suite's own process, its home 12 sections
  of 20 titles, each with one of 40 posters and one of 7 backdrops, installed through SkyStream's catalog, chosen for
  Home and loaded. Each suite takes the package off the app again in a `finally`, and clears Home's choice, so the
  suites after it start unchosen (M12). `ui_isolate_test.dart` runs its five tab switches over it too, and takes it off
  before 2J's screens. `shell_idle_test.dart` leaves the hero's slide changes out of its count, as Home's idle does.
  - **The synced row** (plan 3H, Ruling 3H-15): the idle, the hold and the memory check serve `SyncedSteps` too
    (`support/synced_steps.dart`): Trakt's stand-in holding 23 paused titles, of which the synced row, "Synced from
    Trakt", shows 20; TMDB's stand-in with a made-up key; and a poster server of its own, whose TMDB route,
    `/tmdb/w<size>/poster/<m|t><id>.png`, answers the row's art with poster `id % count`. All three are served from the
    suite's own process and put on the app by `startApp`'s overrides, so `memory_tour.sh` needs no change (HF§4). Their
    token, client id and key are made-up values, which nothing prints, and no suite reads the Keychain. The row is row
    1, above the provider rows. A suite waits for it with `untilShown`, a weak listen, which neither builds the feed nor
    keeps it active, so it never makes a hidden Home read as shown (M4). In the `finally` that takes `HomeSteps`'
    package off, each suite calls `remove` with the app's container: it notes Home's synced-row hint false, so the next
    suite's Home reserves no slot for the row, and stops the servers (M6). `ui_isolate_test.dart`,
    `shell_idle_test.dart`, `home_cached_test.dart` and `HOME-SCREEN` stay signed out: the default build has no client
    id, so their Home is a signed-out one, as most people's. The TMDB client's override is `tmdbClientOverrideOf`
    (`support/tmdb_override.dart`), which search60 and Search's memory check share since plan 3G (Ruling 3G-23).
  - **`home_dpad_hold_test.dart`** (`home_hold`, `home_key_to_focus`): signed in, it waits for the synced row
    (`untilShown`) before its first focus (M5). Then from the row's first card, `home-synced.0`, Right held 19 repeats
    to its last card, `home-synced.19`, on every device, since the row has no end tile, then Down through the provider
    rows to the tenth, by the device's count, under one traced action, `home_hold_timeline`, which `compare.dart` reads
    into `home_hold.*` as it reads the rail's. Each hold goes through `holdReadingPresses`
    (`support/held_presses.dart`), which reads every press, and once the trace is over `expectRepeatsJumped` judges its
    presses one by one: each repeat that revealed a stop must jump, and at least one must reveal. The key-down starts no
    run, so it may glide, and a press that revealed nothing has nothing to judge, so each press is judged where it moved
    (Ruling 3F-23). On a TV, Down enters each provider row on its first card: 9 repeats, to the tenth's, `home-row.9.0`.
    **Off a TV, the hold times a walk through headings and cards:** a provider row's heading opens its page there and
    stands over its cards, and Down goes through both, 18 repeats. The first Down starts on the synced row's last card,
    at the window's right edge, and the first heading stands at its left: in a window up to about 400 dp wide Down takes
    the heading, and in a wider one, where it lies too far to the side, the row's first card. Both are right, and each
    has its own end, one stop apart: `home-row.9.viewAll` after a heading, `home-row.9.0` after a card. The suite reads
    the first Down's stop, demands the same stop of the tenth row, and fails on any other. The workflow's phone emulator
    runs it so, unbudgeted; its figures are not to be compared with those from before 27 December 2026, when a press
    passed a whole row. Its budgets are unchanged (Ruling 3H-15).
    **What a press waits,** by the device (plan 3F's final review, lens C's finding 1): on a TV, the key's own 50 ms
    alone, whatever has been drawn, since a longer wait would slow the presses just when frames fall behind, which is
    what the budget judges. Off a TV, its own frame too, while that is still due after the 50 ms (`realDelayAndFrame`,
    `support/perf_report.dart`): a Down that finds the next row not built yet moves nothing there, so a phone that falls
    behind would end the hold short though the app is right. The suite prints how many waited: `PERF_HOLD home_hold: 0
    of 30 presses waited past their delay for their own frame` (39 off a TV). Above 0, the hold ran at the pace of the
    frames, slower than a remote's, so read its figures as that.
    `home_hold_frames` is the recorder's cross-check, read as the rail's on the stick: `frame_count` in
    `build/perf/home_hold_timeline.timeline_summary.json` at least 90 % of `frames` in
    `build/perf/home_hold_frames.perf.json`. Then, from the tenth row's first card, ten single Right presses, timed to
    the frame that shows each one's focus: `home_key_to_focus.p90_ms` and `max_ms`.
  - **`home_idle_test.dart`** (`idle_home`, `hero`, `idle_home_paused`): signed in, it waits for the synced row
    (`untilShown`) once the feed has loaded, so the row's landing and its reveal are behind both windows. Rotating, with
    focus off the hero, it counts over 10 s once the first change has settled, through the kit's rotating window and its
    self-checks (`support/rotating_window.dart`, which `kit_idle_test.dart` shares): on a TV, focus goes off the hero's
    art onto row 1's first card, the synced row's, `home-synced.0`, which keeps the page at its top (M21); off a TV it
    stays where the start left it. It reports `idle_home.requests_5s`, the requests outside a change, and
    `hero.transitions_per_5s`, each per 5 s, and `hero.transition_max_ms`, the window's longest change from its `start`
    to its `fadeEnd`, which the suite times on the timeline's clock: the fade's 400 ms and up to one frame more, so its
    line is 420 ms (Ruling 3E-21). Then paused, with focus shown on the hero's art, a key first:
    `idle_home_paused.requests_5s` over 5 s, no change started. Its budgets are unchanged, 0 and 0: a signed-in Home at
    rest asks for no frame, its next sync a scheduler's timer 15 minutes off (Ruling 3H-15).
  - **The idle's window on macOS** (I6): `home_idle_test.dart` sets the window to 1,024 × 720 before it measures
    (`windowManager.setSize`), below large, which starts at 1,200 dp, and waits for a frame at that width, since macOS
    keeps its title bar inside the window's height. At the default 1,280 × 720, a large window, the hero shows its
    queue and its pause toggle, and each change's thumbnails fade in after its settled, which the count would take.
    **Its rotating window leaves focus where the start left it:** hidden, the page at its top, and the hero in full
    view, rotating. At about 692 dp of content row 1, the synced row since plan 3H, as the first provider row was, is
    clipped, so focus there would scroll the hero under half, and the hero would pause (Ruling 3E-57(a)). The paused
    window sends its key first, as everywhere. Elsewhere the window is the device's.
    **A tablet 1,200 dp wide or more is a large window too**, and there the count does take those thumbnails, each the
    first time it is loaded: 1 to 11 requests in 10 s, just behind a change. Once they are kept on the device it is 0,
    so start the suite again there before you call a count too many.
- **Search's hold** (plan 3T, Rulings 3T-17, 3T-51 and 3T-53), `search_dpad_hold_test.dart` (`search_hold`, and on a TV
  `search_key_to_focus` and `search_type`), runs on the real app, started through `startApp`, over `SearchSteps`
  (`support/search_steps.dart`), set up as Search's memory check sets it up (The memory suites): the set installed and
  warmed, the extension state checked fresh first, and the set and the history rows the suite wrote taken off the app
  again in a `finally` (M12). With Search shown it confirms `SearchSteps.query` through the field's own path and waits
  for its search to settle, seven sections with hits, its list built, printing no step line (`confirmQuery`). Then from
  the first section's first card, Right held 19 repeats along it, then Down through the sections to the seventh, held
  by the device's count, under one traced action, `search_hold_timeline`, which `compare.dart` reads into
  `search_hold.*` as it reads Home's. Each end stop is read on the sections Search shows, by its section's place and its
  kind, and Down's count beside it (`holdEnds`, in `support/search_hold_ends.dart`, constants alone), and the suite
  fails on any other stop:
  - **On a TV,** Right ends on the first section's View all tile, `search-<first>.end`. Down is held 5 repeats, six
    moves, each onto the next section's first card, the entry rule's, and ends on the seventh's, `search-<seventh>.0`.
  - **Off a TV,** Right ends on the first section's twentieth card, `search-<first>.19`, the twentieth press moving
    nothing. Down is held 10 repeats, eleven moves, two for each section, its heading and then its row's first card. On
    a phone it ends on the seventh section's heading, `search-<seventh>.viewAll` (Ruling 3T-51). CI's `pixel_6` runs it
    so. In a window of 600 dp or more, a tablet's or a desktop's, the second section's heading lies too far to the side
    of the twentieth card, so the first press enters that section on its first card, and the hold ends on the seventh's,
    `search-<seventh>.0`. A press waits past its delay for its own frame while that is still due, as Home's and
    Explore's holds do, and a `PERF_HOLD search_hold` line says how many did.

  Every press of both holds is read, and each repeat that revealed a stop must have jumped (`expectRepeatsJumped`, Ruling
  3F-23), as Home's, Explore's and the kit's rail's are.

  `search_hold_frames` is the recorder's cross-check, read as Home's on the stick: `frame_count` in
  `build/perf/search_hold_timeline.timeline_summary.json` at least 90 % of `frames` in
  `build/perf/search_hold_frames.perf.json`. Then, on a TV alone, since U3's letter grid is a TV's, the suite writes one
  made-up recent, the query and five a's (`SearchSteps.plant`), and waits until the app's history holds it and the app
  is idle. From the grid's `a`: ten single presses along its top row, five Right and five Left, each timed to the frame
  that shows its focus, `search_key_to_focus.p90_ms` and `max_ms`; and ten OKs, five on `a` and five on Backspace, each
  timed to the frame whose field shows the change, `search_type.p90_ms` and `max_ms`. Each text the OKs make holds the
  planted recent, so the first OK's frame starts the edit's panel over the held results, and the fifth Backspace's
  frame, the query's text again, ends it; on a TV the suite also fails when OK 1 starts no panel over offstage results,
  or Backspace 5 doesn't end it, both checked once the app is idle, outside the timed window. `search_type` times both
  of the panel's flips, the costliest frames a key on the grid makes (Ruling 3T-53). On a TV the suite fails unless it
  measured all twenty. A phone makes neither, so `require/android.txt` names `search_hold.*` and `search_hold_frames.*`
  alone, and `require/tv.txt` the two (Judging).
- **Explore's suites** (plan 3F, Rulings 3F-24, 3F-25 and 3F-26) run on the real app, started through `startApp`, over
  `ExploreSteps` (`support/explore_steps.dart`): TMDB's stand-in, of 60 films and 30 series, with a made-up key that
  nothing prints; a poster server of their art, 8 backdrops among it; and AniList's stand-in, its art on that server.
  All three are served from the suite's own process and put on the app by `startApp`'s overrides,
  `tmdbClientOverrideOf` and `aniListClientOverrideOf`, so no drive passes a TMDB key. Each suite shows Explore by its
  tab, in TMDB mode. The hold and the idle land its eight rows with `ExploreSteps.landRows` before they focus or
  measure anything, so where a hold ends never waits on an answer (Ruling 3F-33, I4); Explore's memory check lands
  them before its walk alone (The memory suites). In a `finally`, whatever the run found, each writes Explore's mode,
  language and title language back (`reset`), so no later suite on the same install starts in Anime mode and asks the
  real AniList, and stops the servers (`close`). `ui_isolate_test.dart` serves `ExploreSteps` beside `HomeSteps` and
  passes its overrides to `startApp`, so its tab switch to Explore builds the real page over the stand-ins, the hero
  and the rows the page builds asking once built (Ruling 3F-36); it lands no row, and resets and closes `ExploreSteps`
  in the `finally` that takes `HomeSteps`' package off, before 2J's screens.
  - **`explore_dpad_hold_test.dart`** (`explore_hold`, `explore_hold_frames`, `explore_key_to_focus`): from row 1's
    first card, `explore-tmdb.0.0`, one Down from a TV's first focus, the hero, and put there on every device
    (`ExploreSteps.focusOn`), Right held 19 repeats, then Down through the rows to row 8, 6 repeats on a TV and 13 off
    one, under one traced action, `explore_hold_timeline`, which `compare.dart` reads into `explore_hold.*` as it reads
    Home's. Each hold goes through `holdReadingPresses`, and once the trace is over `expectRepeatsJumped` judges its
    presses, as Home's. The end stops are constants, `exploreHoldEnds` (`support/explore_hold_ends.dart`), read by the
    device, and the suite fails on any other: on a TV Right ends on row 1's View all tile, `explore-tmdb.0.end`, and
    Down, entering each row on its first card, on row 8's, `explore-tmdb.7.0`; off a TV Right ends on row 1's twentieth
    card, `explore-tmdb.0.19`, the twentieth press moving nothing, and Down, walking each row's heading and then its
    first card, on row 8's first card too. CI's `pixel_6` runs it so. Its presses wait as Home's do, by the device, and
    it prints how many of its 27, 34 off a TV, waited for their own frame, on a `PERF_HOLD explore_hold` line.
    `explore_hold_frames` is the recorder's cross-check, read as Home's on the stick: `frame_count` in
    `build/perf/explore_hold_timeline.timeline_summary.json` at least 90 % of `frames` in
    `build/perf/explore_hold_frames.perf.json`. Then, from row 8's first card, `explore-tmdb.7.0`, focus put there first
    (Ruling 3F-33, M20), ten single Right presses, timed to the frame that shows each one's focus:
    `explore_key_to_focus.p90_ms` and `max_ms`. Its budgets are Home's, on TV-low.
  - **`explore_idle_test.dart`** (`idle_explore`, `explore_hero`, `idle_explore_paused`): Home's idle on Explore,
    rotating, then paused, through the kit's rotating window and its self-checks (`support/rotating_window.dart`). On a
    TV focus is on row 1's first card, `explore-tmdb.0.0`, which keeps the page at its top with the hero in view; off a
    TV it stays where the start left it, hidden. It reports `idle_explore.requests_5s`, the requests outside a change,
    `explore_hero.transitions_per_5s` and `explore_hero.transition_max_ms`; then, with focus shown on the hero's art,
    `explore-hero.art`, `idle_explore_paused.requests_5s` over 5 s, no change started. On macOS it sets the window to
    1,024 × 720 before it measures, as Home's idle does (I6). Its budgets are Home's, for every class: both request
    counts 0, one change per 5 s and 420 ms.
- **Library's suites** (plan 5A, task 5A-11) write a library of their own into the app's stores (`LibrarySteps`, over
  `integration_test/support/library_seed.dart`), and take it off again in a `finally`. They write nothing and fail when
  the app has a download, a bookmark or a history already.
  - **`library_idle_test.dart`** (`idle_library`): 500 episodes of 40 shows, 20 films, 60 bookmarks and 300 history
    titles; each of the three tabs at rest, then left alone for 5 s. `requests_5s` is the most of the three.
    Then three rows on the screen load for 20 s and are told of twice a second (`library_progress`): what that builds
    and draws.
  - **`library_dpad_hold_test.dart`** (`library_hold`, `library_hold_frames`, `library_key_to_focus`,
    `library_grid_hold`): every show's card open, Down held through 100 rows and Up back to the first, under one traced
    action, `library_hold_timeline`; then ten single presses of Down; then Down held through the bookmarks, reported and
    not judged. `library_hold_frames` is the recorder's cross-check, read as Home's on the stick.
  - **`library_open_test.dart`** (`library_open`, `library_after_open`): 2,000 downloads and 3,000 bookmarks; the
    longest the UI isolate is held from the tap until the tab's first row or card is there, over each tab, there and
    back, and into Library again; and from then until the app is at rest.
  - **`library_import_test.dart`** (`library_import`): v2's import with 1,000 downloads, three times into databases of
    the suite's own, over files it writes into its own folder. `ui_max_gap_ms` is the best run's longest hold of the UI
    isolate; `seconds`, the slowest run's time, is reported and not judged. The app isn't started, so its own library
    may hold anything.
- **Settings' suite,** `settings_dpad_hold_test.dart` (plan 6A, §9), runs on the real app, started through `startApp`,
  with one override: after the app's own sections stands one more, whose page has 40 rows (`withLongPage`,
  `support/settings_steps.dart`). It writes nothing of the app's. In this order it reports
  - `settings_page.first_build_ms`: the largest gap from the tab's press until the app is idle, a page's first build;
  - `settings_key_to_focus.p90_ms` and `max_ms`: ten single presses in the list, each timed to the frame that shows its
    focus, and with two panes → from each section into its page;
  - `settings_preview.build_worst_ms`, on a TV and wherever else Settings has two panes: the longest build among the
    other frames of those ten presses, which is where the page of the section that has the focus is built beside the
    list. Its budget is the isolate's 16 ms and not a first build's 50, because the person may press on meanwhile. A
    phone has one pane, so `require/tv.txt` names it;
  - `settings_hold.*`, one traced action, `settings_hold_timeline`: Down held from the first section to the last, into
    the long page, and Down held 19 repeats over twenty of its stops. `settings_hold_frames` is the recorder's
    cross-check, read as Home's on the stick, and `expectRepeatsJumped` judges the presses on the page. Off a TV its
    presses wait as Home's do, on a `PERF_HOLD settings_hold` line. `test/app/settings/settings_hold_ends_test.dart`
    pins both ends on a host;
  - `idle_settings.requests_5s`, the focus at rest on the page.
- **The extension hub's suite,** `extension_hub_test.dart` (plan 6C, §9), on a TV alone: SkyStream's hub with 40
  repositories and 1,200 extensions. The app is the real one, the lists are the host tests' own, so nothing is fetched
  or written. It reports `extension_hub_page.first_build_ms`, the page's first build beside Settings' list;
  `extension_hub_work.*`, the longest the UI isolate is held as the lists come, by a check, and by a search that is typed;
  `extension_hub_key_to_focus.*`, ten single presses; `extension_hub_hold.*`, one traced action, Down held through 200
  of the 1,200 results; and `idle_extension_hub.requests_5s`. Elsewhere it is skipped, so `require/tv.txt` names it.
- **The player's idle,** `player_idle_test.dart` (plan NP-08, Task 9), runs on the real app, started through `startApp`,
  and plays a film of 150 s that it serves from its own process (`support/film_server.dart`). It reports the frames
  asked for in three stretches of 30 s, each after the app is idle: `player_idle.hidden_requests_30s`, the film playing
  once its controls have hidden by themselves; `paused_requests_30s`, paused with them hidden; and `bars_requests_30s`,
  playing with them up, one a second. Each stretch checks that the film moved, or stood still, all the time. The suite
  takes the film off the history again. `require/android.txt` names these metrics, and no desktop's list does yet.
  What is painted in a frame, `test/features/player/presentation/player_drawing_test.dart` holds on a host.
- **A title's links** (plan 4A), `sources_dpad_hold_test.dart`, over `SourcesPerfScreen` (`support/sources_screen.dart`):
  the sources list alone over a stand-in for a film, on the TV shell the kit's rail runs in, in the two looks a film can
  play under: the sources panel's cards, 360 dp wide, and the rows of the player's tab, 460. It starts no app and asks
  no add-on, so its numbers are the list's own.
  `test/integration_support/sources_screen_test.dart` walks both looks on a host. It reports
  - `sources_hold.*` and `source_rows_hold.*`: from link 1 Down held 58 repeats, 59 moves, to link 60,
    `perf-sources.59`, each look under a traced action of its own, `<hold>_timeline`, over a picture that stands still.
    Both go through `holdReadingPresses`, judged by `expectRepeatsJumped`. `<hold>_frames` is the recorder's
    cross-check, read as Home's on the stick;
  - `sources_key_to_focus`: ten single Down presses through the cards, each to the frame that shows its focus;
  - `sources_arriving` and `source_rows_checking`: links that land in tens, half a second apart, from the still cards to
    60, and the checks of 60 links that land so, while the picture moves 24 times a second. They land among those that
    are there, on the screen too, as the panel ranks them. The picture's own frames count too, and in them the list,
    which the same frame puts on the screen; `sources_landing.build_worst_ms` and `source_rows_landing.build_worst_ms`
    are the frames alone that build what landed;
  - `idle_sources` and `idle_source_rows`: 60 links over a still picture, over 5 s.
- **The title page's suite** (plan 4B, §6), `title_page_test.dart`, runs on the real app, started through `startApp`.
  `TitleSteps` (`support/title_steps.dart`) installs a made-up plugin of five series, each of 1,200 episodes, whose
  titles come over the loopback out of the script's isolate, as a real one's do. Their backdrops are JPEGs of
  1920 × 1080, as a site's are. Up to 29 December 2026 they were PNGs of 4096 × 2304, so no figure of that day or
  before it can be compared with a later one, here or in the title pages' memory check. It reports
  - `title_page.open_max_gap_ms`, `first_frame_ms`, `details_max_gap_ms` and `loaded_ms`, the largest of three titles
    opened for the first time: the longest gap until the page stands, which holds its first build; the time to the frame
    that shows it; the longest gap as its details land; and the time until they are there;
  - `title_page.places_max_gap_ms`: the longest gap as a title opens that has a place in each of its 1,200 episodes, and
    `title_page.return_max_gap_ms`, the longest as Back comes to it from a page over it, a place written meanwhile;
  - `idle_title.requests_5s`, the page at rest;
  - on a TV alone `title_hold.*`, one traced action, `title_hold_timeline`: Down held through the episodes, with
    `title_hold_frames` beside it, and `title_key_to_focus`, ten single presses back up (`require/tv.txt`).
- Then it takes three start-up traces of the app, as in the section above:
  1. `build/perf/start_up_info_after_update.json`: the first launch after the app is installed over the suites' data;
  2. `build/perf/start_up_info_first_install.json`: the first launch after `pm clear dev.akash.skystream.preview`;
  3. `build/perf/start_up_info.json`: once more, after a reinstall of the same build.
- **The `pm clear` wipes the preview app's data on the device**: its settings, sign-ins and extensions. It names the
  preview package only, so the production app is never touched.
- Then the cold start: the warm-up launch, the compile and the five launches of the section above, whose median goes
  into `build/perf/cold_start.perf.json`. It comes before the tour, whose drive installs the test build.
- Every launch it makes, from a trace or the cold start, is stopped only once the app has logged its `Startup:` line,
  and 1 s more. Logcat is cleared before each launch, and a launch with no `Startup:` line within 30 s fails its step.
  A cold-start launch whose `am start` fails fails its step at once.
- Then it runs the memory tour (Memory, below) in the foreground, into `build/perf/`, where it keeps the run's
  `run.json`, and last search60 (Memory, search60) the same way, a step of its own: `search60.sh --serial <serial>`,
  with no `--set`, so its mix is offline. **search60 clears the preview app's data first** (`pm clear`), as the
  first-install trace does.
- Each drive and each trace runs in a process group of its own, which is ended once the step has ended: flutter leaves
  its device-log reader, an `adb logcat`, running after it, which kept a logcat stream open on the device for the rest
  of the run (1J-7's rehearsal). `PERF_KILL_GRACE_S` (default 10) is how many seconds a group gets after TERM before
  it is sent KILL.
- Ctrl-C, or a TERM, ends the run at once: the drive or trace in progress is stopped with its process group, then the
  app. During the tour and search60, Ctrl-C reaches them as well, and a TERM sent to the script alone ends the run once
  the one in progress has ended.
- It carries on past a failed step (a suite, a trace, the cold start, the tour or search60), lists each step's result at
  the end, and exits 1 when any failed.
- It needs `perl` on the host, which starts each step in a process group of its own, and `python3` or `perl` for the
  clock.

The suites run only through `flutter drive`. Each one's first statement installs `PerfBinding`, and `flutter test -d`
installs the plain integration binding before a test's `main` runs.

## The rail hold with a real remote

```bash
flutter run --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview -d <serial>
```

Hold Right on a rail for 5 s with the performance overlay on: press `P` in that terminal, or turn it on in DevTools. The
suite's hold is synthetic, and `adb shell input keyevent` is too slow for 50 ms repeats
(`docs/superpowers/redesign/audit/perf-02-lists-rebuilds-focus.md:492`), so this is the hold as a remote sends it.

## Idle on a plain profile build

- The suites count frame requests, because the test binding draws every vsync.
- Request counts cannot see redraws that the engine schedules itself: a `Texture`'s new frame (video), and platform
  views. These call the engine's `ScheduleFrame` directly, never `SchedulerBinding.scheduleFrame`, so a playing video
  reads 0 requests. This step is the cover for them (1J-2's review).
- On the device, run `flutter run --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview -d <serial>`, open
  each tab, and leave it 30 s.
- The performance overlay shows no new frame, or Perfetto shows the app's main thread and `1.raster` near idle
  (`docs/superpowers/redesign/audit/perf-01-animations-effects.md:602-614`). On Android the platform and UI threads
  are merged, so Dart runs on the main thread, which a Perfetto system trace and `top` show by its OS name, the
  package's last 15 characters, `ystream.preview`, with the pid as its thread id. A Dart VM timeline, as the UI
  isolate's traced run writes, shows the same thread as `1.ui`: the engine gives the VM that label and leaves the OS
  name as it is (`runtime/dart_isolate.cc:621-662` in the engine).
  `adb shell top -H -p $(adb shell pidof dev.akash.skystream.preview)` shows the same two threads near 0 %.

## Memory

The memory verdict is a tour of the app's own profile build, walked by hand, in a folder of its own. Each of
`run_android.sh`'s drives builds its suite's test APK at the app's path, so build and install the app again first. Then
start it on the device, and walk the tour:

```bash
flutter build apk --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
adb install -r build/app/outputs/flutter-apk/app-preview-profile.apk
bash tool/perf/memory_tour.sh --serial <serial> --manual --steps "home search explore library settings home" \
  --out build/perf-manual/memory_tour.json
```

- The 220 MB budget is judged by this tour: `--manual` on a plain profile build, with no test code in it (1J Ruling
  F21). The script asks for each step in turn (`Now open search, then press Enter`): open it with the remote, press
  Enter in the terminal, and it samples the step 1.5 s later.
- `--steps` names Phase 1's tour: the five tabs, then Home again. Without it the script asks for spec §7's whole tour:
  the five tabs, five title pages (`title-1` to `title-5`) and a search's results (`search-results`). Phases 3 and 4
  add the title pages and the search, and from then on the tour is that default, with no `--steps`.
- Run alone, the tour writes a new `run.json` beside its out file before it samples anything, which makes every older
  file there stale, and it deletes the `meminfo-*.txt` there. So it refuses a folder that holds any other file. In
  `build/perf/` those would be the suites' results and the start-up traces, so the tour has `build/perf-manual/`,
  which `run_android.sh` doesn't clear either. Judge it by itself (see Judging).
- Run it in the foreground. A script started with `&` from a non-interactive shell inherits SIGINT as ignored, and bash
  can't trap it, so stop such a run with TERM.
- Without `--manual` it needs `perl` on the host, which starts its drive in a process group of its own, and run alone
  it needs `python3` or `perl` for the clock of its `run.json`.
- It saves each raw dump (`meminfo-<step>.txt`) beside the out file, and it force-stops the app at the end, `--manual`
  included.
- Without `--manual`, it drives the tour suite, `integration_test/perf/memory_tour_test.dart`, which carries
  flutter_test and integration_test in its APK, so its peak is an upper bound of the app's. `run_android.sh` runs it
  that way, last. Run alone, give it an `--out` of its own too.
  - Its 1,320 s deadline starts with the drive, so it includes the profile build and install, and the tour test allows
    itself 12 minutes of it (2I-1). A cold standalone tour may need `--deadline-s`. On a slow device,
    `MEMORY_TOUR_DONE_GRACE_S` (default 60) gives the drive longer to end after `done`.
  - Once the tabs are done, the last of the steps the budget counts, the tour test prints `PERF_TOUR budget=done`,
    before the developer page. From then on the script keeps the three peaks whatever ends the tour, so long as every
    budgeted sample could be read. That covers an uncaught async error raised in a later step, which ends the test at
    once, and the drive with it, before `done` (Ruling 2J-61). The tour still fails then, with exit 1. A drive that
    ends before `budget=done` leaves the peaks out. A step line after it is never budgeted, whatever it says: a process
    that restarted runs the tour test from the top, and its new `home` must not reach the peaks.
- **`--target integration_test/perf/memory_<name>_test.dart`** drives that memory suite in place of the tour suite (plan
  3B, Ruling 3B-26), with the tour's drive: a profile build of the preview flavor, with `--no-dds` and
  `--keep-app-running`, and the app force-stopped at the end. It samples the suite's `PERF_TOUR step=<name>` lines the
  same way, a dump 1.5 s after each, kept raw as `meminfo-<step>.txt` beside the out file, and fails the run as it fails
  the tour: a kill, a lost process, a failed drive, or a sample it can't read. Run it alone, into a folder of its own:

  ```bash
  bash tool/perf/memory_tour.sh --serial <serial> --target integration_test/perf/memory_<name>_test.dart \
    --out build/perf-<name>/memory_<name>.memory_tour.json
  ```

  The out file keeps the suite's own name, as the default does (below), so that no folder of a suite's holds a
  `memory_tour.json` that `compare.dart` would read as the tour's (Ruling 3B-64).

  - The file must be an existing `integration_test/perf/memory_*_test.dart`, named from the repository root, whose name
    keeps to letters, digits and `_`, and which is no link. Anything else is refused with exit 2 before the device is
    called, and so is `--target` with `--manual`, which has no drive.
  - Without `--out`, it writes `build/perf/memory_<name>.memory_tour.json`, a name of its own: it never replaces the
    tour's `build/perf/memory_tour.json`, and `compare.dart`, which reads that file by its name, never reads it as the
    tour's. The folder rule above still holds, so a `build/perf/` that holds the tour's result is refused.
  - The tour is the one memory suite a budget judges, the 220 MB of spec §7. No budget judges the others, so their step
    lines all say `budget=no`, and their files have no peaks: such a suite passes without them, where the tour fails.
  - `run_android.sh` runs none of the others: of the memory suites it takes only the tour.
- **The budget covers spec §7's tour only:** every tab, five title pages and a search. The drive's tour also samples
  steps outside it, and none of their samples counts toward `peakPssKb`: three that carry 1F's memory checks (D15 and
  D16, Carried checks), and four over 2J's plain screens. Each step in `memory_tour.json` says whether it did, as
  `budgeted`.
  - The developer page and the player say `budget=no` on their step line. The player's sample comes 3 s after it has
    asked for its silent WAV, so it is playing.
  - The background step samples `background` after Home, then trims the app with TRIM_MEMORY_COMPLETE. The trim is
    sent again every 0.5 s while the system refuses it, as it does while the app is still a foreground process, and is
    given up only after at least 10 s. `trimmed` is sampled once the app has reported it (`PERF_TOUR pressure=critical`
    after the send the system took, waited for at least 10 s more). A trim never taken, or never reported, fails the
    tour: no untrimmed sample is saved as `trimmed`.
  - `compare.dart` reports the four as `memory.tour_devpage_pss_mb`, `memory.tour_player_pss_mb`,
    `memory.tour_background_pss_mb` and `memory.tour_trimmed_pss_mb`, with no budget, and `android.txt` requires them.
  - 2J's plain screens come between the developer page and the player, each with `budget=no`: `extensions`, Settings >
    Extensions; `search-template`, a search that SkyStream's own template answers; `title-template`, the page of its
    first result; and `play-template`, that title's first episode played from its page's sources, as the sources
    panel's pick plays it, sampled 3 s after the player has asked for the silent WAV (2I-1). Its line also carries
    `v2js=gone` (Ruling 2I-12): v2's JS worker, which the field once said whether the play built, went with v2's
    engine in plan 2I. The script reads the line's name and `budget=no`, and leaves the rest alone. So the player's, the
    background's and the trimmed samples hold a loaded JS plugin, a search's state and what the play kept. The tour
    installs the template through its catalog from a test server in the test's process, and takes it off the app once
    it is done. A step of them that fails is printed as a `PERF_FAILED` line, and the tour carries on to the player and
    the background, then fails after `done`: the tour exits 1, and its file keeps the peak (Ruling 2J-57).
    `compare.dart` reports the four as `memory.tour_extensions_pss_mb`, `memory.tour_search_template_pss_mb`,
    `memory.tour_title_template_pss_mb` and `memory.tour_play_template_pss_mb`, with no budget, and no `require/` list
    names them: they are a rehearsal for a phase's perf-log entry.
- **PSS leaves out swap.** On a device with zram, PSS does not count what is swapped out, so `memory_tour.json` also
  holds `swapPssPeakKb` and `pssSwapPeakKb`, the largest swap PSS and PSS plus swap PSS over the budgeted steps
  (`memory.tour_swap_pss_peak_mb` and `memory.tour_pss_swap_peak_mb`, reported). Television_4K at 1 GB swapped
  30–78 MB of the app a step. On a zram stick at 1J-8 the owner weighs the PSS-plus-swap reading: whether the budget
  means PSS alone is a question for the spec.

### search60

Spec §7's search budget: with 60 extensions installed, a search's PSS peaks within 280 MB on TV-low
(`memory.search60_pss_peak_mb`), and a second identical search adds at most 10 MB (`memory.search60_repeat_growth_mb`).
`search60.sh` drives `integration_test/perf/search60_test.dart`, which installs D5's mix of 60 through their catalogs
and searches `game` twice on the Search tab, and it samples the app's memory between the markers each search prints
(plan 2K, Rulings 2K-9 to 2K-11). Run it alone on the TV emulator from a fresh boot, with search60 first (Ruling
2I-49), into a folder of its own:

```bash
bash tool/perf/search60.sh --serial SERIAL --set build/compat --out build/perf-search60/search60.json
```

- **Its two mixes.** With `--set`, the fetched compatibility set's folder (`tool/compat/fetch.dart`), CloudStream's 20
  are the five pinned real plugins and 15 copies of the fixture: the pinned mix. Without it, as in `run_android.sh` and
  CI's perf run, which never fetch, they are 20 copies: the offline mix. `search60.json`'s `mix` says which. A
  verdict needs `pinned`. An `offline` mix after `--set` means one of the five isn't `pinned` or `rebuilt`: a
  `SEARCH60_NOTE` line says why, and the file keeps it in `notes`. Re-pin and fetch, then boot again (Ruling 2K-30,
  M16).
- **TMDB's section** (plan 3G, Ruling 3G-23). Nuvio's 5 scrapers now bring one section of their own, "TMDB", searched
  over TMDB's stand-in (`TmdbStandIn`) with a made-up key, which the suite starts in its own process and puts the app's
  TMDB client on through `tmdbClientOverrideOf` (`support/tmdb_override.dart`), its posters on the poster server's TMDB
  route. It is a 61st section, which D5's 60 never had: the view's readiness waits for Nuvio's entry, and the suite
  measures with 61 sections or more, TMDB's among them, so the mix line says `sections=94` offline, and 84 plus the
  five's own pinned. The search waits until it has settled, no section still searching (Task 3G-7). No drive passes a
  `TMDB_API_KEY` define, neither the synthetic run nor the compat set's (`--set build/compat`), so a keyed build's real
  key never reaches a run. The stand-in's titles all start "Stand-in" and hold no `game`, so the suite starts it finding
  its whole catalogue for any search (`searchFindsAll`, as `Search60Mix.tmdbFindsAll` sets it; Ruling 3G-110): the
  section answers `game` with TMDB's first page of 20, its posters from `PosterServer.tmdbImages`, as TMDB's search
  finds a page, which may add a few MB to the peak. The budgets stand as they are, ≤ 280 and ≤ 10 on `tv_low`, read
  beside 3B's 258.5 MB: a peak past 280 is a finding for the owner. **The round reads TMDB's section answered before it
  counts the peak:** each search's result reads `tmdb=results` with `tmdbHits` above 0, 20 for its page (Ruling 3G-124).
  A section that failed, found nothing or is absent brought none of its posters to the peak, so that run's peak is no
  verdict until the stand-in answers.
- **Its history row.** Since plan 3G each search writes one history row (Task 3G-7, M9), so the first search writes
  `game`'s, and the second folds it to the store's front: nothing grows. It is a known change, not a regression.
  Search's memory check's submit writes one row the same way.
- **An upper bound.** Its APK carries flutter_test and integration_test, as the driven tour's does, so its peak is an
  upper bound of the app's. An AVD's PSS also holds the emulator's graphics buffers (The emulator isn't a budget
  device). The spec's TV-low stick isn't available, so the TV-low figures come from Television_4K at its 2 GB and at
  1.5 GB (`-memory 1536`), booted `-no-snapshot`, as a recorded deviation (Ruling 2K-13).
- **A fresh app.** The suite refuses an app that still holds extension rows, as a run stopped by the suite's own
  20-minute timeout leaves them. So when the preview app is installed, the script clears it with `pm clear` before its
  drive, and says so. **That wipes the preview app's data on the device**, and never another package's.
- **Its servers.** It serves the CloudStream fixture's folder on 127.0.0.1, and with `--set` the set's beside it, each
  on a free port the system picks, so two runs on one Mac never meet, and stops both at its end. The drive reaches them
  at `10.0.2.2`, an Android emulator's address for the host, so the run is an emulator's. When a server can't start, the
  script refuses before it calls the device at all, so the preview app keeps its data then.
- **The sampler.** Between a search's `start` and `end` it saves `dumpsys meminfo` back to back, each dump starting at
  least 2 s after the last began, as `meminfo-search60-<n>-<k>.txt`, and checks the pid after each. Each dump first
  writes a mark, `SEARCH60_DUMP <n>-<k>` under the tag `search60`, into the device's log, and the device's own log
  order settles it. A dump whose mark the search's end precedes began after the end: it is no sample of either search
  (Review Focus 4). Any other is the search's sample, the end during it or after it, so the dump nearest the search's
  height, which comes at its end, counts (Ruling 2K-51). A dump waits for a log read that holds its mark, and a read
  that fails settles nothing. A dropped dump keeps its raw file, and `search60.json` lists it under its search's
  `dropped`, with its figures and why.
- **Its file.** `search60.json` holds every sample with its time, each search's peak and the Java heap at that peak,
  the CloudStream engine's own heap at the search's end (`engine`), the kills and the pid's fate. Each search's
  `SEARCH60_RESULT` line, `search=<n> sections=<total> failed=<f> cloudstreamFailed=<c> tmdb=<status> tmdbHits=<h>
  maxGapMs=<ms>`, is its `result`, each field null when the line lacks it or holds it malformed:
  - `sections`, the done view's sections; `failed`, how many of them failed, of any system; and `cloudstreamFailed`,
    how many of those are CloudStream's. The pinned mix always has a failed CloudStream section, since Invidious's
    default instance is down, and a failed section fails nothing;
  - `tmdb`, TMDB's section's status, `results`, `cutShort`, `none` or `failed`, or `absent` when the search had no
    TMDB section, and `tmdbHits`, the titles it holds (Ruling 3G-124): the round reads them before it counts the peak
    (TMDB's section, above);
  - `maxGapMs`, the largest gap of the app's UI isolate between the search's `start` and its `end`, in milliseconds,
    from sky_test's `MaxGapProbe` (Ruling 3G-124). The probe runs only inside that window, the one the sampler reads,
    so the gap and the samples see the same work. It has no budget: it says whether a search of 60 holds the UI
    isolate, the chips band of 60 built at once among what it does, for 3I to weigh.

  `compare.dart` reads none of `result`. It reads the two budgeted figures, and reports the Java heap apart, with no
  budget: the CloudStream engine runs in the app's ART heap (Ruling 2K-12), and spec §7 judges the growth net of it
  (Ruling 2K-64).
  - `memory.search60_repeat_growth_mb` is net of the Java heap when both searches give their heap at the peak:
    `(second PSS − second heap) − (first PSS − first heap)`. When either doesn't, it is the whole PSS's growth, as it
    was read before.
  - `memory.search60_java_heap_mb` is the Java heap at the first peak.
  - `memory.search60_java_heap_growth_mb`, the second search's heap less the first's, is there only when both searches
    give theirs.
- **Its folder.** Run alone, it writes a new `run.json` beside its file, so it refuses a folder that holds anything but
  `run.json`, its file, its `.partial` and its dumps. Under `run_android.sh` it shares `build/perf/`, and deletes only
  its own `meminfo-search60-*.txt`, never the tour's `meminfo-*.txt`.
- **Its deadline**, `--deadline-s`, starts with the drive, so it counts the build and install: 2,400 s by default, the
  suite's 20-minute timeout and 20 minutes more for a cold runner's build and install. The first measured run set it,
  with `perf.yml`'s two timeouts: on Television_4K its drives took 96 and 101 s, and 184 s with an incremental build
  (Ruling 2K-54).
- The `SEARCH60_UNDO` lines, what the suite's clean-up couldn't take back, are said, and fail nothing by themselves. It
  needs `python3` for its servers and `perl` on the host. Judge its folder by itself (see Judging).

### The memory suites

Nine memory suites besides the tour sample PSS, each driven by `memory_tour.sh --target` (Memory): for plan 3B's checks
(Rulings 3B-24 and 3B-25), the calibration, `memory_calibration_test.dart`, and the trim's proof,
`memory_trim_test.dart`; for plan 3E's, Home's memory check, `memory_home_test.dart` (Ruling 3E-20); for plan 3G's,
Search's memory check, `memory_search_test.dart` (Ruling 3G-24); for plan 3F's, Explore's memory check,
`memory_explore_test.dart` (Ruling 3F-26); for plan 3S's, that of Explore's Stremio page,
`memory_explore_stremio_test.dart` (Task 3S-13); for plan 4B's, five title pages over each other,
`memory_titles_test.dart` (its §6); for plan 5A's, Library's, `memory_library_test.dart`; and for plan 6C's, the
extension shelf's, `memory_shelf_test.dart` (task 6C-4). Each prints the tour's lines: `PERF_TOUR step=<name> budget=no`
once the app is idle on a step, then a 6 s dwell, inside which the step's sample falls, 1.5 s after the line, and at its
end `PERF_TOUR budget=done` and `PERF_TOUR done`. No budget judges them, so their files have no peaks. Each passes or
fails on its drive, its kills, its process and its samples, and on its own expects, which it checks once
`PERF_TOUR done` is out, so that every sample is taken whatever they find.
`run_android.sh` runs none of them.

Run each alone, on a fresh boot of the TV emulator with the run first, into a folder of its own. At 1080p each goes
under the wrapper (At 1080p):

```bash
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_calibration_test.dart \
  --out build/perf-calibration-1080/memory_calibration.memory_tour.json
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_trim_test.dart --out build/perf-trim-1080/memory_trim.memory_tour.json
cp build/perf/trim.perf.json build/perf-trim-1080/
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_home_test.dart --out build/perf-home-1080/memory_home.memory_tour.json
cp build/perf/memhome.perf.json build/perf-home-1080/
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_search_test.dart --out build/perf-search-1080/memory_search.memory_tour.json
cp build/perf/memsearch.perf.json build/perf-search-1080/
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_explore_test.dart --out build/perf-explore-1080/memory_explore.memory_tour.json
cp build/perf/memexplore.perf.json build/perf-explore-1080/
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_explore_stremio_test.dart \
  --out build/perf-stremio-1080/memory_explore_stremio.memory_tour.json
cp build/perf/memstremio.perf.json build/perf-stremio-1080/
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_titles_test.dart --out build/perf-titles-1080/memory_titles.memory_tour.json
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_library_test.dart --out build/perf-library-1080/memory_library.memory_tour.json
cp build/perf/memlibrary.perf.json build/perf-library-1080/
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --target integration_test/perf/memory_shelf_test.dart --out build/perf-shelf-1080/memory_shelf.memory_tour.json
cp build/perf/extshelf.perf.json build/perf-shelf-1080/
```

- Each line is a run of its own, on a boot of its own. The drive is the tour's: a profile build of the preview flavor,
  with `--no-dds` and `--keep-app-running`, and the app force-stopped at its end.
- **What a suite reports** goes where every suite's does: the driver writes it to `build/perf/`, as `memcal.perf.json`,
  `trim.perf.json`, `memhome.perf.json`, `memsearch.perf.json`, `memexplore.perf.json`, `memstremio.perf.json`,
  `memlibrary.perf.json` or `extshelf.perf.json`, whatever `--out` says, and the suite's next run replaces it. Copy it
  beside the run's samples before the next run, as the lines above do from the trim's on (Ruling 3B-65). The drive's
  output holds its `PERF` line too.
- **The calibration** says whether the emulator's PSS counts the images the app decodes, which rule 13's checks read
  (OV3 D7, "The calibration"). It sets the image cache to 96 MiB first, so that nothing the screen decodes is evicted,
  and samples three steps of the kit's hero-and-rails screen (The suites):
  1. `bare`: the kit's TV shell over an empty home;
  2. `art`: the screen with a hero of two slides over its 20 posters, once the hero's first change has settled and
     Right has been held to the last card, then 2 s at rest, so that the backdrops' 4,096 px sources are gone (Ruling
     3C-39). A two-slide hero precaches nothing (Ruling 3C-29), so no evicted precache's decode, untracked until it
     lands, can skew the reading;
  3. `freed`: the empty home again, then `ArtworkMemoryPolicy.trimUnshown()` and 2 s at rest.

  At `art` it reports `memcal.decoded_mb`, the bytes of the latest decode of each URL, made as
  `decode_hero_rails.decoded_mb` is, `memcal.cache_mb`, the bytes the image cache holds, and `memcal.live_images`, the
  images it tracks as live. It fails unless the decode audit saw all 22 pictures.
  - **Reading it:** take each step's TOTAL PSS from its `meminfo-<step>.txt`. PSS counts the decodes when `art − bare`
    and `art − freed` are both at least 80 % of `decoded_mb`, and misses them when both are under 20 %. Between, run it
    again; still between, it reads as missing, and rule 13 adds the suites' decoded bytes to the PSS each check reads.
  - Run it at 1080p, then at 4K for a delta four times larger, unjudged: the same command with no wrapper, on a fresh
    boot, into a folder of its own, such as `build/perf-calibration-4k/`.
- **The trim's proof** shows the tab switch's trim on the real app (Ruling 3B-20): D7's tab with known decodes, a switch
  away, and a reading. Home, Explore and Library have no art of their own yet, so it starts the app through `startApp`
  with one more root override: `gridSourceProvider` gives every grid `PerfGridSource`, the 40 posters of the test's
  `PosterServer` on one page, which come through the app's own artwork client. Four steps:
  1. `home`: Home chosen, at rest;
  2. `grid`: the grid page pushed on Home (`openGrid`), Down held through every row and Up back, then idle;
  3. `library`: Library chosen, then idle;
  4. `home-again`: Home chosen again, its stack and its grid page built again, the posters read from disk.

  It reports `trim.grid_cache_mb` and `trim.grid_live`, the bytes the image cache holds and the images it tracks as
  live at `grid`, and `trim.after_cache_mb` and `trim.after_live`, the same at `library`. It fails unless the grid's
  two are above 0 and all 40 posters came from the server, so that a run whose posters never loaded cannot pass, and
  unless both after figures are 0: the old tab's decodes left the cache with the switch. Read PSS at `grid` against
  `library` beside them.
- **Home's memory check** (Ruling 3E-20; rule 13) reads Home's share of D7 on the real app, over `HomeSteps`' package
  (The suites): 12 sections of 20 titles under a hero of 7 backdrops. Since plan 3H (Rulings 3H-15 and 3H-16) it reads
  the synced row's share too, over `SyncedSteps` (The suites), signed out until `home` is sampled, so that neither the
  base nor 3E's step holds the row. Six steps:
  1. `bare`: no sooner than 60 s after the start, so that the first Home's start-up mapping is reclaimed from every step
     (D7); the package installed and its runtime warmed by one home, nothing chosen, signed out, no row;
  2. `home`: the package chosen and its feed loaded, at rest, signed out, 3E's step as it was: the hero's art focused,
     so the hero is paused with one backdrop;
  3. `home-synced`: signed in (`signIn`), and the synced row shown (`untilShown`), at rest, the hero's art focused as at
     `home`;
  4. `home-rotating`: row 1's first card focused, the synced row's, `home-synced.0`, so the hero rotates, once a change
     has settled, so the next backdrop waits in the cache;
  5. `home-walked`: the synced row walked first, Right 6 cards and back; then each provider row entered, Right 6 cards
     and back, then Down to the next; then Up to the synced row's first card; idle;
  6. `library`: Library chosen, idle.

  At each it reports `memhome.<step>_decoded_mb`, the bytes decoded and held, shown or cached, each image once: the
  image cache's own bytes, and each image live but no longer held by the cache at its latest decode's size in the decode
  audit, found through the key and label of each load (`CountingImageCache.labelsByKey`); beside it
  `memhome.<step>_cache_mb`, the cache's own bytes; `memhome.<step>_kept_mb`, the bytes of the images the cache keeps
  that are no longer live, each at its latest decode's size, which nothing on screen shows (Ruling 3H-43); and
  `memhome.<step>_live`, the step's name with underscores in the key (`home_walked`, `home_synced`). It fails unless
  `library`'s cache and live are 0, the trim, and `home-walked`'s cache is above 0, a walk that decoded.
  - **Reading it is the controller's**, at the exit (Ruling 3H-16): at 1080p on the TV emulator, two runs, each on a
    fresh boot with the run first and from a fresh install (M19), each step's TOTAL PSS from its `meminfo-<step>.txt`,
    plus its `decoded_mb`:
    - `home`, signed out, within `bare` + 2 + 13 MB: 3E's line, the resident row and 3E's share of Home's 14, read again
      on 3H's tree;
    - `home-synced` within `bare` + 2 + 14 MB: the resident row and Home's share, 3E's 13 and 3H's 1; and **3H's
      share**, `home-synced` less `home`, less the growth of `kept_mb` between them (Ruling 3H-43), a difference inside
      one run, free of the emulator's ±3 to 5 MB between boots, read against D7's 1 MB. On TV-low the row's landing
      lets the first provider rail go (Ruling 3H-21), but its posters stay in the image cache, kept for a scroll back
      (1F Ruling 18), and the row's posters are decoded beside them: `home-synced`'s `decoded_mb` holds both, the
      rail's posters still counted (about 2.3 MB, the final review's estimate, unmeasured until the round), and
      `kept_mb` grows by them. A person signed in never holds them: their hint reserves the slot from Home's first
      showing, so the first provider rail is never built;
    - `home-rotating` within `bare` + 2 + 14 + 8.3;
    - `home-walked` within 220 MB, spec §7's tour budget, the binding line; and within `library` + 2 + 14 + 16, the
      cache's cap when walked on TV-low since lever 2 (`kTvLowImageCacheMb`), a loose line, since it counts the shown
      images twice;
    - `library` read beside 3E's finding, 9.4 to 15.0 MB above `bare` (Ruling 3E-72): a reading past that range is a
      finding of 3H's, one within it 3I's still; and within 5 MB of `bare`'s PSS, the next step back at its base;
    - **judged as Ruling 3E-72 judges:** met when one run is within every line and the two runs' mean within each, the
      other run's excesses inside the emulator's spread; 3H's share on the two runs' mean.
  - **Over a line,** D7's levers 1 and 2 being pulled already and lever 1 now holding with the row, Ruling 3E-24's last
    rung stands: a finding the exit records for the owner, with the readings, beside D7's levers 3 and 4, the owner's
    and spec §7's (N4). Since 3H's share is read inside one run, a share past 1 MB is 3H's own excess, named in that
    finding. A `home-synced` less `home` past 1 MB has these likeliest causes, in order (N4): the kept posters, which
    the growth of `kept_mb` reads and the share takes out; then the stand-ins answering inside the app's process,
    Trakt's, TMDB's and the poster server, which no person's app holds; then the TMDB answers' parse, whose fix, a
    poster read without `details`' appended images (`append_to_response: external_ids,images`, sky_data's
    `tmdb_client.dart:266`), costs sharing 3K's stored answer.
- **Search's memory check** (Ruling 3G-24, its steps as Ruling 3G-103 amends them; rule 13) reads Search's share of D7
  on the real app, over `SearchSteps` (`support/search_steps.dart`): five synthetic SkyStream packages of one provider
  each and a Stremio add-on, each with a run of posters of its own on a `PosterServer` of 105, so that no two of their
  cards share a poster (Ruling 3G-109, as Ruling 3G-111 amends it), and two Nuvio scrapers, whose one entry is TMDB's
  section, searched over TMDB's stand-in with a made-up key through `tmdbClientOverrideOf`, its posters on the poster
  server's TMDB route. All of them are served from the suite's own process on the loopback, and put on the app by
  `startApp`'s overrides. It checks first that the extension state is fresh, so the set's seven entries are Search's
  alone, and takes the set and the history rows its steps wrote off the app in a `finally`. `SearchSteps`' own steps
  print the step lines, each once the app is idle on it, and the suite the last two. Five steps:
  1. `bare`: no sooner than 60 s after the start, as Home's `bare`; the set installed and each package's runtime warmed
     by one search from Search's sources, nothing of Search built: the shell at rest on Home;
  2. `search-rest`: 10 made-up recents written through the store (`searchHistoryProvider`), Search shown, then the text
     typed and its suggestions in, past `kSearchSuggestionDelay`, with no submit. On a TV, `stand`, lower-cased, is
     typed through U3's letter grid with the D-pad, as a person types it there (plan 3T, Ruling 3T-16): focus on the
     field, Down onto the grid's `a`, then each key's presses and its OK (sky_test's `letterGridPresses`). Off a TV,
     `Stand` is typed in place, as Ruling 3G-103(1) chose. The panel shows the recents that match, its full four, since
     four of the ten hold "stand", then the stand-in's suggestions, on a TV in the results column beside the grid; the
     step waits for the panel's text to be what it typed. The panel shows ten recents only with the field empty, so the
     typed state is the one that holds every source Search keeps at rest;
  3. `search-results`: `Stand-in` submitted and settled, every section with results, TMDB's among them, and the list
     built: about three sections in view, 2K's `search-template`'s shape;
  4. `search-walked`: shaped as `home-walked`: from the first section's first card, each section entered, Right 6 cards
     and back, then Down to the next, a section of fewer than 7 cards, the add-on's 5, walked to its end tile and back;
     then Up to the first section's first card; idle. On TV-low, Down or Up into a section the list hasn't built jumps
     the list there (Task 3G-15b). Each press is sky_test's `press`, its frames pumped until focus lands, never a
     wall-clock sleep (Ruling 3G-103(2));
  5. `library`: Library chosen, idle.

  At each it reports `memsearch.<step>_decoded_mb`, `_cache_mb`, `_kept_mb` and `_live`, as Home's check reports them
  (`heldImagesOf`), and `memsearch.<step>_search_kept_kb`, what Search's holder keeps, read without asking it anything
  (`searchResultsBytesOf`, Ruling 3G-7's return), 0 while nothing has built it; the step's name with underscores in the
  key (`search_rest`, `search_walked`). It fails unless `library`'s cache and live are 0, the trim, and
  `search-walked`'s cache is above 0, a walk that decoded.
  - **Reading it is the controller's** (Ruling 3G-24): at 1080p on the TV emulator, the TV-low class, two runs, each on
    a fresh boot with the run first and from a fresh install, each step's TOTAL PSS from its `meminfo-<step>.txt` plus
    its `decoded_mb`, judged against the same run's `bare`, on the two runs' mean, as Ruling 3E-72 did, with the
    absolute figure read beside it (3B's 1080p base: search 199.9 MB, `search-template` 186.1 MB):
    - `search-rest` within `bare` + 5 MB: D7's 2 resident and 3 for Search at rest;
    - `search-results` within `bare` + 8 MB: 2, and 6 with results;
    - `search-walked` within `bare` + 24 MB: 2, 6 and TV-low's 16 MiB cap (`kTvLowImageCacheMb`);
      - **the walk overfills the cap** (Ruling 3G-109, as Ruling 3G-111 amends it): one TV poster decodes to 224×336 px
        at DPR 2, 0.287 MiB, and 55 fill the 16 MiB cap; a Right-6 walk builds about 13 cards a rail; five packages give
        about 83 distinct posters, about 23.8 MiB, some 1.5 times the cap: the five's 13 each, the add-on's 5 and TMDB's
        13, no two sharing a poster. Shared posters couldn't fill the cap, and the line would pass by construction;
    - `library` within `bare` + 5 MB, read beside 3E's 9.4 to 15.0 MB and 3H's 13.77 to 18.16 MB above `bare`: a finding
      only if it goes past them.

    A boot's own `bare`, 184.0 to 189.3 MB in 3E's and 3H's runs, so shifts no line. A line still over is Ruling
    3E-24's last rung: a finding for the owner, with the readings, beside D7's levers 3 and 4.
  - **Its history row.** Since plan 3G each search writes one history row (Task 3G-7, M9): `search-results`' submit
    writes `Stand-in`'s at the store's front, and the `finally` takes it off with the ten recents, so nothing grows. It
    is a known change, not a regression.
- **Explore's memory check** (Ruling 3F-26, its waits as Ruling 3F-33's I4 has them; rule 13) reads Explore's share of
  D7 on the real app, over `ExploreSteps` (Explore's suites, The suites): TMDB's stand-in, of 60 films and 30 series,
  a poster server of 105 posters and 8 backdrops, and AniList's stand-in, of 120 titles, all on the loopback and put on
  the app by `startApp`'s overrides. Lever 1 is on from the start (Rulings 3F-18 and 3F-19): on TV-low the page builds
  no row past its view. The suite prints its own step lines, as Home's does. Five steps:
  1. `bare`: no sooner than 60 s after the start, as Home's `bare`; the shell at rest on Home, nothing of Explore built;
  2. `explore-rest`: Explore chosen by its tab, in TMDB mode, which the suite checks first; row 1 shown, and row 2
     where the page builds it, with their posters; the hero on a slide with its backdrop and logo; focus on row 1's
     first card, `explore-tmdb.0.0`, one Down from a TV's first focus, the hero; idle. Nothing is landed before it;
  3. `explore-walked`: TMDB mode's rows landed by `ExploreSteps.landRows` first, so no press waits on an answer; then
     from row 1's first card, each of the eight rows entered on its first card, Right 6 cards and back, then Down to
     the next; then Up, row by row, to row 1's first card; idle. On TV-low a Down into a row the page hasn't built
     jumps the page there (Ruling 3F-19). Each press is sky_test's `press`, its frames pumped until focus lands,
     never a wall-clock sleep;
  4. `explore-anime`: Anime mode chosen as on a TV: Up to the hero's art, Up to the header's Search, Left to the
     source, OK, which opens its picker, Down to Anime, OK; row 1 shown, and row 2 where the page builds it, with
     their covers; the hero on a slide; idle;
  5. `library`: Library chosen, idle.

  The walk and the way to Anime mode, each press with its stop, are records of `support/explore_walk.dart`
  (`exploreWalk`, `exploreToAnime`), which import nothing, so `explore_tv_test.dart` makes the same presses on TV-low
  and pins each stop. At each step it reports `memexplore.<step>_decoded_mb`, `_cache_mb`, `_kept_mb` and `_live`, as
  Home's check reports them (`heldImagesOf`), and `memexplore.<step>_explore_kept_kb`, what Explore's feed keeps of
  its titles (`exploreFeedBytesOf`), read without asking anything: the state a weak listen of the feed last heard,
  which neither builds the feed nor keeps it active, so `bare`'s is 0; the step's name with underscores in the key
  (`explore_rest`, `explore_walked`). It fails unless `library`'s cache and live are 0, the trim. Its walk and its
  way to Anime mode are a TV's: it runs on the TV-low emulator alone.
  - **Reading it is the controller's** (Ruling 3F-26): at 1080p on the TV emulator, the TV-low class, two runs, each
    on a fresh boot with the run first and from a fresh install, each step's TOTAL PSS from its `meminfo-<step>.txt`
    plus its `decoded_mb`, against the same run's `bare`, on the two runs' mean, with the absolute figure read beside
    it (3B's 1080p base: Explore 180.8 MB, walked 219.8 MB with a 24 MB cap, OV3:247-252):
    - `explore-rest` within `bare` + 23.3 MB: D7's 2 resident, 13 for Explore and 8.3 of cache;
    - `explore-walked` and `explore-anime` within `bare` + 31 MB: 2, 13 and TV-low's 16 MiB cap
      (`kTvLowImageCacheMb`). At `explore-anime` the feed holds TMDB's walked rows and Anime's too: the second mode's
      share fits inside `exploreFeedBytesOf`'s 256 KiB, which bounds both modes full, and its covers inside the cap,
      so the line is `explore-walked`'s (Ruling 3F-33, M12);
    - `library` within `bare` + 5 MB, read beside 3E's 9.4 to 15.0, 3H's 13.77 to 18.16 and 3T's 19.60 MB above
      `bare`: a finding only past them.
  - **The memory tour is unchanged:** its Explore step shows Explore's no-key state, with no override, which asks
    nothing. Its content steps are 3I's.
- **The memory check of Explore's Stremio page** (plan 3S, Task 3S-13; rule 13) is Explore's own, over two made-up
  add-ons (`support/explore_addons.dart`) with eight catalogs, a row each, two of them of wide pictures. It has four
  steps, on the TV-low emulator alone:
  1. `bare`: as Explore's, with both add-ons served and Explore's mode set to Stremio, nothing of Explore built;
  2. `stremio-rest`: Explore chosen by its tab; row 1 and each row built shown, the hero on a slide, focus on row 1's
     first card; idle;
  3. `stremio-walked`: as `explore-walked`, but each row is waited for as it is entered: a catalog's row asks only once
     the page rests on it;
  4. `library`: Library chosen, idle.

  At each it reports `memstremio.<step>_decoded_mb`, `_cache_mb`, `_kept_mb` and `_live`. It fails unless
  `stremio-rest` holds pictures and `library`'s cache and live are 0. It is read as Explore's is, against its own `bare`: `stremio-rest` within `bare` + 23.3 MB,
  `stremio-walked` within `bare` + 31 MB, `library` within `bare` + 5 MB, each beside the same step of
  `memory_explore_test` in the same round.
- **The title pages' memory check** (plan 4B, §6), `memory_titles_test.dart`, over `TitleSteps`: five pages lying on
  each other, each a series of 1,200 episodes with a backdrop and a poster of its own. Seven steps: `titles-home`, before
  any page; `title-1` to `title-5`, each opened over the one before; and `titles-closed`, Back having closed all five.
  Spec §7 holds a TV-low's app to 220 MB after every tab and five title pages: read each step's TOTAL PSS plus its
  `decoded_mb`, as Explore's, and above all what a page more adds, since a page that is covered lets its pictures go.
  With the PNG backdrops of 29 December 2026 and before, a phone kept up to 97 MB more on its graphics card than with a
  JPEG.
- **Library's memory check** (plan 5A, task 5A-11; rule 13) reads a usual library on the real app: 500 episodes of 40
  shows, 20 films, 60 bookmarks and 300 history titles (`LibrarySteps`), with pictures from a server on the loopback.
  Five steps: `bare`, no sooner than 60 s after the start; `library-rest`, Downloads as it opens; `library-walked`,
  every show's card open, Down held through 100 rows and Up back; `library-bookmarks`, Bookmarks walked to its end; and
  `home-again`. At each it reports `memlibrary.<step>_decoded_mb`, `_cache_mb`, `_kept_mb` and `_live`, as Home's check
  does. Whoever delivers judges it, on the TV-low emulator: each step's TOTAL PSS plus its `decoded_mb` at 220 MB at the
  most, and `home-again` read beside `bare`, for what Library leaves behind.
- **The extension shelf's memory check** (plan 6C, task 6C-4) has no page: 41 made-up repositories in the app's stores,
  40 lists of 30 extensions and one of 4 MiB, 300 of them installed and switched off, and a listener on
  `extensionShelfProvider`, as a hub is. Three steps: `bare`, no sooner than 60 s after the start, the rows stored and
  no shelf; `shelf-open`, every list read; and `shelf-freed`, 2 min 10 s after the listener went, read beside `bare`.
  Between the first two it reports, in ms,
  `extshelf.open_first_ms` and `open_whole_ms`, from the listener to what is installed and to the last row;
  `large_ms`, a check that changed the 4 MiB list alone; `again_ms`, an install, which decodes nothing; and
  `open_max_gap_ms`, `large_max_gap_ms` and `again_max_gap_ms`, the longest the UI isolate was held in each. The plan's
  line is 16 ms, judged by whoever delivers.

## Kills

- These come from the script's output: kill lines for the tour's pid, `processLost`, `lowMemoryEvents` and
  `pressureKills`. In `memory_tour.json` they are `killLines`, `processLost`, `lowMemoryEvents` and `pressureKills`, and
  `compare.dart` reads the first two as `memory.lmk_kills` and `memory.process_lost`, and the last as
  `memory.pressure_kills`.
- The budget judges PSS over the spec's steps, and that the tour's own process is never killed. Another process's kill
  is device pressure, which is reported and judges nothing.
- `lowMemoryEvents` is a late signal: the system writes `am_low_memory` only once no cached process is left to kill.
  `pressureKills` counts the low-memory killer's kills of other processes from the tour's first step line to `done` (the
  whole log with `--manual`), which shows pressure well before that. The build, install and start before the first step
  are left out: on Television_4K at 1 GB they cost 18 kills of cached processes, with `lowMemoryEvents` at 0.
- To check by hand:
  - `adb logcat -b events | grep -E 'am_kill|am_low_memory|am_proc_died'`;
  - `adb logcat | grep -iE 'lowmemorykiller|lmkd'`;
  - on API 30+, `adb shell dumpsys activity exit-info dev.akash.skystream.preview`.
- A force-stop's `am_kill … stop dev.akash.skystream.preview` is not a kill.
- search60 finds its kills the same way, by its own pid, and keeps them in `search60.json` (`killLines`, `processLost`,
  `lowMemoryEvents`). They fail `search60.sh`'s exit code, and `compare.dart` doesn't read them, so in `build/perf/`
  `memory.lmk_kills` and `memory.process_lost` stay the tour's.
- On API 36, a force-stop and `am kill` log only `am_kill`, with no `am_proc_died`. The script's pid check catches every
  death (1J-3's rehearsal).

## Judging

The suites' folder, with the start-up traces, the cold start, the tour and search60 that `run_android.sh` wrote there:

```bash
dart run tool/perf/compare.dart --results build/perf --class tv_low \
  --require "$(cat tool/perf/require/android.txt tool/perf/require/tv.txt | paste -sd, -)"
```

- **A phone** has no first focus to press from and one pane, so what `tv.txt` lists reads "not measured" there: leave
  that file out of the command.
- **The cold-start verdict** is `cold_start.fully_drawn_ms`, here. The traces' `startup.*engine_first_frame_ms` are
  reported, and judge nothing on Android (Start-up).
- `memory.tour_pss_peak_mb` here is the driven tour's, **an upper bound**: its test APK carries flutter_test and
  integration_test (Memory). Over 220 MB here is not the memory verdict, which is the next folder's.
- `memory.search60_pss_peak_mb` and `memory.search60_repeat_growth_mb` here are search60's offline mix, after the tour
  on the same boot: a regression signal, and not the search verdict, which is search60's own folder's.

The memory tour's folder, on its own, which holds **the 1J-8 memory verdict**:

```bash
dart run tool/perf/compare.dart --results build/perf-manual --class tv_low \
  --require "$(paste -sd, tool/perf/require/tour.txt)"
```

- **The memory verdict** is `memory.tour_pss_peak_mb` here, the peak of the tour walked by hand, with `memory.lmk_kills`
  and `memory.process_lost` at 0.
- On a phone-low device, use `--class phone_low`.
- `memory.tour_pss_peak_mb` is the peak over the spec's tour only (Memory). The driven tour's other samples, its swap
  peaks and its pressure kills are reported beside it, with no budget.
- `--require` names every metric the run must have measured: `tool/perf/require/android.txt`, one per line, which
  `perf.yml`'s Compare step reads too. Without it, a metric that was never measured reads "not measured" and passes. A
  suite that adds a metric adds its line there, or to `tv.txt` when only a TV makes it. The desktop run has its own list (Desktop), and so have the tour run on
  its own, `tour.txt`, search60 on its own, `search60.txt`, and Home with cached content, `home_cached.txt`
  (Start-up).
- A metric budgeted only for `tv_low` is reported, not judged, on another class.
- Exit 0 is a pass. 1 is a finding (over budget, a regression, a missing metric or a stale file), or a run that measured
  nothing. 2 is a command line or a file that could not be used.

search60's folder, on its own, which holds **the search verdict**:

```bash
dart run tool/perf/compare.dart --results build/perf-search60 --class tv_low \
  --require "$(paste -sd, tool/perf/require/search60.txt)"
```

- **The search verdict** is `memory.search60_pss_peak_mb` and `memory.search60_repeat_growth_mb` here, from a fresh boot
  with search60 first, its `mix` `pinned`, each search's `result` reading TMDB's section answered (`tmdb` `results`,
  `tmdbHits` above 0), and `search60.sh` exiting 0: its kills and a lost process fail its exit code, not this table
  (Memory, search60). The growth is net of the Java heap when both searches gave their heap at the
  peak, else the whole PSS's (Ruling 2K-64). `memory.search60_java_heap_mb` is reported beside them, with no budget, and
  so, when both searches gave theirs, is `memory.search60_java_heap_growth_mb`.
- The 1.5 GB run goes into a folder of its own, `build/perf-search60-1536`, judged the same way:

  ```bash
  dart run tool/perf/compare.dart --results build/perf-search60-1536 --class tv_low \
    --require "$(paste -sd, tool/perf/require/search60.txt)"
  ```

## The UI isolate's after-start gap

`ui.after_start_max_gap_ms` counts the after-start window's largest gap, whatever held the isolate. At 1J-8, after
Judging, attribute it with one traced run of the suite (1J-7's re-review ruling). Its numbers carry the tracing's
cost, so it reports them under `ui_traced`, in `build/perf/ui_traced.perf.json`, which no `--require` list names: the
judged `build/perf/ui.perf.json` stays the untraced run's, and Judging run again reads the same `ui.*`.

```bash
flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=PERF_TRACE_UI=true \
  --no-dds --keep-app-running --endless-trace-buffer --driver test_driver/perf_driver.dart \
  --target integration_test/perf/ui_isolate_test.dart -d <serial>
adb shell am force-stop dev.akash.skystream.preview
```

- In `build/perf/ui_traced.perf.json`, `after_start_max_gap_ms` is how long the traced run's largest after-start gap
  lasted, and `after_start_worst_gap_at_ms` when it began, in milliseconds from first idle (below 0, before it).
  `after_start_worst_gap_at_trace_us` is when it began, and `after_start_window_at_trace_us` when the window began,
  both in microseconds on the trace's own clock.
- **First check that the trace kept the gap.** On Android the trace buffer is a ring of fixed size, since
  `--endless-trace-buffer` never reaches the engine (The suites), and a ring that fills keeps only the window's end.
  The trace's first and last times, on the same clock:

  ```bash
  python3 -c 'import json; t = [e["ts"] for e in json.load(open("build/perf/ui_after_start.timeline.json"))["traceEvents"] if "ts" in e]; print(min(t), max(t))'
  ```

  - A first time at or before `after_start_window_at_trace_us`: the trace holds the whole window.
  - Later than that, and not later than `after_start_worst_gap_at_trace_us`: the ring dropped the window's start,
    perhaps first idle's mark with it, and kept the gap. Find the gap by its trace time, the first way in the step
    after next: first idle's instant may be gone with the window's start.
  - Later than `after_start_worst_gap_at_trace_us`: the ring dropped the gap. Record "the gap could not be
    attributed: the trace buffer wrapped", with the trace's first and last times, and stop here.
- In any case, a gap that begins less than about 100 ms (100,000 µs) after the trace's first time is not attributed.
  Dart's trace ring recycles each thread's blocks on their own, so the trace's first 100 ms or so can hold one
  thread's events and not another's. Record "the gap could not be attributed: it begins at the trace's start", with
  the trace's first and last times, and stop here.
- Open `build/perf/ui_after_start.timeline.json` in Perfetto (ui.perfetto.dev, Open trace file). In Perfetto's default
  timecode, which counts from the trace's first event, the gap begins (`after_start_worst_gap_at_trace_us` less the
  first time) / 1000 ms into the `1.ui` track. With the timestamp format set to Raw, the trace's own clock in
  nanoseconds, it begins at `after_start_worst_gap_at_trace_us` × 1000 ns. When the trace holds the whole window, it
  is also `after_start_worst_gap_at_ms` on from the instant `skystream.startup.firstIdle`. `1.ui` is how a Dart VM
  timeline labels the app's main thread, where Dart runs; a system trace and `top` call it `ystream.preview` (Idle on
  a plain profile build). The span that starts there, about as long as the gap, is what held the isolate.
- If it is `NotifyIdle`, the engine's idle GC, with no GC phase inside it and running past its deadline, it is the
  pattern PHASE-1-ORDER:193 records: the GC waiting for the drift worker, which shares the isolate group, during the
  data layer's first request. That is an app finding, not a budget exception: record it in the run's perf-log entry,
  and the budget stays as it is.
- If no span on `1.ui` covers the gap, Dart was not running then. The main thread may have run Java or Kotlin work,
  which a Dart timeline doesn't record: a Perfetto system trace of the same steps shows it, on `ystream.preview`.
  Or the device ran other threads instead. Record what ran across the gap. On Television_4K the worst gap had no span,
  while `1.raster` spent 146 ms in one software `GPURasterizer::Draw` (the final wave's walk-through).
- Any other span is the app's too: record its name.

## Recording

Add an entry to `docs/superpowers/redesign/perf-log.md`, from its template: the device's facts, one row per
`budgets.yaml` metric for its class, and any re-baselining decision. Results from an AVD or the macOS host are labelled
"emulator rehearsal, not a budget measurement".
- `memory.tour_pss_peak_mb`'s row holds the memory verdict, the tour walked by hand (`build/perf-manual`), with the
  driven tour's peak in its Notes as an upper bound.
- The metrics of a hold, `home_hold.*` and every other `*_hold.*`, read "not measured" when its frame-count check
  failed (The suites), and `ui.after_start_max_gap_ms`'s Notes hold what its attribution found
  (The UI isolate's after-start gap).

## Measured elsewhere

- Background work is 1G's scheduler tests (`test/app/background/`).
- The UI-isolate budget is 1J-7's `ui_isolate_test.dart`, and its after-start gap is attributed at 1J-8 (The UI
  isolate's after-start gap). The suite also reports four gaps over 2J's plain screens and SkyStream's template,
  `ui.extensions_max_gap_ms`, `ui.search_results_max_gap_ms`, `ui.search_return_max_gap_ms` and `ui.title_max_gap_ms`. No
  budget names them but the third's: the others are a rehearsal, as the tour's 2J steps are. It reports them apart,
  after the start's and the tabs' gaps, so a step that fails loses none of those.
  - `ui.search_return_max_gap_ms` (plan 3G, Ruling 3G-25) is the return to Search: once the template's search has
    settled, Home, then Search, the UI isolate's largest gap from the tab's press to Search's list built from the
    sections its holder kept, with no request (Task 3G-15a). Its budget is a tab switch's, ≤ 50 on `tv_low` (plan 3I,
    decision 26).
- Spec §5.13's long-task watchdog was never built.

## Baselines

The owner downloads a green run's `perf-results` artifact (Actions › Perf, the run's page), unzips it into a new,
empty `<dir>`, and writes the baseline from it:

```bash
unzip perf-results.zip -d <dir>
touch <dir>/*
dart run tool/perf/compare.dart --results <dir> --write-baseline tool/perf/baselines/emulator-api30.json
```

- `<dir>` is new and empty because the `touch` freshens every file in it: unzipped over an earlier artifact, that
  run's leftovers would pass for this one's, and the baseline would mix two runs.
- A zip keeps each file's time without its time zone, so east of UTC an unzip always dates every file early by the
  zone's offset. At UTC+5:30 every file lands 5 h 30 min early, before the run's `run.json`, and `compare.dart` would
  refuse them all as stale. The artifact holds one run, from an emptied folder, so the `touch` hides nothing.
- `--write-baseline` writes nothing, and leaves an existing baseline alone, when a file is stale or nothing was measured.
- Once the baseline is committed, `perf.yml` compares every later run with it.

## The emulator isn't a budget device

- CI uses software rendering (`swiftshader_indirect`) and an x86_64 build.
- The AVDs on the development Mac are arm64 and 64-bit only.
- A 1 GB low-memory rehearsal runs on Television_4K, session only:
  `emulator -avd Television_4K -read-only -no-snapshot-save -memory 1024 -no-snapshot-load`.
- Every AVD result is a rehearsal.
- An AVD's PSS includes the emulator's graphics buffers. On Television_4K, Private Other was about 368 MB and the tour
  peaked at about 464 MB (1J-3's rehearsal), so AVD memory numbers are never held to the 220 MB budget.

## At 1080p

Phase 3's TV checks run at 1080p, the TV-low class's screen (D7, `docs/superpowers/redesign/phase-3/00-overview.md`).
A TV-low stick draws 1080p at a pixel ratio of 2. Television_4K is 3840 × 2160 at 640 dpi, a ratio of 4, so each of
its decodes is four times a stick's: a backdrop across the 960 dp band decodes 1,962 px wide at 1080p and 3,923 at 4K.
With `wm size 1920x1080` and `wm density 320`, set before the launch and never mid-session, the app lays out at the
same 960 × 540 dp at a ratio of 2 (1D-13). `at_1080p.sh` runs one command at that display on the TV emulator, and
resets the display whatever ends it (plan 3B, Ruling 3B-26):

```bash
bash tool/perf/at_1080p.sh --serial <serial> -- COMMAND [ARG...]
```

- It sets both on the device `--serial` names, then reads both back. Unless `wm size` prints the line
  `Override size: 1920x1080` and `wm density` the line `Override density: 320`, it runs nothing and exits 2, with the
  display reset. A display that is already 1920 × 1080 at 320 dpi prints no override line, and needs no wrapper.
- It runs the command in the folder it was called from, in a process group of its own, and exits with the command's
  exit code. What the command leaves running in its group, as `flutter drive` leaves its device-log reader, is ended
  once the command has ended. The command's stdin is `/dev/null`, so nothing that reads the terminal works under it:
  not `memory_tour.sh --manual`, nor `flutter run`'s keys.
- **The settings outlast the session,** a reboot included. So an EXIT trap force-stops the preview app and resets both,
  `wm size reset` then `wm density reset`, however the script ends: the command's end, a read-back that failed, Ctrl-C
  or a TERM. Ctrl-C and a TERM stop the command and its group first: TERM, then KILL once `PERF_KILL_GRACE_S` seconds
  (default 10) have passed.
- The trap starts with `set +e`, since under `set -e` the Mac's bash 3.2 abandons an EXIT trap at its first failing
  command, and a failed force-stop would then skip both resets, leaving the next run, at 4K, to measure at 1080p (Ruling
  3C-65). A call of the trap's that fails is said, with the command that makes it by hand. A reset that fails after a
  command that succeeded makes the exit 3, so that the run reads as failed (Ruling 3B-61); otherwise the exit code
  stays the command's, 2, or the signal's. After such a line, make the reset before any run at 4K: `adb shell wm size`
  then prints no `Override size:` line, and `adb shell wm density` no `Override density:` line.
- It refuses, with exit 2 and before it calls the device, a command line with no `--serial` or no command after `--`,
  and a device that `adb devices` does not list exactly once, ready.
- One device at a time, on a quiet host: no agent running, and `sysctl -n vm.loadavg` under about 3 (1 min) and 5
  (5 min). Each memory run gets a fresh boot of the emulator, with the run first.

**A script's run** goes under the wrapper whole, so the display stays at 1080p through its build, its install and each
of its drives. Each of these scripts drives a profile build of the preview flavor with `--keep-app-running`, and
force-stops the app itself. **Each line below is a run of its own, on a fresh boot of its own,** never two on one boot:
the tour, alone; and the suites, whose `run_android.sh` clears `build/perf/` and writes its `run.json` itself:

```bash
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/memory_tour.sh --serial SERIAL \
  --out build/perf-tour-1080/memory_tour.json
bash tool/perf/at_1080p.sh --serial SERIAL -- bash tool/perf/run_android.sh SERIAL
```

- `run_android.sh` takes its own tour and search60 after its suites, on the suites' boot, so those two are signals, not
  the base: the 1080p base of the tour and of search60 comes from their standalone runs, one per boot.
- `search60.sh` and `memory_tour.sh --target` (Memory) go under the wrapper the same way, each on its own boot.

**The kit suites,** as plan 3C's exit ran them. Start with a clear `build/perf/` and its `run.json`, as the top of this
file says, then drive each under the wrapper:

```bash
s=SERIAL
failed=0
for suite in kit_idle_test decode_audit_test; do
  bash tool/perf/at_1080p.sh --serial $s -- \
    flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
    --keep-app-running --driver test_driver/perf_driver.dart \
    --target integration_test/perf/$suite.dart -d $s || failed=1
done
echo "failed=$failed"
```

- Each drive has the display set before its launch and reset after it, with the preview app force-stopped there. A
  failed drive skips neither its force-stop nor the second suite (plan 3C, Ruling 3C-40, N3), and leaves `failed=1`.
- Then move the folder aside, out of the way of a run that clears `build/perf/`, and judge it by the two suites'
  metrics, which `android.txt` holds. The grep takes every `idle_kit*` and `decode*` metric there, today exactly the
  ten these two suites report: a later suite's metric under either prefix would be required of this run too, and the
  pattern would then need narrowing.

  ```bash
  rm -rf build/perf-1080 && mv build/perf build/perf-1080
  dart run tool/perf/compare.dart --results build/perf-1080 --class tv_low \
    --require "$(grep -E '^(idle_kit|decode)[._]' tool/perf/require/android.txt | paste -sd, -)"
  ```

## The cache's cap

`cache_cap_test.dart` measures TV-low's image cache cap, `kTvLowImageCacheMb` (plan 3B, Ruling 3B-23; plan 3E's lever 2,
Rulings 3E-24 and 3E-28): D7's floors, "no re-decodes on scroll-back" and "one hero backdrop", on a TV of the low RAM
class, whose hero decodes its backdrops at `kTvLowBackdropDecodeScale`, ¾ of their drawn width. It holds the kit's
hero-and-rails screen (The suites) at three slides over its 20 posters, its backdrops at that scale, the rail focused.
With three slides the next backdrop is held by the image cache alone until its change, precached over what the rail
has decoded. After the hero's first change settles, Right is held to the last card and Left back to the first, at
200 ms a card: a walk of about 8 s, which spans a change. The low class's other devices keep `kLowClassImageCacheMb`,
which plan 3B's exit measured here with whole backdrops (Ruling 3B-72).

- **Its cap** is `PERF_IMAGE_CACHE_MB`'s: `--dart-define=PERF_IMAGE_CACHE_MB=<n>` makes it n MiB, when n is a whole
  number above 0. With no define, or any other value, it is the cap the app gives TV-low at the view's size,
  `lowClassImageCacheBytes(kTvLowImageCacheMb, <the view's physical size>, ceilingMb: 96)`: the suite starts no app to
  read the device's RAM, and at 1080p the bound never acts. The suite sets it with `ArtworkMemoryPolicy.configure`
  before it pumps the screen.
- **It reports `cache_cap`:**
  - `mb`, the cap in MiB;
  - `changes`, the hero's changes started in the walk. The suite fails at 0, before it reports, since such a walk held
    no backdrop;
  - `poster_redecodes`, the loads that missed the image cache again for a poster, over the whole test: for each label
    of `CountingImageCache.loadsByLabel` that holds `/poster/`, its misses beyond the first. A label is the loaded
    image's URL and its resize, so a backdrop's planned re-precache, a cycle later, never counts;
  - `backdrop_misses`, the walk's changes whose backdrop never showed: each that adds no record of a `/backdrop/` URL
    to the decode audit between its start and its settled. A precache the cache let go shows the slide's surface and
    fetches nothing (Ruling 3C-6), so it leaves no record.
- **With no define it expects both counts at 0**, as `cache_cap.poster_redecodes` and `cache_cap.backdrop_misses` do
  on TV-low in `budgets.yaml`. With one it only reports, so that a cap below the floor can be read.
- `run_android.sh` drives it as it drives every suite, with no define, so every Android run, the workflow's included,
  measures the cap the app ships, at the device's display, and `android.txt` requires its four metrics. A shipped cap
  under the floor fails the suite there.

A run at a candidate cap, at 1080p, starts from a clear `build/perf/` and its `run.json`, as the top of this file says:

```bash
bash tool/perf/at_1080p.sh --serial SERIAL -- \
  flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
  --dart-define=PERF_IMAGE_CACHE_MB=24 --no-dds --keep-app-running \
  --driver test_driver/perf_driver.dart --target integration_test/perf/cache_cap_test.dart -d SERIAL
```

With no define it is the same without `--dart-define=PERF_IMAGE_CACHE_MB`. On macOS it takes `-d macos`, with no
wrapper and no `--keep-app-running`.

**Choosing the cap,** as plan 3E's exit does (Task 3E-13's Step 5): at 1080p on the TV emulator, three runs at each
candidate, 14, 16, 18, 20, 22 and 24 MiB. The cap is the least candidate whose three runs read both counts at 0. If none
does, the candidates go on in steps of 4 MiB, and the reason is recorded with the figure. Each run starts from a clear
`build/perf/` and a `run.json` of its own, a failed run stops the loop, and a run's file is copied aside only once it
has passed:

```bash
mkdir -p build/perf-cap
for mb in 14 16 18 20 22 24; do for run in 1 2 3; do
  rm -rf build/perf && mkdir -p build/perf
  python3 -c 'import json, time; print(json.dumps({"startedAtMs": int(time.time() * 1000)}))' > build/perf/run.json
  bash tool/perf/at_1080p.sh --serial SERIAL -- \
    flutter drive --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
    --dart-define=PERF_IMAGE_CACHE_MB=$mb --no-dds --keep-app-running \
    --driver test_driver/perf_driver.dart --target integration_test/perf/cache_cap_test.dart -d SERIAL \
    || { echo "cap run $mb/$run failed"; break 2; }
  cp build/perf/cache_cap.perf.json "build/perf-cap/cache_cap-$mb-$run.perf.json"
done; done
```

- A run that failed is looked into, and the loop is started again: no figure rests on a run that did not finish.
- The figure goes into `kTvLowImageCacheMb`, in `packages/sky_core/lib/src/device/runtime_limits.dart`, the one line
  that sets it (Task 3E-13's Step 5), as plan 3B's went into `kLowClassImageCacheMb` (Ruling 3B-22).

## Desktop

- Start the run as the top of this file says, with a clear `build/perf/` and its `run.json`: a bare drive writes none.
- Run `flutter run --profile --trace-startup -d macos --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview`, give the
  launch 5 s, as on Android, then quit the app and copy `build/start_up_info.json` into `build/perf/`.
- Run the start-up, idle and decode suites, `startup_test.dart`, `shell_idle_test.dart`, `kit_idle_test.dart`,
  `home_idle_test.dart`, `explore_idle_test.dart` and `decode_audit_test.dart`, each with the command below.
  `home_idle_test.dart` and `explore_idle_test.dart` set their own window, 1,024 × 720 (The suites).
  `decode.max_over_drawn_ratio` is budgeted for every class, the desktop's included:

  ```bash
  flutter drive --profile -d macos --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
    --driver test_driver/perf_driver.dart --target integration_test/perf/<file>
  ```

  macOS needs no `--keep-app-running`, since its uninstall is a no-op.
- Judge with the desktop run's list, `tool/perf/require/desktop.txt`:

  ```bash
  dart run tool/perf/compare.dart --results build/perf --class desktop \
    --require "$(paste -sd, tool/perf/require/desktop.txt)"
  ```

- These runs use the preview app's support folder, `~/Library/Application Support/dev.akash.skystream.preview/` on
  macOS, and never the production app's. A build under a test's own id has a folder of that name beside it.
- **Before each suite, delete `diagnostics/unclean_exit.marker` from the folder of the app that runs.** A run that was cut off leaves it, and
  the next start then says that the app closed unexpectedly, over the page that the suite measures.
- **During an idle suite, keep the pointer outside the window.** A pointer entering or leaving makes `FormFactorScope`
  call `setState` (`packages/nightfall/lib/src/adaptive/form_factor_scope.dart:61-63`), which is a frame request. It
  can only cause a false failure, never a false pass (1J-4's review).
- **Keep the window at its default size for the hold suites.** Their jump check judges the presses that scrolled, and
  fails when none did: a row has to be wider than the window. The default 800-pt window is well inside that.
- integration_test prints "plugin was not detected" when a macOS drive ends. Under `flutter drive` the results come
  through the driver extension, so it is harmless.

## Carried checks

The device checks that earlier plans carried to 1J, one row each. After a carry's id comes where it was carried from:
a line of the phase's order file, `.superpowers/sdd/PHASE-1-ORDER.md` (kept locally, outside the repository), or a step
of 1D-13's TV density record in `perf-log.md`.
- **Where** says who runs it. `suite`: a perf suite or `run_android.sh` measures it on every run. `AVD`: an AVD can show
  it, read-only, as a rehearsal, and never as a budget measurement. `owner`: it needs the owner's devices, accounts or
  release key.
- **perf-log block** says where a run's entry in `perf-log.md` records it: `Run`, the run's metrics; `Carried checks`,
  one line under the entry's heading of that name, by the carry's id; `TV density`, a block in the log's TV density
  section.
- **An AVD reports no graphics memory.** Its `dumpsys meminfo` has no `GL mtrack` or `EGL mtrack` row, and its App
  Summary reads `Graphics: 0`, so D15's Graphics reading is the owner's, on the stick.
- **D2 cannot be undone.** It upgrades the production v2.9 in place, and nothing takes a device back to v2.9 with its
  data. Run it only on a device whose v2.9 data can be lost.

| Carry | What to run | Where | perf-log block |
|---|---|---|---|
| D1 (PHASE-1-ORDER:59) | The first image request's wait for clearance on a TV-low cold start (DevTools network view of `flutter run --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview -d <serial>`). The 60-extension search's isolate churn waits for Phase 2 | owner | Carried checks |
| D2 (:63) | Install the v2.9.0 release, sign in to Trakt and save a debrid key, install a v3 production build over it, and check that both still read. On Android, Windows and Linux, deleting an absent secure key is a no-op | owner (the release key and the owner's accounts) | Carried checks |
| D3 (:71) | `startup.mark.database_ms` from the startup suite. On the stick: the store warm-up's peak RSS and per-page max gap, and the importer's per-batch gap with a large v2 data set. The downloads tab waits for Phase 5 | suite `startup_test.dart`; owner on the stick | Run |
| D4 (:72) | `flutter build apk --release --split-per-abi --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview`: `unzip -l` shows `libsqlite3.so` in the armeabi-v7a and arm64-v8a APKs. Then the database opens on an Android 7 armv7 stick | owner (the `unzip` check runs here) | Carried checks |
| D5 (:79) | Push and pop a page over a rail on the stick, and time the covered page's stop and group rebuilds (DevTools timeline with `debugProfileBuildsEnabledUserWidgets`) | owner | Carried checks |
| D6 (:91) | `adb shell settings put secure long_press_timeout 800` inside the session, then the startup suite: `startup.long_press_timeout_ms` reads 800 | AVD Television_4K | Carried checks |
| D7 (:93) | With the emulator's remote: Back on the developer page's open text panel closes the panel first, and Back again pops the page | AVD Television_4K | Carried checks |
| D8 (:101) | With `wm density 160` inside the session, the shell lays out at 960 dp (`adb logcat -s TvDensity`). A playing video and a challenge_browser sheet fill that layout | AVD Television_4K; owner for the video and the WebView | TV density |
| D9 (:102) | Nothing to run: 1J builds no scroll view, and NfRail already uses `scrollCacheExtent` | suite: none needed | — |
| D10 (:116) | Show the safe-start toast (two launches stopped early); TalkBack and VoiceOver each announce it once | AVD SkyStream_SignIn_Phone, where its image has TalkBack; owner for VoiceOver | Carried checks |
| D11 (:120) | Set the system language to Hindi, then Kannada, and look for clipped or crowded lines on every tab and on the developer page | AVD SkyStream_SignIn_Phone | Carried checks |
| D12 (:121) | On the developer page's link field, the system keyboard: the first Back hides it, the second closes the panel, Done submits, and OK sent as Enter submits | AVD Television_4K; owner with a real remote | Carried checks |
| D13 (:136) | Scroll a phone tab and time NfBottomPill's shrink frames (DevTools); Phase 3's long tabs make it measurable | owner (phone-low) | Carried checks |
| D14 (:144) | Background the app with artwork on screen, and compare meminfo's Graphics before and after; Phase 3's Home makes it meaningful | owner | Carried checks |
| D15 (:145) | The tour's `devpage`, `player`, `background` and `trimmed` samples, with meminfo's Graphics column | suite `memory_tour_test.dart` | Run |
| D16 (:146) | The tour's `player` sample: the baseline at player open | suite `memory_tour_test.dart` | Run |
| D17 (:149) | Time to picture after a pop over 40 posters, and the hero `original`'s decode peak (Phase 3's hero) | owner | Carried checks |
| D18 (:151) | `ui.after_start_max_gap_ms` spans the disk-cache trim at first idle | suite `ui_isolate_test.dart` | Run |
| D19 (:154) | The startup suite reads the timeline after `firstIdle` | suite `startup_test.dart` | Run |
| D20 (:158) | The error panel's Restart and Go back read as focused from 3 m: its 1G-10 golden, full screen on the owner's TV | owner | Carried checks |
| D21 (:159) | `ui.after_start_max_gap_ms` spans the image-cache manager's open | suite `ui_isolate_test.dart` | Run |
| D22 (:163) | 1G-15 Step 6's four adb link cases, and a foreign link sent while a video plays | AVD Television_4K (1G's W2 runs them); owner on the stick | Carried checks |
| D23 (:164) | `startup.mark.errorCapture_ms` on each first launch after install, and the traces' first frames | suite `startup_test.dart` and `run_android.sh` | Run |
| D24 (:168) | `ui.to_shell_max_gap_ms` and `ui.after_start_max_gap_ms` span SiteKeys' load; `AppClearanceHook().ready()`'s time is read from a `--trace-startup` timeline | suite `ui_isolate_test.dart` | Run |
| D25 (perf-log.md, 1D-13 step 3) | Connect a keyboard mid-session on the stick: `adb logcat -s TvDensity` still reads 960 dp | owner | TV density |
| D26 (perf-log.md, 1D-13 step 4) | `flutter test integration_test/device/tv_density_test.dart -d <stick> --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-uninstall` (`--no-uninstall` keeps production v2.9 safe: Ruling F4) | owner (1J-8 Step 3) | TV density |
| D27 (:170) | `run_android.sh`'s three traces: after an update, a first install (`pm clear`) and a normal cold start | suite `run_android.sh` | Run |
| D28 (:170) | Clearance's `fitToBrowser` platform calls before the first frame: their span in a `--trace-startup` timeline, between `errorCapture` and `runApp` | owner | Carried checks |
