/// Whether the app updates itself and its extensions in the background as it
/// launches.
///
/// v2's `MyApp` started two of them after the first frame: the app's own
/// update check at 5 s, which can put an update prompt up, and at 15 s every
/// extension system's update - SkyStream plugins, Nuvio scrapers, CloudStream
/// extensions and Stremio add-ons - which downloads and installs whatever is
/// outdated. Phase 1's start-up starts neither; Phase 2's extension updates and
/// Phase 6's app update check pass this gate. The QoE suite turns them off with
/// `--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true`: each of its rows
/// starts the app afresh, and the macOS test identity's 459 MB of CloudStream
/// extensions were updated 15 s into every row, network, disk and engine work
/// beside the playback being measured (P1 Part 5 research A, 3.9).
library;

/// The define, fixed at build time: true only for a build given
/// `--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true`.
const bool kNoBackgroundUpdates = bool.fromEnvironment(
  'SKYSTREAM_NO_BACKGROUND_UPDATES',
);

/// Whether the launch starts its background updates, for a build whose
/// define is [noBackgroundUpdates].
bool backgroundUpdatesWanted({required bool noBackgroundUpdates}) =>
    !noBackgroundUpdates;
