// Plan 5D, R16: a download that Library plays in the other maker's player that
// the person has chosen. `other_player_test.dart` of the title's page has the
// same for a saved copy that is played from there.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfSpinner, loadNfFonts;
import 'package:sky_core/sky_core.dart' show Episode, LibraryTab, StreamResult;
import 'package:sky_data/sky_data.dart'
    show
        DataStoreException,
        EpisodeProgressEntry,
        HistoryEntry,
        HistoryStore,
        WatchedTitle;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_players.dart'
    show externalPlayerById;
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/common/playback/external_torrent.dart';
import 'package:skystream/common/playback/other_player.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/application/saved_play.dart'
    show SavedPlay;

import '../../support/player_probe.dart' show PlayerProbe;
import 'support/downloads_page.dart';

/// The player [id] as it is started on [platform].
OtherPlayer _player(String id, TargetPlatform platform) {
  final player = externalPlayerById(id)!;
  return OtherPlayer(player, player.starts[platform]!);
}

/// Goes on at a place.
final _mpv = _player('mpv', TargetPlatform.linux);

/// Begins at the start, always.
final _vlc = _player('vlc', TargetPlatform.macOS);

/// Starts nothing, and says [outcome] once [gate] opens.
final class _Starter implements ExternalStarter {
  _Starter([this.outcome = ExternalOutcome.started]);

  ExternalOutcome outcome;
  Completer<void>? gate;
  final List<ExternalCall> calls = [];

  @override
  Future<ExternalOutcome> start(ExternalCall call) async {
    calls.add(call);
    await gate?.future;
    return outcome;
  }
}

/// The torrent server, which says how often it was let go.
final class _Torrent implements ExternalTorrent {
  int released = 0;

  @override
  bool get canServe => true;

  @override
  Future<TorrentAnswer> serve(StreamResult link, {Episode? episode}) async =>
      TorrentNotServed.failed;

  @override
  Future<void> release() async => released++;
}

/// A history that knows how far the film `f0` was watched.
final class _History extends Fake implements HistoryStore {
  _History(this.minutes, {this.fails = false});

  final int minutes;
  final bool fails;

  @override
  Future<WatchedTitle?> anyTitle(String titleUrl) async {
    if (fails) throw const DataStoreException('select', 'SqliteException', '');
    return titleUrl != 'https://made.test/f0'
        ? null
        : (
            entry: HistoryEntry(
              titleUrl: titleUrl,
              title: 'Sample Film',
              posterUrl: '',
              contentType: 'movie',
              positionMs: Duration(minutes: minutes).inMilliseconds,
              durationMs: const Duration(minutes: 100).inMilliseconds,
              updatedAtMs: 0,
            ),
            isFinished: minutes >= 85,
          );
  }

  @override
  Future<EpisodeProgressEntry?> episode(String episodeUrl) async => null;
}

void main() {
  setUpAll(loadNfFonts);

  Future<(DownloadsPage, _Starter, _Torrent)> open(
    WidgetTester tester, {
    OtherPlayer? player,
    ExternalOutcome outcome = ExternalOutcome.started,
    HistoryStore? history,
    MadeUpDisk? disk,
  }) async {
    final starter = _Starter(outcome);
    final torrent = _Torrent();
    final page = await openDownloads(
      tester,
      films(2),
      disk: disk ?? (MadeUpDisk()..looks = const {'f0': there}),
      overrides: <Override>[
        otherPlayerProvider.overrideWithValue(player ?? _mpv),
        externalStarterProvider.overrideWithValue(starter),
        externalTorrentProvider.overrideWithValue(torrent),
        if (history != null) historyStoreProvider.overrideWithValue(history),
      ],
    );
    return (page, starter, torrent);
  }

  final play = findStop(rowStopOf('task:f0', 'go'));

  testWidgets('goes to that player as a file, at its place, and ours stays '
      'closed', (tester) async {
    final (_, starter, torrent) = await open(tester, history: _History(31));
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(
      (starter.calls.single as CommandCall).arguments,
      containsAll([
        '--start=1860',
        '--force-media-title=Sample Film',
        'file:///saved/x.mp4',
      ]),
    );
    expect(find.byType(PlayerProbe), findsNothing);
    expect(torrent.released, 1, reason: 'nobody plays the torrent before it');
    expect(find.textContaining('mpv'), findsNothing);

    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(starter.calls, hasLength(2), reason: 'it can be played again');
  });

  testWidgets(
    'starts at the beginning when it was watched to the end, when the '
    "history can't be read, and in a player that takes no place",
    (tester) async {
      for (final history in [_History(95), _History(31, fails: true)]) {
        final (_, starter, _) = await open(tester, history: history);
        await tester.tap(play);
        await tester.pumpAndSettle();
        expect(
          (starter.calls.single as CommandCall).arguments.join(' '),
          allOf(contains('file:///saved/x.mp4'), isNot(contains('--start'))),
        );
      }
      // Its history isn't even asked: there is none here.
      final (_, starter, _) = await open(tester, player: _vlc);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(starter.calls, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  for (final (outcome, words) in [
    (
      ExternalOutcome.notInstalled,
      "VLC isn't installed, so the built-in player played this.",
    ),
    (
      ExternalOutcome.failed,
      "VLC couldn't open this, so the built-in player played it.",
    ),
  ]) {
    testWidgets('plays in ours when it is ${outcome.name}, and says so once '
        'ours has closed', (tester) async {
      final (_, _, torrent) = await open(
        tester,
        player: _vlc,
        outcome: outcome,
      );
      await tester.tap(play);
      await tester.pumpAndSettle();
      final probe = tester.widget<PlayerProbe>(find.byType(PlayerProbe));
      expect(probe.launch.preloadedStreams!.single.url, '/saved/x.mp4');
      expect(find.text(words, skipOffstage: false), findsNothing);
      expect(torrent.released, 0, reason: 'our player lets it go by itself');

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PlayerProbe), findsNothing);
      expect(find.text(words), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text(words), findsNothing);
    });
  }

  testWidgets('shows that it still starts, and starts once however often it is '
      'pressed', (tester) async {
    final (_, starter, _) = await open(tester, player: _vlc);
    starter.gate = Completer();
    await tester.tap(play);
    await tester.pump();
    await tester.tap(play);
    await tester.pump(SavedPlay.moment);
    await tester.pump();
    expect(find.byType(NfSpinner), findsOneWidget);
    starter.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(NfSpinner), findsNothing);
    expect(starter.calls, hasLength(1));
    expect(find.byType(PlayerProbe), findsNothing);
  });

  testWidgets('starts nothing once the person has gone to another tab of '
      'Library', (tester) async {
    final disk = MadeUpDisk()
      ..looks = const {'f0': there}
      ..held = Completer();
    final (page, starter, _) = await open(tester, disk: disk, player: _vlc);
    await tester.tap(play);
    await tester.pump();
    page.container
        .read(libraryTabProvider.notifier)
        .choose(LibraryTab.bookmarks);
    await tester.pumpAndSettle();
    disk.held!.complete();
    await tester.pumpAndSettle();
    expect(starter.calls, isEmpty);
    expect(find.byType(PlayerProbe), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
