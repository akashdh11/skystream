// Plan 2I (Task 2I-5; Rulings 2I-3, 2I-6, 2I-8, 2I-10, 2I-19 and 2I-22 (1)
// and (5); Review Focus 4): the registry's Stremio names, v2's add-on
// repository, own links, stream converter and subtitle service by their
// names, over the Stremio runtime and the add-ons it holds.
//
// - Each case runs over a real StremioRuntime asking a FakeExtensionHttp, as
//   the providers view's test builds one, since the runtime is a final class;
//   an add-on that never answers is a port that holds each request. Its
//   scheduler is the app's own kind, noting each call's lane and priority
//   (the shared RecordingScheduler).
//   Nothing listens to the repository unless a case says so: the player
//   reads it.
// - Under safe start the runtime is the app's own provider, which the
//   decision builds closed.
//
// Every add-on is synthetic, and every address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:dio/dio.dart' show CancelToken, Dio;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCancelled,
        ExtensionHttp,
        ExtensionHttpException,
        ExtensionHttpRequest,
        ExtensionHttpResponse,
        ExtensionLane,
        HeightOrder,
        StremioAddress,
        StremioBuiltIns,
        StremioHelp,
        StremioManifest,
        StremioRuntime;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/own_links.dart' show AppOwnLinks;
import 'package:skystream/common/extensions/stremio_play.dart'
    show stremioPlayResults;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderOf;
import 'package:skystream/features/player/application/subtitle_search_provider.dart'
    show subtitleSources;
import 'package:skystream/features/player/data/registry/addon_manifest.dart';
import 'package:skystream/features/player/data/registry/addon_own_links.dart';
import 'package:skystream/features/player/data/registry/addon_playback_launcher.dart';
import 'package:skystream/features/player/data/registry/addon_repository.dart';
import 'package:skystream/features/player/data/registry/addon_stream_service.dart';
import 'package:skystream/features/player/data/registry/addon_stream_source.dart';
import 'package:skystream/features/player/data/registry/addon_subtitle_service.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, QualityPreference;

import '../../../support/fake_extension_http.dart' show FakeExtensionHttp;
import '../../../support/recording_scheduler.dart' show RecordingScheduler;
import '../../../support/same_stream_results.dart' show expectSameStreamResults;

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A bridge add-on's address, shaped like QRSVerse's: its catalog, its
/// titles' meta and their streams.
const _bridgeUrl = 'https://bridge.test/u/a/manifest.json';

/// A subtitle add-on's address.
const _subsUrl = 'https://subs.test/manifest.json';

/// A film's IMDb id, as a subtitle search asks by it.
const _film = 'tt0133093';

/// A synthetic add-on at [url], named [name], that serves [resources] for
/// films, shows and `other`, taking `tt` and `cnc:` ids: switched on unless
/// [enabled] says otherwise.
ManagedAddon _addon(
  String url, {
  required String name,
  List<String> resources = const ['catalog', 'meta', 'stream'],
  bool enabled = true,
}) => ManagedAddon(
  id: ExtensionIds.stremio(url),
  manifestUrl: url,
  manifest: StremioManifest.parse({
    'id': 'test.${name.toLowerCase()}',
    'name': name,
    'version': '1.0.0',
    'types': ['movie', 'series', 'other'],
    'idPrefixes': ['tt', 'cnc:'],
    'resources': resources,
  })!,
  enabled: enabled,
);

/// Gives a change the runtime told its readers the time to land: its
/// `registryChanged` is a broadcast stream, whose events come in a later
/// microtask.
Future<void> _landed() => Future<void>.delayed(Duration.zero);

/// A port that holds each request until its scope is cancelled, then fails
/// it: an add-on that never answers. It notes each request and the scope it
/// was sent under.
final class _HeldHttp implements ExtensionHttp {
  final requests = <ExtensionHttpRequest>[];
  final scopes = <CallScope>[];

  /// Completes once the first request is sent.
  final sent = Completer<void>();

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    requests.add(request);
    scopes.add(scope);
    if (!sent.isCompleted) sent.complete();
    await scope.whenCancelled;
    throw const ExtensionHttpException('the request was cancelled');
  }
}

/// One case's app: the container, the port its runtime asks, and the
/// scheduler its calls run on.
final class _App {
  _App(this.container, this.http, this.scheduler);

  final ProviderContainer container;

  /// The port the runtime asks, unless the case gave its own.
  final FakeExtensionHttp http;

  /// The scheduler the runtime's calls run on.
  final RecordingScheduler scheduler;

  /// The runtime, as the container holds it.
  StremioRuntime get runtime => container.read(stremioRuntimeProvider);

  /// The repository's state, read as the player reads it: nothing listens.
  AddonsState get state => container.read(addonRepositoryProvider);
}

/// A container over a real [StremioRuntime] asking [http], or [port] when
/// given, as the providers view's test builds one, on a phone's facts and a
/// [RecordingScheduler] sized for them. With [broken], the runtime's provider
/// throws as it builds, as one that can't be built does. Disposed after the
/// case, which closes the runtime, and then the scheduler.
_App _app({ExtensionHttp? port, bool broken = false}) {
  final http = FakeExtensionHttp();
  final scheduler = RecordingScheduler.sizedFor(_phone);
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      stremioRuntimeProvider.overrideWith((ref) {
        if (broken) throw StateError('no Stremio runtime here');
        final runtime = StremioRuntime(
          scheduler: ref.read(extensionSchedulerProvider),
          http: port ?? http,
          clearance: const AppClearanceAccess(),
          ramClass: ref.read(deviceFactsProvider).ramClass,
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await scheduler.close();
  });
  return _App(container, http, scheduler);
}

/// A container over the app's own Stremio runtime provider on a launch that
/// leaves extensions out: the decision builds the runtime closed. Disposed
/// after the case.
ProviderContainer _safeStart() {
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      safeStartDecisionProvider.overrideWithValue(
        const SafeStartDecision(skipExtensions: true, failedStarts: 2),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test("AddonsState holds the runtime's add-ons, and a read after setAddons "
      'sees them with nothing listening', () async {
    final app = _app();
    final bridge = _addon(_bridgeUrl, name: 'Bridge');
    final subs = _addon(_subsUrl, name: 'Subs', resources: const ['subtitles']);
    // Read before anything is registered, as the player reads it. Nothing
    // listens to it here: its own subscription to the runtime, which
    // Riverpod never pauses, is what follows the hand-overs.
    expect(app.state.addons, isEmpty);

    app.runtime.setAddons([bridge, subs]);
    await _landed();
    expect(app.state.addons, [bridge, subs]);

    app.runtime.setAddons([subs]);
    await _landed();
    expect(app.state.addons, [subs]);

    // A runtime built again, as late facts of another RAM class build it,
    // builds the repository again over it: it holds the new runtime's
    // add-ons, none yet, and follows its hand-overs.
    app.container.invalidate(stremioRuntimeProvider);
    expect(app.state.addons, isEmpty);
    app.runtime.setAddons([bridge]);
    await _landed();
    expect(app.state.addons, [bridge]);

    // A listener, as the subtitle search is, hears each hand-over, one of
    // the same add-ons included: the state has no `==`, as v2's had none.
    final heard = <List<ManagedAddon>>[];
    app.container.listen(
      addonRepositoryProvider,
      (_, next) => heard.add(next.addons),
    );
    app.runtime.setAddons([bridge]);
    await _landed();
    app.runtime.setAddons([bridge, subs]);
    await _landed();
    expect(heard, [
      [bridge],
      [bridge, subs],
    ]);
  });

  test('a repository built again over the same runtime hears each hand-over '
      'once', () async {
    final app = _app();
    final bridge = _addon(_bridgeUrl, name: 'Bridge');
    // Built, then built again over the same runtime, which goes on: the
    // first build's subscription ends with that build, cancelled when it is
    // disposed, or each hand-over would set the state twice.
    expect(app.state.addons, isEmpty);
    app.container.invalidate(addonRepositoryProvider);
    expect(app.state.addons, isEmpty);

    final heard = <List<ManagedAddon>>[];
    app.container.listen(
      addonRepositoryProvider,
      (_, next) => heard.add(next.addons),
    );
    app.runtime.setAddons([bridge]);
    await _landed();
    expect(heard, [
      [bridge],
    ]);
    expect(app.state.addons, [bridge]);
  });

  test(
    'enabled keeps the active add-ons: switched on, with a manifest',
    () async {
      final app = _app();
      final on = _addon(_bridgeUrl, name: 'Bridge');
      final off = _addon(
        'https://off.test/manifest.json',
        name: 'Off',
        enabled: false,
      );
      // A row with no listing: registered, with no manifest.
      final bare = ManagedAddon(
        id: ExtensionIds.stremio('https://bare.test/manifest.json'),
        manifestUrl: 'https://bare.test/manifest.json',
      );
      app.runtime.setAddons([off, on, bare]);
      await _landed();

      expect(app.state.addons, [off, on, bare]);
      expect(app.state.enabled, [on]);
      // The runtime's own rule.
      expect(app.state.enabled, app.runtime.enabledAddons);
    },
  );

  test("ownPlayableLinks asks the add-on's own links through the runtime, as "
      'a person waiting, and gives none on a failure', () async {
    final app = _app();
    final bridge = _addon(_bridgeUrl, name: 'Bridge');
    app.runtime.setAddons([bridge]);
    await _landed();
    // The episode, asked by the id the add-on published for it.
    final address = StremioAddress.resourceUrl(
      _bridgeUrl,
      resource: 'stream',
      type: 'other',
      id: 'cnc:s1e2',
    );
    app.http.answer(
      address,
      jsonEncode({
        'streams': [
          {'url': 'https://cdn.test/e2.m3u8', 'name': 'Bridge\n1080p'},
          // It only opens elsewhere: no playable link.
          {'externalUrl': 'https://elsewhere.test/watch', 'name': 'Away'},
        ],
      }),
    );
    final service = app.container.read(addonStreamServiceProvider);
    const request = AddonStreamRequest(
      type: 'other',
      contentId: 'cnc:show',
      videoId: 'cnc:s1e2',
      season: 1,
      episode: 2,
      title: 'Money Heist',
    );

    final links = await ownPlayableLinks(
      service,
      bridge,
      request,
      scope: CallScope(),
      personWaiting: true,
    );
    expect(links.map((link) => link.url), ['https://cdn.test/e2.m3u8']);
    expect(app.http.requests.map((sent) => sent.url), [address]);
    expect(app.http.requests.single.personWaiting, isTrue);
    // One call on the http lane, at `sources`, the priority a play waits on,
    // as the sources panel's own asks are: at `onScreen` it would start ahead
    // of them.
    expect(app.scheduler.calls, [(ExtensionLane.http, CallPriority.sources)]);

    // With nobody waiting, it is asked in the background.
    app.runtime.clearCache();
    final background = await ownPlayableLinks(
      service,
      bridge,
      request,
      scope: CallScope(),
    );
    expect(background.map((link) => link.url), ['https://cdn.test/e2.m3u8']);
    expect(app.http.requests, hasLength(2));
    expect(app.http.requests.last.personWaiting, isFalse);
    expect(app.scheduler.calls, [
      (ExtensionLane.http, CallPriority.sources),
      (ExtensionLane.http, CallPriority.background),
    ]);

    // Kept, unless it is asked again because the links have run out.
    Future<void> ask({required bool again}) => ownPlayableLinks(
      service,
      bridge,
      request,
      scope: CallScope(),
      again: again,
    );
    await ask(again: false);
    expect(app.http.requests, hasLength(2));
    await ask(again: true);
    expect(app.http.requests, hasLength(3));

    // A failure the runtime passes on, its close's cancel, gives none.
    await app.runtime.close();
    await expectLater(
      service.ownLinks(
        bridge,
        request,
        scope: CallScope(),
        personWaiting: true,
      ),
      throwsA(isA<ExtensionCancelled>()),
    );
    expect(
      await ownPlayableLinks(
        service,
        bridge,
        request,
        scope: CallScope(),
        personWaiting: true,
      ),
      isEmpty,
    );
    // Of the four asks before the close, a kept answer spared one its request.
    expect(app.http.requests, hasLength(3));
    expect(app.scheduler.calls, hasLength(4));
  });

  test(
    "a title's own links stand by the height that suits the device",
    () async {
      final app = _app();
      final bridge = _addon(_bridgeUrl, name: 'Bridge');
      app.runtime.setAddons([bridge]);
      await _landed();
      app.http.answer(
        StremioAddress.resourceUrl(
          _bridgeUrl,
          resource: 'stream',
          type: 'movie',
          id: _film,
        ),
        jsonEncode({
          'streams': [
            for (final height in [2160, 720, 1080])
              {'name': '${height}p', 'url': 'https://cdn.test/$height'},
          ],
        }),
      );
      Future<List<String?>> found(HeightOrder? heights) async => [
        for (final link
            in (await AppOwnLinks(
              () => app.runtime,
              heights: () async => heights,
            ).find(
              bridge,
              const AddonStreamRequest(type: 'movie', contentId: _film),
              scope: CallScope(),
              priority: CallPriority.sources,
            ))!)
          link.name,
      ];
      expect(await found(null), ['2160p', '1080p', '720p']);
      expect(await found(heightOrderOf(QualityPreference.automatic)), [
        '1080p', '2160p', '720p', //
      ]);
      expect(await found(heightOrderOf(QualityPreference.q720)), [
        '720p', '1080p', '2160p', //
      ]);

      // Whoever leaves while the order is still on its way gets no links.
      final order = Completer<HeightOrder?>();
      final scope = CallScope();
      final left = AppOwnLinks(() => app.runtime, heights: () => order.future)
          .find(
            bridge,
            const AddonStreamRequest(type: 'movie', contentId: _film),
            scope: scope,
            priority: CallPriority.sources,
          );
      await _landed();
      scope.cancel();
      order.complete(null);
      expect(await left, isNull);
    },
  );

  test(
    'Back ends an ask of an add-on that has not answered, and gives none',
    () async {
      final http = _HeldHttp();
      final app = _app(port: http);
      final bridge = _addon(_bridgeUrl, name: 'Bridge');
      app.runtime.setAddons([bridge]);
      await _landed();
      final service = app.container.read(addonStreamServiceProvider);
      const request = AddonStreamRequest(type: 'movie', contentId: _film);

      final scope = CallScope();
      final asked = service.ownLinks(bridge, request, scope: scope);
      final links = ownPlayableLinks(service, bridge, request, scope: scope);
      await http.sent.future;
      scope.cancel();

      await expectLater(asked, throwsA(isA<ExtensionCancelled>()));
      expect(await links, isEmpty);
    },
  );

  test("toStreamResults names a stream's subtitles by the player's table, the "
      'selected one first', () {
    final app = _app();
    final bridge = ExtensionIds.stremio(_bridgeUrl);
    final first = AddonStreamSource(
      addon: bridge,
      addonName: 'Bridge',
      url: 'https://cdn.test/1080.m3u8',
      name: 'Bridge\n1080p',
      subtitles: const [
        AddonSubtitleTrack(
          id: 'e',
          url: 'https://subs.test/e.srt',
          lang: 'eng',
        ),
        AddonSubtitleTrack(
          id: 'h',
          url: 'https://subs.test/h.srt',
          lang: 'hin',
        ),
        AddonSubtitleTrack(
          id: 'p',
          url: 'https://subs.test/p.srt',
          lang: 'pob',
        ),
      ],
    );
    final picked = AddonStreamSource(
      addon: bridge,
      addonName: 'Bridge',
      url: 'https://cdn.test/720.m3u8',
      name: 'Bridge\n720p',
    );

    final results = app.container
        .read(addonStreamConverterProvider)
        .toStreamResults([first, picked], selected: picked);

    expect(results.map((result) => result.url), [picked.url, first.url]);
    expect(results[1].subtitles!.map((subtitle) => subtitle.label), [
      'English',
      'Hindi',
      'Portuguese (Brazil)',
    ]);
    // The one mapping with the player's table, which the sources panel's
    // first play uses too: the two agree.
    final mapped = stremioPlayResults(
      [first, picked],
      selected: picked,
      languageName: languageNameOf,
    );
    expectSameStreamResults(results, mapped);
  });

  test('the subtitle sources are the enabled add-ons that serve subtitles, '
      'then OpenSubtitles v3', () async {
    final app = _app();
    final subs = _addon(_subsUrl, name: 'Subs', resources: const ['subtitles']);
    final bridge = _addon(_bridgeUrl, name: 'Bridge');
    final off = _addon(
      'https://off.test/manifest.json',
      name: 'Off',
      resources: const ['subtitles'],
      enabled: false,
    );
    final more = _addon(
      'https://more.test/manifest.json',
      name: 'More',
      resources: const ['subtitles'],
    );
    app.runtime.setAddons([subs, bridge, off, more]);
    await _landed();

    final service = app.container.read(addonSubtitleServiceProvider);
    final sources = service.sources(app.state.enabled);

    expect(sources, [subs, more, StremioBuiltIns.openSubtitles]);
    expect(sources.map((addon) => addon.displayName), [
      'Subs',
      'More',
      'OpenSubtitles v3',
    ]);
    // The runtime's own getter agrees.
    expect(sources, app.runtime.subtitleSources);
  });

  test(
    'ask goes through the runtime, and a cancel of its token gives none',
    () async {
      final subs = _addon(
        _subsUrl,
        name: 'Subs',
        resources: const ['subtitles'],
      );
      final address = StremioAddress.resourceUrl(
        _subsUrl,
        resource: 'subtitles',
        type: 'movie',
        id: _film,
      );

      final app = _app();
      app.runtime.setAddons([subs]);
      app.http.answer(
        address,
        jsonEncode({
          'subtitles': [
            {'id': '1', 'url': 'https://subs.test/1.srt', 'lang': 'eng'},
          ],
        }),
      );
      final tracks = await app.container
          .read(addonSubtitleServiceProvider)
          .ask(subs, type: 'movie', id: _film);
      expect(tracks.map((track) => (track.id, track.url, track.label)), [
        ('1', 'https://subs.test/1.srt', 'English'),
      ]);
      expect(app.http.requests.map((sent) => sent.url), [address]);

      // An add-on that holds the ask: its token's cancel ends it with none at
      // once, not at the request's 12 s, and the request ends with it.
      final held = _HeldHttp();
      final slow = _app(port: held);
      slow.runtime.setAddons([subs]);
      final service = slow.container.read(addonSubtitleServiceProvider);
      final token = CancelToken();
      final asked = service.ask(
        subs,
        type: 'movie',
        id: _film,
        cancelToken: token,
      );
      await held.sent.future;
      token.cancel();
      expect(await asked.timeout(const Duration(seconds: 5)), isEmpty);
      expect(held.requests.single.url, address);
      expect(held.scopes.single.isCancelled, isTrue);

      // A token cancelled before the ask gives none, and nothing is asked.
      final early = CancelToken()..cancel();
      expect(
        await service.ask(subs, type: 'movie', id: _film, cancelToken: early),
        isEmpty,
      );
      expect(held.requests, hasLength(1));
    },
  );

  test('under safe start the subtitle sources are the built-in OpenSubtitles '
      'v3 alone, and ask gives none at once', () async {
    final container = _safeStart();
    // No join runs under safe start, so nothing is registered.
    final installed = container.read(addonRepositoryProvider).enabled;
    expect(installed, isEmpty);
    final service = container.read(addonSubtitleServiceProvider);
    final sources = service.sources(installed);
    expect(sources, [StremioBuiltIns.openSubtitles]);

    // The runtime was built closed, and refuses the ask: none, before even a
    // timer of no length could fire.
    List<AddonSubtitleTrack>? tracks;
    unawaited(
      service
          .ask(sources.single, type: 'movie', id: _film)
          .then((answer) => tracks = answer),
    );
    await Future<void>.delayed(Duration.zero);
    expect(tracks, isEmpty);
    await expectLater(
      container
          .read(stremioRuntimeProvider)
          .subtitles(sources.single, 'movie', _film, scope: CallScope()),
      throwsA(isA<ExtensionCancelled>()),
    );
  });

  // 6G-R7: who switched OpenSubtitles v3 off, or removed it, gets none from it.
  test('OpenSubtitles v3 is no subtitle source once the runtime says that it '
      'does not help', () async {
    final app = _app();
    final subs = _addon(_subsUrl, name: 'Subs', resources: const ['subtitles']);
    app.runtime.setAddons([subs], help: const StremioHelp(subtitles: false));
    await _landed();
    final service = app.container.read(addonSubtitleServiceProvider);
    expect(service.sources(app.state.enabled), [subs]);

    app.runtime.setAddons([subs]);
    await _landed();
    expect(service.sources(app.state.enabled), [
      subs,
      StremioBuiltIns.openSubtitles,
    ]);
  });

  test('a safe start, with its closed runtime, and a runtime that throws keep '
      'the subtitle sources with a key of their own', () {
    for (final (name, container) in [
      ('safe start', _safeStart()),
      ('broken', _app(broken: true).container),
    ]) {
      final sources = subtitleSources(
        dio: Dio(),
        settings: const PlayerSettings(),
        addons: container.read(addonSubtitleServiceProvider),
        installed: const [],
      );
      expect(sources.map((source) => source.name), [
        'OpenSubtitles',
        'SubDL',
        'SubSource',
        'OpenSubtitles v3',
      ], reason: name);
    }
  });

  test('a Stremio runtime that throws as it builds gives no add-ons', () async {
    final app = _app(broken: true);
    expect(app.state.addons, isEmpty);
    expect(app.state.enabled, isEmpty);

    // Nothing built over it throws either: each ask gives none.
    final bridge = _addon(_bridgeUrl, name: 'Bridge');
    expect(
      await ownPlayableLinks(
        app.container.read(addonStreamServiceProvider),
        bridge,
        const AddonStreamRequest(type: 'movie', contentId: _film),
        scope: CallScope(),
        personWaiting: true,
      ),
      isEmpty,
    );
    final subtitles = app.container.read(addonSubtitleServiceProvider);
    expect(subtitles.sources(app.state.enabled), [
      StremioBuiltIns.openSubtitles,
    ]);
    expect(
      await subtitles.ask(
        StremioBuiltIns.openSubtitles,
        type: 'movie',
        id: _film,
      ),
      isEmpty,
    );
  });
}
