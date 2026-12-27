# sky_player_darwin

The player engine for iPhone, iPad and Mac, from iOS 18 and macOS 15 on: AetherEngine
over AVPlayer for almost everything, and libmpv for DASH and ClearKey.

It implements `PlayerEngine` from
[`sky_player_platform_interface`](../sky_player_platform_interface), whose README
holds the rules every engine follows. It resolves on its own, outside the
workspace.

| Where | What |
|---|---|
| `lib/` | Registers the engine, says what it can do, and shows its surface. The rest of the Dart side is the port's `PigeonPlayerEngine` |
| `darwin/sky_player_darwin/Sources/SkyPlayerCore/` | What the engine decides, in plain Swift without AVFoundation: which way a film goes, when to try again, which track plays. All of it is tested without a device |
| `darwin/sky_player_darwin/Sources/sky_player_darwin/` | What touches the system. `aether/` and `mpv/` hold one engine each, `system/` what both need of it, `pigeon/` the bridge, made from the port's `pigeons/messages.dart`: never edit it |
| `darwin/sky_player_darwin/Tests/` | The core's tests |
| `example/` | Hosts the device tests, in `integration_test/` |
| `tool/` | `libmpv/` builds mpv's library, `acceptance/` runs the device tests and measures what playing costs |

## The ways a film can go

`stats().route` names it. `Router` picks it by the kind of source, and
`RouteVerdict` once the film is open.

| Route | For |
|---|---|
| `aether.loopback` | Files. AetherEngine reads them and hands AVPlayer an HLS stream on this device, so any container plays with the system's own decoders |
| `aether.bypass` | HLS. AVPlayer plays it by itself |
| `aether.software` | What AVPlayer has no decoder for. Never on a Mac: there it goes to mpv |
| `aether.audio` | Sound alone |
| `mpv` | DASH, ClearKey, links that are not HTTP, and what AetherEngine gives up |

Three rules came from faults that are hard to find again:

- **A sample-buffer layer never leaves the screen while it shows.** On macOS 27
  that can hang the whole display. `SampleLayerView` and `PlayerContainerView` hide
  it first and take it down 0.2 s later.
- **Two FFmpegs live in the app.** Each library has to call its own, so
  `SkyMpv.xcframework` offers mpv's and libass's functions and no others.
- **No address, header or key is in a log.** `LogSecrets` knows them all.

An HLS film with a part missing on the server fails there, at the beginning of the
gap and with the server's status, so that the app can open it again behind the gap.
AVPlayer itself says nothing: it stands still, or plays the part before it again and
again. `AetherGap` notices. A subtitle that is missing ends no film: AVPlayer would
wait for it and then give up, so the engine turns it off and goes on.

Automatic quality is AVPlayer's to choose: it goes by the line and by the size of its
view. The engine cuts off what is too much for the largest screen, which is whatever is
above the smallest picture with at least 80 percent of its lines (`ScreenCover`): 4K on
an iPhone, not on a Mac or an iPad Pro. And where 1080p has less than 80 percent of the
picture's own lines, on an iPad Pro or a Mac in full screen, it tells AVPlayer the
height, which by itself would stay at 1080p there. While a TV shows the picture there is
no such limit. mpv doesn't choose by itself, so for DASH it gets that smallest picture. The app doesn't have to know the screen: `maxVideoHeight` is for what
the viewer allows, and for going down when a device is too slow.

One gap is left on purpose. `authorizationStays` is true for every source, but when
a source's first HLS list stays where it is and one of its variant lists is
redirected to another server, AVPlayer still sends that server `Authorization` for
the parts the list names. Everywhere else the header ends at such a redirect.

## What the app has to bring

| Entry | Where | Without it |
|---|---|---|
| `UIBackgroundModes` with `audio` | `ios/Runner/Info.plist` | The sound stops when the screen locks, and there is no picture-in-picture |
| `NSAppTransportSecurity` with `NSAllowsArbitraryLoads` alone | both `Info.plist` | Plain `http://` doesn't play. Next to a second key such as `NSAllowsLocalNetworking` it no longer counts |
| `NSLocalNetworkUsageDescription` | both `Info.plist` | The system asks about a server or tuner at home without saying what for |
| `com.apple.security.network.client` and `.server` | the Mac's entitlements, in a sandbox | Nothing plays: AVPlayer reads a file from a server inside the app |

The package has a privacy manifest, and so have AetherEngine and `SkyMpv`. It links
CallKit, only to know that a call is on. Apple's shop in China refuses apps with it.

## What it keeps on the disk

AetherEngine plays a file from the disk: it writes there what plays next, and keeps
what has played for as long as `BufferBudget` allows, but never more than a quarter
of the free space. mpv keeps nothing there.

- **200 MB stay free** (`AetherBufferPlan.bytesLeftFree`), as beside a download. Where
  there is less, the engine writes no more, and mpv takes the film over at the same
  place. Where the engine decodes by itself (`aether.software`) there is only the
  quarter.
- **The last film's part stays for ten minutes** (`LastFilm`), so whoever opens it
  again goes on from there. It goes earlier with another film, with less than 2 GB
  free, with little memory, and at `SkyPlayerDarwin.forgetLastFilm()`. When it is
  closed and when it is opened again the server is asked for two bytes: with another
  size, ETag or date, or without an answer in time, the film is loaded anew. A server
  that has refused the engine for asking too often isn't asked, and its films aren't
  kept. Only `aether.loopback` keeps something, and only of a file on a server whose
  address stays the same: not of a torrent, nor of what goes through `FilmRelay`.
- **All others go with the film.** An app that is ended in the middle of one leaves
  its part, and its next start clears it. What another running app plays stays.

`SkyPlayerDarwin.diskCacheBytes()` and `clearDiskCache()` are for the app's settings.

## libmpv

`SkyMpv.xcframework` is mpv, its FFmpeg and libass in one file, for iPhone, simulator
and Mac (Apple silicon and Intel). To build it again, in a new folder outside the
repository:

```sh
bash tool/libmpv/build.sh WORK_DIR
```

It takes from twenty minutes to two hours, by how busy the Mac is, and 5 GB. What is inside, and what we change in it, is in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

## Checks

```sh
flutter test
```

runs the Dart tests and, on a Mac, the core's. The repo's `tool/check.sh` does the
same.

The device tests need the media of [`tool/qoe`](../../tool/qoe/README.md):

```sh
QOE_PORT=18881 bash tool/acceptance/run.sh macos
QOE_PORT=18881 bash tool/acceptance/run.sh macos-intel     # under Rosetta
QOE_PORT=18881 bash tool/acceptance/run.sh SIMULATOR_ID    # one that is up
QOE_PORT=18881 bash tool/acceptance/run.sh macos --only live,hls
```

`run.sh` starts a test origin of its own on that port and stops it again. It prints a
line for each of the player's scenarios, by route, and leaves what was said in
`example/build/acceptance/`. All files are in one build (`--build`), and each runs in a
start of its own (`--built`). A new one goes into `integration_test/suite_test.dart`
too: `run.sh` refuses a suite that leaves one out.

What playing costs in energy, beside AVPlayer alone, on a Mac that does nothing else:

```sh
bash tool/acceptance/heat.sh prepare
QOE_PORT=18881 bash tool/acceptance/heat.sh run 1080p   # or 2160p, channel, rest
```

A simulator has no video decoder of its own and no HDR. What only an iPhone can show
is in the plan's list.
