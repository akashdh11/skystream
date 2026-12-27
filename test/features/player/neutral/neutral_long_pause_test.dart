/// A viewer who comes back to a film after a long pause, or after a long time
/// away from the app.
library;

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

StreamResult _link(String mirror, String age) => StreamResult(
  url: 'https://$mirror.test/film.mp4?at=$age',
  source: 'Mirror $mirror',
);

final _channel = MultimediaItem(
  title: 'Channel',
  url: 'https://example.com/channel',
  posterUrl: '',
  contentType: MultimediaContentType.livestream,
);

const _at = Duration(minutes: 2);
const _loaded = Duration(minutes: 2, seconds: 30);

void main() {
  late FakePlayerEngine engine;

  /// The links whose server was asked, and what it said, zero for nothing.
  late List<String> looks;
  late int status;

  /// How often new ones were asked for, and what came.
  late int asked;
  late FutureOr<List<StreamResult>?> Function() links;

  setUp(() {
    installEngineMocks();
    FakeWakelock.install();
    engine = FakePlayerEngine();
    looks = [];
    status = 206;
    asked = 0;
    links = () => [_link('a', 'new'), _link('b', 'new')];
  });
  tearDown(removeEngineMocks);

  Future<CheckResult> check(StreamResult link) async {
    looks.add(link.url);
    if (status == 0) return noAnswer;
    return status == 206
        ? answeringCheck(link)
        : CheckResult(
            kind: CheckClass.gone,
            outcome: ProbeOutcome.unhealthy,
            status: status,
          );
  }

  Future<List<StreamResult>?> reload({
    required MultimediaItem item,
    required Episode? episode,
    required String videoUrl,
    required StreamResult playing,
    required bool quietly,
    required CallScope scope,
  }) async {
    asked++;
    return links();
  }

  Future<void> play(WidgetTester tester, {MultimediaItem? item}) async {
    await pumpPlayerOn(
      tester,
      engine,
      item: item,
      preloadedStreams: [_link('a', 'old'), _link('b', 'old')],
      overrides: [
        sourceCheckProvider.overrideWithValue(check),
        linkReloadProvider.overrideWithValue(reload),
      ],
    );
    await firstFrame(tester, engine);
    looks.clear();
  }

  Future<void> stands(
    WidgetTester tester, {
    required bool paused,
    Duration at = _at,
  }) => report(tester, engine, paused: paused, position: at, buffered: _loaded);

  /// The film of [play], paused at [_at] for [time].
  Future<void> pauseFor(WidgetTester tester, Duration time) async {
    await stands(tester, paused: false);
    unawaited(playerHooks(tester).debugPlayback.pause());
    await stands(tester, paused: true);
    await tester.pump(time);
  }

  /// The viewer moves the mouse, or touches the picture.
  Future<void> isThere(WidgetTester tester) async {
    playerHooks(tester).debugChrome.poke();
    await settle(tester);
  }

  for (final refusal in [403, 404]) {
    testWidgets(
      'a link that ran out in a long pause ($refusal) is replaced before they '
      'press Play',
      (tester) async {
        status = refusal;
        await play(tester);
        await pauseFor(tester, const Duration(minutes: 11));
        expect(looks, isEmpty, reason: 'nobody is there');
        expect(asked, 0);

        await isThere(tester);
        expect(looks, [_link('a', 'old').url]);
        expect(asked, 1);
        expect(opens(engine), hasLength(2));
        expect(opens(engine).last, endsWith('at=new@120000:paused'));
        expect(find.byKey(PlayerKeys.startupView), findsNothing);
        await stands(tester, paused: true);
        await isThere(tester);
        expect(looks, hasLength(1));
      },
      variant: texturePlatform,
    );
  }

  testWidgets(
    'one that still works is left alone, and looked at again after as '
    'long',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await pauseFor(tester, const Duration(minutes: 9));
      await isThere(tester);
      expect(looks, isEmpty);
      await tester.pump(const Duration(minutes: 1));
      for (var i = 0; i < 3; i++) {
        await isThere(tester);
      }
      expect(looks, hasLength(1));
      await tester.pump(const Duration(minutes: 10));
      await isThere(tester);
      expect(looks, hasLength(2));
      expect(asked, 0);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'a device that has only just woken has no network yet: it is looked at as '
    'they touch it again',
    variant: texturePlatform,
    (tester) async {
      status = 0;
      await play(tester);
      await pauseFor(tester, const Duration(hours: 1));
      await isThere(tester);
      await isThere(tester);
      expect(looks, hasLength(1));
      expect(asked, 0);

      status = 403;
      await tester.pump(const Duration(seconds: 5));
      await isThere(tester);
      expect(looks, hasLength(2));
      expect(asked, 1);
      expect(opens(engine).last, endsWith('at=new@120000:paused'));
    },
  );

  testWidgets(
    'it is looked at too as the app comes back, and the bars are up',
    (tester) async {
      status = 403;
      await play(tester);
      await stands(tester, paused: false);
      final chrome = playerHooks(tester).debugChrome..dismiss();
      await tester.pump();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await stands(tester, paused: true);
      await tester.pump(const Duration(minutes: 11));
      expect(looks, isEmpty);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(looks, hasLength(1));
      expect(opens(engine).last, endsWith('at=new@120000:paused'));
      expect(chrome.value, isTrue);
    },
  );

  testWidgets(
    'played on at once, it plays what is loaded, and the new link opens '
    'as that runs out',
    variant: texturePlatform,
    (tester) async {
      status = 403;
      await play(tester);
      await pauseFor(tester, const Duration(hours: 1));
      // On a headset: nobody has touched the player.
      await stands(tester, paused: false);
      await settle(tester);
      expect(asked, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(opens(engine), hasLength(1));
      await stands(tester, paused: false, at: const Duration(seconds: 146));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(opens(engine), hasLength(2));
      expect(opens(engine).last, endsWith('at=new@146000'));
    },
  );

  testWidgets('without a new link the film stays as it is', (tester) async {
    status = 403;
    links = () => null;
    await play(tester);
    await pauseFor(tester, const Duration(minutes: 11));
    await isThere(tester);
    expect(asked, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(opens(engine), hasLength(1));
    expect(find.byKey(PlayerKeys.startupView), findsNothing);
    expect(find.byKey(PlayerKeys.statusNotice), findsNothing);
  }, variant: texturePlatform);

  group('a channel that is played on after a pause', () {
    Future<void> shows(
      WidgetTester tester, {
      required bool paused,
      required Duration from,
    }) => report(
      tester,
      engine,
      paused: paused,
      position: _at,
      window: (from, from + const Duration(minutes: 3)),
    );

    for (final (gone, from) in [
      (true, const Duration(minutes: 7)),
      (false, const Duration(seconds: 90)),
    ]) {
      testWidgets(
        gone ? 'goes live where its place has gone' : 'and else stays there',
        (tester) async {
          await play(tester, item: _channel);
          await shows(tester, paused: false, from: Duration.zero);
          unawaited(playerHooks(tester).debugPlayback.pause());
          await shows(tester, paused: true, from: Duration.zero);
          await shows(tester, paused: true, from: from);
          expect(engine.calls, isNot(contains('live-edge')));
          await shows(tester, paused: false, from: from);
          expect(
            engine.calls.where((call) => call == 'live-edge'),
            hasLength(gone ? 1 : 0),
          );
        },
        variant: texturePlatform,
      );
    }
  });
}
