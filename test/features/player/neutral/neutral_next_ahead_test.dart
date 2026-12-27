/// The next episode's links are asked for while this one still plays: when,
/// what the engine gets ready of them, and what Next makes of them.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show EpisodeKind, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/background/network_is_metered_provider.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/playback/filler_marks.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/plays_next_provider.dart';
import 'package:skystream/features/player/application/proxied_servers.dart';
import 'package:skystream/features/player/application/slow_hosts.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreen;
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart'
    show UpNextPrompt;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show QualityPreference;

import '../../../support/memory_preferences.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../support/slow_host_findings.dart';
import '../vlc_screen_harness.dart';

const _minute = Duration(minutes: 1);

/// From here on the next episode's links are asked for: the film of these tests
/// has 90 minutes.
const _early = Duration(minutes: 72, seconds: 5);

/// And from here on once more.
const _late = Duration(minutes: 88, seconds: 5);

StreamResult _link(String name, {int height = 1080}) => StreamResult(
  url: 'https://cdn.test/$name',
  source: '${height}p',
  quality: height,
  providerName: 'Alpha',
);

/// Whether the link is metered, as [answer] has it.
Override _metered(Future<bool> Function() answer) =>
    networkIsMeteredProvider.overrideWithValue(answer);

/// The server of [_link]s is known to slow each connection.
Future<SlowHosts> _slowServer() async {
  final hosts = SlowHosts(
    (_, {required at, required lasts, required within}) async => kSlowsEach,
    reads: toldNobody,
  );
  final film = RemoteSource(
    uri: Uri.parse('https://cdn.test/1.mkv'),
    mediaType: MediaType.progressive,
  );
  await hosts.ask(
    film,
    at: 0,
    lasts: const Duration(hours: 1),
    downloadRests: ValueNotifier(false),
  );
  expect(hosts.takes(film), isTrue);
  return hosts;
}

/// The viewer was in the middle of the second episode once.
class _SecondBegun extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => episode?.episode != 2
      ? null
      : (
          positionMs: (_minute * 40).inMilliseconds,
          durationMs: filmLength.inMilliseconds,
          updatedAtMs: 0,
        );
}

final _show = MultimediaItem(
  title: 'Show',
  url: 'https://site.test/show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: [
    for (var number = 1; number <= 3; number++)
      Episode(
        name: 'Ep $number',
        url: 'https://site.test/show/$number',
        season: 1,
        episode: number,
      ),
  ],
);

/// Notes each ask, `ahead:` or `now:` and the episode's number, and answers as
/// a test says.
class _Plugin extends SkyStreamProvider {
  FutureOr<List<StreamResult>> Function(String number) answer = (number) => [
    _link('$number.mkv'),
  ];

  final asked = <String>[];
  final scopes = <CallScope>[];

  Future<List<StreamResult>> _ask(
    String how,
    String url,
    CallScope scope,
  ) async {
    final number = url.split('/').last;
    asked.add('$how:$number');
    scopes.add(scope);
    return answer(number);
  }

  @override
  String get name => 'Alpha';
  @override
  String get packageName => 'test.alpha';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => _ask('now', url, scope);
  @override
  Future<List<StreamResult>?> loadStreamsAhead(
    String url, {
    required CallScope scope,
  }) => _ask('ahead', url, scope);
}

/// v2's downloads, with [file] saved of every episode.
class _Downloads extends DownloadService {
  _Downloads(super.ref, this.file);

  File? file;

  @override
  Future<File?> getDownloadedFile(
    MultimediaItem item, {
    Episode? episode,
  }) async => file;
}

void main() {
  late FakePlayerEngine engine;
  late _Plugin plugin;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    plugin = _Plugin();
  });
  tearDown(removeEngineMocks);

  /// Runs [body] with every link but [dead] a film that can be sought in. Its
  /// server answers once [wait] is over. It has the file [whole] only from its
  /// start.
  Future<void> online(
    Future<void> Function() body, {
    Future<void> Function()? wait,
    String? dead,
    String? whole,
  }) => http.runWithClient(
    body,
    () => MockClient((request) async {
      await wait?.call();
      if (request.url.pathSegments.last == dead) return http.Response('', 404);
      if (request.url.pathSegments.last == whole) {
        return http.Response('x', 200, headers: {'content-type': 'video/mp4'});
      }
      return http.Response(
        'x',
        206,
        headers: {
          'content-type': 'video/mp4',
          'content-range': 'bytes 0-1023/1048576',
        },
      );
    }),
  );

  /// The first episode, playing.
  Future<void> pumpShow(
    WidgetTester tester, {
    File? saved,
    bool isTv = true,
    List<Override> overrides = const [],
    List<StreamResult>? links,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: isTv,
      item: _show,
      episode: _show.episodes!.first,
      videoUrl: _show.episodes!.first.url,
      preloadedStreams: links ?? [_link('1.mkv')],
      overrides: [
        activeProviderProvider.overrideWithValue(plugin),
        downloadServiceProvider.overrideWith((ref) => _Downloads(ref, saved)),
        ...overrides,
      ],
    );
    await firstFrame(tester, engine);
  }

  Future<void> at(WidgetTester tester, Duration position) async {
    await report(tester, engine, position: position);
    await settle(tester);
  }

  /// The film plays from [start] on for [time].
  Future<void> playFor(
    WidgetTester tester,
    Duration time, {
    required Duration start,
  }) async {
    const step = Duration(seconds: 15);
    for (var played = step; played <= time; played += step) {
      await tester.pump(step);
      await report(tester, engine, position: start + played);
    }
  }

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;

  /// Of each open in the QoE log, whether its links were there before.
  List<bool> cameAhead() => [
    for (final event in QoeLog.latest!.events)
      if (event.kind == QoeEventKind.open) event.fields['ahead'] == true,
  ];

  /// Of each open in the QoE log, whether the engine had it ready.
  List<bool> wasReady() => [
    for (final event in QoeLog.latest!.events)
      if (event.kind == QoeEventKind.open) event.fields['preloaded'] == true,
  ];

  /// What the engine was told to get ready, in order.
  List<String> preloads() => [
    for (final call in engine.calls)
      if (call.startsWith('preload:')) call,
  ];

  Future<void> next(WidgetTester tester) async {
    session(tester).next();
    await settle(tester);
  }

  testWidgets(
    'once near the end, for a viewer who jumped there, and Next opens them '
    'without another word',
    (tester) => online(() async {
      await pumpShow(tester);
      await at(tester, _minute * 71);
      expect(plugin.asked, isEmpty);

      await at(tester, _late);
      await at(tester, _late + const Duration(seconds: 5));
      expect(plugin.asked, ['ahead:2']);

      await next(tester);
      expect(plugin.asked, ['ahead:2']);
      expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
      expect(cameAhead(), [false, true]);

      // The episode after it is asked for in its turn.
      await firstFrame(tester, engine);
      await at(tester, _late);
      expect(plugin.asked, ['ahead:2', 'ahead:3']);
      await tester.pumpWidget(const SizedBox());
    }),
  );

  group('after four fifths of the episode, and', () {
    final unmetered = _metered(() async => false);

    /// The first links are there, and the film has played on for [time].
    Future<void> pumpAsked(
      WidgetTester tester, {
      Duration time = const Duration(minutes: 3),
    }) async {
      await pumpShow(tester, overrides: [unmetered]);
      await at(tester, _early);
      expect(plugin.asked, ['ahead:2']);
      await playFor(tester, time, start: _early);
      expect(plugin.asked, ['ahead:2']);
    }

    testWidgets(
      'Next opens those',
      (tester) => online(() async {
        await pumpAsked(tester);
        await next(tester);
        expect(plugin.asked, ['ahead:2']);
        expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
        expect(cameAhead(), [false, true]);
        // The engine was told nothing of them yet.
        expect(preloads(), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'once more shortly before the end: those are got ready and opened',
      (tester) => online(() async {
        // For longer than links are good, and nobody is asked in between.
        await pumpAsked(tester, time: _minute * 12);
        plugin.answer = (number) => [_link('$number.mkv?at=new')];
        await at(tester, _late);
        await at(tester, _late + const Duration(seconds: 5));
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(preloads(), ['preload:https://cdn.test/2.mkv?at=new']);

        await playFor(tester, _minute, start: _late);
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        await next(tester);
        expect(
          opens(engine).last,
          startsWith('open:https://cdn.test/2.mkv?at=new@'),
        );
        expect(cameAhead(), [false, true]);
        expect(wasReady(), [false, true]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    /// "Skip filler episodes" is on, with [marks] of the title's page.
    List<Override> skipping(OpenFillerMarks marks) => [
      openFillerMarksProvider.overrideWithValue(marks),
      preferencesProvider.overrideWithValue(
        MemoryPreferences({PrefKeys.skipFiller.name: true}),
      ),
    ];

    testWidgets(
      'when only then somebody knows that the next one is filler, those of the '
      'one after it, and Next opens them',
      (tester) => online(() async {
        final marks = OpenFillerMarks();
        await pumpShow(tester, overrides: [unmetered, ...skipping(marks)]);
        await at(tester, _early);
        expect(plugin.asked, ['ahead:2']);

        marks.put(_show.url, const FillerMarks({(1, 2): EpisodeKind.filler}));
        await at(tester, _early + const Duration(seconds: 5));
        expect(plugin.asked, ['ahead:2', 'ahead:3']);
        await at(tester, _late);
        expect(preloads(), ['preload:https://cdn.test/3.mkv']);

        await next(tester);
        expect(plugin.asked, ['ahead:2', 'ahead:3']);
        expect(opens(engine).last, startsWith('open:https://cdn.test/3.mkv@'));
        expect(cameAhead(), [false, true]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'the card names that one, says what it passes, and changes when the marks '
      'come while it is there',
      (tester) => online(() async {
        final marks = OpenFillerMarks();
        await pumpShow(tester, overrides: [unmetered, ...skipping(marks)]);
        UpNextPrompt card() =>
            filmControls(tester).prompts.prompt! as UpNextPrompt;
        await at(tester, filmLength - const Duration(seconds: 12));
        expect((card().title, card().passes), ('Ep 2', null));

        marks.put(_show.url, const FillerMarks({(1, 2): EpisodeKind.filler}));
        await at(tester, filmLength - const Duration(seconds: 11));
        expect(
          (card().title, card().passes),
          ('Ep 3', 'Skips 1 filler episode'),
        );
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'not once more where the end comes less than two minutes later',
      (tester) => online(() async {
        await pumpAsked(tester, time: _minute);
        await at(tester, _late);
        expect(preloads(), ['preload:https://cdn.test/2.mkv']);
        await playFor(tester, const Duration(seconds: 90), start: _late);
        expect(plugin.asked, ['ahead:2']);
        expect(preloads(), hasLength(1));
        await next(tester);
        expect(wasReady(), [false, true]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'once more a little later where the first ask, just before, had no answer',
      (tester) => online(() async {
        await pumpShow(tester, overrides: [unmetered]);
        plugin.answer = (_) => const [];
        await at(tester, _early);
        plugin.answer = (number) => [_link('$number.mkv')];
        await at(tester, _late);
        await playFor(tester, _minute, start: _late);
        expect(plugin.asked, ['ahead:2']);
        await playFor(
          tester,
          const Duration(seconds: 75),
          start: _late + const Duration(seconds: 15),
        );
        await settle(tester);
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(preloads(), ['preload:https://cdn.test/2.mkv']);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'the first ones stay until the second ask has an answer',
      (tester) => online(() async {
        await pumpAsked(tester);
        plugin.answer = (_) => Completer<List<StreamResult>>().future;
        await at(tester, _late);
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(preloads(), isEmpty);

        await next(tester);
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(plugin.scopes.last.isCancelled, isTrue);
        expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
        expect(cameAhead(), [false, true]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets('the first ones stay while the second ones are checked', (
      tester,
    ) {
      Completer<void>? held;
      return online(wait: () async => await held?.future, () async {
        await pumpAsked(tester);
        final check = held = Completer();
        plugin.answer = (_) => [_link('2-new.mkv')];
        await at(tester, _late);
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(preloads(), isEmpty);

        held = null;
        await next(tester);
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
        expect(cameAhead(), [false, true]);
        check.complete();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
      });
    });

    for (final (what, answer) in <(String, List<StreamResult> Function())>[
      ('is empty', () => const []),
      ('fails', () => throw StateError('the site is away')),
      ('has only a dead link', () => [_link('2-dead.mkv')]),
    ]) {
      testWidgets(
        'the first ones are taken where the second answer $what',
        (tester) => online(dead: '2-dead.mkv', () async {
          await pumpAsked(tester);
          plugin.answer = (_) => answer();
          await at(tester, _late);
          await at(tester, _late + const Duration(seconds: 5));
          expect(plugin.asked, ['ahead:2', 'ahead:2']);
          expect(preloads(), ['preload:https://cdn.test/2.mkv']);
          await next(tester);
          expect(plugin.asked, ['ahead:2', 'ahead:2']);
          expect(engine.lastSource, engine.lastPreload!.source);
          expect(cameAhead(), [false, true]);
          await tester.pumpWidget(const SizedBox());
        }),
      );
    }

    testWidgets(
      'nobody is asked twice at once',
      (tester) => online(() async {
        final slow = Completer<List<StreamResult>>();
        await pumpShow(tester, overrides: [unmetered]);
        plugin.answer = (_) => slow.future;
        await at(tester, _early);
        await playFor(tester, _minute * 3, start: _early);
        await at(tester, _late);
        expect(plugin.asked, ['ahead:2']);
        expect(plugin.scopes.single.isCancelled, isFalse);

        plugin.answer = (number) => [_link('$number.mkv')];
        slow.complete([_link('slow.mkv')]);
        await settle(tester);
        await at(tester, _late + const Duration(seconds: 5));
        expect(plugin.asked, ['ahead:2', 'ahead:2']);
        expect(preloads(), ['preload:https://cdn.test/2.mkv']);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'the second ask makes way for the link of what plays, and comes after '
      'it',
      (tester) => online(() async {
        await pumpAsked(tester);
        plugin.answer = (_) => Completer<List<StreamResult>>().future;
        await at(tester, _late);
        plugin.answer = (number) => [_link('$number.mkv?at=new')];
        engine.fail(FailureKind.expired, httpStatus: 403);
        await settle(tester);
        expect(plugin.asked, ['ahead:2', 'ahead:2', 'now:1']);
        expect(plugin.scopes[1].isCancelled, isTrue);

        await firstFrame(tester, engine);
        await at(tester, _late + const Duration(seconds: 5));
        expect(plugin.asked, ['ahead:2', 'ahead:2', 'now:1', 'ahead:2']);
        expect(preloads(), ['preload:https://cdn.test/2.mkv?at=new']);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'nothing is got ready of an episode that was saved since',
      (tester) => online(() async {
        await pumpAsked(tester);
        final downloads = ProviderScope.containerOf(
          tester.element(find.byType(PlayerScreen)),
        ).read(downloadServiceProvider) as _Downloads;
        downloads.file = File('/saved/2.mkv');
        await at(tester, _late);
        expect(plugin.asked, ['ahead:2']);
        expect(preloads(), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }),
    );
  });

  testWidgets(
    'and the delay that the sound was given goes along',
    (tester) => online(() async {
      await pumpShow(tester);
      await session(tester).trackActions
          .setAudioDelay(const Duration(milliseconds: 250));
      await at(tester, _late);
      engine.calls.clear();
      await next(tester);
      expect(
        engine.calls.where((call) => call.startsWith('delays:')).last,
        'delays:250:0',
      );
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'and after more than ten minutes they are asked for again',
    (tester) => online(() async {
      await pumpShow(tester);
      await at(tester, _late);
      await tester.pump(const Duration(minutes: 11));
      await next(tester);
      expect(plugin.asked, ['ahead:2', 'now:2']);
      // Nothing moved in those minutes, so the film was opened anew as well.
      expect(cameAhead(), everyElement(isFalse));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'also when the film played on meanwhile, from further back',
    (tester) => online(() async {
      await pumpShow(tester);
      await at(tester, _late);
      await at(tester, _minute * 60);
      await playFor(tester, _minute * 9, start: _minute * 60);
      await at(tester, _late);
      expect(plugin.asked, ['ahead:2']);

      await at(tester, _minute * 60);
      await playFor(tester, _minute * 2, start: _minute * 60);
      expect(plugin.asked, ['ahead:2']);
      await at(tester, _late);
      expect(plugin.asked, ['ahead:2', 'ahead:2']);
      await next(tester);
      expect(cameAhead(), [false, true]);
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'going back ends an ask that still runs, and later it is asked again',
    (tester) => online(() async {
      await pumpShow(tester);
      plugin.answer = (_) => Completer<List<StreamResult>>().future;
      await at(tester, _late);
      await at(tester, _minute * 60);
      expect(plugin.scopes.single.isCancelled, isTrue);

      plugin.answer = (number) => [_link('$number.mkv')];
      await at(tester, _late);
      expect(plugin.asked, ['ahead:2', 'ahead:2']);
      await next(tester);
      expect(plugin.asked, ['ahead:2', 'ahead:2']);
      expect(cameAhead(), [false, true]);
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'the ask makes way for the link of what plays, and is sent once more '
    'after it',
    (tester) => online(() async {
      await pumpShow(tester);
      plugin.answer = (_) => Completer<List<StreamResult>>().future;
      await at(tester, _late);

      final link = Completer<List<StreamResult>>();
      plugin.answer = (_) => link.future;
      engine.fail(FailureKind.expired, httpStatus: 403);
      await settle(tester);
      expect(plugin.asked, ['ahead:2', 'now:1']);
      expect(plugin.scopes.first.isCancelled, isTrue);
      expect(plugin.scopes.last.isCancelled, isFalse);

      link.complete([_link('1.mkv?at=new')]);
      await settle(tester);
      expect(
        opens(engine).last,
        startsWith('open:https://cdn.test/1.mkv?at=new@'),
      );
      await firstFrame(tester, engine);
      await at(tester, _late + const Duration(seconds: 5));
      expect(plugin.asked, ['ahead:2', 'now:1', 'ahead:2']);
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'while a server refuses the film nobody is asked for the next episode, but '
    'as soon as all of the film is there',
    (tester) => online(() async {
      await pumpShow(tester);
      Future<void> stands(Duration position, {Duration? reach}) async {
        await report(
          tester,
          engine,
          position: position,
          buffered: reach ?? position + _minute,
        );
        await settle(tester);
      }

      await stands(_minute * 60);
      final given = Completer<List<StreamResult>>();
      plugin.answer = (_) => given.future;
      engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
      await settle(tester);
      await stands(_late);
      expect(plugin.asked, ['ahead:1'], reason: 'one call at a time');

      plugin.answer = (number) => [_link('$number.mkv')];
      given.complete([_link('1.mkv?at=new')]);
      await settle(tester);
      await stands(_late + const Duration(seconds: 1));
      expect(plugin.asked, ['ahead:1'], reason: 'it may be the same server');
      await stands(_late + const Duration(seconds: 2), reach: filmLength);
      expect(plugin.asked, ['ahead:1', 'ahead:2']);
      expect(opens(engine), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'a busy server costs neither ask: each comes as soon as the film goes on',
    (tester) => online(() async {
      await pumpShow(tester);
      Future<void> isBusyFrom(Duration position) async {
        await at(tester, position - const Duration(seconds: 10));
        engine.fail(FailureKind.source, httpStatus: 429, recoverable: true);
        // The picture stands, and the engine tries again by itself.
        for (var second = 0; second < 5; second++) {
          await report(
            tester,
            engine,
            position: position,
            buffered: position + const Duration(milliseconds: 100) * second,
            state: PlaybackState.buffering,
          );
          await tester.pump(const Duration(seconds: 1));
        }
      }

      await isBusyFrom(_early);
      expect(plugin.asked, isEmpty);
      await at(tester, _early + const Duration(seconds: 1));
      expect(plugin.asked, ['ahead:2']);

      await playFor(tester, const Duration(minutes: 3), start: _early);
      await isBusyFrom(_late);
      expect(plugin.asked, ['ahead:2']);
      await at(tester, _late + const Duration(seconds: 1));
      expect(plugin.asked, ['ahead:2', 'ahead:2']);
      expect(opens(engine), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'nor does one that refuses the film: each comes once it lets the film in',
    (tester) => online(() async {
      await pumpShow(tester);
      Future<void> stands(Duration position, Duration reach) async {
        await report(tester, engine, position: position, buffered: reach);
        await settle(tester);
      }

      /// It refuses the film before [from], and lets it in again after it.
      Future<void> refusesAround(Duration from, List<String> asked) async {
        final reach = from + const Duration(seconds: 40);
        await stands(from - const Duration(seconds: 10), reach);
        engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
        await settle(tester);
        for (var second = 0; second < 5; second++) {
          await stands(from + const Duration(seconds: 1) * second, reach);
          await tester.pump(const Duration(seconds: 1));
        }
        expect(plugin.asked, asked);
        for (var second = 5; second < 8; second++) {
          final more = const Duration(seconds: 5) * (second - 4);
          await stands(
            from + const Duration(seconds: 1) * second,
            reach + more,
          );
        }
      }

      plugin.answer = (number) => [_link('$number.mkv?at=new')];
      await refusesAround(_early, ['ahead:1']);
      expect(plugin.asked, ['ahead:1', 'ahead:2']);

      await playFor(tester, const Duration(minutes: 3), start: _early);
      await refusesAround(_late, ['ahead:1', 'ahead:2']);
      expect(plugin.asked, ['ahead:1', 'ahead:2', 'ahead:2']);
      expect(opens(engine), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets('Next while the links are being checked takes them', (
    tester,
  ) async {
    var waits = 0;
    await online(
      wait: () => waits++ == 0 ? Completer<void>().future : Future.value(),
      () async {
        await pumpShow(tester);
        waits = 0;
        await at(tester, _late);
        expect(waits, 1);

        await next(tester);
        expect(plugin.asked, ['ahead:2']);
        expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
        expect(cameAhead(), [false, true]);
        await tester.pumpWidget(const SizedBox());
        // The server that never answers is given up.
        await tester.pump(const Duration(seconds: 10));
      },
    );
  });

  testWidgets(
    'one of them that has run out by then is asked for again',
    (tester) => online(() async {
      await pumpShow(tester);
      await at(tester, _late);
      await playFor(tester, const Duration(seconds: 75), start: _late);
      plugin.answer = (number) => [_link('$number.mkv?at=new')];
      await next(tester);
      expect(plugin.asked, ['ahead:2']);

      engine.fail(FailureKind.expired, httpStatus: 410);
      await settle(tester);
      expect(plugin.asked, ['ahead:2', 'now:2']);
      expect(
        opens(engine).last,
        startsWith('open:https://cdn.test/2.mkv?at=new@'),
      );
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'an ask that fails changes nothing',
    (tester) => online(() async {
      await pumpShow(tester);
      plugin.answer = (_) => throw StateError('the site is away');
      await at(tester, _late);
      expect(playerHooks(tester).debugPlayback.value.isPlaying, isTrue);

      plugin.answer = (number) => [_link('$number.mkv')];
      await next(tester);
      expect(plugin.asked, ['ahead:2', 'now:2']);
      expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'Next during the ask ends it, and asks at once',
    (tester) => online(() async {
      final slow = Completer<List<StreamResult>>();
      await pumpShow(tester);
      plugin.answer = (_) => slow.future;
      await at(tester, _late);
      expect(plugin.scopes.single.isCancelled, isFalse);

      plugin.answer = (number) => [_link('$number.mkv')];
      await next(tester);
      expect(plugin.scopes.first.isCancelled, isTrue);
      expect(plugin.asked, ['ahead:2', 'now:2']);

      // What it says later is about nothing any more.
      slow.complete([_link('late.mkv')]);
      await settle(tester);
      expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'leaving ends the ask',
    (tester) => online(() async {
      await pumpShow(tester);
      plugin.answer = (_) => Completer<List<StreamResult>>().future;
      await at(tester, _late);
      await tester.pumpWidget(const SizedBox());
      expect(plugin.scopes.single.isCancelled, isTrue);
    }),
  );

  testWidgets(
    'another episode than the next one is asked for itself',
    (tester) => online(() async {
      await pumpShow(tester);
      await at(tester, _late);
      unawaited(session(tester).pickEpisode(_show.episodes!.last));
      await settle(tester);
      expect(plugin.asked, ['ahead:2', 'now:3']);
      expect(opens(engine).last, startsWith('open:https://cdn.test/3.mkv@'));
      await tester.pumpWidget(const SizedBox());
    }),
  );

  for (final (what, saved, overrides, position, window) in [
    (
      'with "Play next episode" switched off',
      null,
      [playsNextProvider.overrideWithValue(false)],
      _late,
      null,
    ),
    (
      'for an episode that is saved on the device',
      File('/saved/2.mkv'),
      const <Override>[],
      _late,
      null,
    ),
    (
      'in a live stream',
      null,
      const <Override>[],
      _late,
      (Duration.zero, filmLength),
    ),
    // The first length that Android gives of some films.
    (
      'near the end of a length that is no film',
      null,
      const <Override>[],
      const Duration(seconds: 9),
      null,
    ),
  ]) {
    testWidgets(
      'nobody is asked $what',
      (tester) => online(() async {
        await pumpShow(tester, saved: saved, overrides: overrides);
        await report(
          tester,
          engine,
          position: position,
          duration: position < _minute
              ? const Duration(seconds: 10)
              : filmLength,
          window: window,
        );
        await settle(tester);
        expect(plugin.asked, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }),
    );
  }

  group('the engine', () {
    final unmetered = _metered(() async => false);

    testWidgets(
      'gets the link ready that Next then opens, the very same way',
      (tester) => online(() async {
        await pumpShow(tester, isTv: false, overrides: [unmetered]);
        plugin.answer = (number) => [
          _link('$number.mkv').copyWith(
            headers: {'Referer': 'https://site.test/', 'Cookie': 'seen=1'},
            subtitles: [
              SubtitleFile(url: 'https://cdn.test/2.srt', label: 'English'),
            ],
          ),
        ];
        await at(tester, _early);
        expect(preloads(), isEmpty);
        await at(tester, _late);
        await at(tester, _late + const Duration(seconds: 5));
        expect(preloads(), ['preload:https://cdn.test/2.mkv']);

        final (:source, :budget) = engine.lastPreload!;
        expect((source as RemoteSource).headers, contains('Cookie'));
        expect(budget.diskCacheBytes, isPositive);
        await next(tester);
        expect(engine.lastSource, source);
        expect(engine.lastBudget, budget);
        expect(wasReady(), [false, true]);

        // Of the episode after it nothing is there yet.
        await firstFrame(tester, engine);
        engine.fail(FailureKind.network);
        await settle(tester);
        await tester.pump(const Duration(seconds: 5));
        expect(opens(engine), hasLength(greaterThan(2)));
        expect(wasReady().skip(2), everyElement(isFalse));
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'gets the first that the check found good, and no dead one',
      (tester) => online(dead: '2-dead.mkv', () async {
        await pumpShow(tester, overrides: [unmetered]);
        plugin.answer = (_) => [_link('2-dead.mkv'), _link('2.mkv')];
        await at(tester, _late);
        expect(preloads(), ['preload:https://cdn.test/2.mkv']);
        await next(tester);
        expect(engine.lastSource, engine.lastPreload!.source);
        expect(wasReady(), [false, true]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'gets nothing ready from a server that sends this film only as a whole',
      (tester) => online(whole: '1.mkv', () async {
        for (final (host, gets) in [('cdn.test', false), ('two.test', true)]) {
          engine = FakePlayerEngine();
          await pumpShow(tester, overrides: [unmetered]);
          final link = 'https://$host/2.mkv';
          plugin.answer = (_) => [StreamResult(url: link, source: '1080p')];
          await at(tester, _late);
          expect(preloads(), [if (gets) 'preload:$link'], reason: host);
          await next(tester);
          expect(opens(engine).last, startsWith('open:$link@'));
          await tester.pumpWidget(const SizedBox());
        }
      }),
    );

    testWidgets(
      'gets the quality that the viewer picked for this one',
      (tester) => online(() async {
        await pumpShow(
          tester,
          overrides: [unmetered],
          links: [_link('1.mkv'), _link('1-low.mkv', height: 480)],
        );
        plugin.answer = (_) => [
          _link('2.mkv'),
          _link('2-low.mkv', height: 480),
        ];
        session(tester).pickSource(1, onTrial: false);
        await settle(tester);
        await firstFrame(tester, engine);
        expect(
          opens(engine).last,
          startsWith('open:https://cdn.test/1-low.mkv@'),
        );
        await at(tester, _late);
        expect(preloads(), ['preload:https://cdn.test/2-low.mkv']);
        await next(tester);
        expect(engine.lastSource, engine.lastPreload!.source);
        expect(wasReady().last, isTrue);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    for (final (what, declines) in [
      ('has switched "Play next episode" off', false),
      ('has declined it', true),
    ]) {
      testWidgets(
        'gets nothing ready where the viewer $what while the site was asked',
        (tester) => online(() async {
          var playsNext = true;
          final links = Completer<List<StreamResult>>();
          await pumpShow(
            tester,
            overrides: [
              unmetered,
              playsNextProvider.overrideWith((ref) => playsNext),
            ],
          );
          plugin.answer = (_) => links.future;
          await at(tester, _late);
          expect(plugin.asked, ['ahead:2']);
          if (declines) {
            session(tester).declineUpNext();
          } else {
            playsNext = false;
            ProviderScope.containerOf(tester.element(find.byType(PlayerScreen)))
                .invalidate(playsNextProvider);
          }
          links.complete([_link('2.mkv')]);
          await settle(tester);
          expect(preloads(), isEmpty);
          await tester.pumpWidget(const SizedBox());
        }),
      );
    }

    testWidgets(
      'has it for nothing where the viewer wants another quality by then',
      (tester) => online(() async {
        await pumpShow(tester, overrides: [unmetered]);
        plugin.answer = (_) => [
          _link('2.mkv'),
          _link('2-low.mkv', height: 720),
        ];
        await at(tester, _late);
        expect(preloads(), ['preload:https://cdn.test/2.mkv']);

        await settingsOf(tester).setWifiQuality(QualityPreference.q720);
        await next(tester);
        expect(
          opens(engine).last,
          startsWith('open:https://cdn.test/2-low.mkv@'),
        );
        expect(cameAhead(), [false, true]);
        expect(wasReady(), [false, false]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'holds nobody up, whatever it makes of it',
      (tester) => online(() async {
        for (final answer in <Future<void> Function()>[
          () => Completer<void>().future,
          () => throw StateError('gone'),
        ]) {
          plugin.asked.clear();
          engine = FakePlayerEngine()..onPreload = answer;
          await pumpShow(tester, overrides: [unmetered]);
          await at(tester, _late);
          expect(preloads(), hasLength(1));
          expect(playerHooks(tester).debugPlayback.value.isPlaying, isTrue);
          await next(tester);
          expect(plugin.asked, ['ahead:2']);
          expect(
            opens(engine).last,
            startsWith('open:https://cdn.test/2.mkv@'),
          );
          await tester.pumpWidget(const SizedBox());
        }
        // What it refused it hasn't got.
        expect(wasReady(), [false, false]);
      }),
    );

    testWidgets(
      'has nothing ready any more once it was stopped',
      (tester) => online(() async {
        await pumpShow(tester, overrides: [unmetered]);
        await at(tester, _late);
        expect(preloads(), hasLength(1));
        await engine.stop();
        await settle(tester);
        await next(tester);
        expect(opens(engine).last, startsWith('open:https://cdn.test/2.mkv@'));
        expect(wasReady(), [false, false]);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'is told nothing once Next was quicker, or while nobody is there',
      (tester) => online(() async {
        final link = Completer<bool>();
        await pumpShow(tester, overrides: [_metered(() => link.future)]);
        await at(tester, _late);
        await next(tester);
        link.complete(false);
        await settle(tester);
        expect(cameAhead(), [false, true]);
        expect(preloads(), isEmpty);
        await tester.pumpWidget(const SizedBox());

        engine = FakePlayerEngine();
        await pumpShow(tester, overrides: [unmetered]);
        final links = Completer<List<StreamResult>>();
        plugin.answer = (_) => links.future;
        await at(tester, _late);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        links.complete([_link('2.mkv')]);
        await settle(tester);
        expect(preloads(), isEmpty);
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpWidget(const SizedBox());
      }),
    );

    // Start-up's own answer to the platform's silence is "not metered".
    testWidgets(
      'gets nothing ready on mobile data that the platform says nothing of',
      (tester) => online(() async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          connectivityChannel,
          (call) async => <String>['mobile'],
        );
        await pumpShow(tester, overrides: [unmetered]);
        await at(tester, _late);
        expect(plugin.asked, ['ahead:2']);
        expect(preloads(), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    late SlowHosts slowServer;
    setUp(() async => slowServer = await _slowServer());

    const all = FakePlayerEngine.everything;
    final film = _link('2.mkv');
    for (final (what, link, able, overrides)
        in <(String, StreamResult, EngineCapabilities, List<Override>)>[
          ('on a metered link', film, all, [_metered(() async => true)]),
          (
            'where nobody knows whether the link is metered',
            film,
            all,
            [_metered(() async => throw StateError('no answer'))],
          ),
          (
            'where the platform never says so',
            film,
            all,
            [_metered(() => Completer<bool>().future)],
          ),
          ('where it can\'t', film, all.copyWith(preload: false), [unmetered]),
          (
            'of a link that needs the proxy',
            film.copyWith(headers: {'Origin': 'https://site.test'}),
            all.copyWith(headers: HeaderSupport.userAgentAndReferer),
            [unmetered],
          ),
          (
            'from a server that needs the proxy',
            film,
            all,
            [
              unmetered,
              proxyGatewayProvider.overrideWithValue(RecordingGateway()),
              proxiedServersProvider.overrideWithValue(
                ProxiedServers()
                  ..add(Uri.parse('https://cdn.test/1.mkv'), ProxyReason.tls),
              ),
            ],
          ),
          (
            'from a server that slows each connection',
            film,
            all,
            [
              unmetered,
              proxyGatewayProvider.overrideWithValue(RecordingGateway()),
              slowHostsProvider.overrideWith((_) => slowServer),
            ],
          ),
          (
            'of a link whose manifest has to be read first',
            film.copyWith(mediaType: 'dash'),
            all.copyWith(dashLive: false),
            [unmetered],
          ),
          (
            'of a link with a key',
            film.copyWith(drmKid: '0' * 32, drmKey: '1' * 32),
            all,
            [unmetered],
          ),
          (
            'of a link with a licence',
            film.copyWith(licenseUrl: 'https://drm.test/widevine'),
            all,
            [unmetered],
          ),
          (
            'of a link that says it is protected',
            film.copyWith(drmKind: DrmKind.widevine),
            all,
            [unmetered],
          ),
          (
            'of a link with several keys',
            film.copyWith(
              drmKey: '${'1' * 32}:${'2' * 32},${'3' * 32}:${'4' * 32}',
            ),
            all,
            [unmetered],
          ),
          (
            "of a link that plays through an extension's interceptor",
            film.copyWith(interceptorHandle: 'cs3:42'),
            all,
            [unmetered],
          ),
          ('of a link that looks live', _link('live/2.ts'), all, [unmetered]),
          (
            'of a torrent',
            film.copyWith(url: 'magnet:?xt=urn:btih:${'2' * 40}'),
            all,
            [unmetered],
          ),
          (
            'of an episode that goes on in its middle',
            film,
            all,
            [
              unmetered,
              historyRepositoryProvider.overrideWithValue(_SecondBegun()),
            ],
          ),
        ]) {
      testWidgets(
        'gets nothing ready $what',
        (tester) => online(() async {
          engine = FakePlayerEngine(capabilities: able);
          await pumpShow(tester, overrides: overrides);
          plugin.answer = (_) => [link];
          await at(tester, _late);
          // As long as the platform has for its answer.
          await tester.pump(const Duration(seconds: 3));
          await settle(tester);
          expect(plugin.asked, ['ahead:2']);
          expect(preloads(), isEmpty);

          // It was a good link for all that.
          await next(tester);
          expect(plugin.asked, ['ahead:2']);
          expect(cameAhead(), [false, true]);
          expect(wasReady(), [false, false]);
          await tester.pumpWidget(const SizedBox());
        }),
      );
    }
  });
}
