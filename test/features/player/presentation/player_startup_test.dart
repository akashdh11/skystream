/// The start-up page on the real screen: the check that a plugin's links wait
/// for, another maker's player, and the list that somebody chooses from. How it
/// looks and who has the focus is `startup_view_test.dart`'s.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        SettingsPage,
        StreamResult,
        kTmdbItemSource;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/every_second.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/addon_meta.dart';
import 'package:skystream/features/player/data/registry/addon_repository.dart';
import 'package:skystream/features/player/data/registry/addon_stream_service.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../../support/fake_episode_links.dart';
import '../../../support/fake_title_downloads.dart';
import '../../developer/support/fakes.dart' show FakeNavigator;
import '../stremio_fakes.dart';
import '../support/neutral_player_harness.dart';
import '../support/stand_in_host_checks.dart';
import '../vlc_screen_harness.dart';

const _ok = LogicalKeyboardKey.select;
const _down = LogicalKeyboardKey.arrowDown;

const _film = StreamResult(url: 'https://a.test/film.mkv', source: 'A 1080p');
const _other = StreamResult(url: 'https://b.test/film.mkv', source: 'B 720p');

/// A plugin whose links wait until the test gives them.
class _Plugin extends SkyStreamProvider {
  final asks = <Completer<List<StreamResult>>>[];

  @override
  String get name => 'Nimbus';
  @override
  String get packageName => 'test.nimbus';
  @override
  String? get checkSource => 'js:nimbus';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) {
    final ask = Completer<List<StreamResult>>();
    asks.add(ask);
    return ask.future;
  }
}

class _Manager extends ExtensionManager {
  _Manager(this.plugin);

  final SkyStreamProvider plugin;

  @override
  List<SkyStreamProvider> build() => [plugin];
}

/// Starts nothing, and answers what the test says.
class _Starter implements ExternalStarter {
  final calls = <ExternalCall>[];
  ExternalOutcome outcome = ExternalOutcome.started;

  /// What a start takes its time for.
  Completer<void>? takes;

  @override
  Future<ExternalOutcome> start(ExternalCall call) async {
    calls.add(call);
    await takes?.future;
    return outcome;
  }
}

/// A store in which every title was left at 40:00.
class _LeftAtForty extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => (
    positionMs: const Duration(minutes: 40).inMilliseconds,
    durationMs: filmLength.inMilliseconds,
    updatedAtMs: 0,
  );
}

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await settle(tester);
  }

  /// Until a press counts again after the focus has moved by itself.
  Future<void> calm(WidgetTester tester) =>
      tester.pump(StartupModel.settles + const Duration(milliseconds: 50));

  Future<void> refuse(WidgetTester tester, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      engine.fail(FailureKind.unsupported);
      await settle(tester);
    }
    await calm(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a title whose extension is missing says so, and leads to the '
      'extensions', (tester) async {
    final navigator = FakeNavigator();
    await pumpPlayerOn(
      tester,
      engine,
      pushed: true,
      item: MultimediaItem(
        title: 'Film',
        url: 'https://gone.test/film',
        posterUrl: '',
        provider: 'test.gone',
      ),
      videoUrl: 'https://gone.test/film',
      overrides: [
        appNavigatorProvider.overrideWithValue(navigator),
        activeProviderProvider.overrideWithValue(null),
      ],
    );
    await settle(tester);
    expect(
      find.text("This title's extension isn't installed, or it's switched off"),
      findsOneWidget,
    );
    await calm(tester);
    await press(tester, _ok);
    expect(navigator.pages, [SettingsPage.extensions]);
    expect(find.byType(PlayerScreen), findsNothing);
  });

  group('the check that the links wait for', () {
    late StandInHostChecks checks;
    late _Plugin plugin;

    setUp(() {
      checks = StandInHostChecks();
      plugin = _Plugin();
    });

    Future<void> ask(WidgetTester tester) async {
      await pumpPlayerOn(
        tester,
        engine,
        item: MultimediaItem(
          title: 'Film',
          url: 'https://nimbus.test/film',
          posterUrl: '',
          provider: 'test.nimbus',
        ),
        videoUrl: 'https://nimbus.test/film',
        overrides: [
          hostChecksProvider.overrideWithValue(checks),
          extensionManagerProvider.overrideWith(() => _Manager(plugin)),
        ],
      );
      await settle(tester);
      expect(plugin.asks, hasLength(1));
    }

    testWidgets('is said and counted while it is being tried', (tester) async {
      await ask(tester);
      checks.met('nimbus.test', source: 'js:nimbus');
      await tester.pump();
      // It counts by itself, and stops with the check.
      for (var seconds = 0; seconds < 3; seconds++) {
        expect(
          find.textContaining('Checking nimbus.test automatically… $seconds s'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 1));
      }
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PlayerScreen)),
      );
      expect(container.read(everySecondProvider.exists), isTrue);
      checks.met(
        'nimbus.test',
        source: 'js:nimbus',
        state: HostCheckState.cleared,
      );
      await tester.pump();
      expect(container.read(everySecondProvider.exists), isFalse);
      expect(find.textContaining('nimbus.test'), findsNothing);
      expect(find.textContaining('Nimbus'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('of another extension is none of its business', (tester) async {
      await ask(tester);
      checks.met('lumen.test', source: 'js:lumen');
      await tester.pump();
      expect(find.textContaining('lumen.test'), findsNothing);
      await leave(tester);
    });

    testWidgets('from before the wait says nothing of it', (tester) async {
      await ask(tester);
      checks.met(
        'nimbus.test',
        source: 'js:nimbus',
        state: HostCheckState.needsPerson,
        ago: const Duration(minutes: 1),
      );
      await settle(tester);
      expect(find.textContaining('nimbus.test'), findsNothing);
      expect(find.text('Verify'), findsNothing);
      await leave(tester);
    });

    for (final (state, words) in [
      (HostCheckState.opening, 'Opening nimbus.test'),
      (HostCheckState.outdated, 'Update Android System WebView'),
      (HostCheckState.ineffective, 'The check passed, but this site still'),
      (HostCheckState.keepsAsking, 'This site keeps asking'),
    ]) {
      testWidgets('says how it stands: ${state.name}', (tester) async {
        await ask(tester);
        checks.met('nimbus.test', source: 'js:nimbus', state: state);
        await settle(tester);
        expect(find.textContaining(words), findsOneWidget);

        // It is still the reason once nothing was found, unless it is only
        // under way.
        plugin.asks.single.complete(const []);
        await settle(tester);
        expect(find.text('Try again'), findsOneWidget);
        expect(
          find.textContaining(words),
          state.pending ? findsNothing : findsOneWidget,
        );
        await leave(tester);
      });
    }

    testWidgets('that needs somebody has Verify, and the links go on', (
      tester,
    ) async {
      await ask(tester);
      checks.met(
        'nimbus.test',
        source: 'js:nimbus',
        state: HostCheckState.needsPerson,
      );
      await settle(tester);
      expect(
        find.textContaining('nimbus.test needs a quick check'),
        findsOneWidget,
      );
      expect(find.text('Verify'), findsOneWidget);
      await calm(tester);
      await press(tester, _ok);
      expect(checks.verified, ['nimbus.test']);
      // The plugin still waits for its answer: it isn't asked a second time.
      expect(plugin.asks, hasLength(1));
      plugin.asks.single.complete([_film]);
      await settle(tester);
      expect(opens(engine), ['open:${_film.url}@0']);
      await leave(tester);
    });

    testWidgets('no longer wants its page once the person has left', (
      tester,
    ) async {
      final cleared = Completer<bool>();
      checks.clears = (_) => cleared.future;
      await ask(tester);
      checks.met(
        'nimbus.test',
        source: 'js:nimbus',
        state: HostCheckState.needsPerson,
      );
      await settle(tester);
      await calm(tester);
      await press(tester, _ok);
      expect(checks.stillWanted!(), isTrue);
      await leave(tester);
      expect(checks.stillWanted!(), isFalse);
      cleared.complete(false);
      await tester.pump();
    });

    for (final clears in [true, false]) {
      testWidgets('after the plugin has given up, Verify asks it '
          '${clears ? 'once more' : 'only if the site let us in'}', (
        tester,
      ) async {
        checks.clears = (_) => clears;
        await ask(tester);
        checks.met(
          'nimbus.test',
          source: 'js:nimbus',
          state: HostCheckState.needsPerson,
        );
        plugin.asks.single.complete(const []);
        await settle(tester);
        await calm(tester);
        expect(find.text('Verify'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        await press(tester, _ok);
        expect(checks.verified, ['nimbus.test']);
        expect(plugin.asks, hasLength(clears ? 2 : 1));
        await leave(tester);
      });
    }

    testWidgets('that is passed after the plugin has given up lets it ask once '
        'more by itself', (tester) async {
      await ask(tester);
      void stands(HostCheckState state) =>
          checks.met('nimbus.test', source: 'js:nimbus', state: state);
      // The site's page has come up by itself, and the person takes their time.
      stands(HostCheckState.opening);
      plugin.asks.single.complete(const []);
      await settle(tester);
      expect(plugin.asks, hasLength(1));
      stands(HostCheckState.cleared);
      await settle(tester);
      expect(plugin.asks, hasLength(2));
      expect(checks.verified, isEmpty);

      // Once: it is no check that keeps the links away now.
      plugin.asks.last.complete(const []);
      await settle(tester);
      stands(HostCheckState.cleared);
      await settle(tester);
      expect(plugin.asks, hasLength(2));
      await leave(tester);
    });

    testWidgets('that is passed while the site refuses us all the same asks '
        'nobody again, and is said', (tester) async {
      await ask(tester);
      for (final state in [
        HostCheckState.opening,
        HostCheckState.cleared,
        HostCheckState.ineffective,
      ]) {
        checks.met('nimbus.test', source: 'js:nimbus', state: state);
        await settle(tester);
      }
      plugin.asks.single.complete(const []);
      await settle(tester);
      expect(plugin.asks, hasLength(1));
      expect(
        find.textContaining('The check passed, but this site still'),
        findsOneWidget,
      );
      await leave(tester);
    });

    testWidgets('that is passed before the plugin has given up counts too: it '
        'asks once more, and by itself no oftener', (tester) async {
      await ask(tester);
      Future<void> stands(HostCheckState state) async {
        checks.met('nimbus.test', source: 'js:nimbus', state: state);
        await settle(tester);
      }

      Future<void> givesUp() async {
        plugin.asks.last.complete(const []);
        await settle(tester);
      }

      // The request that waited is over, and the plugin still tries others.
      await stands(HostCheckState.needsPerson);
      await stands(HostCheckState.cleared);
      expect(plugin.asks, hasLength(1));
      await givesUp();
      expect(plugin.asks, hasLength(2));

      // A site that asks again and again doesn't keep it going.
      await stands(HostCheckState.opening);
      await givesUp();
      await stands(HostCheckState.cleared);
      expect(plugin.asks, hasLength(2));

      // Whoever presses Try again starts anew.
      await calm(tester);
      await press(tester, _ok);
      expect(plugin.asks, hasLength(3));
      await stands(HostCheckState.opening);
      await givesUp();
      await stands(HostCheckState.cleared);
      expect(plugin.asks, hasLength(4));
      await leave(tester);
    });

    testWidgets('that Verify passes before the plugin has given up counts '
        'too', (tester) async {
      await ask(tester);
      checks.met(
        'nimbus.test',
        source: 'js:nimbus',
        state: HostCheckState.needsPerson,
      );
      await settle(tester);
      await calm(tester);
      await press(tester, _ok);
      expect(checks.verified, ['nimbus.test']);
      expect(plugin.asks, hasLength(1));
      plugin.asks.single.complete(const []);
      await settle(tester);
      expect(plugin.asks, hasLength(2));
      await leave(tester);
    });

    testWidgets("that is passed behind another site's page is not forgotten", (
      tester,
    ) async {
      final seen = Completer<bool>();
      checks.clears = (_) => seen.future;
      await ask(tester);
      void stands(String host, HostCheckState state) =>
          checks.met(host, source: 'js:nimbus', state: state);
      stands('one.test', HostCheckState.opening);
      stands('two.test', HostCheckState.needsPerson);
      plugin.asks.single.complete(const []);
      await settle(tester);
      await calm(tester);
      await press(tester, _ok);
      expect(checks.verified, ['two.test']);
      stands('one.test', HostCheckState.cleared);
      await settle(tester);
      expect(plugin.asks, hasLength(1));

      // Closed, without a word about the second one.
      seen.complete(false);
      await settle(tester);
      expect(plugin.asks, hasLength(2));
      await leave(tester);
    });

    testWidgets('that is passed late leaves a list of links alone', (
      tester,
    ) async {
      await ask(tester);
      plugin.asks.single.complete(const [_film]);
      await settle(tester);
      await refuse(tester);
      expect(find.text('Try again'), findsOneWidget);
      for (final state in [HostCheckState.checking, HostCheckState.cleared]) {
        checks.met('nimbus.test', source: 'js:nimbus', state: state);
        await settle(tester);
      }
      expect(plugin.asks, hasLength(1));
      expect(find.text('Try again'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('leaves the page as it is while Verify shows it, and one press '
        'is enough', (tester) async {
      final seen = Completer<bool>();
      checks.clears = (_) => seen.future;
      await ask(tester);
      void stands(HostCheckState state) =>
          checks.met('nimbus.test', source: 'js:nimbus', state: state);
      stands(HostCheckState.needsPerson);
      plugin.asks.single.complete(const []);
      await settle(tester);
      await calm(tester);
      await press(tester, _ok);

      // Its page is on its way, or lies over ours.
      stands(HostCheckState.opening);
      await settle(tester);
      expect(
        find.textContaining('nimbus.test needs a quick check'),
        findsOneWidget,
      );
      expect(find.text('Verify'), findsOneWidget);
      await calm(tester);
      await press(tester, _ok);
      expect(checks.verified, ['nimbus.test']);

      // The person has closed it: the same button still has the focus.
      stands(HostCheckState.needsPerson);
      seen.complete(false);
      await settle(tester);
      checks.clears = (_) => true;
      await calm(tester);
      await press(tester, _ok);
      expect(checks.verified, ['nimbus.test', 'nimbus.test']);
      expect(plugin.asks, hasLength(2));
      await leave(tester);
    });

    testWidgets("that a Stremio title's add-on met has Verify too", (
      tester,
    ) async {
      final addon = FakeStreamService(const []);
      await pumpPlayerOn(
        tester,
        engine,
        item: MultimediaItem(
          title: 'Film',
          url: 'cnc:film',
          posterUrl: '',
          provider: 'Bridge',
          source: kAddonItemSource,
          addonUrl: kBridgeUrl,
          addonType: 'other',
        ),
        videoUrl: 'cnc:film',
        overrides: [
          hostChecksProvider.overrideWithValue(checks),
          addonRepositoryProvider.overrideWith(BridgeRepo.new),
          addonStreamServiceProvider.overrideWithValue(addon),
        ],
      );
      await settle(tester);
      expect(addon.asked, hasLength(1));
      checks
        ..met(
          'bridge.test',
          source: ExtensionIds.stremio(kBridgeUrl).label,
          state: HostCheckState.needsPerson,
        )
        ..met('other.test', source: 'stremio:other.test');
      await settle(tester);
      await calm(tester);
      expect(
        find.textContaining('bridge.test needs a quick check'),
        findsOneWidget,
      );
      expect(find.textContaining('other.test'), findsNothing);
      await press(tester, _ok);
      expect(checks.verified, ['bridge.test']);
      expect(addon.again, [false, true], reason: 'a kept answer has failed');
      await leave(tester);
    });

    testWidgets("that one of a TMDB title's finders met is said until there "
        'are links', (tester) async {
      final found = Completer<List<StreamResult>>();
      final finders = FakeEpisodeLinks()..onFind = (_, _) => found.future;
      await pumpPlayerOn(
        tester,
        engine,
        item: MultimediaItem(
          title: 'Film',
          url: 'tmdb:1',
          posterUrl: '',
          source: kTmdbItemSource,
          tmdbId: 1,
          contentType: MultimediaContentType.movie,
        ),
        videoUrl: 'tmdb:1',
        overrides: [
          hostChecksProvider.overrideWithValue(checks),
          episodeLinksProvider.overrideWithValue(finders),
        ],
      );
      await settle(tester);
      expect(finders.calls, hasLength(1));
      checks
        ..met(
          'first.test',
          source: 'stremio:first.test',
          state: HostCheckState.needsPerson,
        )
        ..met(
          'second.test',
          source: 'stremio:second.test',
          state: HostCheckState.cleared,
        );
      await settle(tester);
      expect(
        find.textContaining('first.test needs a quick check'),
        findsOneWidget,
      );
      expect(find.text('Verify'), findsOneWidget);
      found.complete(const [_film]);
      await settle(tester);
      expect(opens(engine), ['open:${_film.url}@0']);
      expect(find.text('Verify'), findsNothing);
      await leave(tester);
    });

    testWidgets("that is passed after all of a TMDB title's finders have given "
        'up lets them be asked once more', (tester) async {
      final finders = FakeEpisodeLinks()..onFind = (_, _) async => const [];
      final again = Completer<List<StreamResult>>();
      await pumpPlayerOn(
        tester,
        engine,
        item: MultimediaItem(
          title: 'Film',
          url: 'tmdb:1',
          posterUrl: '',
          source: kTmdbItemSource,
          tmdbId: 1,
          contentType: MultimediaContentType.movie,
        ),
        videoUrl: 'tmdb:1',
        overrides: [
          hostChecksProvider.overrideWithValue(checks),
          episodeLinksProvider.overrideWithValue(finders),
        ],
      );
      await settle(tester);
      expect(finders.calls, hasLength(1));
      void stands(String host, HostCheckState state) =>
          checks.met(host, source: 'stremio:$host', state: state);
      stands('first.test', HostCheckState.opening);
      stands('second.test', HostCheckState.opening);
      await settle(tester);
      finders.onFind = (_, _) => again.future;
      stands('first.test', HostCheckState.cleared);
      // Heard before the page is drawn anew.
      await tester.idle();
      stands('second.test', HostCheckState.cleared);
      await settle(tester);
      expect(finders.calls, hasLength(2), reason: 'once for them both');
      await leave(tester);
    });

    for (final needsPerson in [false, true]) {
      testWidgets("that this device's browser is too old for says why nobody "
          'found a TMDB title${needsPerson ? ', unless one has Verify' : ''}', (
        tester,
      ) async {
        final found = Completer<List<StreamResult>>();
        final finders = FakeEpisodeLinks()..onFind = (_, _) => found.future;
        await pumpPlayerOn(
          tester,
          engine,
          item: MultimediaItem(
            title: 'Film',
            url: 'tmdb:1',
            posterUrl: '',
            source: kTmdbItemSource,
            tmdbId: 1,
            contentType: MultimediaContentType.movie,
          ),
          videoUrl: 'tmdb:1',
          overrides: [
            hostChecksProvider.overrideWithValue(checks),
            episodeLinksProvider.overrideWithValue(finders),
          ],
        );
        await settle(tester);
        if (needsPerson) {
          checks.met(
            'first.test',
            source: 'stremio:first.test',
            state: HostCheckState.needsPerson,
          );
        }
        checks.met(
          'second.test',
          source: 'stremio:second.test',
          state: HostCheckState.outdated,
        );
        await settle(tester);
        final tooOld = find.textContaining('Update Android System WebView');
        expect(tooOld, findsNothing, reason: 'others may still find some');
        found.complete(const []);
        await settle(tester);
        expect(find.text('Try again'), findsOneWidget);
        expect(tooOld, needsPerson ? findsNothing : findsOneWidget);
        expect(
          find.text('Verify'),
          needsPerson ? findsOneWidget : findsNothing,
        );
        await leave(tester);
      });
    }

    group('once a link has run out', () {
      final first = ExtensionIds.stremio('https://first.test/manifest.json');
      final second = ExtensionIds.stremio('https://second.test/manifest.json');
      final tmdb = MultimediaItem(
        title: 'Film',
        url: 'tmdb:1',
        posterUrl: '',
        source: kTmdbItemSource,
        tmdbId: 1,
        contentType: MultimediaContentType.movie,
      );
      final stremio = MultimediaItem(
        title: 'Film',
        url: 'cnc:film',
        posterUrl: '',
        provider: 'Bridge',
        source: kAddonItemSource,
        addonUrl: kBridgeUrl,
        addonType: 'other',
      );
      final nimbus = MultimediaItem(
        title: 'Film',
        url: 'https://nimbus.test/film',
        posterUrl: '',
        provider: 'test.nimbus',
      );
      late List<StreamResult> asked;

      /// Everybody who is asked for a TMDB title's links at its start.
      late FakeEpisodeLinks finders;

      /// Whoever gave a link is asked for a new one: its site wants a person.
      late List<StreamResult> Function(StreamResult) answer;

      setUp(() {
        asked = [];
        finders = FakeEpisodeLinks();
        answer = (link) {
          checks.met(
            link.finder!.label.split(':').last,
            source: link.finder!.label,
            state: HostCheckState.needsPerson,
            ago: const Duration(milliseconds: 1),
          );
          return const [];
        };
      });

      Future<FakeStreamService> play(
        WidgetTester tester,
        MultimediaItem item, [
        List<StreamResult>? links,
        bool picture = true,
      ]) async {
        final own = FakeStreamService(const []);
        await pumpPlayerOn(
          tester,
          engine,
          item: item,
          videoUrl: item.url,
          preloadedStreams: links,
          overrides: [
            hostChecksProvider.overrideWithValue(checks),
            episodeLinksProvider.overrideWithValue(finders),
            extensionManagerProvider.overrideWith(() => _Manager(plugin)),
            addonRepositoryProvider.overrideWith(BridgeRepo.new),
            addonStreamServiceProvider.overrideWithValue(own),
            sourceCheckProvider.overrideWithValue(goneCheck),
            linkReloadProvider.overrideWithValue(({
              required item,
              required episode,
              required videoUrl,
              required playing,
              required quietly,
              required scope,
            }) async {
              asked.add(playing);
              return answer(playing);
            }),
          ],
        );
        await settle(tester);
        if (picture) await firstFrame(tester, engine);
        return own;
      }

      Future<void> expire(WidgetTester tester) async {
        engine.fail(FailureKind.expired, httpStatus: 410);
        await settle(tester);
        await waitGone(tester);
      }

      for (final (name, item) in [
        ('a TMDB title', tmdb),
        ("another add-on's title", stremio),
      ]) {
        testWidgets('that keeps a new one from us has Verify, on $name', (
          tester,
        ) async {
          final link = _film.copyWith(finder: first);
          final own = await play(tester, item, [link]);
          checks.met(
            'third.test',
            source: 'stremio:third.test',
            state: HostCheckState.needsPerson,
          );
          await expire(tester);
          expect(asked.map((link) => link.url), [_film.url]);
          expect(
            find.textContaining("the link has expired and couldn't be renewed"),
            findsOneWidget,
          );
          expect(
            find.textContaining('first.test needs a quick check'),
            findsOneWidget,
          );
          expect(find.textContaining('third.test'), findsNothing);

          // Verify has the focus. The site lets us in, and there is a new link.
          answer = (_) => [link.copyWith(url: 'https://a.test/new.mkv')];
          await calm(tester);
          await press(tester, _ok);
          expect(checks.verified, ['first.test']);
          await expire(tester);
          expect(asked, hasLength(2));
          expect(opens(engine).last, startsWith('open:https://a.test/new.mkv'));
          expect(own.asked, isEmpty, reason: 'it never had that link');
          expect(find.text('Verify'), findsNothing);
          await leave(tester);
        });
      }

      for (final picture in [true, false]) {
        testWidgets('that is up as the page fails goes on once it is passed, '
            '${picture ? 'after' : 'before'} the first picture', (
          tester,
        ) async {
          final link = _film.copyWith(finder: first);
          void stands(HostCheckState state) =>
              checks.met('first.test', source: first.label, state: state);
          // The person takes longer over the site's page than recovery waits.
          answer = (_) {
            stands(HostCheckState.opening);
            return const [];
          };
          await play(tester, tmdb, [link], picture);
          await expire(tester);
          expect(asked, hasLength(1));
          expect(find.text('Try again'), findsOneWidget);

          answer = (_) => [link.copyWith(url: 'https://a.test/new.mkv')];
          stands(HostCheckState.cleared);
          await settle(tester);
          expect(checks.verified, isEmpty);
          expect(find.text('Try again'), findsNothing);
          await expire(tester);
          expect(asked, hasLength(2));
          expect(opens(engine).last, startsWith('open:https://a.test/new.mkv'));
          await leave(tester);
        });
      }

      for (final byVerify in [false, true]) {
        testWidgets("that a plugin's own link waits for goes on too, "
            '${byVerify ? 'after Verify' : 'once it is passed'}', (
          tester,
        ) async {
          // Such a link doesn't say who gave it.
          void stands(HostCheckState state) =>
              checks.met('nimbus.test', source: 'js:nimbus', state: state);
          answer = (_) {
            stands(
              byVerify ? HostCheckState.needsPerson : HostCheckState.opening,
            );
            return const [];
          };
          await play(tester, nimbus, const [_film]);
          await expire(tester);
          expect(asked, hasLength(1));
          expect(find.text('Try again'), findsOneWidget);
          expect(find.text('Verify'), byVerify ? findsOneWidget : findsNothing);

          answer = (_) => [_film.copyWith(url: 'https://a.test/new.mkv')];
          if (byVerify) {
            await calm(tester);
            await press(tester, _ok);
          } else {
            stands(HostCheckState.cleared);
            await settle(tester);
          }
          expect(checks.verified, hasLength(byVerify ? 1 : 0));
          expect(find.text('Try again'), findsNothing);
          await expire(tester);
          expect(asked, hasLength(2));
          expect(opens(engine).last, startsWith('open:https://a.test/new.mkv'));
          await leave(tester);
        });
      }

      testWidgets('is the one that opens after Verify, before all others, '
          'however often it was asked for', (tester) async {
        final film = _film.copyWith(finder: first);
        await play(tester, tmdb, [film, _other.copyWith(finder: second)]);
        final wantsPerson = answer;
        answer = (link) => link.finder == first ? wantsPerson(link) : const [];
        await expire(tester);
        // The other add-on has not been asked by that: it is now.
        await expire(tester);
        expect(asked.map((link) => link.url), [_film.url, _other.url]);

        for (var times = 0; times < 2; times++) {
          await calm(tester);
          await press(tester, _ok);
          expect(checks.verified, hasLength(times + 1));
          expect(opens(engine).last, startsWith('open:${_film.url}'));
          await expire(tester);
          expect(asked.last.url, _film.url);
          expect(asked, hasLength(3 + times));
          // The other one has had its turn: the page is back at once.
          expect(find.text('Verify'), findsOneWidget);
        }

        answer = (_) => [film.copyWith(url: 'https://a.test/new.mkv')];
        await calm(tester);
        await press(tester, _ok);
        await expire(tester);
        expect(opens(engine).last, startsWith('open:https://a.test/new.mkv'));
        await leave(tester);
      });

      testWidgets(
        'is asked for alone after Verify, where the links were looked '
        'for',
        (tester) async {
          final film = _film.copyWith(finder: first);
          finders.onFind = (_, _) => [film];
          await play(tester, tmdb);
          expect(finders.calls, hasLength(1));
          await expire(tester);
          expect(asked, hasLength(1));

          answer = (_) => [film.copyWith(url: 'https://a.test/new.mkv')];
          await calm(tester);
          await press(tester, _ok);
          await expire(tester);
          expect(asked, hasLength(2));
          expect(opens(engine).last, startsWith('open:https://a.test/new.mkv'));
          expect(finders.calls, hasLength(1));
          await leave(tester);
        },
      );

      testWidgets(
        'that waits for somebody is said, not one that is under way',
        (tester) async {
          await play(tester, tmdb, [
            _film.copyWith(finder: first),
            _other.copyWith(finder: second),
          ]);
          await expire(tester);
          await firstFrame(tester, engine);
          answer = (_) => const [];
          await expire(tester);
          checks.met('second.test', source: second.label);
          await settle(tester);
          expect(asked.map((link) => link.url), [_film.url, _other.url]);
          expect(
            find.textContaining('first.test needs a quick check'),
            findsOneWidget,
          );
          expect(find.text('Verify'), findsOneWidget);
          await leave(tester);
        },
      );

      testWidgets('has no say in what debrid made of its link', (tester) async {
        await play(tester, tmdb, [
          _film.copyWith(
            finder: first,
            madeFrom: (magnet: 'magnet:?xt=urn:btih:ab', filename: null),
          ),
        ]);
        await expire(tester);
        expect(
          find.textContaining("the link has expired and couldn't be renewed"),
          findsOneWidget,
        );
        expect(find.text('Verify'), findsNothing);
        await leave(tester);
      });

      testWidgets('has no say in a link that this device can’t play', (
        tester,
      ) async {
        await play(tester, tmdb, [_film.copyWith(finder: first)]);
        checks.met(
          'first.test',
          source: first.label,
          state: HostCheckState.needsPerson,
        );
        await refuse(tester);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Verify'), findsNothing);
        await leave(tester);
      });
    });
  });

  group('another player', () {
    late _Starter starter;

    setUp(() => starter = _Starter());

    Future<void> play(
      WidgetTester tester, {
      List<StreamResult> links = const [_film],
      String? chosen = 'vlc',
      Widget? below,
      List<Override> overrides = const [],
    }) => pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: links,
      pushed: true,
      below: below,
      settings: PlayerSettings(preferredPlayer: chosen),
      overrides: [
        externalStarterProvider.overrideWithValue(starter),
        ...overrides,
      ],
    ).then((_) => settle(tester));

    testWidgets('is offered for a link that this one can’t play, and the page '
        'goes once it is open', (tester) async {
      await play(tester, links: const [_film, _other]);
      await refuse(tester);
      // Another link is being tried: it isn't the time for that.
      expect(find.text('Open in VLC'), findsNothing);
      await refuse(tester);
      expect(find.text('Open in VLC'), findsOneWidget);

      await press(tester, _ok);
      expect(
        starter.calls.single,
        isA<AndroidIntentCall>()
            .having((call) => call.package, 'player', 'org.videolan.vlc')
            .having((call) => call.address, 'link', _other.url),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PlayerScreen), findsNothing);
      await leave(tester);
    });

    testWidgets("gets a film's place too, whatever its address looks like", (
      tester,
    ) async {
      await play(
        tester,
        links: const [
          StreamResult(
            url: 'https://a.test/live/film/stream.m3u8',
            source: 'A',
          ),
        ],
        overrides: [
          historyRepositoryProvider.overrideWithValue(_LeftAtForty()),
        ],
      );
      await refuse(tester);
      await press(tester, _ok);
      expect(
        starter.calls.single,
        isA<AndroidIntentCall>().having(
          (call) => call.extras['position'],
          'place',
          const Duration(minutes: 40).inMilliseconds,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await leave(tester);
    });

    testWidgets('that takes its time closes one page, however often it is '
        'pressed', (tester) async {
      final takes = starter.takes = Completer<void>();
      await play(tester, below: const Text('the title page'));
      await refuse(tester);
      await press(tester, _ok);
      await press(tester, _ok);
      expect(find.byType(PlayerScreen), findsOneWidget);
      takes.complete();
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.text('the title page'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('that isn’t there says so, until it is tried again', (
      tester,
    ) async {
      starter.outcome = ExternalOutcome.notInstalled;
      await play(tester);
      await refuse(tester);
      await press(tester, _ok);
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(find.textContaining("VLC isn't on this device"), findsOneWidget);
      expect(find.text('Open in VLC'), findsNothing);

      await calm(tester);
      await press(tester, _ok);
      expect(opens(engine), hasLength(2));
      await refuse(tester);
      expect(find.text('Open in VLC'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('isn’t offered when none is chosen in Settings', (
      tester,
    ) async {
      await play(tester, chosen: null);
      await refuse(tester);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('Open in'), findsNothing);
      await leave(tester);
    });

    testWidgets('never gets a path that an extension gave', (tester) async {
      await play(
        tester,
        links: const [
          StreamResult(url: '/data/user/0/app/files/app.db', source: 'A'),
        ],
        overrides: [
          titleDownloadsProvider.overrideWithValue(FakeTitleDownloads()),
        ],
      );
      await refuse(tester);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('Open in'), findsNothing);
      await leave(tester);
    });

    testWidgets('gets the copy that we saved ourselves', (tester) async {
      const path = '/storage/films/channel-one.mkv';
      final item = MultimediaItem(
        title: 'Channel One',
        url: 'https://example.com/movie.mp4',
        posterUrl: '',
      );
      await play(
        tester,
        links: const [StreamResult(url: path, source: 'Video')],
        overrides: [
          titleDownloadsProvider.overrideWithValue(
            FakeTitleDownloads()
              ..save(DownloadId.of(item), const DownloadedCopy(path: path)),
          ),
        ],
      );
      await refuse(tester);
      await tester.pump();
      expect(find.text('Open in VLC'), findsOneWidget);
      await calm(tester);
      await press(tester, _ok);
      if (starter.calls.isEmpty) await press(tester, _ok);
      expect(
        starter.calls.single,
        isA<AndroidIntentCall>().having((call) => call.address, 'file', path),
      );
      await leave(tester);
    });
  });

  group('the list with a remote', () {
    testWidgets('an arrow holds the next link back, and OK takes one', (
      tester,
    ) async {
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: const [_film, _other],
      );
      await settle(tester);
      await calm(tester);
      expect(opens(engine), hasLength(1));
      await press(tester, _down);
      await refuse(tester);
      expect(opens(engine), hasLength(1));
      expect(find.text('Choose a source'), findsOneWidget);
      // Its row says what was wrong with it, and the page is still the list.
      expect(find.byKey(PlayerKeys.startupRow(0)), findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      // The first arrow had gone on to the second row, and the focus stayed.
      await press(tester, _ok);
      expect(opens(engine), hasLength(2));
      expect(opens(engine).last, startsWith('open:${_other.url}'));
      await leave(tester);
    });

    testWidgets('the OK that comes just after the picture isn’t the film’s', (
      tester,
    ) async {
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: const [_film, _other],
      );
      await settle(tester);
      await calm(tester);
      await press(tester, _down);
      engine.calls.clear();
      await report(tester, engine);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      await tester.sendKeyEvent(_ok);
      await tester.pump(const Duration(milliseconds: 50));
      expect(engine.calls, isNot(contains('pause')));

      await calm(tester);
      await tester.sendKeyEvent(_ok);
      await settle(tester);
      expect(engine.calls, contains('pause'));
      await report(tester, engine, paused: true);
      await leave(tester);
    });

    testWidgets('nor is it where nobody had moved in the list', (tester) async {
      await pumpPlayerOn(tester, engine, preloadedStreams: const [_film]);
      await settle(tester);
      engine.calls.clear();
      await report(tester, engine);
      await tester.sendKeyEvent(_ok);
      await tester.pump(const Duration(milliseconds: 50));
      expect(engine.calls, isNot(contains('pause')));

      await calm(tester);
      await tester.sendKeyEvent(_ok);
      await settle(tester);
      expect(engine.calls, contains('pause'));
      await report(tester, engine, paused: true);
      await leave(tester);
    });
  });
}
