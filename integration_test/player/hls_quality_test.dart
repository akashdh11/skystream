/// Choosing an HLS stream's quality on a real platform:
///  * the player's Quality tab over Mux's test stream (sound inside each
///    variant) and Apple's (sound as a rendition of its own);
///  * Auto under a 480p preference;
///  * the test origin's two ladders, 1080p, 720p and 480p, with the sound inside
///    and with it apart: as a link that a source hands over with no quality of
///    its own, which is how the adaptive ones come, and as one with a label.
///    No live list is among them.
///
/// The origin is `tool/qoe/server.py` over `mkmedia.sh`'s media
/// (`tool/qoe/README.md`); the others need the internet.
///
/// ```
/// flutter test integration_test/player/hls_quality_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-uninstall \
///   --dart-define=HLS_QUALITY_E2E=true \
///   [--dart-define=QOE_HOST=127.0.0.1] [--dart-define=QOE_PORT=18081] \
///   [--dart-define=HLS_QUALITY_TV=true]
/// ```
///
/// The preview flavor and `--no-uninstall` keep a device's production app
/// safe: flutter works out the app id it uninstalls before the build, and on a
/// fresh tree that is the production app's. Windows and Linux take the channel
/// define without `--flavor`.
///
/// HLS_QUALITY_TV moves through the panel with a remote's keys instead of
/// taps. Each test prints one `HLS-QUALITY {json}` line: the rows the tab
/// listed, the picture's height after each pick, and the audio tracks.
// The printed lines are the test's report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackType;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/domain/hls_quality.dart';
import 'package:skystream/features/player/domain/playback_value.dart'
    show PlaybackValue;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreenTestHooks, PlayerScreen;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../test/features/player/support/panel_finders.dart'
    show panelRows, panelRowsOn;
import '../cloudstream/support.dart';
import '../support/player_controls.dart' show playerButton;

const _run = bool.fromEnvironment('HLS_QUALITY_E2E');
const _tv = bool.fromEnvironment('HLS_QUALITY_TV');

/// Mux's test stream: five heights, audio muxed into each.
const _mux = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';

/// Apple's advanced sample: six heights, audio in three separate renditions.
const _apple =
    'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8';

/// The test origin, where the device reaches it.
const _host = String.fromEnvironment('QOE_HOST', defaultValue: '127.0.0.1');
const _port = int.fromEnvironment('QOE_PORT', defaultValue: 18081);

/// A path of the origin's own to each ladder in each run: history is kept by
/// address, and a film left in one would go on there in the next.
final _tag = 'hlsq${DateTime.now().millisecondsSinceEpoch}';

/// The origin's ladders. A link with [quality] 0 says nothing of its height,
/// and the player reads the list to know.
const _ladders = <({String name, String path, int quality})>[
  (name: 'sound inside', path: 'inside/master.m3u8', quality: 0),
  (name: 'sound inside, labelled', path: 'inside/master.m3u8', quality: 1080),
  (name: 'sound apart', path: 'hls/master.m3u8', quality: 0),
  (name: 'sound apart, labelled', path: 'hls/master.m3u8', quality: 720),
];

/// The player's picture. Offstage too: it is there until a link plays, and a
/// screen whose link never played must still be left.
final _player = find.byKey(PlayerKeys.video, skipOffstage: false);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Mux, audio muxed: each pick plays its height, with sound',
    skip: !_run,
    (tester) async {
      await withApp(tester, (container) async {
        final l10n = _l10n(tester);
        final playback = await _open(tester, _direct(_mux));
        final rows = await _qualityRows(tester, l10n);
        expect(rows.skip(1), ['1080p', '720p', '480p', '288p', '184p']);
        final report = <String, Object?>{'stream': 'mux', 'rows': rows};
        for (final (row, height) in const [('480p', 480), ('288p', 288)]) {
          await _pick(tester, l10n, row);
          await _waitForHeight(tester, playback, height, _ladderOf(rows));
          report[row] = await _audio(tester, playback);
        }
        await _pick(tester, l10n, l10n.playerQualityAuto);
        await pumpUntil(
          tester,
          () => (playback.value.videoSize?.height ?? 0) > 288,
          what: 'Auto above the last pick',
        );
        report['auto'] = playback.value.videoSize?.height;
        print('HLS-QUALITY ${asciiJson(report)}');
        await _leave(tester);
      });
    },
  );

  testWidgets('Apple, audio separate: a pick keeps the audio', skip: !_run, (
    tester,
  ) async {
    await withApp(tester, (container) async {
      final l10n = _l10n(tester);
      final playback = await _open(tester, _direct(_apple));
      final rows = await _qualityRows(tester, l10n);
      expect(rows.skip(1), ['1080p', '720p', '540p', '432p', '360p', '270p']);
      await _pick(tester, l10n, '540p');
      await _waitForHeight(tester, playback, 540, _ladderOf(rows));
      final audio = await _audio(tester, playback);
      expect(
        audio['tracks'],
        greaterThanOrEqualTo(1),
        reason: 'a split 540p link would be silent; the master keeps its audio',
      );
      print(
        'HLS-QUALITY ${asciiJson({'stream': 'apple', 'rows': rows, '540p': audio})}',
      );
      await _leave(tester);
    });
  });

  testWidgets(
    'Auto under a 480p preference, in a new player that starts on Auto',
    skip: !_run,
    (tester) async {
      await withApp(tester, (container) async {
        final l10n = _l10n(tester);
        final settings = container.read(playerSettingsProvider.notifier);
        final before = container.read(playerSettingsProvider).requireValue;
        await tester.runAsync(() async {
          await settings.setWifiQuality(QualityPreference.q480);
          await settings.setMobileQuality(QualityPreference.q480);
        });
        try {
          final playback = await _open(tester, _direct(_mux));
          await _waitForHeight(tester, playback, 480, const [
            1080,
            720,
            480,
            288,
            184,
          ]);
          await _openQualityTab(tester, l10n);
          final ticked = panelRowsOn(tester);
          expect(ticked.single, startsWith(l10n.playerQualityAuto));
          await tester.binding.handlePopRoute();
          await pumpFor(tester, const Duration(milliseconds: 600));
          print(
            'HLS-QUALITY ${asciiJson({'stream': 'mux', 'preference': 480, 'height': playback.value.videoSize?.height, 'ticked': ticked})}',
          );
          await _leave(tester);
        } finally {
          await tester.runAsync(() async {
            await settings.setWifiQuality(before.wifiQuality);
            await settings.setMobileQuality(before.mobileQuality);
          });
        }
      });
    },
  );

  for (final (index, ladder) in _ladders.indexed) {
    testWidgets(
      "a source's link to the test origin's ladder, ${ladder.name}: each pick "
      'plays its height, with sound',
      skip: !_run,
      (tester) async {
        await withApp(tester, (container) async {
          final l10n = _l10n(tester);
          final link = StreamResult(
            url: 'http://$_host:$_port/r/$_tag-$index/${ladder.path}',
            source: ladder.name,
            quality: ladder.quality,
          );
          final playback = await _open(
            tester,
            MultimediaItem(title: ladder.name, url: link.url, posterUrl: ''),
            streams: [link],
          );
          final rows = await _qualityRows(tester, l10n);
          expect(rows.skip(1), ['1080p', '720p', '480p']);
          final report = <String, Object?>{'stream': ladder.name, 'rows': rows};
          for (final (row, height) in const [('480p', 480), ('720p', 720)]) {
            await _pick(tester, l10n, row);
            await _waitForHeight(tester, playback, height, _ladderOf(rows));
            final audio = await _audio(tester, playback);
            expect(
              audio['tracks'],
              greaterThanOrEqualTo(1),
              reason: '$row: the pick keeps the sound',
            );
            report[row] = audio;
          }
          print('HLS-QUALITY ${asciiJson(report)}');
          await _leave(tester);
        });
      },
    );
  }
}

/// The height a Quality row names.
int _heightOf(String label) => switch (label) {
  '4K' => 2160,
  '2K' => 1440,
  _ => int.parse(label.replaceAll('p', '')),
};

/// The app's own strings, in whatever language it is running in.
AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;

MultimediaItem _direct(String url) => MultimediaItem(
  title: 'HLS quality',
  url: url,
  posterUrl: '',
  provider: 'Remote',
);

/// Opens the player on [item] - its own address, or [streams] when given -
/// and waits for its picture and the Quality tab's read.
Future<PlaybackNotifier> _open(
  WidgetTester tester,
  MultimediaItem item, {
  List<StreamResult>? streams,
}) async {
  unawaited(
    ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
          listen: false,
        )
        .read(appNavigatorProvider)
        .openPlayer(
          PlayerLaunch(
            item: item,
            videoUrl: item.url,
            preloadedStreams: streams,
          ),
        ),
  );
  await waitFor(tester, _player);
  final playback = (tester.state(
    find.byType(PlayerScreen, skipOffstage: false),
  ) as PlayerScreenTestHooks).debugPlayback;
  await pumpUntil(
    tester,
    () =>
        playback.value.videoSize != null &&
        playback.value.position > Duration.zero,
    what: 'a picture',
    timeout: const Duration(minutes: 1),
  );
  await pumpFor(tester, const Duration(seconds: 3));
  return playback;
}

/// Options, then the Quality tab: taps, or a remote's keys in the panel.
Future<void> _openQualityTab(WidgetTester tester, AppLocalizations l10n) async {
  // Bars that fade are still there for a moment: only an Options button that
  // answers a tap is one a viewer can press.
  final options = playerButton(PlayerStop.options).hitTestable();
  if (options.evaluate().isEmpty) {
    // The bars come up for a tap on the picture, or Select on a remote.
    if (_tv) {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
    } else {
      await tester.tapAt(tester.getCenter(_player));
    }
    await waitFor(tester, options, timeout: const Duration(seconds: 10));
  }
  await tester.tap(options);
  await waitFor(
    tester,
    find.byKey(PlayerKeys.panel),
    timeout: const Duration(seconds: 10),
  );
  await pumpFor(tester, const Duration(milliseconds: 600));
  if (_tv) {
    // The panel opens focused on the playing source. Up reaches the tab strip,
    // past the qualities where there are any. Left walks it to Sources, Right
    // to Quality, and Select opens it.
    final tabs = {
      l10n.sources,
      l10n.playerQuality,
      l10n.audio,
      l10n.subtitles,
      l10n.episodes,
      l10n.playerFiles,
    };
    for (var i = 0; i < 6 && !tabs.contains(_focusedText()); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await pumpFor(tester, const Duration(milliseconds: 300));
    }
    await _keyTo(tester, LogicalKeyboardKey.arrowLeft, l10n.sources);
    await _keyTo(tester, LogicalKeyboardKey.arrowRight, l10n.playerQuality);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
  } else {
    final quality = find.text(l10n.playerQuality);
    if (quality.evaluate().isEmpty) throw TestFailure('no Quality tab');
    await tester.tap(quality);
  }
  await pumpFor(tester, const Duration(milliseconds: 600));
}

/// The Quality tab's rows, Auto's first; the panel closed again after.
Future<List<String>> _qualityRows(
  WidgetTester tester,
  AppLocalizations l10n,
) async {
  await _openQualityTab(tester, l10n);
  final rows = panelRows(tester);
  await tester.binding.handlePopRoute();
  await pumpFor(tester, const Duration(milliseconds: 600));
  return rows;
}

/// Picks [row] in the Quality tab: a tap, or the remote's Down and Select.
Future<void> _pick(
  WidgetTester tester,
  AppLocalizations l10n,
  String row,
) async {
  await _openQualityTab(tester, l10n);
  if (_tv) {
    await _keyTo(tester, LogicalKeyboardKey.arrowDown, row);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
  } else {
    // A phone's panel can be shorter than the list.
    final target = find.descendant(
      of: find.byKey(PlayerKeys.panel),
      matching: find.text(row),
    );
    await tester.ensureVisible(target);
    await pumpFor(tester, const Duration(milliseconds: 300));
    await tester.tap(target);
  }
  // The panel slides away in a quarter of a second, longer on a television
  // emulator busy decoding: waited for, not timed.
  await pumpUntil(
    tester,
    () => find.byKey(PlayerKeys.panel).evaluate().isEmpty,
    what: 'a pick to close the panel',
    timeout: const Duration(seconds: 10),
  );
}

/// The text of what has focus: a row's label, a tab's name.
String? _focusedText() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context is! Element) return null;
  String? text;
  void visit(Element element) {
    if (text != null) return;
    final widget = element.widget;
    if (widget is Text && widget.data != null) {
      text = widget.data;
      return;
    }
    element.visitChildren(visit);
  }

  context.visitChildren(visit);
  return text;
}

/// Presses [key] until [wanted] has focus, as a remote would.
Future<void> _keyTo(
  WidgetTester tester,
  LogicalKeyboardKey key,
  String wanted,
) async {
  for (var i = 0; i < 12 && _focusedText() != wanted; i++) {
    await tester.sendKeyEvent(key);
    await pumpFor(tester, const Duration(milliseconds: 300));
  }
  expect(_focusedText(), wanted, reason: 'a remote reaches "$wanted"');
}

/// The heights the Quality tab's [rows] list, Auto's row aside.
List<int> _ladderOf(List<String> rows) => [
  for (final row in rows.skip(1)) _heightOf(row),
];

/// Waits until the picture plays [ladder]'s [height], read as the player
/// reads it: the ladder height nearest the picture's. Windows and Linux can
/// publish the decoder's padded buffer instead of the picture - for H.264 the
/// height aligned to 32 lines, plus 2: 290 for 270, 738 for 720 - so exact
/// pixels would fail a picture that is right. A neighbouring rung is never
/// that near.
Future<void> _waitForHeight(
  WidgetTester tester,
  PlaybackNotifier playback,
  int height,
  List<int> ladder,
) async {
  await _passWhatIsLoaded(tester, playback, height);
  try {
    await pumpUntil(
      tester,
      () =>
          nearestLadderHeight(playback.value.videoSize?.height, ladder) ==
          height,
      what: 'the ${height}p picture',
      timeout: const Duration(minutes: 1),
    );
  } on TestFailure catch (e) {
    // Says what plays instead, which the screen's text does not.
    throw TestFailure('${e.message} The picture: ${playback.value.videoSize}.');
  }
}

/// On Apple's devices a better picture than [height] stays until all of it that
/// AVPlayer had loaded has played, which can be minutes. The film goes on behind
/// that, where it has to load anew.
Future<void> _passWhatIsLoaded(
  WidgetTester tester,
  PlaybackNotifier playback,
  int height,
) async {
  if (!Platform.isIOS && !Platform.isMacOS) return;
  final PlaybackValue(:videoSize, :buffered, :duration) = playback.value;
  if (buffered == null || (videoSize?.height ?? 0) <= height) return;
  final behind = buffered + const Duration(seconds: 10);
  final last = duration - const Duration(seconds: 30);
  await playback.seekTo(behind < last ? behind : last);
  await pumpFor(tester, const Duration(seconds: 1));
}

/// The audio the engine lists for what plays now, Disable aside, and the
/// track that is on.
Future<Map<String, Object?>> _audio(
  WidgetTester tester,
  PlaybackNotifier playback,
) async {
  await pumpUntil(
    tester,
    () => playback.value.activeAudioId != null,
    what: 'an audio track on',
    timeout: const Duration(seconds: 30),
  );
  return {
    'tracks': playback.engine.tracks
        .where((t) => t.ref.type == TrackType.audio && !t.ref.isOff)
        .length,
    'on': playback.value.activeAudioId,
  };
}

/// Back out of the player: the first Back can be spent putting the bars or a
/// panel away, so another goes only while the player's route is still on the
/// navigator, and the leave ends when the player is gone. A Back sent while a
/// popped player animates out reaches the shell's root and leaves the app
/// (plan 2A; routeTakesBack).
Future<void> _leave(WidgetTester tester) async {
  for (var i = 0; i < 3 && routeTakesBack(_player); i++) {
    await tester.binding.handlePopRoute();
    final next = DateTime.now().add(const Duration(seconds: 1));
    while (routeTakesBack(_player) && DateTime.now().isBefore(next)) {
      await pumpFor(tester, const Duration(milliseconds: 100));
    }
  }
  final gone = DateTime.now().add(const Duration(seconds: 5));
  while (_player.evaluate().isNotEmpty && DateTime.now().isBefore(gone)) {
    await pumpFor(tester, const Duration(milliseconds: 100));
  }
}
