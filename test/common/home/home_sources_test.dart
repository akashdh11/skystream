// Plan 3D (Task 3D-4b; Ruling 3D-12, with I2, I7 and M5, its stop as Ruling
// 3D-29 amends it, its skipped names as Rulings 3D-31 and 3D-33 do): Home's
// sources, the app's seam over the runtimes' homes. SkyStream's home, cut in
// its worker, comes as one answer; CloudStream's sections come as they land,
// an answer a request, resumable at a request; a home holds 24 sections of 40
// titles at most, a title with no address left out; a section comes whole for
// a View all; each title is a BrowseItem with a ProviderTitle. And
// FakeHomeSources, the feed's fake, refuses what the real sources never give.
//
// - SkyStream's own template and synthetic plugins, registered on a real pool:
//   their home runs in a worker isolate on the host QuickJS library
//   (LIBQUICKJSC_TEST_PATH, which tool/check.sh sets).
// - A CloudStream plugin on the real runtime over a FakeCs3Engine holding
//   `mainPage`, and `loadPlugin`, which the test answers with the plugin's
//   provider as the engine describes one: its main page and its sections.
// - A scheduler of the app's own kind that notes each call's lane and
//   priority (RecordingScheduler), on a phone of 4 GB, whose cloudstream lane
//   runs two calls at once, and one background call at a time.
//
// Every package, plugin, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io' show Directory;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase, ExtensionDataStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart' show RowShape;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/home/section_paging.dart';

import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../support/fake_cs3_engine.dart';
import '../../support/recording_scheduler.dart';
import 'support/home_fakes.dart';

/// A phone with 4 GB: the middle class, whose cloudstream lane runs two calls
/// at once.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A container on [_phone], its runtimes as [overrides] make them, over a
/// [RecordingScheduler] sized for it; both closed after the test.
({ProviderContainer container, RecordingScheduler scheduler}) _container(
  List<Override> overrides,
) {
  final scheduler = RecordingScheduler.sizedFor(_phone);
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      ...overrides,
    ],
  );
  addTearDown(() async {
    container.dispose();
    await scheduler.close();
  });
  return (container: container, scheduler: scheduler);
}

/// A container whose runtimes are the rigs': SkyStream's on a real pool
/// (`testJsPool`) whose plugins' storage is over the test's database, and
/// CloudStream's (`testCloudStreamRuntime`), which starts its engine from
/// the [FakeCs3Engine] made before it, when the test has one.
({ProviderContainer container, RecordingScheduler scheduler}) _rigs() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final rigs = _container([
    jsPoolProvider.overrideWith(
      (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
    ),
    skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
    cloudStreamRuntimeProvider.overrideWith(
      (ref) => testCloudStreamRuntime(
        ref,
        startEngine: () => Cs3Client.start(
          dataDir: '/data/support/extensions/cloudstream/engine',
        ),
      ),
    ),
  ]);
  // The runtime and the pool close before the database does, so their
  // worker stops first.
  addTearDown(() async {
    await rigs.container.read(skyStreamRuntimeProvider).close();
    await rigs.container.read(jsPoolProvider).close();
  });
  return rigs;
}

/// An engine that holds `mainPage` and `loadPlugin` for the test, put back
/// after it.
FakeCs3Engine _engine() {
  final engine = FakeCs3Engine()..held.addAll({'mainPage', 'loadPlugin'});
  addTearDown(engine.close);
  return engine;
}

/// [homeCs]'s provider, with a main page of [sections].
CloudStreamProviderInfo _homeInfo(List<String> sections) =>
    CloudStreamProviderInfo(
      name: 'Home Provider',
      mainUrl: 'https://home.test',
      hasMainPage: true,
      sections: sections,
    );

/// Registers [homeCs]'s plugin, with [info] its one provider.
void _registerHome(ProviderContainer container, CloudStreamProviderInfo info) {
  container
      .read(cloudStreamRuntimeProvider)
      .register(
        CloudStreamPluginSource(
          id: homeCs.plugin,
          name: 'HomePlugin',
          version: '1.0.0',
          repositoryUrl: 'https://repo.home.test/plugins.json',
          filePath:
              '/data/support/extensions/cloudstream/plugins/HomePlugin.cs3',
          providers: [info],
        ),
      );
}

/// Answers the plugin's load as the engine describes its provider: [info],
/// its main page and its sections among it.
Future<void> _load(FakeCs3Engine engine, CloudStreamProviderInfo info) async {
  await engine.until(() => engine.requestsOf('loadPlugin').isNotEmpty);
  engine.requestsOf('loadPlugin').first.answer({
    'providers': [info.toJson()],
    'extractors': 0,
    'hasSettings': false,
    'ms': 1,
  });
}

/// The `mainPage` requests the engine was sent, in order.
List<FakeCs3Request> _mainPages(FakeCs3Engine engine) =>
    engine.requestsOf('mainPage');

/// The requests the engine was told to cancel, by id.
Set<Object?> _cancelled(FakeCs3Engine engine) => {
  for (final request in engine.requestsOf('cancel')) request.params['id'],
};

/// A title of a CloudStream home answer: [name], at [url], else at an address
/// of its own, with a poster and the headers it is fetched with.
Map<String, Object?> _csItem(String name, {String? url}) => {
  'name': name,
  'url': url ?? 'https://home.test/$name',
  'posterUrl': 'https://img.home.test/$name.jpg',
  'posterHeaders': {'Referer': 'https://home.test'},
  'type': 'TvSeries',
  'year': 2021,
};

/// Answers [request] with one section, named [name], else as it asked, of
/// [count] titles, `<name>-1` and on; a title in [blank] has an address of
/// spaces alone, which CloudStream's parse keeps and the seam's trim reads as
/// none. With [wide], the extension says so of its pictures, and with [hasNext]
/// whether a page follows.
void _answer(
  FakeCs3Request request, {
  String? name,
  int count = 2,
  Set<String> blank = const {},
  bool? wide,
  bool? hasNext,
}) {
  final section = name ?? request.params['section']! as String;
  request.answer({
    'sections': [
      {
        'name': section,
        'horizontalImages': ?wide,
        'hasNext': ?hasNext,
        'items': [
          for (var i = 1; i <= count; i++)
            _csItem(
              '$section-$i',
              url: blank.contains('$section-$i') ? '   ' : null,
            ),
        ],
      },
    ],
  });
}

/// The title [name] of [homeCs], as Home's sources make what [_csItem]
/// makes.
BrowseItem _csTitle(String name) => BrowseItem(
  title: name,
  target: ProviderTitle(
    homeCs.plugin,
    'https://home.test/$name',
    provider: 'Home Provider',
    name: name,
  ),
  posterUrl: 'https://img.home.test/$name.jpg',
  artHeaders: const {'Referer': 'https://home.test'},
  type: MultimediaContentType.series,
  year: 2021,
);

/// The live section [key] that [_answer] makes of two titles named after
/// [titlesOf], else after [key], for [request]: with no page after it.
HomeSection _landed(String key, {String? titlesOf, int request = 0}) =>
    HomeSection(
      key,
      [_csTitle('${titlesOf ?? key}-1'), _csTitle('${titlesOf ?? key}-2')],
      live: true,
      paging: (request: request, hasNext: false),
    );

/// Long enough for what is not going to happen to have happened, in real
/// time, as the engine's isolates run in it.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 60));

/// After a walk has stopped at [answered] requests: each call the engine was
/// asked after them has been told to cancel there. The engine then ends each
/// as it ends a call it cancelled, and the scheduler's cloudstream lane
/// neither runs nor holds a call; nothing more is asked. Gives those calls.
Future<List<FakeCs3Request>> _cancelledAfter(
  FakeCs3Engine engine,
  RecordingScheduler scheduler,
  int answered,
) async {
  await _settle();
  final after = _mainPages(engine).skip(answered).toList();
  await engine.until(
    () => after.every((request) => _cancelled(engine).contains(request.id)),
  );
  for (final request in after) {
    request.fail('Cancelled', 'the call was cancelled');
  }
  await engine.until(
    () =>
        scheduler.stats.running(ExtensionLane.cloudstream) == 0 &&
        scheduler.stats.queued(ExtensionLane.cloudstream) == 0,
  );
  await _settle();
  expect(
    _mainPages(engine),
    hasLength(answered + after.length),
    reason: 'nothing more is asked',
  );
  expect(
    after.length,
    lessThanOrEqualTo(2),
    reason: 'only the calls in flight on the lane had been asked',
  );
  return after;
}

/// What [future] gives, within 5 s in real time, else [what] fails the case:
/// a walk that missed its key would wait for requests nobody answers until
/// the file's timeout.
Future<T> _soon<T>(Future<T> future, String what) => future.timeout(
  const Duration(seconds: 5),
  onTimeout: () => throw TestFailure('$what never came'),
);

/// Waits, in real time, until [done], 10 s at most.
Future<void> _until(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 10)) fail('it never came');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

/// A ready entry of the Home-providers view for [plugin]'s provider [sub],
/// or its base provider.
HomeProvider _entry(ExtensionId plugin, {String? sub, String? id}) =>
    HomeProvider(
      id: id ?? '${plugin.key}${sub == null ? '' : '::$sub'}',
      plugin: plugin,
      provider: sub,
      name: sub ?? plugin.id,
      state: SearchableState.ready,
    );

/// Registers the SkyStream plugin `Alpha` of [alphaBase] and [alphaSub], with
/// [providers] its sub-providers, and [script] its code.
Future<void> _registerAlpha(
  ProviderContainer container, {
  required String script,
  List<String> providers = const [],
}) => container
    .read(skyStreamRuntimeProvider)
    .register(
      SkyStreamPluginSource(
        packageName: alphaBase.plugin.id,
        version: 1,
        manifest: {
          'packageName': alphaBase.plugin.id,
          'name': 'Alpha',
          'baseUrl': 'https://alpha.home.test',
          if (providers.isNotEmpty)
            'providers': [
              for (final id in providers) {'id': id, 'name': 'Alpha $id'},
            ],
        },
        script: script,
      ),
    );

/// What a sections stream gave, as it gave it: its answers, then its error,
/// in [events]; and whether it [closed].
final class _Heard {
  _Heard(Stream<HomeAnswer> answers) {
    subscription = answers.listen(
      events.add,
      onError: (Object error) => events.add(error),
      onDone: () => closed = true,
    );
  }

  final events = <Object>[];
  late final StreamSubscription<HomeAnswer> subscription;
  var closed = false;

  List<HomeAnswer> get answers => events.whereType<HomeAnswer>().toList();
}

void main() {
  test("a SkyStream provider's home comes as one answer of its sections, each "
      'title a ProviderTitle of its plugin, its art as the plugin sent '
      'it', () async {
    final (:container, :scheduler) = _rigs();
    final source = (await SkyStreamPluginSource.read(
      Directory('assets/plugins'),
    ))!;
    expect(source.script, isNotNull, reason: 'registered from its script');
    await container.read(skyStreamRuntimeProvider).register(source);
    final plugin = ExtensionId(ExtensionSystem.skystream, source.packageName);
    final base = source.manifest['baseUrl']! as String;

    final answers = await container
        .read(homeSourcesProvider)
        .sections(
          _entry(plugin),
          scope: CallScope(),
          priority: CallPriority.onScreen,
        )
        .toList();

    expect(answers, [
      HomeAnswer(0, [
        HomeSection('Trending', [
          BrowseItem(
            title: 'Example Movie (Carousel)',
            target: ProviderTitle(
              plugin,
              '$base/movie',
              name: 'Example Movie (Carousel)',
            ),
            posterUrl: 'https://placehold.co/400x600.png?text=Trending+Movie',
            backdropUrl:
                'https://placehold.co/1280x720.png?text=Trending+Banner',
            artHeaders: {'Referer': base},
            type: MultimediaContentType.movie,
          ),
        ], live: true),
        HomeSection('Latest Series', [
          BrowseItem(
            title: 'Example Series (Thumb)',
            target: ProviderTitle(
              plugin,
              '$base/series',
              name: 'Example Series (Thumb)',
            ),
            posterUrl: 'https://placehold.co/400x600.png?text=Series+Poster',
            type: MultimediaContentType.series,
          ),
        ], live: true),
      ]),
    ]);
    // One call of SkyStream's own, at the priority asked.
    expect(scheduler.calls, [(ExtensionLane.js, CallPriority.onScreen)]);
  });

  test("a sub-provider's titles name it", () async {
    final (:container, :scheduler) = _rigs();
    await _registerAlpha(
      container,
      providers: ['sub1', 'sub2'],
      script: '''
function getHome(cb) {
  var id = manifest.providerId;
  cb({ success: true, data: { Picks: [
    { title: id + ' pick', url: 'https://alpha.home.test/' + id + '/pick',
      posterUrl: '' },
    { title: id + ' next', url: 'https://alpha.home.test/' + id + '/next',
      posterUrl: '' }
  ] } });
}
''',
    );

    final answers = await container
        .read(homeSourcesProvider)
        .sections(
          alphaSub,
          scope: CallScope(),
          priority: CallPriority.background,
        )
        .toList();

    final section = answers.single.sections.single;
    expect(answers.single.request, 0);
    expect(section.key, 'Picks');
    expect(section.live, isTrue);
    expect(section.items.map((item) => item.target), [
      ProviderTitle(
        alphaSub.plugin,
        'https://alpha.home.test/sub1/pick',
        provider: 'sub1',
        name: 'sub1 pick',
      ),
      ProviderTitle(
        alphaSub.plugin,
        'https://alpha.home.test/sub1/next',
        provider: 'sub1',
        name: 'sub1 next',
      ),
    ]);
    // A blank poster is none.
    expect(section.items.map((item) => item.posterUrl), [null, null]);
    expect(scheduler.calls, [(ExtensionLane.js, CallPriority.background)]);

    // Resumed, it asks again whole: from and taken are CloudStream's alone,
    // so not even 24 keys taken, the cut for a CloudStream home, count
    // against it.
    final again = await container
        .read(homeSourcesProvider)
        .sections(
          alphaSub,
          scope: CallScope(),
          priority: CallPriority.onScreen,
          from: 2,
          taken: {'Picks', for (var s = 1; s <= 23; s++) 'S$s'},
        )
        .toList();
    expect(again, answers);
  });

  test("a SkyStream home is asked as its worker cuts it: past the cut, a "
      'title that is no object never reaches the seam, though the whole home '
      'fails on it', () async {
    final (:container, :scheduler) = _rigs();
    await _registerAlpha(
      container,
      script: '''
function getHome(cb) {
  var a = [];
  for (var i = 1; i <= 41; i++) {
    a.push({ title: 'A-' + i, url: 'https://alpha.home.test/A-' + i,
      posterUrl: '' });
  }
  a.push(7);
  cb({ success: true, data: { A: a } });
}
''',
    );
    final sources = container.read(homeSourcesProvider);

    final answers = await sources
        .sections(
          alphaBase,
          scope: CallScope(),
          priority: CallPriority.onScreen,
        )
        .toList();
    expect(answers.map((answer) => answer.request), [0]);
    final section = answers.single.sections.single;
    expect(section.key, 'A');
    expect(section.items.map((item) => item.title), [
      for (var i = 1; i <= 40; i++) 'A-$i',
    ]);

    // A View all's whole home reads past the cut, and fails on the 42nd.
    await expectLater(
      sources.section(alphaBase, 'A', scope: CallScope()),
      throwsA(
        isA<ExtensionFailure>()
            .having(
              (failure) => failure.extension,
              'extension',
              alphaBase.plugin,
            )
            .having(
              (failure) => failure.message,
              'message',
              contains('getHome'),
            ),
      ),
    );
  });

  test('a SkyStream home that fails gives its failure alone, as the runtime '
      'typed it, then closes', () async {
    final (:container, :scheduler) = _rigs();
    await _registerAlpha(
      container,
      script: '''
function getHome(cb) {
  cb({ success: false, errorCode: 'E_DOWN', message: 'the site is down' });
}
''',
    );

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            alphaBase,
            scope: CallScope(),
            priority: CallPriority.onScreen,
          ),
    );
    await _until(() => heard.closed);

    expect(heard.events, [
      isA<ExtensionFailed>()
          .having((failure) => failure.extension, 'extension', alphaBase.plugin)
          .having((failure) => failure.message, 'message', 'the site is down'),
    ]);
    expect(scheduler.calls, [(ExtensionLane.js, CallPriority.onScreen)]);
  });

  test('a CloudStream section marked as one of wide pictures has wide cards, '
      "told by the first picture it keeps; one that isn't marked waits for its "
      'picture', () async {
    final engine = _engine();
    final (:container, scheduler: _) = _rigs();
    final info = _homeInfo(['Marked', 'Denied', 'Silent']);
    _registerHome(container, info);

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            homeCs,
            scope: CallScope(),
            priority: CallPriority.onScreen,
          ),
    );
    await _load(engine, info);
    const said = <String, bool?>{'Marked': true, 'Denied': false};
    for (var asked = 0; asked < 3; asked++) {
      await engine.until(() => _mainPages(engine).length > asked);
      final request = _mainPages(engine)[asked];
      final section = request.params['section']! as String;
      // Its first title has no address, so the feed leaves it out.
      _answer(request, wide: said[section], blank: {'$section-1'});
    }
    await engine.until(() => heard.closed);

    final sections = {
      for (final answer in heard.answers)
        for (final section in answer.sections) section.key: section,
    };
    expect(sections.keys, ['Marked', 'Denied', 'Silent']);
    final marked = sections['Marked']!;
    expect(marked.shape, RowShape.wide);
    expect(marked.judgedBy, 'https://img.home.test/Marked-2.jpg');
    expect(marked.toJudge, isNull, reason: 'no picture is asked again');
    // Most extensions never set the mark, so without it nothing is said.
    for (final key in ['Denied', 'Silent']) {
      expect(sections[key]!.shape, isNull, reason: key);
      expect(sections[key]!.toJudge, _csTitle('$key-2'), reason: key);
    }
  });

  test("a CloudStream provider's sections come as they land, an answer a "
      'request, each title a ProviderTitle of its plugin and '
      'provider', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final info = _homeInfo(['S1', 'S2', 'S3']);
    _registerHome(container, info);

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            homeCs,
            scope: CallScope(),
            priority: CallPriority.onScreen,
          ),
    );
    await _load(engine, info);
    // The lane runs two at once: S1 and S2 are asked first.
    await engine.until(() => _mainPages(engine).length == 2);
    final asked = {
      for (final request in _mainPages(engine))
        request.params['section']: request,
    };
    expect(asked.keys, unorderedEquals(['S1', 'S2']));
    _answer(asked['S2']!);
    await _settle();
    expect(heard.events, isEmpty, reason: 'S1 has not come');
    _answer(asked['S1']!);
    await engine.until(() => heard.events.length == 2);
    expect(heard.events, [
      HomeAnswer(0, [_landed('S1')]),
      HomeAnswer(1, [_landed('S2', request: 1)]),
    ]);
    await engine.until(() => _mainPages(engine).length == 3);
    expect(heard.closed, isFalse);
    _answer(_mainPages(engine).last);
    await engine.until(() => heard.closed);
    expect(heard.events, [
      HomeAnswer(0, [_landed('S1')]),
      HomeAnswer(1, [_landed('S2', request: 1)]),
      HomeAnswer(2, [_landed('S3', request: 2)]),
    ]);
    // Each section one call of CloudStream's own, at the priority asked.
    expect(scheduler.calls, [
      for (var i = 0; i < 3; i++)
        (ExtensionLane.cloudstream, CallPriority.onScreen),
    ]);
  });

  test('a section is cut to 40 titles and the home to 24 sections, a title '
      'with no address left out first, and the calls after the 24th '
      'cancelled', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final info = _homeInfo([for (var s = 1; s <= 30; s++) 'S$s']);
    _registerHome(container, info);
    final scope = CallScope();

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(homeCs, scope: scope, priority: CallPriority.onScreen),
    );
    await _load(engine, info);
    // 30 sections of 50 titles, each answered as it is asked, up to the
    // 24th; the first title of the first has an empty address.
    for (var answered = 0; answered < 24; answered++) {
      await engine.until(() => _mainPages(engine).length > answered);
      _answer(_mainPages(engine)[answered], count: 50, blank: {'S1-1'});
    }
    await engine.until(() => heard.closed);

    expect(
      heard.events,
      everyElement(isA<HomeAnswer>()),
      reason: 'no failure follows the 24th section: the answers end cleanly',
    );
    expect(heard.answers.map((answer) => answer.request), [
      for (var r = 0; r < 24; r++) r,
    ]);
    final sections = [for (final answer in heard.answers) ...answer.sections];
    expect(sections.map((section) => section.key), [
      for (var s = 1; s <= 24; s++) 'S$s',
    ]);
    expect(sections.first.items.map((item) => item.title), [
      for (var i = 2; i <= 41; i++) 'S1-$i',
    ]);
    for (final section in sections.skip(1)) {
      expect(section.items.map((item) => item.title), [
        for (var i = 1; i <= 40; i++) '${section.key}-$i',
      ], reason: section.key);
    }
    expect(sections.first.items.first, _csTitle('S1-2'));
    expect(sections.every((section) => section.live), isTrue);

    await _cancelledAfter(engine, scheduler, 24);
    expect(scope.isCancelled, isFalse);
    expect(scope.debugChildCount, 0, reason: 'its walk left nothing on it');
  });

  test('resumed, a CloudStream home asks from its request and counts taken '
      'among the 24', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final info = _homeInfo([for (var s = 1; s <= 30; s++) 'S$s']);
    _registerHome(container, info);
    final scope = CallScope();
    // The keys of the 20 sections the cut fetch's parts gave.
    final taken = {for (var s = 1; s <= 20; s++) 'S$s'};

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            homeCs,
            scope: scope,
            priority: CallPriority.onScreen,
            from: 20,
            taken: taken,
          ),
    );
    await _load(engine, info);
    for (var answered = 0; answered < 4; answered++) {
      await engine.until(() => _mainPages(engine).length > answered);
      final request = _mainPages(engine)[answered];
      // Request 20's section has a name a taken key has: it is named as a
      // whole walk names it.
      _answer(request, name: request.params['section'] == 'S21' ? 'S20' : null);
    }
    await engine.until(() => heard.closed);

    expect(heard.events, [
      HomeAnswer(20, [_landed('S20 (2)', titlesOf: 'S20', request: 20)]),
      HomeAnswer(21, [_landed('S22', request: 21)]),
      HomeAnswer(22, [_landed('S23', request: 22)]),
      HomeAnswer(23, [_landed('S24', request: 23)]),
    ]);
    expect(_mainPages(engine).first.params['section'], 'S21');
    expect(
      _mainPages(engine).map((request) => request.params['section']),
      everyElement(isNot(isIn(taken))),
      reason: 'no request before 20 is asked',
    );
    await _cancelledAfter(engine, scheduler, 4);
    expect(scope.isCancelled, isFalse);
    expect(scope.debugChildCount, 0);

    // With 24 keys taken, the cut has come: it closes at once, asking
    // nothing.
    final asked = _mainPages(engine).length;
    final full = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            homeCs,
            scope: scope,
            priority: CallPriority.onScreen,
            from: 24,
            taken: {for (var s = 1; s <= 24; s++) 'S$s'},
          ),
    );
    await _settle();
    expect(full.closed, isTrue);
    expect(full.events, isEmpty);
    expect(_mainPages(engine), hasLength(asked));
    expect(scope.debugChildCount, 0);
  });

  test('a section whose titles all lack an address is left out and not '
      'counted, and a request left with no section gives no answer', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final info = _homeInfo([for (var s = 1; s <= 24; s++) 'S$s']);
    _registerHome(container, info);
    final scope = CallScope();
    // Twenty requests gave 22 sections before the cut: two places are left.
    final taken = {for (var s = 1; s <= 22; s++) 'T$s'};

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            homeCs,
            scope: scope,
            priority: CallPriority.onScreen,
            from: 20,
            taken: taken,
          ),
    );
    await _load(engine, info);
    for (var answered = 0; answered < 3; answered++) {
      await engine.until(() => _mainPages(engine).length > answered);
      final request = _mainPages(engine)[answered];
      final asked = request.params['section']! as String;
      // S22's one section: titles with no address alone.
      _answer(request, blank: asked == 'S22' ? {'S22-1', 'S22-2'} : const {});
    }
    await engine.until(() => heard.closed);

    expect(heard.events, [
      HomeAnswer(20, [_landed('S21', request: 20)]),
      HomeAnswer(22, [_landed('S23', request: 22)]),
    ]);
    await _cancelledAfter(engine, scheduler, 3);
    expect(scope.isCancelled, isFalse);
    expect(scope.debugChildCount, 0);
  });

  test("a section left out for having no title with an address is named in "
      "its answer's skipped, so a walk resumed after it names a later section "
      'of its name as a whole walk does, and a View all finds that '
      'one', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final info = _homeInfo(['S1', 'S2']);
    _registerHome(container, info);
    final sources = container.read(homeSourcesProvider);
    // S1's request answers Popular, none of whose titles has an address, and
    // Trending; S2's answers Popular again.
    void answerHome(FakeCs3Request request) {
      if (request.params['section'] == 'S2') {
        _answer(request, name: 'Popular');
        return;
      }
      request.answer({
        'sections': [
          {
            'name': 'Popular',
            'items': [
              _csItem('Hidden-1', url: '   '),
              _csItem('Hidden-2', url: ''),
            ],
          },
          {
            'name': 'Trending',
            'items': [_csItem('Trending-1'), _csItem('Trending-2')],
          },
        ],
      });
    }

    final whole = _Heard(
      sources.sections(
        homeCs,
        scope: CallScope(),
        priority: CallPriority.onScreen,
      ),
    );
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 2);
    for (final request in _mainPages(engine)) {
      answerHome(request);
    }
    await engine.until(() => whole.closed);
    expect(whole.events, [
      HomeAnswer(0, [_landed('Trending')], skipped: const {'Popular'}),
      HomeAnswer(1, [_landed('Popular (2)', titlesOf: 'Popular', request: 1)]),
    ]);

    // Resumed after request 0, with its key taken and its skipped name apart,
    // as the feed passes them (Ruling 3D-33(a)).
    final resumed = _Heard(
      sources.sections(
        homeCs,
        scope: CallScope(),
        priority: CallPriority.onScreen,
        from: 1,
        taken: {'Trending'},
        skipped: {'Popular'},
      ),
    );
    await engine.until(() => _mainPages(engine).length == 3);
    expect(_mainPages(engine)[2].params['section'], 'S2');
    answerHome(_mainPages(engine)[2]);
    await engine.until(() => resumed.closed);
    expect(resumed.events, [
      HomeAnswer(1, [_landed('Popular (2)', titlesOf: 'Popular', request: 1)]),
    ]);

    // A View all of that key walks from the first request, and finds it.
    final viewAll = sources.section(homeCs, 'Popular (2)', scope: CallScope());
    await engine.until(() => _mainPages(engine).length == 5);
    for (final request in _mainPages(engine).skip(3)) {
      answerHome(request);
    }
    expect((await viewAll)!.items, [
      _csTitle('Popular-1'),
      _csTitle('Popular-2'),
    ]);
  });

  test('on a home past 24 sections, a walk resumed after a skipped section, '
      'its keys in taken and its skipped name in skipped, gives the same '
      'sections up to the same 24th as the whole walk, and names a later '
      'namesake as it does', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    // R1 answers Popular, none of whose titles has an address, and Trending;
    // R2 answers S2 to S23; R3 answers Popular again, then After; R4 is past
    // the cut. 25 sections hold a title with an address: the 24th is R3's
    // Popular, which the whole walk names "Popular (2)".
    final info = _homeInfo(['R1', 'R2', 'R3', 'R4']);
    _registerHome(container, info);
    final sources = container.read(homeSourcesProvider);
    Map<String, Object?> section(String name, {bool blank = false}) => {
      'name': name,
      'items': [
        for (var i = 1; i <= 2; i++)
          _csItem('$name-$i', url: blank ? '   ' : null),
      ],
    };
    void answerHome(FakeCs3Request request) => request.answer({
      'sections': switch (request.params['section']) {
        'R1' => [section('Popular', blank: true), section('Trending')],
        'R2' => [for (var s = 2; s <= 23; s++) section('S$s')],
        'R3' => [section('Popular'), section('After')],
        _ => [section('Late')],
      },
    });

    // At background, the lane runs one of the home's calls at a time, so
    // the requests come in order.
    final whole = _Heard(
      sources.sections(
        homeCs,
        scope: CallScope(),
        priority: CallPriority.background,
      ),
    );
    await _load(engine, info);
    for (var answered = 0; answered < 3; answered++) {
      await engine.until(() => _mainPages(engine).length > answered);
      answerHome(_mainPages(engine)[answered]);
    }
    await engine.until(() => whole.closed);
    final s2ToS23 = [for (var s = 2; s <= 23; s++) _landed('S$s', request: 1)];
    expect(whole.events, [
      HomeAnswer(0, [_landed('Trending')], skipped: const {'Popular'}),
      HomeAnswer(1, s2ToS23),
      HomeAnswer(2, [_landed('Popular (2)', titlesOf: 'Popular', request: 2)]),
    ]);
    await _cancelledAfter(engine, scheduler, 3);

    // Resumed after request 0: its key taken, its skipped name apart.
    final before = _mainPages(engine).length;
    final resumed = _Heard(
      sources.sections(
        homeCs,
        scope: CallScope(),
        priority: CallPriority.background,
        from: 1,
        taken: {'Trending'},
        skipped: {'Popular'},
      ),
    );
    for (var answered = 0; answered < 2; answered++) {
      await engine.until(() => _mainPages(engine).length > before + answered);
      answerHome(_mainPages(engine)[before + answered]);
    }
    await engine.until(() => resumed.closed);
    expect(_mainPages(engine)[before].params['section'], 'R2');
    expect(resumed.events, [
      HomeAnswer(1, s2ToS23),
      HomeAnswer(2, [_landed('Popular (2)', titlesOf: 'Popular', request: 2)]),
    ], reason: "the whole walk's answers from request 1 on");
    expect(resumed.events, whole.events.skip(1));
    await _cancelledAfter(engine, scheduler, before + 2);
  });

  test('a failure after landed sections comes after them', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final info = _homeInfo(['A', 'B', 'C']);
    _registerHome(container, info);

    final heard = _Heard(
      container
          .read(homeSourcesProvider)
          .sections(
            homeCs,
            scope: CallScope(),
            priority: CallPriority.background,
          ),
    );
    await _load(engine, info);
    // At background, the lane runs one of the home's calls at a time: A,
    // then B, then C.
    await engine.until(() => _mainPages(engine).length == 1);
    _answer(_mainPages(engine)[0]);
    await engine.until(() => _mainPages(engine).length == 2);
    // B fails, the engine's own timeout.
    _mainPages(
      engine,
    )[1].fail('java.util.concurrent.TimeoutException', 'B took long');
    await engine.until(() => _mainPages(engine).length == 3);
    expect(heard.events, [
      HomeAnswer(0, [_landed('A')]),
    ], reason: "B's failure waits for the sections after it");
    _answer(_mainPages(engine)[2]);
    await engine.until(() => heard.closed);

    expect(heard.events, [
      HomeAnswer(0, [_landed('A')]),
      HomeAnswer(2, [_landed('C', request: 2)]),
      isA<ExtensionTimedOut>()
          .having((failure) => failure.extension, 'extension', homeCs.plugin)
          .having(
            (failure) => failure.after,
            'after',
            const Duration(seconds: 30),
          ),
    ]);
    expect(
      [for (final request in _mainPages(engine)) request.params['section']],
      ['A', 'B', 'C'],
    );
    // Each one call of CloudStream's own, at the priority asked.
    expect(scheduler.calls, [
      for (var i = 0; i < 3; i++)
        (ExtensionLane.cloudstream, CallPriority.background),
    ]);
  });

  test("a CloudStream site that is down fails the home, and a View all of it, "
      "though the engine answers every call: a section's failure stands inside "
      'its answer', () async {
    final engine = _engine();
    final (:container, scheduler: _) = _rigs();
    final info = _homeInfo(['A', 'B']);
    _registerHome(container, info);
    final sources = container.read(homeSourcesProvider);
    void answerBroken(FakeCs3Request request) => request.answer({
      'sections': [
        {'name': request.params['section'], 'error': 'the site is down'},
      ],
    });
    final down = isA<ExtensionFailed>()
        .having((failure) => failure.extension, 'extension', homeCs.plugin)
        .having((failure) => failure.message, 'message', 'the site is down');

    final home = _Heard(
      sources.sections(
        homeCs,
        scope: CallScope(),
        priority: CallPriority.onScreen,
      ),
    );
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 2);
    _mainPages(engine).forEach(answerBroken);
    await engine.until(() => home.closed);
    expect(home.events, [down], reason: 'an empty home would say so');

    final viewAll = expectLater(
      sources.section(homeCs, 'B', scope: CallScope()),
      throwsA(down),
    );
    await engine.until(() => _mainPages(engine).length == 3);
    answerBroken(_mainPages(engine).last);
    await viewAll;
  });

  test('a listener that stops listening ends the walk: its calls still '
      'running are cancelled, and the scope it handed in lives on', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final sources = container.read(homeSourcesProvider);

    // CloudStream: the listener stops after the first section.
    final info = _homeInfo([for (var s = 1; s <= 6; s++) 'S$s']);
    _registerHome(container, info);
    final scope = CallScope();
    final heard = _Heard(
      sources.sections(homeCs, scope: scope, priority: CallPriority.onScreen),
    );
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 2);
    _answer(_mainPages(engine)[0]);
    await engine.until(() => heard.events.length == 1);
    await heard.subscription.cancel();
    await _cancelledAfter(engine, scheduler, 1);
    expect(heard.events, [
      HomeAnswer(0, [_landed('S1')]),
    ]);
    expect(scope.isCancelled, isFalse);
    expect(scope.debugChildCount, 0);

    // SkyStream: a home that never answers, whose call ends at the stop.
    await _registerAlpha(container, script: 'function getHome(cb) {}');
    final skyScope = CallScope();
    final sky = _Heard(
      sources.sections(
        alphaBase,
        scope: skyScope,
        priority: CallPriority.onScreen,
      ),
    );
    await _until(() => scheduler.stats.running(ExtensionLane.js) == 1);
    await sky.subscription.cancel();
    await _until(() => scheduler.stats.running(ExtensionLane.js) == 0);
    expect(sky.events, isEmpty);
    expect(skyScope.isCancelled, isFalse);
    expect(skyScope.debugChildCount, 0);
  });

  test(
    'a provider its runtime no longer serves fails ExtensionCancelled',
    () async {
      final (:container, :scheduler) = _rigs();
      await _registerAlpha(
        container,
        providers: ['sub1', 'sub2'],
        script: 'function getHome(cb) { cb({ success: true, data: {} }); }',
      );
      final sources = container.read(homeSourcesProvider);
      const beta = ExtensionId(
        ExtensionSystem.skystream,
        'dev.skystream.home.beta',
      );
      for (final provider in [
        // A SkyStream plugin not registered, or one that no longer serves the
        // sub-provider.
        _entry(beta),
        _entry(alphaBase.plugin, sub: 'sub3'),
        // A CloudStream provider whose plugin is not registered, and a
        // plugin-wide entry, which names no provider.
        homeCs,
        _entry(homeCs.plugin, id: 'cloudstream:${homeCs.plugin.id}'),
      ]) {
        final heard = _Heard(
          sources.sections(
            provider,
            scope: CallScope(),
            priority: CallPriority.onScreen,
          ),
        );
        await pumpEventQueue();
        expect(heard.events, [
          isA<ExtensionCancelled>().having(
            (failure) => failure.extension,
            'extension',
            provider.plugin,
          ),
        ], reason: provider.id);
        expect(heard.closed, isTrue, reason: provider.id);
        await expectLater(
          sources.section(provider, 'Picks', scope: CallScope()),
          throwsA(
            isA<ExtensionCancelled>().having(
              (failure) => failure.extension,
              'extension',
              provider.plugin,
            ),
          ),
          reason: provider.id,
        );
      }
      expect(scheduler.runs, isEmpty, reason: 'nothing is asked');
    },
  );

  test("a runtime that can't be read, its provider's build having thrown, "
      'fails the home in its stream, never at the call; a section fails in '
      'its future', () async {
    final (:container, :scheduler) = _container([
      skyStreamRuntimeProvider.overrideWith(
        (ref) => throw StateError('no SkyStream runtime'),
      ),
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => throw StateError('no CloudStream runtime'),
      ),
    ]);
    final sources = container.read(homeSourcesProvider);
    // A read of a provider whose build threw: Riverpod's, wrapping the error.
    Matcher unread(String message) => isA<ProviderException>().having(
      (failure) => failure.exception,
      'exception',
      isA<StateError>().having((error) => error.message, 'message', message),
    );
    for (final (provider, message) in [
      (alphaBase, 'no SkyStream runtime'),
      (alphaSub, 'no SkyStream runtime'),
      (homeCs, 'no CloudStream runtime'),
    ]) {
      Stream<HomeAnswer>? answers;
      expect(
        () => answers = sources.sections(
          provider,
          scope: CallScope(),
          priority: CallPriority.onScreen,
        ),
        returnsNormally,
        reason: '${provider.id}: nothing thrown at the call',
      );
      final heard = _Heard(answers!);
      await pumpEventQueue();
      expect(heard.events, [unread(message)], reason: provider.id);
      expect(heard.closed, isTrue, reason: provider.id);
      await expectLater(
        sources.section(provider, 'Picks', scope: CallScope()),
        throwsA(unread(message)),
        reason: provider.id,
      );
    }
    expect(scheduler.runs, isEmpty, reason: 'nothing is asked');
  });

  test('section gives the whole of one section, or null for one the provider '
      'lacks, and never cancels the scope it is handed', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final sources = container.read(homeSourcesProvider);

    // SkyStream: its whole home, a section of 60 titles among it, the third
    // with a blank address, which is left out.
    await _registerAlpha(
      container,
      script: '''
function getHome(cb) {
  var big = [];
  for (var i = 1; i <= 60; i++) {
    big.push({ title: 'Big-' + i, posterUrl: '',
      url: i == 3 ? ' ' : 'https://alpha.home.test/Big-' + i });
  }
  cb({ success: true, data: { Small: [item('Small-1')], Big: big } });
}
function item(title) {
  return { title: title, url: 'https://alpha.home.test/' + title,
    posterUrl: '' };
}
''',
    );
    final skyScope = CallScope();
    final big = await sources.section(alphaBase, 'Big', scope: skyScope);
    expect(big!.items.map((item) => item.title), [
      for (var i = 1; i <= 60; i++)
        if (i != 3) 'Big-$i',
    ]);
    expect(big.paging, isNull, reason: 'all there is');
    expect(
      big.items.first,
      BrowseItem(
        title: 'Big-1',
        target: ProviderTitle(
          alphaBase.plugin,
          'https://alpha.home.test/Big-1',
          name: 'Big-1',
        ),
        type: MultimediaContentType.movie,
      ),
    );
    expect(await sources.section(alphaBase, 'Nope', scope: skyScope), isNull);
    expect(skyScope.isCancelled, isFalse);
    expect(skyScope.debugChildCount, 0);

    // CloudStream: the page of the request that the provider names so, whole,
    // and no other is asked.
    final info = _homeInfo([for (var s = 1; s <= 6; s++) 'S$s']);
    _registerHome(container, info);
    final csScope = CallScope();
    final s2 = sources.section(homeCs, 'S2', scope: csScope);
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 1);
    _answer(_mainPages(engine).single, count: 50, hasNext: true);
    final first = await s2;
    expect(first!.items.map((item) => item.title), [
      for (var i = 1; i <= 50; i++) 'S2-$i',
    ]);
    expect(first.items.first, _csTitle('S2-1'));
    expect(first.paging, (request: 1, hasNext: true));
    expect(_mainPages(engine).single.params['section'], 'S2');
    expect(_mainPages(engine).single.params['page'], 1);
    expect(csScope.isCancelled, isFalse);
    expect(csScope.debugChildCount, 0);

    // A key the provider lacks: its walk ends without it.
    final before = _mainPages(engine).length;
    final nope = sources.section(homeCs, 'Nope', scope: csScope);
    for (var answered = 0; answered < 6; answered++) {
      await engine.until(() => _mainPages(engine).length > before + answered);
      _answer(_mainPages(engine)[before + answered]);
    }
    expect(await nope, isNull);
    expect(csScope.isCancelled, isFalse);
    expect(csScope.debugChildCount, 0);
  });

  test('a SkyStream section comes from getHomeSection, and a CloudStream one '
      'from its own request, each matched without a leading U+FEFF', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final sources = container.read(homeSourcesProvider);

    // SkyStream: one section read in the worker. Big's 1,100th title is no
    // object, past getHomeSection's cut of 1,000: the whole home's parse
    // fails on it, so only the section's read in the worker gives Big.
    await _registerAlpha(
      container,
      script: '''
function getHome(cb) {
  var big = [];
  for (var i = 1; i <= 1200; i++) big.push(i == 1100 ? 7 : item('Big-' + i));
  var home = { Plain: [item('Plain-1')], Big: big };
  home['\\uFEFFMarked'] = [item('Marked-1'), item('Marked-2')];
  home['\\uFEFF\\uFEFFTwice'] = [item('Twice-1')];
  home['Mid\\uFEFFdle'] = [item('Middle-1')];
  cb({ success: true, data: home });
}
function item(title) {
  return { title: title, url: 'https://alpha.home.test/' + title,
    posterUrl: '' };
}
''',
    );
    final skyScope = CallScope();
    final big = await sources.section(alphaBase, 'Big', scope: skyScope);
    expect(big!.items.map((item) => item.title), [
      for (var i = 1; i <= kHomeSectionMaxItems; i++) 'Big-$i',
    ]);
    expect(
      big.items.first.target,
      ProviderTitle(
        alphaBase.plugin,
        'https://alpha.home.test/Big-1',
        name: 'Big-1',
      ),
    );
    Future<List<String>?> skyTitles(String key) async => (await sources.section(
      alphaBase,
      key,
      scope: skyScope,
    ))?.items.map((item) => item.title).toList();
    // A mark on the section's name, on the key, or several, is matched as
    // sectionNameOf names both, the rule Home's View all opens by: the
    // worker finds a section just when that rule makes its name the key's.
    // A mark that doesn't lead is the name's.
    for (final (key, name, titles) in [
      ('Marked', '\uFEFFMarked', ['Marked-1', 'Marked-2']),
      ('\uFEFFPlain', 'Plain', ['Plain-1']),
      ('Twice', '\uFEFF\uFEFFTwice', ['Twice-1']),
      ('\uFEFFTwice', '\uFEFF\uFEFFTwice', ['Twice-1']),
      ('Middle', 'Mid\uFEFFdle', null),
    ]) {
      expect(await skyTitles(key), titles, reason: key);
      expect(
        sectionNameOf(key) == sectionNameOf(name),
        titles != null,
        reason: key,
      );
    }
    // Each a call of its own in the worker; no home crossed whole.
    expect(scheduler.calls, [
      for (var i = 0; i < 6; i++) (ExtensionLane.js, CallPriority.onScreen),
    ]);
    expect(skyScope.isCancelled, isFalse);

    // CloudStream: a section whose name carries two marks the key hasn't, and
    // the other way round.
    final info = _homeInfo(['S1', 'S2', '\uFEFFS3']);
    _registerHome(container, info);
    final csScope = CallScope();
    final marked = sources.section(homeCs, 'S2', scope: csScope);
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 1);
    _answer(_mainPages(engine).single, name: '\uFEFF\uFEFFS2');
    expect((await _soon(marked, 'S2'))!.items, hasLength(2));
    for (final (key, name) in [('\uFEFFS2', 'S2'), ('S3', 'S3')]) {
      final before = _mainPages(engine).length;
      final section = sources.section(homeCs, key, scope: csScope);
      await engine.until(() => _mainPages(engine).length == before + 1);
      _answer(_mainPages(engine).last, name: name);
      expect((await _soon(section, key))!.items, [
        _csTitle('$name-1'),
        _csTitle('$name-2'),
      ]);
    }
    expect(
      [for (final request in _mainPages(engine)) request.params['section']],
      ['S2', 'S2', '\uFEFFS3'],
    );
    expect(csScope.isCancelled, isFalse);
  });

  test("a CloudStream row that has its answer's own name is looked for in the "
      'sections, whose walk stops there', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final sources = container.read(homeSourcesProvider);
    final info = _homeInfo([for (var s = 1; s <= 6; s++) 'S$s']);
    _registerHome(container, info);
    final scope = CallScope();

    final own = sources.section(homeCs, 'Own', scope: scope);
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 2);
    _answer(_mainPages(engine)[1], name: 'Own', hasNext: true);
    _answer(_mainPages(engine)[0]);
    final page = await _soon(own, 'Own, the walk stopped at its key');
    expect(page!.items, [_csTitle('Own-1'), _csTitle('Own-2')]);
    expect(page.paging, (request: 1, hasNext: true));
    // Each call asked after it is cancelled.
    await _cancelledAfter(engine, scheduler, 2);

    // Its second page, as nobody knows yet which request gives it.
    final before = _mainPages(engine).length;
    final second = sources.section(homeCs, 'Own', page: 2, scope: scope);
    await engine.until(() => _mainPages(engine).length == before + 2);
    _answer(_mainPages(engine)[before + 1], name: 'Own');
    _answer(_mainPages(engine)[before]);
    // The walk's calls give way to it.
    List<FakeCs3Request> rest() => [..._mainPages(engine).skip(before + 2)];
    await engine.until(
      () =>
          rest().length == 2 &&
          rest().every((it) => _cancelled(engine).contains(it.id)),
    );
    for (final request in rest()) {
      request.fail('Cancelled', 'the call was cancelled');
    }
    bool isSecond(FakeCs3Request request) => request.params['page'] == 2;
    await engine.until(() => _mainPages(engine).any(isSecond));
    final asked = _mainPages(engine).singleWhere(isSecond);
    expect(asked.params['section'], 'S2');
    _answer(asked, name: 'Own', count: 1);
    expect((await _soon(second, 'its page 2'))!.items, [_csTitle('Own-1')]);
    expect(scope.isCancelled, isFalse);
  });

  test('a later page of a CloudStream section is one call to the request that '
      'gives it, found by its name alone', () async {
    final engine = _engine();
    final (:container, scheduler: _) = _rigs();
    final sources = container.read(homeSourcesProvider);
    final info = _homeInfo(['S1', 'S2', 'S3']);
    _registerHome(container, info);
    Future<HomeSectionPage?> page(String key, {int? request}) => sources
        .section(homeCs, key, page: 2, request: request, scope: CallScope());

    final known = page('Own', request: 2);
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 1);
    expect(_mainPages(engine).last.params['section'], 'S3');
    expect(_mainPages(engine).last.params['page'], 2);
    _answer(_mainPages(engine).last, name: 'Own', hasNext: true);
    expect((await known)!.paging, (request: 2, hasNext: true));

    // The walk named it "S1 (2)", for another request had given an "S1".
    final numbered = page('S1 (2)', request: 1);
    await engine.until(() => _mainPages(engine).length == 2);
    _answer(_mainPages(engine).last, name: 'S1');
    expect((await numbered)!.items.first, _csTitle('S1-1'));

    // Its request goes on for another row alone: this one has ended.
    final ended = page('Own', request: 2);
    await engine.until(() => _mainPages(engine).length == 3);
    _answer(_mainPages(engine).last, name: 'Another');
    expect(await ended, isNull);

    // Without a request, the one that the provider names so.
    final named = page('S2');
    await engine.until(() => _mainPages(engine).length == 4);
    expect(_mainPages(engine).last.params['section'], 'S2');
    _answer(_mainPages(engine).last);
    expect((await named)!.items, hasLength(2));

    // A SkyStream section has no second page, and is asked for none.
    await _registerAlpha(
      container,
      script: 'function getHome(cb) { cb({ success: false }); }',
    );
    final sky = await sources.section(
      alphaBase,
      'A',
      page: 2,
      scope: CallScope(),
    );
    expect([sky!.items, sky.paging], [isEmpty, null]);
  });

  test("section passes its priority to SkyStream's getHomeSection and to "
      "CloudStream's sections, onScreen unless given", () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final sources = container.read(homeSourcesProvider);

    await _registerAlpha(
      container,
      script: '''
function getHome(cb) {
  cb({ success: true, data: { A: [{ title: 'A-1',
    url: 'https://alpha.home.test/A-1', posterUrl: '' }] } });
}
''',
    );
    for (final priority in [CallPriority.background, CallPriority.onScreen]) {
      final items = await sources.section(
        alphaBase,
        'A',
        scope: CallScope(),
        priority: priority,
      );
      expect(items!.items, hasLength(1), reason: priority.name);
    }
    final unsaid = await sources.section(alphaBase, 'A', scope: CallScope());
    expect(unsaid!.items, hasLength(1));
    expect(scheduler.calls, [
      (ExtensionLane.js, CallPriority.background),
      (ExtensionLane.js, CallPriority.onScreen),
      (ExtensionLane.js, CallPriority.onScreen),
    ]);

    final info = _homeInfo(['S1', 'S2']);
    _registerHome(container, info);
    // At background, both its own request and the walk after it, one at a time.
    final background = sources.section(
      homeCs,
      'S2',
      scope: CallScope(),
      priority: CallPriority.background,
    );
    await _load(engine, info);
    for (final (answered, name) in ['Other', 'S1', 'S2'].indexed) {
      await engine.until(() => _mainPages(engine).length > answered);
      _answer(_mainPages(engine)[answered], name: name);
    }
    expect((await background)!.items, hasLength(2));
    // Unless given, at onScreen.
    final onScreen = sources.section(homeCs, 'S1', scope: CallScope());
    await engine.until(() => _mainPages(engine).length > 3);
    _answer(_mainPages(engine)[3]);
    expect((await onScreen)!.items, hasLength(2));
    expect(
      [
        for (final (lane, priority) in scheduler.calls)
          if (lane == ExtensionLane.cloudstream) priority,
      ],
      [
        CallPriority.background,
        CallPriority.background,
        CallPriority.background,
        CallPriority.onScreen,
      ],
    );
  });

  test('neither cancels the scope it is handed', () async {
    final engine = _engine();
    final (:container, :scheduler) = _rigs();
    final sources = container.read(homeSourcesProvider);
    void expectWhole(CallScope scope, String reason) {
      expect(scope.isCancelled, isFalse, reason: reason);
      expect(scope.debugChildCount, 0, reason: reason);
    }

    // SkyStream: a section found, at either priority; one the home lacks;
    // and a home that fails, from the fourth call on.
    await _registerAlpha(
      container,
      script: '''
function getHome(cb) {
  globalThis.calls = (globalThis.calls || 0) + 1;
  if (globalThis.calls > 3) {
    cb({ success: false, errorCode: 'E_DOWN', message: 'the site is down' });
    return;
  }
  cb({ success: true, data: { A: [{ title: 'A-1',
    url: 'https://alpha.home.test/A-1', posterUrl: '' }] } });
}
''',
    );
    final skyScope = CallScope();
    expect(await sources.section(alphaBase, 'A', scope: skyScope), isNotNull);
    expectWhole(skyScope, 'SkyStream, found');
    expect(
      await sources.section(
        alphaBase,
        'A',
        scope: skyScope,
        priority: CallPriority.background,
      ),
      isNotNull,
    );
    expectWhole(skyScope, 'SkyStream, found at background');
    expect(await sources.section(alphaBase, 'Nope', scope: skyScope), isNull);
    expectWhole(skyScope, 'SkyStream, not found');
    await expectLater(
      sources.section(alphaBase, 'A', scope: skyScope),
      throwsA(
        isA<ExtensionFailed>().having(
          (failure) => failure.message,
          'message',
          'the site is down',
        ),
      ),
    );
    expectWhole(skyScope, 'SkyStream, failed');

    // CloudStream: a walk stopped at its key, and one that fails before it.
    final info = _homeInfo(['S1', 'S2', 'S3']);
    _registerHome(container, info);
    final csScope = CallScope();
    final found = sources.section(homeCs, 'Own', scope: csScope);
    await _load(engine, info);
    await engine.until(() => _mainPages(engine).length == 2);
    for (final request in _mainPages(engine)) {
      _answer(request, name: request.params['section'] == 'S2' ? 'Own' : null);
    }
    expect((await found)!.items, hasLength(2));
    await _cancelledAfter(engine, scheduler, 2);
    expectWhole(csScope, 'CloudStream, stopped at its key');

    // S1 fails, so a walk for a section the provider lacks ends with S1's
    // failure once the rest have come.
    final before = _mainPages(engine).length;
    final failing = sources.section(homeCs, 'Nope', scope: csScope);
    for (var asked = 0; asked < 3; asked++) {
      await engine.until(() => _mainPages(engine).length > before + asked);
      final request = _mainPages(engine)[before + asked];
      if (request.params['section'] == 'S1') {
        request.fail('java.util.concurrent.TimeoutException', 'S1 took long');
      } else {
        _answer(request);
      }
    }
    await expectLater(failing, throwsA(isA<ExtensionTimedOut>()));
    expectWhole(csScope, 'CloudStream, failed');
  });

  test('homeItemOf: a blank poster, backdrop or logo is none, and empty '
      'headers are none', () {
    const plugin = ExtensionId(ExtensionSystem.skystream, 'dev.test.items');
    final full = MultimediaItem(
      title: 'Dune',
      url: 'https://items.test/dune',
      posterUrl: 'https://img.items.test/dune.jpg',
      bannerUrl: 'https://img.items.test/dune-banner.jpg',
      logoUrl: 'https://img.items.test/dune-logo.png',
      headers: const {'Referer': 'https://items.test'},
      contentType: MultimediaContentType.anime,
      year: 2021,
      score: 8.4,
    );
    expect(
      homeItemOf(full, plugin: plugin, provider: 'sub1'),
      const BrowseItem(
        title: 'Dune',
        target: ProviderTitle(
          plugin,
          'https://items.test/dune',
          provider: 'sub1',
          name: 'Dune',
        ),
        posterUrl: 'https://img.items.test/dune.jpg',
        backdropUrl: 'https://img.items.test/dune-banner.jpg',
        logoUrl: 'https://img.items.test/dune-logo.png',
        artHeaders: {'Referer': 'https://items.test'},
        type: MultimediaContentType.anime,
        year: 2021,
        score: 8.4,
      ),
    );
    final none = [
      MultimediaItem(
        title: 'Dune',
        url: 'https://items.test/dune',
        posterUrl: '',
      ),
      for (final blank in ['', '  ', '\t\n'])
        MultimediaItem(
          title: 'Dune',
          url: 'https://items.test/dune',
          posterUrl: blank,
          bannerUrl: blank,
          logoUrl: blank,
          headers: const {},
        ),
    ];
    for (final item in none) {
      expect(
        homeItemOf(item, plugin: plugin),
        const BrowseItem(
          title: 'Dune',
          target: ProviderTitle(
            plugin,
            'https://items.test/dune',
            name: 'Dune',
          ),
          type: MultimediaContentType.movie,
        ),
      );
    }
  });

  test("homeItemOf cuts a title's text to 512 UTF-16 units, on a code point "
      "boundary, its target's name with it, so CloudStream's titles are cut "
      'too; every address stays whole', () {
    const plugin = ExtensionId(
      ExtensionSystem.cloudstream,
      'a1b2c3d4e5/HomePlugin',
    );
    String address(String key, String what) =>
        'https://items.test/$what/$key/${'a' * 1000}?k=v';
    for (final (key, title, kept) in [
      // A title of 100,000 units: its first 512.
      ('long', 'T' * 100000, 'T' * 512),
      // Exactly 512: whole.
      ('exact', 'W' * 512, 'W' * 512),
      // An emoji, a surrogate pair, at units 511 and 512: left out whole.
      ('straddling', '${'S' * 511}\u{1F600}tail', 'S' * 511),
      // An emoji that ends at unit 512: whole.
      ('ending', '${'E' * 510}\u{1F600}', '${'E' * 510}\u{1F600}'),
    ]) {
      final item = homeItemOf(
        MultimediaItem(
          title: title,
          url: address(key, 'title'),
          posterUrl: address(key, 'poster'),
          bannerUrl: address(key, 'backdrop'),
          logoUrl: address(key, 'logo'),
        ),
        plugin: plugin,
        provider: 'Home Provider',
      );
      expect(item.title.length, kept.length, reason: key);
      expect(
        item,
        BrowseItem(
          title: kept,
          target: ProviderTitle(
            plugin,
            address(key, 'title'),
            provider: 'Home Provider',
            name: kept,
          ),
          posterUrl: address(key, 'poster'),
          backdropUrl: address(key, 'backdrop'),
          logoUrl: address(key, 'logo'),
          type: MultimediaContentType.movie,
        ),
        reason: key,
      );
    }
  });

  test('a HomeSection is equal by every field and a HomeAnswer by request, '
      'sections and skipped names; each toString names keys and counts, an '
      'address in a key cut to its host', () {
    final a = homeSection('A', 2, of: alphaBase, live: true);
    expect(homeSection('A', 2, of: alphaBase, live: true), a);
    expect(homeSection('A', 2, of: alphaBase, live: true).hashCode, a.hashCode);
    for (final other in [
      homeSection('B', 2, of: alphaBase, live: true),
      homeSection('A', 3, of: alphaBase, live: true),
      homeSection('A', 2, of: alphaSub, live: true),
      homeSection('A', 2, of: alphaBase),
    ]) {
      expect(other, isNot(a), reason: '$other');
    }
    const keyed = 'See https://q.home.test/list?key=k3y';
    HomeAnswer answer() => HomeAnswer(3, [
      homeSection('A', 2, of: alphaBase, live: true),
      homeSection(keyed, 1, of: alphaBase, live: true),
    ]);
    expect(answer(), answer());
    expect(answer().hashCode, answer().hashCode);
    for (final other in [
      HomeAnswer(4, answer().sections),
      HomeAnswer(3, answer().sections.reversed.toList()),
      HomeAnswer(3, [a]),
      HomeAnswer(3, answer().sections, skipped: const {'Gone'}),
    ]) {
      expect(other, isNot(answer()), reason: '$other');
    }
    // Its skipped names are a set: their order is no part of it.
    final skipped = HomeAnswer(3, [a], skipped: const {'X', 'Y'});
    expect(HomeAnswer(3, [a], skipped: const {'Y', 'X'}), skipped);
    expect(
      HomeAnswer(3, [a], skipped: const {'Y', 'X'}).hashCode,
      skipped.hashCode,
    );
    expect('$a', 'HomeSection(A, 2 titles, live)');
    expect('${homeSection('A', 2, of: alphaBase)}', 'HomeSection(A, 2 titles)');
    expect(
      '${homeSection(keyed, 1, of: alphaBase)}',
      'HomeSection(See https://q.home.test/…, 1 titles)',
    );
    expect(
      '${answer()}',
      'HomeAnswer(3, [A (2), See https://q.home.test/… (1)])',
    );
    expect(
      '${HomeAnswer(3, [a], skipped: const {keyed})}',
      'HomeAnswer(3, [A (2)], skipped [See https://q.home.test/…])',
    );
  });

  test('FakeHomeSources refuses what the real sources never give', () async {
    void refuses(void Function() give, String why) =>
        expect(give, throwsA(isA<TestFailure>()), reason: why);
    HomeSection cs(String key, [int count = 1]) =>
        homeSection(key, count, of: homeCs, live: true);

    // CloudStream, resumed at request 2 with two keys taken and one name
    // skipped before it.
    final fake = FakeHomeSources();
    final scope = CallScope();
    final heard = _Heard(
      fake.sections(
        homeCs,
        scope: scope,
        priority: CallPriority.background,
        from: 2,
        taken: {'T1', 'T2'},
        skipped: {'K1'},
      ),
    );
    final call = fake.calls.single;
    expect(call.provider, homeCs);
    expect(call.scope, same(scope));
    expect(call.priority, CallPriority.background);
    expect(call.from, 2);
    expect(call.taken, {'T1', 'T2'});
    expect(call.skipped, {'K1'});
    refuses(
      () => fake.answer(HomeAnswer(1, [cs('A')])),
      'a request before from',
    );
    fake.answer(HomeAnswer(2, [cs('A', 40)]));
    refuses(() => fake.answer(HomeAnswer(2, [cs('B')])), 'a request again');
    refuses(() => fake.answer(HomeAnswer(3, [cs('A')])), 'a key repeated');
    refuses(
      () => fake.answer(HomeAnswer(3, [cs('B'), cs('B')])),
      'a key repeated within an answer',
    );
    refuses(() => fake.answer(HomeAnswer(3, [cs('T2')])), 'a key taken');
    refuses(
      () => fake.answer(HomeAnswer(3, [cs('K1')])),
      'a key skipped before from',
    );
    refuses(
      () => fake.answer(HomeAnswer(3, [cs('B')], skipped: const {'K1'})),
      'a skipped name skipped before from',
    );
    refuses(
      () =>
          fake.answer(const HomeAnswer(3, [HomeSection('E', [], live: true)])),
      'an empty section',
    );
    refuses(() => fake.answer(HomeAnswer(3, [cs('B', 41)])), '41 titles');
    refuses(() => fake.answer(const HomeAnswer(3, [])), 'an answer of none');
    refuses(
      () => fake.answer(HomeAnswer(3, [homeSection('B', 1, of: homeCs)])),
      'a section not live',
    );
    // 21 more: with the two taken and A, the 24th; the name skipped before
    // from is not counted.
    fake.answer(HomeAnswer(5, [for (var s = 1; s <= 21; s++) cs('S$s')]));
    refuses(() => fake.answer(HomeAnswer(6, [cs('S22')])), 'a 25th section');
    refuses(
      () => fake.fail(
        const ExtensionFailed(
          ExtensionId(ExtensionSystem.cloudstream, 'x/y'),
          'late',
        ),
      ),
      'a failure after the 24th section',
    );
    fake.close();
    refuses(() => fake.close(), 'an end after the end');
    await pumpEventQueue();
    expect(heard.answers.map((answer) => answer.request), [2, 5]);
    expect(heard.closed, isTrue);

    // A failure after landed sections, CloudStream's partial-failure signal.
    const failure = ExtensionFailed(
      ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/HomePlugin'),
      'B broke',
    );
    final partial = _Heard(
      fake.sections(homeCs, scope: scope, priority: CallPriority.onScreen),
    );
    fake
      ..answer(HomeAnswer(0, [cs('A')]))
      ..fail(failure);
    refuses(
      () => fake.answer(HomeAnswer(1, [cs('B')])),
      'an answer after the end',
    );
    await pumpEventQueue();
    expect(partial.events, [
      HomeAnswer(0, [cs('A')]),
      failure,
    ]);
    expect(partial.closed, isTrue);

    // SkyStream: its home comes whole, as one answer of request 0, or fails
    // with none; from, taken and skipped are not its own.
    HomeSection sky(String key) =>
        homeSection(key, 1, of: alphaBase, live: true);
    final skyStream = FakeHomeSources();
    final whole = _Heard(
      skyStream.sections(
        alphaBase,
        scope: scope,
        priority: CallPriority.onScreen,
        taken: {'A'},
        skipped: {'B'},
      ),
    );
    refuses(
      () => skyStream.answer(HomeAnswer(1, [sky('A')])),
      'a request but 0',
    );
    refuses(
      () => skyStream.answer(
        HomeAnswer(0, [for (var s = 1; s <= 25; s++) sky('S$s')]),
      ),
      '25 sections',
    );
    skyStream.answer(HomeAnswer(0, [sky('A'), sky('B')]));
    refuses(
      () => skyStream.answer(HomeAnswer(0, [sky('C')])),
      "a SkyStream provider's second answer",
    );
    refuses(
      () => skyStream.fail(failure),
      "a failure after a SkyStream provider's answer",
    );
    skyStream.close();
    await pumpEventQueue();
    expect(whole.events, [
      HomeAnswer(0, [sky('A'), sky('B')]),
    ]);
    expect(whole.closed, isTrue);

    // A section answers by its key, or null.
    skyStream.sectionItems['A'] = sky('A').items;
    final answered = await skyStream.section(alphaBase, 'A', scope: scope);
    expect(answered!.items, sky('A').items);
    expect(await skyStream.section(alphaBase, 'B', scope: scope), isNull);

    // A skipped name is one the walk named: never a name given already, in
    // this call or taken, and never one given after it.
    final named = FakeHomeSources();
    final namedHeard = _Heard(
      named.sections(
        homeCs,
        scope: scope,
        priority: CallPriority.onScreen,
        taken: {'T1'},
      ),
    );
    refuses(
      () => named.answer(HomeAnswer(0, [cs('A')], skipped: const {'A'})),
      'a skipped name its own answer gives',
    );
    refuses(
      () => named.answer(HomeAnswer(0, [cs('A')], skipped: const {'T1'})),
      'a skipped name taken',
    );
    named.answer(HomeAnswer(0, [cs('A')], skipped: const {'Gone'}));
    refuses(
      () => named.answer(HomeAnswer(1, [cs('Gone')])),
      'a key skipped already',
    );
    refuses(
      () => named.answer(HomeAnswer(1, [cs('B')], skipped: const {'A'})),
      'a skipped name given already',
    );
    named
      ..answer(HomeAnswer(1, [cs('B')], skipped: const {'Gone (2)'}))
      ..close();
    await pumpEventQueue();
    expect(namedHeard.answers.map((answer) => answer.skipped), [
      {'Gone'},
      {'Gone (2)'},
    ]);

    // A call that ends on its own was not cancelled; one whose listener
    // stops listening was.
    final ends = FakeHomeSources();
    final closes = _Heard(
      ends.sections(homeCs, scope: scope, priority: CallPriority.onScreen),
    );
    ends.close();
    final fails = _Heard(
      ends.sections(homeCs, scope: scope, priority: CallPriority.onScreen),
    );
    ends.fail(failure);
    final stops = _Heard(
      ends.sections(homeCs, scope: scope, priority: CallPriority.onScreen),
    );
    await pumpEventQueue();
    expect(closes.closed, isTrue);
    expect(fails.closed, isTrue);
    await stops.subscription.cancel();
    expect(
      [for (final call in ends.calls) call.cancelled],
      [false, false, true],
    );
    // So were the calls before, each ended by the test.
    expect([
      for (final call in [...fake.calls, ...skyStream.calls, ...named.calls])
        call.cancelled,
    ], everyElement(isFalse));

    // With 24 keys taken, the cut has come before anything is asked: the
    // real sources close at once, and fail only for a provider their runtime
    // no longer serves, which they tell before the count.
    final full = FakeHomeSources();
    final fullHeard = _Heard(
      full.sections(
        homeCs,
        scope: scope,
        priority: CallPriority.onScreen,
        taken: {for (var s = 1; s <= 24; s++) 'T$s'},
      ),
    );
    for (final other in [
      ExtensionTimedOut(homeCs.plugin, const Duration(seconds: 30)),
      ExtensionFailed(homeCs.plugin, 'late'),
      ExtensionNeedsPerson(homeCs.plugin, 'site.test'),
    ]) {
      refuses(() => full.fail(other), '$other once 24 keys are taken');
    }
    full.fail(ExtensionCancelled(homeCs.plugin));
    await pumpEventQueue();
    expect(fullHeard.events, [isA<ExtensionCancelled>()]);
    expect(fullHeard.closed, isTrue);

    // The names skipped before from are not counted (Ruling 3D-33(a)): with
    // 23 keys taken and one name skipped, the cut has not come, so a failure
    // before any answer is the home's.
    final short = FakeHomeSources();
    final shortHeard = _Heard(
      short.sections(
        homeCs,
        scope: scope,
        priority: CallPriority.onScreen,
        from: 23,
        taken: {for (var s = 1; s <= 23; s++) 'T$s'},
        skipped: {'Gone'},
      ),
    );
    final timeout = ExtensionTimedOut(
      homeCs.plugin,
      const Duration(seconds: 30),
    );
    short.fail(timeout);
    await pumpEventQueue();
    expect(shortHeard.events, [timeout]);
    expect(shortHeard.closed, isTrue);
  });
}
