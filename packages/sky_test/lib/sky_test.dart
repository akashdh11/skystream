/// Test support for the app and the packages: form-factor presets
/// ([FormFactorPreset]), the harness that lays a widget out for one ([pumpNf],
/// [applyPreset]) and its twin for an app whose pages come from a router
/// ([pumpNfRouter]), where golden tests run ([skipGoldens]) and how their
/// pictures are compared ([NearGoldenComparator]), the D-pad driver ([press],
/// [hold], [expectFocus], [focusedStopId], [findStop]) and the focus stop it
/// drives ([TestStop]), the presses that move and type on the kit's letter grid
/// ([letterGridPath], [letterGridPresses]), a loopback HTTP server
/// ([TestHttpServer]), a DNS over HTTPS service on one ([TestDohServer]) and
/// the message such a service answers with ([dnsAnswer]), TMDB's API
/// ([TmdbStandIn]), AniList's and ani.zip's ([AniListStandIn]), Trakt's
/// playback list ([TraktStandIn]) and a Stremio add-on's catalogs
/// ([StremioStandIn]) served on one from synthetic catalogues, and the record
/// of each request a stand-in answered ([StandInRequest]), a
/// scripted dio adapter ([ScriptedAdapter]), a tick-gap probe that tells
/// whether work keeps an isolate responsive ([MaxGapProbe], [lowestMaxGap],
/// [lowestMaxHold], [kFrameBudget]), the processor time of a call
/// ([threadTime]), a directory fingerprint that tells whether code left a
/// directory untouched ([fingerprint]), and the byte-level helpers that find
/// and read the frames of a Hive box and damage a file the way a failing disk
/// does ([hiveFrames], [hiveFrameKey], [hiveFrameIsIntact], [garbleFrameValue],
/// [truncateTail]), finders for package:material_ui's widgets
/// ([MaterialUiFinders]), a guard that holds a test's sockets to the loopback
/// ([LoopbackOnly]) and keeps a shell's proxy off it ([LoopbackDirect]), and
/// the scan of a folder's files for a needle ([filesHolding]), which can leave
/// out the executables and libraries, told by their first bytes
/// ([isExecutable], [executablesUnder]).
/// A dev dependency only.
library;

export 'goldens.dart';
export 'loopback.dart';
// The D-pad driver's own tests read its key table; the driver does not export it.
export 'src/dpad.dart' hide remotePhysicalKeys;
export 'src/form_factor_preset.dart';
export 'src/fs/files_holding.dart';
export 'src/fs/fingerprint.dart';
export 'src/fs/hive_frames.dart';
export 'src/letter_grid.dart';
export 'src/material_ui_finders.dart';
export 'src/max_gap_probe.dart';
export 'src/net/anilist_stand_in.dart';
export 'src/net/scripted_adapter.dart';
export 'src/net/stand_in_request.dart';
export 'src/net/stremio_stand_in.dart';
export 'src/net/test_doh_server.dart';
export 'src/net/test_http_server.dart';
export 'src/net/tmdb_stand_in.dart';
export 'src/net/trakt_stand_in.dart';
export 'src/package_info.dart';
export 'src/pump_nf.dart';
export 'src/test_stop.dart';
export 'thread_time.dart';
