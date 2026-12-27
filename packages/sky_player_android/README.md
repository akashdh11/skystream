# sky_player_android

The player engine for Android phones, tablets and TVs: Media3's ExoPlayer, with
CloudStream's parts around it.

It implements `PlayerEngine` from
[`sky_player_platform_interface`](../sky_player_platform_interface), whose README
holds the rules every engine follows. The app plays with it on Android. It
resolves on its own, outside the workspace.

| Where | What |
|---|---|
| `lib/` | Registers the engine, says what it can do on a phone, and shows its surface. The rest of the Dart side is the port's `PigeonPlayerEngine` |
| `android/src/main/kotlin/dev/akash/skyplayer/` | The native side. `SkyPlayerAndroidPlugin` takes each of Dart's calls to the `SkyPlayer` it is for. What is open there is a `Playback`, the one place that builds an ExoPlayer. `Decoding` tells it when there has to be another because of a decoder |
| `android/src/main/kotlin/dev/akash/skyplayer/pigeon/` | The bridge, made from the port's `pigeons/messages.dart`. Never edit it |
| `android/src/test/` | The JVM tests |
| `example/` | Hosts the device tests, in `integration_test/` |
| `tool/` | `check.sh`, `accept.sh` and its `leave.sh`, below. `check_notices.py` knows the licence of each library |
| `LICENSE`, `THIRD_PARTY_NOTICES.md` | The licences of all that an app gets with this package, which Flutter's licence page shows, and where the source of each part is |

## The order of messages

Dart runs on Android's main thread. What native code may count on, as
`bridge_order_test.dart` measures it:

- Calls come in the order Dart made them. The next one may come before Dart has
  the answer of the one before.
- Messages arrive in the order they were said, snapshots and events alike.
- What is said during a call arrives before the call's answer, even what is said
  after the answer was given.
- What comes from the main thread's queue may arrive before an answer or after
  it.
- Dart learns a player's id from the answer of `create`, and drops what is for a
  player it doesn't know. So nothing may come from a player, said or posted,
  before Dart's first call for it.

## A box that shows what no other does

`adb logcat -s SkyPlayer` has a line for each open, return and new start. Before the
film is opened, `adb shell setprop log.tag.SkyPlayer VERBOSE` asks for every step of
Media3 too: states, decoders, underruns, loads that failed. No line has an address or a
title in it, and a minified app has them as well.

## Checks

```bash
bash tool/check.sh
```

runs the JVM tests and Android's lint, through the example's Gradle build, and
compares the libraries it takes with `THIRD_PARTY_NOTICES.md`. The repo's
`tool/check.sh` analyzes and tests the Dart side.

The device tests need an emulator that is up, and the media of
[`tool/qoe`](../../tool/qoe/README.md):

```bash
QOE_PORT=18081 bash tool/accept.sh emulator-5554
QOE_PORT=18081 bash tool/accept.sh emulator-5554 --file smoke_test.dart
QOE_PORT=18081 bash tool/accept.sh emulator-5554 --groups live,errors
```

`accept.sh` starts a test origin of its own on that port, and on the one two after it
the server of the links that aren't `http` (`tool/qoe/links.py`). It stops both again.
What the tests, the servers and the device said is in `example/build/accept/`. A new
test file goes into `integration_test/suite_test.dart` too, so that all of them
run from one install. `accept.sh` won't run a suite that leaves one out.
On a real phone (its serial in place of the emulator's) the origin is reached through
`adb reverse`. Tests that switch the screen off are left out there, since nobody could
unlock it, and the group `links` can't run.

A test can't press Home and come back by itself. It prints a `LEAVE` line (`leaveApp`
in `integration_test/support/device.dart`), and `accept.sh` has `tool/leave.sh` do it:
Home, the list of recent apps, a dark screen, and Android short of memory. Screenshots
from before and after are in `away/`.

`integration_test/timing.dart` (how long things take) and `endurance.dart` (half an hour, for
what wears out) are no part of the suite. They run with `accept.sh … --file timing.dart`, on a
computer that does nothing else.
