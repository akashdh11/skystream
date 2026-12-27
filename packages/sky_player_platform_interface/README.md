# sky_player_platform_interface

The player's engine-neutral API. The app plays through `PlayerEngine` and never
names an engine. The engines live in `sky_player_android` (Media3),
`sky_player_darwin` (AetherEngine, and libmpv for DASH) and `sky_player_mpv`
(mpv, for Windows and Linux).

- `sky_player_platform_interface.dart` is the port: the engine, its value types,
  the delivery rules and the MPD reader. It also has what an engine written in
  Dart needs to keep the rules: `EngineReports`, `CapabilityGuards` and
  `withoutAddresses`.
- `testing.dart` has `FakePlayerEngine`, for the app's tests.
- `pigeon.dart` is the Dart half of the bridge the Android and Apple engines
  share. `pigeons/messages.dart` is its schema.

## The rules of the port

Every engine follows them. The app relies on them.

1. **`open` replaces whatever is loaded.** Its future ends when the engine has
   accepted the request, not when playback starts. A source that can't play
   arrives as `Failed`, and so does an engine that can't start.
2. **Nothing of the old source arrives after `open` is called**, not even what
   still waited in a stream. `current` becomes `PlayerSnapshot.opening` at once,
   and every later snapshot and event is about the new source. Otherwise the old
   episode's position would be saved as the new one's. A `seekPreview` that still
   waits answers null.
3. **`start: null` is the engine's default**: the beginning, or the live edge.
4. **During a seek the position is the target.** `current` becomes
   `PlayerSnapshot.seeking` at once, and until the engine has landed snapshots
   give the target, a clock that stands still, and the state `buffering`. The
   same holds for `start` while a source opens, with the state `opening`. In a
   live stream `liveOffset` and `atLiveEdge` are the target's as well.
   `seekToLiveEdge` is a seek too. Its target shows at once where the engine holds
   that place already, and otherwise only once it has landed.
5. **`ready` means the picture is up.** See `PlaybackState`. The app takes the
   first `ready` of an open as its first picture, and keeps `buildSurface` in the
   tree from `open` on, under its loading view: without it there may be nothing
   to draw a picture on.
6. **Snapshots before events.** When both tell of one change, the snapshot goes
   first, so `current` is right by the time the event arrives. `Ended` follows
   the snapshot that first says `ended`, once for each end. A seek away from the
   end that the engine refuses brings `ended`, and with it `Ended`, again: the
   app has taken the end's screen down by then. `EngineReports` sees to all of it.
7. **A missing capability is refused, not ignored.** The method throws
   `UnsupportedError`. `CapabilityGuards` has one check per row:

   | Method | Needs |
   |---|---|
   | `setScrubbing(true)` | `scrubbing` |
   | `frameStep` | `frameStep` |
   | `seekToLiveEdge` | `liveEdgeSeek` |
   | `setRate`, any rate but 1.0 | `minRate` to `maxRate` |
   | `setVolume` above 1.0 | `maxVolume` |
   | `addSubtitle` | `externalSubtitles` |
   | `setSubtitleEncoding` | `subtitleEncoding` |
   | `selectSecondarySubtitle` with a track | `secondarySubtitles` |
   | `setDelays` with an audio delay | `audioDelay` |
   | `setDelays` with a subtitle delay | `subtitleDelay` |
   | `setVideoFit` | the fit in `videoFits` |
   | `setVideoTransform` away from its defaults | `videoTransform` |
   | `enterPictureInPicture`, `setAutoPip(true)` | `pip` |
   | `setBackgroundPlayback(true)` | `backgroundAudio` |
   | `stats` | `stats` |

   These do nothing instead: `preload` without `preload`, `setSubtitleStyle` for
   the fields outside `subtitleStyleFields`, `setSubtitleInsets`,
   `setMediaMetadata` without `mediaSession`, `configure` for options the engine
   doesn't have, `open`'s `keepPicture` without `keepsPicture`, and `open`'s
   `liveTargetOffset`. An audio delay beyond `audioDelayMost` is cut to it:
   delays outlive `open`, and the next source may take less. `seekPreview`
   answers null without `seekPreviews`, the capability or the option. `goOnFrom`
   answers false where the engine or the film can't do it, and the app opens the
   new link instead.
8. **Settings outlive `open`.** Each lasts until it is set again:

   | Lasts until it is set again | Ends with the next `open` |
   |---|---|
   | `configure`, `setRate`, `setVolume`, `setDelays` | `selectTrack`, `selectSecondarySubtitle` |
   | `setSubtitleStyle`, `setSubtitleInsets`, `setSubtitleEncoding` | `addSubtitle` |
   | `setVideoFit`, `setVideoTransform` | `setScrubbing(true)` |
   | `setAutoPip`, `setBackgroundPlayback`, `setMediaMetadata` | |

   `configure` applies what it can at once and the rest at the next `open`. What
   belongs to one title, such as a delay, the app sets back itself.
9. **Capabilities can change.** `capabilitiesFor` answers for a source before it
   opens. An engine whose answer changes later, after `open` or `configure`,
   sends `CapabilitiesChanged`, and the app reads `capabilities` again.
   The flags a new engine's `capabilities` has go along, as a constant, when its
   package registers it: `SkyPlayerPlatform.register(f, capabilities: …)`. The
   settings page reads them there, without making an engine. Left out,
   `SkyPlayerPlatform.capabilities` is null. Once an engine is there, its own
   flags count.
10. **A `RemoteCommand` says who acts.** With `handled` true the engine has done
    it. With `handled` false nothing happens until the app does it. What the
    system's controls offer the app says in `MediaMetadata`: rule 16.
11. **`osd` exists exactly when `controlsDrawnByEngine`, `window` exactly when
    `ownsWindow`.** Then `buildSurface` returns an empty box, and a hidden window
    comes up with the first picture of what `open` opened, or with its sound when
    there is no picture, right before the snapshot that says `ready`. A source
    that never plays shows none, and one whose window can't come up fails. Once
    up, the window stays through every `open` and `stop` until `hide` or
    `dispose`.
12. **After `dispose` every method throws `StateError`**, but for `buildSurface`,
    which returns an empty box, and those of `osd` and `window`, which do
    nothing. All streams are closed.
13. **A future fails only for a mistake in the code**: a call after `dispose`, or
    one the engine has no support for. Whatever else goes wrong arrives as
    `Failed` when it stops playback. When it doesn't, the call has no effect.
14. **Calls are carried out in the order they were made**, also when the app
    didn't wait for the one before. What a call changes shows in `current` with
    the next snapshot, which may come after its future has ended. Only `open` and
    `seekTo` show at once.
15. **An engine may put down what is open while nobody watches or listens**, as
    Android asks of an app behind others. `PlayerSnapshot.isDormant` is true
    then: nothing is loaded, no decoder is held, and `paused` is true. One
    snapshot says that it begins, and one that it is over: the app is on the
    screen again, or somebody presses play in the system's controls while those
    are still there. Until then

    - `open`, `play`, `pause`, `seekTo`, `seekToLiveEdge` and `selectTrack` are
      kept, and count from the return on. The position shows the target of a
      seek at once, as ever.
    - no `Failed` is said. What is broken is tried again at the return, and said
      then.
    - `stop` ends it: nothing is open any more.

    The app asks no server for anything while it lasts, and doesn't count it as a
    stall. So far the Android engine does this, half a minute after the last
    viewer has gone. For the others `isDormant` is always false.
16. **The system's controls offer a seek only while `isSeekable` and
    `MediaMetadata.canSeek` are both true.** One that comes all the same is
    dropped, and no `RemoteCommand` tells of it. `canSeek` stands beside `hasNext`
    and `hasPrevious`: it is the app's word on what the controls offer, and
    changes nothing about `seekTo`. The app's own seek bar follows the same rule.
    All three engines keep it.

## Changing it

Five packages build on this one. After a change to `pigeons/messages.dart`, write
the three generated files again from this folder and commit them together:

```bash
dart run pigeon --input pigeons/messages.dart
dart format lib/src/pigeon/messages.g.dart
```
