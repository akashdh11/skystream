/// A source whose sound can't be had while its picture plays: the film goes on in
/// another one at the same second, or whoever picked it is told.
library;

import 'package:flutter/widgets.dart' show Locale, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart'
    show activeProviderProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _place = Duration(minutes: 10);

StreamResult _link(String host, {String says = ''}) => StreamResult(
  url: 'https://$host.test/film.m3u8',
  source: '1080p$says',
  quality: 1080,
  providerName: 'Alpha',
);

MultimediaItem _title({bool isChannel = false}) => MultimediaItem(
  title: 'Harbour Lights',
  url: 'https://site.test/film',
  posterUrl: '',
  provider: 'Alpha',
  contentType: isChannel
      ? MultimediaContentType.livestream
      : MultimediaContentType.movie,
);

/// Gives the film's links, best first.
class _Plugin extends SkyStreamProvider {
  _Plugin(this.links);

  final List<StreamResult> links;

  @override
  String get name => 'Alpha';
  @override
  String get packageName => 'test.alpha';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => links;
}

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  /// The hosts that refuse everything.
  late Set<String> dead;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
    dead = {};
  });
  tearDown(removeEngineMocks);

  Future<void> online(Future<void> Function() body) => http.runWithClient(
    body,
    () => MockClient(
      (request) async => dead.contains(request.url.host.split('.').first)
          ? http.Response('', 404)
          : http.Response(
              '#EXTM3U\n',
              200,
              headers: {'content-type': 'application/vnd.apple.mpegurl'},
            ),
    ),
  );

  Future<void> opensFirstOf(
    WidgetTester tester,
    List<StreamResult> links, {
    bool picked = false,
    bool isChannel = false,
  }) async {
    final title = _title(isChannel: isChannel);
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      item: title,
      videoUrl: title.url,
      preloadedStreams: picked ? links : null,
      isPicked: picked,
      overrides: [activeProviderProvider.overrideWithValue(_Plugin(links))],
    );
    await settle(tester);
    expect(opens(engine), hasLength(1));
  }

  Future<void> pictureComes(
    WidgetTester tester, {
    bool isChannel = false,
  }) async {
    await report(
      tester,
      engine,
      position: _place,
      duration: isChannel ? Duration.zero : filmLength,
    );
    await settle(tester);
  }

  Future<void> plays(
    WidgetTester tester,
    List<StreamResult> links, {
    bool picked = false,
    bool isChannel = false,
  }) async {
    await opensFirstOf(tester, links, picked: picked, isChannel: isChannel);
    await pictureComes(tester, isChannel: isChannel);
    engine.calls.clear();
  }

  Future<void> losesSound(WidgetTester tester) async {
    engine.send(const SoundMissing());
    await settle(tester);
  }

  String? toast(WidgetTester tester) => playerHooks(tester).debugToast?.message;

  Matcher opened(List<String> hosts) => equals([
    for (final host in hosts)
      'open:https://$host.test/film.m3u8@${_place.inMilliseconds}',
  ]);

  /// Ends the film, so that no timer outlives the test.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets(
    'the film goes on in the next one at the same second, under the bars',
    (tester) => online(() async {
      await plays(tester, [_link('a'), _link('b'), _link('c')]);
      await losesSound(tester);
      expect(opens(engine), opened(['b']));
      expect(engine.lastKeepPicture, isTrue);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);

      await pictureComes(tester);
      expect(find.text(l10n.playerReconnecting), findsNothing);
      expect(toast(tester), isNull, reason: 'it is heard, that says it');
      final panel = playerHooks(tester).debugSession.panelData.value;
      expect(panel.currentSourceIndex, 1);
      expect(panel.failedSources, isEmpty, reason: 'it can be picked again');
      await leave(tester);
    }),
  );

  testWidgets(
    'one that says so before its first picture is left once that is up',
    (tester) => online(() async {
      await opensFirstOf(tester, [_link('a'), _link('b')]);
      engine.calls.clear();
      await losesSound(tester);
      expect(opens(engine), isEmpty);
      await pictureComes(tester);
      expect(opens(engine), hasLength(1));
      expect(opens(engine).single, startsWith('open:https://b.test/'));
      await leave(tester);
    }),
  );

  for (final onTitle in [true, false]) {
    testWidgets(
      'whoever has picked it ${onTitle ? 'on the title\'s page' : 'here'} '
      'keeps it, and is told once',
      (tester) => online(() async {
        await plays(tester, [_link('a'), _link('b')], picked: onTitle);
        if (!onTitle) {
          playerHooks(tester).debugPickSource(1);
          await settle(tester);
          await pictureComes(tester);
          engine.calls.clear();
        }
        await losesSound(tester);
        expect(opens(engine), isEmpty);
        expect(find.text(l10n.playerAudioNotPlayable), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(l10n.playerAudioNotPlayable), findsNothing);
        await losesSound(tester);
        expect(find.text(l10n.playerAudioNotPlayable), findsNothing);
        await leave(tester);
      }),
    );
  }

  testWidgets(
    'whoever has picked the sound keeps the source',
    (tester) => online(() async {
      await plays(tester, [_link('a'), _link('b')]);
      const hindi = TrackInfo(
        ref: TrackRef(TrackType.audio, 'hi'),
        label: 'Hindi',
        language: 'hi',
      );
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.audio, 'en'),
          label: 'English',
          language: 'en',
          selected: true,
        ),
        hindi,
      ]);
      await settle(tester);
      playerHooks(tester).debugSession.tracks.audioPicked(hindi);
      await losesSound(tester);
      expect(opens(engine), isEmpty);
      expect(toast(tester), l10n.playerAudioNotPlayable);
      await leave(tester);
    }),
  );

  testWidgets(
    'with nothing else left the film stays, and that is said',
    (tester) => online(() async {
      await plays(tester, [
        _link('a', says: ' English'),
        _link('b', says: ' Hindi'),
      ]);
      await losesSound(tester);
      expect(opens(engine), isEmpty, reason: 'that is another language');
      expect(toast(tester), l10n.playerAudioNotPlayable);
      await leave(tester);
    }),
  );

  testWidgets(
    'two that are silent as well are enough',
    (tester) => online(() async {
      await plays(tester, [_link('a'), _link('b'), _link('c'), _link('d')]);
      await losesSound(tester);
      await pictureComes(tester);
      await losesSound(tester);
      expect(opens(engine), opened(['b', 'c']));
      await pictureComes(tester);
      expect(toast(tester), isNull);
      await losesSound(tester);
      expect(opens(engine), hasLength(2));
      expect(toast(tester), l10n.playerAudioNotPlayable);
      await leave(tester);
    }),
  );

  testWidgets(
    'one that will not play gives the film back without a word, and the next '
    'has a try',
    (tester) => online(() async {
      await plays(tester, [_link('a'), _link('b'), _link('c')]);
      await losesSound(tester);
      engine.fail(FailureKind.source);
      for (var i = 0; i < 40 && opens(engine).length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(opens(engine), opened(['b', 'a']));
      await pictureComes(tester);
      expect(toast(tester), isNull);
      await losesSound(tester);
      expect(opens(engine), opened(['b', 'a', 'c']));
      await leave(tester);
    }),
  );

  testWidgets(
    'one that nobody has looked at is asked first, and a dead one is passed over',
    (tester) => online(() async {
      dead = {'b', 'c', 'd'};
      await plays(tester, [for (final host in 'abcde'.split('')) _link(host)]);
      await losesSound(tester);
      await settle(tester);
      expect(opens(engine), opened(['e']));
      await leave(tester);
    }),
  );

  testWidgets(
    'a channel goes on in the next one, wherever that is',
    (tester) => online(() async {
      await plays(tester, [_link('a'), _link('b')], isChannel: true);
      await losesSound(tester);
      expect(opens(engine), hasLength(1));
      expect(opens(engine).single, startsWith('open:https://b.test/'));
      expect(
        opens(engine).single,
        isNot(contains('@${_place.inMilliseconds}')),
      );
      await leave(tester);
    }),
  );
}
