/// A film of which nobody says how long it is: its server names no size, and the
/// file no length. That is no channel, and lasts to its end.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

/// Its address looks like a channel's too.
const _url = 'https://a.test/live/film/stream.m3u8';
const _other = 'https://b.test/film.mkv';

/// [minutes] is how long its page says it is.
MultimediaItem _film({int? minutes}) => MultimediaItem(
  title: 'Title',
  url: 'https://a.test/title',
  posterUrl: '',
  provider: 'Remote',
  duration: minutes,
);

final _episodes = [
  for (final number in const [1, 2])
    Episode(
      name: 'Ep $number',
      url: 'https://a.test/watch/e$number',
      season: 1,
      episode: number,
      runtime: 45,
    ),
];

void main() {
  late FakePlayerEngine engine;
  late RecordingWatchHistory history;
  late RecordingTrackers trackers;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    history = RecordingWatchHistory(engine.calls);
    trackers = RecordingTrackers();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  Future<void> open(
    WidgetTester tester,
    MultimediaItem item, {
    Episode? episode,
    List<String> links = const [_url],
  }) => pumpPlayerOn(
    tester,
    engine,
    item: item,
    episode: episode,
    videoUrl: episode?.url ?? item.url,
    preloadedStreams: episode != null
        ? null
        : [for (final url in links) StreamResult(url: url, source: url)],
    isTv: false,
    overrides: [
      watchHistoryProvider.overrideWith(() => history),
      watchTrackerProvider.overrideWithValue(trackers),
      sourceCheckProvider.overrideWithValue(answeringCheck),
    ],
  );

  /// It plays, and is at each of [minutes] in turn.
  Future<void> plays(
    WidgetTester tester,
    List<int> minutes, {
    Duration length = Duration.zero,
  }) async {
    for (final at in minutes) {
      await report(
        tester,
        engine,
        position: Duration(minutes: at),
        duration: length,
      );
      await settle(tester);
    }
  }

  /// The engine comes to the end of what the server sends. Whatever the app
  /// makes of it has happened by the time this is over.
  Future<void> ends(WidgetTester tester) async {
    final opened = opens(engine).length;
    engine.end();
    await settle(tester);
    for (var s = 0; s < 10 && opens(engine).length == opened; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await settle(tester);
  }

  PlayerViewState view(WidgetTester tester) =>
      playerHooks(tester).debugSession.viewState.value;

  testWidgets(
    'is a film with its time and no more, and nobody hears that it was watched',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film());
      await plays(tester, const [0, 1, 40]);
      await revealPlayerControls(tester);
      expect(find.text('40:00 / --:--'), findsOneWidget);
      expect(find.text(l10n.live), findsNothing);

      engine.calls.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      expect(engine.calls, isEmpty);
      expect(
        (view(tester).stage, view(tester).ended),
        (PlayerStage.playing, null),
      );
      expect(opens(engine), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(history.writes, isEmpty);
      expect(trackers.calls, isEmpty);
    },
  );

  testWidgets(
    'gets its length while it plays, and is a film like any other from then on',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film());
      await plays(tester, const [0, 1, 40]);
      await revealPlayerControls(tester);
      final before = view(tester);
      engine.calls.clear();
      await plays(tester, const [40], length: filmLength);
      expect(engine.calls, isEmpty, reason: 'nothing moves under the viewer');
      expect(view(tester).stage, before.stage);
      expect(view(tester).ended, isNull);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect(find.text('40:00 / 1:30:00'), findsOneWidget);
      expect(find.text(l10n.live), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(engine.calls.single, startsWith('seek:24'));
      await plays(tester, const [41], length: filmLength);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(history.writes.last.position, 41 * 60 * 1000);
      expect(history.writes.last.duration, filmLength.inMilliseconds);
      expect(trackers.calls.first, startsWith('start:'));
      expect(
        trackers.calls.where((call) => call.startsWith('watched')),
        isEmpty,
      );
    },
  );

  testWidgets(
    'is over where it ends, when that is about as long as its page says',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film(minutes: 90));
      await plays(tester, const [1, 40, 86]);
      await ends(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      expect(opens(engine), hasLength(1));
      final last = history.writes.single;
      expect(last.position, last.duration, reason: 'it was seen to its end');
    },
  );

  testWidgets(
    'has broken off where its page says there is much more of it',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film(minutes: 90), links: const [_url, _other]);
      await plays(tester, const [1, 20]);
      for (var opened = 2; opened < 7; opened++) {
        await ends(tester);
        expect(opens(engine), hasLength(opened));
        if (opens(engine).last.contains(_other)) break;
        await plays(tester, const [20]);
      }
      expect(opens(engine).last, 'open:$_other@1200000');
      expect(view(tester).ended, isNull);
      expect(history.writes, isEmpty);
    },
  );

  for (final (what, picture) in const [
    ('with a last picture', true),
    ('without one', false),
  ]) {
    testWidgets(
      'is opened once more when nobody knows better, and over when it ends '
      'there again, $what',
      variant: texturePlatform,
      (tester) async {
        await open(tester, _film());
        await plays(tester, const [1, 40, 86]);
        await ends(tester);
        expect(opens(engine).last, 'open:$_url@5160000');
        if (picture) await plays(tester, const [86]);
        await ends(tester);
        expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
        expect(opens(engine), hasLength(2));
      },
    );
  }

  testWidgets(
    'is none of the clips that a host shows in its place: the next link has '
    'its turn',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film(), links: const [_url, _other]);
      for (var opened = 2; opened < 7; opened++) {
        await report(
          tester,
          engine,
          position: const Duration(seconds: 30),
          duration: Duration.zero,
        );
        await ends(tester);
        expect(opens(engine), hasLength(opened));
        if (opens(engine).last.contains(_other)) break;
      }
      expect(opens(engine).last, contains(_other));
      expect(view(tester).ended, isNull);
      expect(history.writes, isEmpty);
    },
  );

  testWidgets(
    'as an episode it offers the next one at its end and not before',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        MultimediaItem(
          title: 'Show',
          url: 'https://a.test/show',
          posterUrl: '',
          provider: 'Remote',
          contentType: MultimediaContentType.series,
          episodes: _episodes,
        ),
        episode: _episodes.first,
      );
      await plays(tester, const [0, 1, 20, 44]);
      expect(find.byKey(PlayerKeys.upNextCard), findsNothing);
      expect(opens(engine), ['open:${_episodes[0].url}@0']);
      await ends(tester);
      expect(opens(engine).last, 'open:${_episodes[1].url}@0');
    },
  );
}
