// Plan 5D (Task 5D-6; R13, R15): who is asked for a download's next link, and
// which of the links it may take. Every address, name and token is made up.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart'
    show Dio, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart' show StreamWish;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionBlocked,
        ExtensionCancelled,
        ExtensionCrashed,
        ExtensionFailed,
        ExtensionHttpFailed,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut,
        LaneLimits,
        NuvioRunOutcome,
        NuvioStreamsProgress,
        StremioAddon,
        StremioAddress,
        StremioManifest,
        StremioQueryOutcome,
        StremioRuntime,
        StremioStreamRequest,
        StremioStreamsProgress;
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/site_check.dart'
    show linkCheckProvider;
import 'package:skystream/common/downloads/stream_choice.dart'
    show streamChoiceProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridAnswer,
        DebridDirect,
        DebridLink,
        DebridNothing,
        DebridProgress,
        DebridService,
        DebridWhy,
        debridServiceProvider,
        debridSettingsProvider;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show stremioRequestOf;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/sources/episode_link_finder.dart';
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderOf, heightOrderProvider;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show QualityPreference;

import '../../features/title/support/sources_fakes.dart';
import '../../support/fake_episode_links.dart';
import '../../support/fake_extension_http.dart';
import '../../support/recording_scheduler.dart';
import 'support/download_bench.dart'
    show BenchCheck, BenchSites, kPlantedToken, until;

const _plugin = ExtensionId(ExtensionSystem.skystream, 'dev.example.alpha');

SearchableProviders _view(
  SearchableState state, {
  ExtensionId plugin = _plugin,
}) => SearchableProviders([
  SearchableProvider(
    id: 'skystream:${plugin.id}',
    system: plugin.system,
    plugin: plugin,
    name: 'Alpha',
    state: state,
  ),
]);

/// A film's entry, or an episode of a series.
Episode _episode(int number) => Episode(
  name: 'Part $number',
  url: 'https://site.test/watch/$number',
  season: 1,
  episode: number,
);

MultimediaItem _film({List<Episode>? episodes}) => MultimediaItem(
  title: 'Film',
  url: 'https://site.test/film',
  posterUrl: '',
  contentType: MultimediaContentType.movie,
  provider: 'dev.example.alpha',
  episodes: episodes,
);

final _series = MultimediaItem(
  title: 'Series',
  url: 'https://site.test/series',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  provider: 'dev.example.alpha',
  episodes: [_episode(1), _episode(2)],
);

/// A title of TMDB, which every source is asked for.
final _ofTmdb = MultimediaItem(
  title: 'Known',
  url: 'tmdb:tv:12',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  source: kTmdbItemSource,
  tmdbId: 12,
  episodes: [_episode(1), _episode(2)],
);

StreamResult _link(
  String name, {
  int? height = 1080,
  String provider = 'Alpha',
  String source = 'Server',
  Map<String, String>? headers,
}) => StreamResult(
  url: 'https://cdn.site.test/$name.mkv?token=$kPlantedToken',
  source: source,
  providerName: provider,
  quality: height,
  headers: headers,
);

/// A torrent of the release [name], as an add-on names it.
StreamResult _torrent(String name, {int? height = 1080}) => StreamResult(
  url:
      'magnet:?xt=urn:btih:$kPlantedToken${name.hashCode}'
      '&dn=${Uri.encodeQueryComponent(name)}',
  source: name,
  providerName: 'Alpha',
  quality: height,
);

final _providersProvider = Provider<ProvidersOnceKnown>(
  (ref) =>
      (isEnough, within) => providersOnceKnown(ref, isEnough, within),
);

/// An add-on whose address holds the person's key.
const _byAddon = ExtensionId(
  ExtensionSystem.stremio,
  'https://addon.site.test/$kPlantedToken/manifest.json',
);

final _sites = BenchSites();
DownloadLink _saved(StreamResult link) =>
    SavedLink.of(link, siteOf: _sites.siteOf)!.toLink();

DownloadRecord _record(
  MultimediaItem item, {
  Episode? episode,
  DownloadLink? link,
  int? total = 1000,
  int? bytes = 400,
}) => DownloadRecord.of(
  taskId: 'v3-a',
  item: item,
  episode: episode,
  createdAtMs: 1,
  phase: DownloadPhase.running,
  totalBytes: total,
  receivedBytes: bytes,
  link: link,
);

/// The finder over a provider, sources and sites that a test plays.
class _Desk {
  SearchableProviders? view = _view(SearchableState.ready);
  FakeEpisodeLinks? sources = FakeEpisodeLinks();
  bool isOnline = true;
  StreamWish choice = const StreamWish(atMost: 1080);

  /// What the provider has.
  FutureOr<List<StreamResult>> Function(CallScope scope) onProvider = (_) =>
      const [];
  final asked = <(ProviderOrigin, String)>[];
  final scopes = <CallScope>[];

  /// What the check says of the link called so. Any other can be saved, and
  /// its site doesn't say how large it is.
  final Map<String, LinkAnswer> says = {};
  final checked = <String>[];

  /// What debrid answers for a magnet, and what it was asked for: the magnet, the
  /// file's name, and whether it is an episode's.
  DebridAnswer Function(String magnet) onDebrid = (_) => const DebridNothing();
  final sent = <(String, String?, bool)>[];

  /// How each of them was.
  final ways = <({bool wantsSeason, bool isSent, bool isAsked})>[];
  final check = BenchCheck();

  late final finder = AppLinkFinder(
    providers: (isEnough, within) async => view,
    ofProvider: (origin, address, {required scope}) async {
      asked.add((origin, address));
      scopes.add(scope);
      return onProvider(scope);
    },
    ofAddons: (title, wanted, {required scope}) async => null,
    ofDebrid:
        (
          madeFrom, {
          required isEpisode,
          required wantsSeason,
          required isSent,
          required isAsked,
          required scope,
        }) async {
          sent.add((madeFrom.magnet, madeFrom.filename, isEpisode));
          ways.add((
            wantsSeason: wantsSeason,
            isSent: isSent,
            isAsked: isAsked,
          ));
          return onDebrid(madeFrom.magnet);
        },
    addonBy: (ref) => ref == stremioAddonRef(_byAddon) ? _byAddon : null,
    episodeLinks: () => sources,
    check: check
      ..onAsk = (link, {required inCompany}) async {
        final name = Uri.parse(link.url).pathSegments.last.split('.').first;
        checked.add(name);
        return says[name] ?? const LinkAnswer();
      },
    sites: _sites,
    isOnline: () async => isOnline,
    choice: () async => choice,
  );

  Future<LinkSearch> find(WantedLink wanted, {CallScope? scope}) => finder.find(
    wanted,
    isInCompany: (_) => false,
    scope: scope ?? CallScope(),
  );

  /// Which of [links] a film takes whose link has died: the name of the one, or
  /// what came of the search.
  Future<String> takes(
    List<StreamResult> links, {
    bool isAsked = false,
    int? height = 1080,
    int? size = 1000,
    int? bytes = 400,
    int? room,
    StreamResult? dead,
  }) {
    onProvider = (_) => links;
    return nameOf(
      WantedLink.of(
        _record(
          _film(),
          link: _saved(dead ?? _link('dead', height: height)),
          total: size,
          bytes: bytes,
        ),
        room: room,
        isAsked: isAsked,
      ),
    );
  }

  Future<String> nameOf(WantedLink wanted) async =>
      switch (await find(wanted)) {
        LinkFound(:final link) => Uri.parse(
          link.url,
        ).pathSegments.last.split('.').first,
        NoLinkFound() => 'none',
        DebridCant(:final why) => 'debrid: ${why.name}',
        NotNow(:final why) => why.name,
      };
}

/// The person's debrid service, which has every file.
final class _Debrid extends Fake implements DebridService {
  final asked =
      <
        ({
          String magnet,
          String? name,
          bool isEpisode,
          bool wantsSeason,
          bool isSent,
          bool isAsked,
        })
      >[];

  @override
  Future<DebridAnswer> unrestrictForDownload(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    bool wantsSeason = false,
    bool isSent = false,
    bool isAsked = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) async {
    asked.add((
      magnet: magnet,
      name: fileName,
      isEpisode: isEpisode,
      wantsSeason: wantsSeason,
      isSent: isSent,
      isAsked: isAsked,
    ));
    return const DebridDirect(DebridLink(url: 'https://cdn.site.test/new.mkv'));
  }
}

/// The internet is there, whoever is asked. No test asks it.
class _Online implements HttpClientAdapter {
  const _Online();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString('', 200);

  @override
  void close({bool force = false}) {}
}

LinkAnswer _stream([int? bytes]) => LinkAnswer(bytes: bytes, isStream: true);
LinkAnswer _of(int bytes) => LinkAnswer(bytes: bytes);
LinkAnswer _fails(DownloadProblem problem) => LinkAnswer(problem: problem);

void main() {
  group('what is wanted', () {
    test("a film's one entry is asked for by its own address, also as v2 "
        'saved it', () {
      final film = _film(episodes: [_episode(1)]);
      for (final record in [
        _record(film),
        _record(film, episode: _episode(1)),
      ]) {
        final wanted = WantedLink.of(record);
        expect(wanted.address, 'https://site.test/watch/1');
        expect(wanted.episode, isNull);
      }
      expect(WantedLink.of(_record(_film())).address, 'https://site.test/film');
    });

    test('an episode by its own', () {
      final wanted = WantedLink.of(_record(_series, episode: _episode(2)));
      expect(wanted.address, 'https://site.test/watch/2');
      expect((wanted.episode!.season, wanted.episode!.episode), (1, 2));
    });

    test('an episode that nobody knows any more: nothing, and not the first '
        'one', () async {
      final desk = _Desk()..onProvider = (_) => [_link('a')];
      final film = _film(episodes: [_episode(1), _episode(2)]);
      expect(await desk.nameOf(WantedLink.of(_record(film))), 'a');
      desk.asked.clear();
      final lost = [
        _record(_series),
        DownloadRecord.of(
          taskId: 'v3-a',
          item: _film(),
          key: downloadKeyOf(_series, _episode(2)),
          createdAtMs: 1,
        ),
      ];
      for (final record in lost) {
        expect(await desk.nameOf(WantedLink.of(record)), 'none');
      }
      expect(desk.asked, isEmpty);
    });

    test("not by the number that v2 kept of AniList's in the place of "
        "TMDB's", () {
      final item = _ofTmdb.copyWith(url: 'anilist:4711', source: 'anilist');
      final wanted = WantedLink.of(_record(item, episode: _episode(1)));
      expect(item.tmdbId, 12);
      expect(wanted.item.tmdbId, isNull);
      final known = WantedLink.of(_record(_ofTmdb, episode: _episode(1)));
      expect(known.item.tmdbId, 12);
    });

    test('like the link it had, or like the one that was picked for all; the '
        'size counts only for one that it had', () {
      final dead = WantedLink.of(
        _record(_film(), link: _saved(_link('a', height: 720))),
      );
      expect(dead.dead, isNotNull);
      expect(dead.like!.height, 720);
      expect((dead.size, dead.hasPart), (1000, true));

      final pattern = LinkPattern.of(_link('a', height: 480));
      final first = WantedLink.of(_record(_film(), link: pattern.toLink()));
      expect(first.dead, isNull);
      expect(first.like, pattern);
      expect((first.size, first.hasPart), (null, false));

      final lost = WantedLink.of(_record(_film()));
      expect((lost.dead, lost.like, lost.size), (null, null, null));
      for (final wanted in [dead, first, lost]) {
        expect('$wanted', 'WantedLink(hidden)');
      }
    });
  });

  group('who is asked', () {
    test("a provider's title: its provider alone", () async {
      final desk = _Desk()..onProvider = (_) => [_link('a')];
      final search = await desk.find(
        WantedLink.of(_record(_series, episode: _episode(2))),
      );
      expect(search, isA<LinkFound>());
      expect(desk.asked, [
        (const ProviderOrigin(plugin: _plugin), 'https://site.test/watch/2'),
      ]);
      expect(desk.sources!.calls, isEmpty);
    });

    for (final hadOne in [true, false]) {
      test(
        'any other: the sources, while nobody waits, '
        '${hadOne ? 'past a kept answer' : 'a kept answer will do'}',
        () async {
          final desk = _Desk();
          desk.sources!.onFind = (_, _) => [_link('a')];
          final link = _link('dead', provider: 'Beta', height: 720);
          final search = await desk.find(
            WantedLink.of(
              _record(
                _ofTmdb,
                episode: _episode(2),
                link: hadOne ? _saved(link) : LinkPattern.of(link).toLink(),
              ),
              isAsked: true,
            ),
          );
          // It is higher than the one that was picked.
          expect(search, isA<NoLinkFound>());
          final call = desk.sources!.calls.single;
          expect((call.ahead, call.again), (true, hadOne));
          expect((call.episode!.season, call.episode!.episode), (1, 2));
          expect(call.item.tmdbId, 12);
          expect(
            call.playing,
            isNull,
            reason: 'else they stop at the first like it, the dead one',
          );
          expect(desk.asked, isEmpty);
        },
      );
    }

    test('nobody can be asked, or whoever is asked fails: there is '
        'none', () async {
      final wanted = WantedLink.of(_record(_film()));
      Future<String> of(void Function(_Desk desk) change, [WantedLink? it]) {
        final desk = _Desk();
        change(desk);
        return desk.nameOf(it ?? wanted);
      }

      expect(
        await of((desk) => desk.view = _view(SearchableState.failed)),
        'none',
      );
      expect(
        await of((desk) => desk.view = const SearchableProviders([])),
        'none',
        reason: 'not installed any more',
      );
      expect(
        await of(
          (desk) =>
              desk.onProvider = (_) => throw const ExtensionCancelled(_plugin),
        ),
        'none',
      );
      expect(
        await of((desk) => desk.onProvider = (_) => throw StateError('no')),
        'none',
      );
      expect(
        await of(
          (desk) => desk.sources = null,
          WantedLink.of(_record(_ofTmdb)),
        ),
        'none',
      );
    });

    test('a provider whose site is down says nothing; one that has nothing, or '
        'wants a person, has none', () async {
      final wanted = WantedLink.of(_record(_film()));
      const down = [
        ExtensionTimedOut(_plugin, Duration(seconds: 30)),
        ExtensionNetworkFailed(_plugin, 'made up'),
        ExtensionHttpFailed(_plugin, 503, 'site.test'),
        ExtensionHttpFailed(_plugin, 429, 'site.test'),
        // What the runtimes make of a site that is down.
        ExtensionFailed(_plugin, 'made up'),
        ExtensionCrashed(_plugin, 'made up'),
      ];
      const has = [
        ExtensionHttpFailed(_plugin, 404, 'site.test'),
        ExtensionBlocked(_plugin, 'site.test'),
        ExtensionNeedsPerson(_plugin, 'site.test'),
      ];
      for (final failure in [...down, ...has]) {
        final desk = _Desk()..onProvider = (_) => throw failure;
        final isDown = down.contains(failure);
        expect(await desk.nameOf(wanted), isDown ? 'timeUp' : 'none');
        desk.isOnline = false;
        expect(await desk.nameOf(wanted), 'noInternet');
      }
    });

    test('they still load, or this start leaves them out: that says '
        'nothing', () async {
      final wanted = WantedLink.of(_record(_film()));
      for (final view in [
        null,
        _view(SearchableState.pending),
        const SearchableProviders([], safeStart: true),
      ]) {
        final desk = _Desk()..view = view;
        expect(await desk.nameOf(wanted), 'noExtensions');
        expect(desk.asked, isEmpty);
      }
    });

    test('without the internet, no links say nothing', () async {
      final desk = _Desk()..isOnline = false;
      expect(await desk.takes(const []), 'noInternet');
      desk.isOnline = true;
      expect(await desk.takes(const []), 'none');
    });

    test('whoever takes too long is stopped, and that says nothing', () {
      fakeAsync((async) {
        final desk = _Desk()
          ..onProvider = (_) => Completer<List<StreamResult>>().future;
        String? came;
        desk
            .nameOf(WantedLink.of(_record(_film())))
            .then((name) => came = name);
        async.elapse(desk.finder.answerWithin - const Duration(seconds: 1));
        expect(came, isNull);
        async.elapse(const Duration(seconds: 1));
        expect(came, 'timeUp');
        expect(desk.scopes.single.isCancelled, isTrue);
      });
    });

    test('cancelled meanwhile: no link is tried', () async {
      final desk = _Desk();
      final gate = Completer<List<StreamResult>>();
      desk.onProvider = (_) => gate.future;
      final scope = CallScope();
      final search = desk.find(WantedLink.of(_record(_film())), scope: scope);
      await pumpEventQueue();
      scope.cancel();
      expect(desk.scopes.single.isCancelled, isTrue);
      gate.complete([_link('a')]);
      expect(await search, isA<NoLinkFound>());
      expect(desk.checked, isEmpty);
    });
  });

  group("the app's own", () {
    final item = tmdbLoaded(
      kind: TmdbKind.tv,
      id: 1001,
      title: 'Stand-in Series 1001',
      imdbId: 'tt910001001',
      seasons: const [1],
    ).item;
    final episodes = tmdbEpisodesAt(1001, 1, 4);
    late FakeSourcesCalls calls;
    late ProviderContainer container;
    SearchableProviders view = const SearchableProviders([]);
    List<Override> ownOverrides() => [
      searchableProvidersProvider.overrideWith((ref) => Stream.value(view)),
      sourcesCallsProvider.overrideWithValue(calls),
      subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
      debridSettingsProvider.overrideWith(() => FakeDebridSettings(debridOff)),
      debridServiceProvider.overrideWithValue(FakeDebridService()),
      linkCheckProvider.overrideWithValue(BenchCheck()),
      skyDioProvider.overrideWithValue(
        Dio()..httpClientAdapter = const _Online(),
      ),
      streamChoiceProvider.overrideWithValue(
        () async => const StreamWish(atMost: 1080),
      ),
      episodeLinksProvider.overrideWith((ref) => EpisodeLinkFinder(ref.read)),
      heightOrderProvider.overrideWithValue(
        () async => heightOrderOf(QualityPreference.automatic),
      ),
    ];
    setUp(() {
      view = const SearchableProviders([]);
      calls = FakeSourcesCalls()..addons = 2;
      container = ProviderContainer(overrides: ownOverrides());
      addTearDown(container.dispose);
    });

    StreamResult oldOf(StremioAddon addon, String name) => StreamResult(
      url: 'https://${Uri.parse(addon.id.id).host}/$name.mkv',
      source: '1080p',
      providerName: addon.name,
      quality: 1080,
    );

    /// Looks for the link of the second episode, whose own has died.
    Future<LinkSearch> find({bool isAsked = false}) => container
        .read(linkFinderProvider)
        .find(
          WantedLink.of(
            _record(
              item,
              episode: episodes[1],
              link: _saved(oldOf(addonA, 'old')),
            ),
            isAsked: isAsked,
          ),
          isInCompany: (_) => false,
          scope: CallScope(),
        );

    /// The last call is answered: each add-on with its links, or not yet.
    void answer(Map<StremioAddon, List<(String, int)>?> addons) =>
        calls.stremioCalls.last.send(
          StremioStreamsProgress(
            statuses: [
              for (final MapEntry(key: addon, value: links) in addons.entries)
                stremioStatus(
                  addon,
                  links == null
                      ? StremioQueryOutcome.pending
                      : StremioQueryOutcome.links,
                ),
            ],
            streams: [
              for (final MapEntry(key: addon, value: links) in addons.entries)
                for (final (name, height) in links ?? const <(String, int)>[])
                  stremioStream(
                    addon,
                    'https://${Uri.parse(addon.id.id).host}/$name.mkv',
                    name: '${height}p',
                  ),
            ],
            ids: const ['tt910001001:1:2'],
            isLoading: addons.values.contains(null),
          ),
        );

    test('waits for the others when the old source has only the dead link, or '
        'a poorer one', () async {
      for (final isAsked in [false, true]) {
        final before = calls.stremioCalls.length;
        final search = find(isAsked: isAsked);
        await until(() => calls.stremioCalls.length > before);
        LinkSearch? came;
        unawaited(search.then((it) => came = it));
        answer({
          addonA: [('old', 1080), ('low', 720)],
          addonB: null,
        });
        await pumpEventQueue();
        expect(came, isNull, reason: 'the other is still out');
        for (final call in calls.nuvioCalls) {
          unawaited(call.close());
        }
        answer({
          addonA: [('old', 1080), ('low', 720)],
          addonB: [('same', 1080)],
        });
        final found = await search as LinkFound;
        expect(Uri.parse(found.link.url).path, '/same.mkv');
      }
    });

    test('says which add-on the link is from: the one to ask for the next '
        'episode', () async {
      final search = find();
      await until(() => calls.stremioCalls.isNotEmpty);
      for (final call in calls.nuvioCalls) {
        unawaited(call.close());
      }
      answer({
        addonA: [('old', 1080)],
        addonB: [('same', 1080)],
      });
      final found = await search as LinkFound;
      expect(found.streamAddonUrl, addonB.id.id);
      expect('$found', 'LinkFound(hidden)', reason: 'a key can be in it');
    });

    test("names no add-on for a scraper's link, or a provider's", () async {
      final search = find();
      await until(() => calls.nuvioCalls.isNotEmpty);
      calls.nuvioCalls.single
        ..send(
          NuvioStreamsProgress(
            statuses: [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
            streams: [nuvioStream(scraperOne, 'https://one.test/same.mkv')],
          ),
        )
        ..close().ignore();
      answer({addonA: []});
      expect((await search as LinkFound).streamAddonUrl, isNull);

      final desk = _Desk()..onProvider = (_) => [_link('same')];
      final ofProvider = await desk.find(
        WantedLink.of(_record(_film(), link: _saved(_link('dead')))),
      );
      expect((ofProvider as LinkFound).streamAddonUrl, isNull);
    });

    test("and the player's have nothing to do with each other: Play ends no "
        "search, and a search takes nothing of the player's away", () async {
      final player = container.read(episodeLinksProvider)!;
      // The player has the next episode's links already.
      final ahead = player.find(
        item,
        episode: episodes[2],
        ahead: true,
        scope: CallScope(),
      );
      await until(() => calls.stremioCalls.length == 1);
      for (final call in calls.nuvioCalls) {
        unawaited(call.close());
      }
      answer({
        addonA: [('next', 1080)],
      });
      expect(await ahead, hasLength(1));

      final search = find();
      LinkSearch? came;
      unawaited(search.then((it) => came = it));
      await until(() => calls.stremioCalls.length == 2);
      final asked = calls.stremioCalls.last;
      final played = await player.find(
        item,
        episode: episodes[2],
        scope: CallScope(),
      );
      expect(played, hasLength(1), reason: 'it was kept');
      expect(calls.stremioCalls, hasLength(2));
      // Another one isn't, and has to be asked for.
      unawaited(player.find(item, episode: episodes[3], scope: CallScope()));
      await until(() => calls.stremioCalls.length == 3);
      await pumpEventQueue();
      expect(came, isNull);
      expect(asked.scope.isCancelled, isFalse);
    });

    test('nobody has one, as far as they say: that says nothing, for whoever '
        'was too slow is among them', () async {
      final search = find();
      await until(() => calls.stremioCalls.isNotEmpty);
      for (final call in calls.nuvioCalls) {
        unawaited(call.close());
      }
      answer({addonA: const [], addonB: const []});
      expect((await search as NotNow).why, NotNowReason.timeUp);
    });

    test('links that do not fit are an answer', () async {
      final search = find();
      await until(() => calls.stremioCalls.isNotEmpty);
      for (final call in calls.nuvioCalls) {
        unawaited(call.close());
      }
      answer({
        addonA: [('old', 1080)],
        addonB: [('higher', 2160)],
      });
      expect(await search, isA<NoLinkFound>());
    });

    test('in a safe start nobody is asked, and that says nothing', () async {
      view = const SearchableProviders([], safeStart: true);
      expect((await find() as NotNow).why, NotNowReason.noExtensions);
      expect(calls.stremioCalls, isEmpty);
    });

    group("a title of an add-on's own catalogue", () {
      /// Lists and describes, at an address with a key in it.
      const listingUrl = 'https://list.test/$kPlantedToken/manifest.json';
      final listing = StremioAddon(
        id: ExtensionIds.stremio(listingUrl),
        manifestUrl: listingUrl,
        manifest: StremioManifest.parse({
          'id': 'test.listing',
          'name': 'Listing',
          'version': '1.0.0',
          'resources': ['meta', 'stream'],
          'types': ['movie', 'series', 'channel'],
        }),
      );
      late RecordingScheduler scheduler;
      late FakeExtensionHttp http;
      late ProviderContainer container;
      late StremioRuntime runtime;
      setUp(() {
        scheduler = RecordingScheduler(
          const LaneLimits(js: 1, cloudstream: 1, http: 8),
        );
        http = FakeExtensionHttp();
        runtime = StremioRuntime(
          scheduler: scheduler,
          http: http,
          clearance: const AppClearanceAccess(),
          ramClass: RamClass.mid,
        )..setAddons([addonA, listing]);
        container = ProviderContainer(
          overrides: [
            ...ownOverrides(),
            stremioRuntimeProvider.overrideWith((ref) => runtime),
          ],
        );
        addTearDown(runtime.close);
        addTearDown(container.dispose);
      });

      Map<String, Object?> video(String id, {int? season, int? episode}) => {
        'id': id,
        'title': 'Video $id',
        'season': ?season,
        'episode': ?episode,
      };

      /// The title as its page has it: the listing add-on describes it.
      Future<LoadedTitle> open(
        String type,
        String id, {
        List<Map<String, Object?>> videos = const [],
        String? defaultVideoId,
      }) async {
        http.answer(
          StremioAddress.resourceUrl(
            listing.manifestUrl,
            resource: 'meta',
            type: type,
            id: id,
          ),
          jsonEncode({
            'meta': {
              'id': id,
              'type': type,
              'name': 'Own $id',
              'releaseInfo': '2021',
              if (videos.isNotEmpty) 'videos': videos,
              if (defaultVideoId != null)
                'behaviorHints': {'defaultVideoId': defaultVideoId},
            },
          }),
        );
        final titles = container.read(titleServiceProvider);
        final target = StremioTitle(
          type,
          id,
          addonRef: stremioAddonRef(listing.id),
          name: 'Own $id',
        );
        final ready = titles.resolve(
          target,
          const SearchableProviders([]),
        ) as ResolutionReady;
        return (await titles.load(target, ready, scope: CallScope()))!;
      }

      /// Looks for the link of [episode] of [loaded], as it was saved.
      Future<LinkSearch> look(
        LoadedTitle loaded, {
        Episode? episode,
        bool isDead = true,
        MultimediaItem? item,
      }) => container
          .read(linkFinderProvider)
          .find(
            WantedLink.of(
              _record(
                item ?? loaded.item,
                episode: episode,
                link: isDead
                    ? _saved(oldOf(addonA, 'old'))
                    : LinkPattern.of(oldOf(addonA, 'old')).toLink(),
              ),
            ),
            isInCompany: (_) => false,
            scope: CallScope(),
          );

      Object partsOf(StremioStreamRequest it) => (
        (it.type, it.contentId, it.videoId, it.season, it.episode),
        (it.imdbId, it.tmdbId, it.title, it.year),
        it.idCandidates.join(' '),
      );

      const film = ('movie', 'own:film', <Map<String, Object?>>[]);
      final show = (
        'series',
        'own:show',
        [
          video('own:show:1:1', season: 1, episode: 1),
          video('own:show:1:2', season: 1, episode: 2),
        ],
      );
      final channel = (
        'channel',
        'own:channel',
        [video('own:clip-a'), video('own:clip-b')],
      );
      final young = (
        'series',
        'own:young',
        [video('own:young:1:1', season: 1, episode: 1)],
      );
      for (final (name, (type, id, videos), at) in [
        ('a film with an id of its own for its links', film, null),
        ('an episode', show, 1),
        ('an entry without a number', channel, 1),
        ('a show with one episode so far', young, null),
      ]) {
        test('$name: the add-ons are asked what the sources panel asks them, '
            'while nobody waits', () async {
          final loaded = await open(
            type,
            id,
            videos: videos,
            defaultVideoId: type == 'movie' ? 'own:film-video' : null,
          );
          final episode = at == null ? null : loaded.item.episodes![at];
          final search = look(loaded, episode: episode);
          await until(() => calls.stremioCalls.isNotEmpty);
          final call = calls.stremioCalls.single;
          expect(
            partsOf(call.request),
            partsOf(stremioRequestOf(loaded, episode)!),
          );
          expect(call.priority, CallPriority.background);
          expect(call.again, isTrue, reason: 'past the dead one');
          answer({
            addonA: [('old', 1080), ('new', 1080)],
          });
          for (final call in calls.nuvioCalls) {
            unawaited(call.close());
          }
          final found = await search as LinkFound;
          expect(Uri.parse(found.link.url).path, '/new.mkv');
          expect(call.scope.isCancelled, isTrue, reason: 'nothing goes on');
        });
      }

      test('with its add-ons forgotten nobody is asked, and it ends as when '
          'nobody answers', () async {
        final loaded = await open('movie', 'own:film');
        final db = AppDatabase.memory();
        addTearDown(db.close);
        final store = DownloadRecordStore(db);
        await store.save(
          _record(loaded.item, link: _saved(oldOf(addonA, 'old'))),
        );
        for (final addon in [addonA, listing]) {
          await store.readdress(addon.manifestUrl, null);
        }
        runtime.setAddons(const []);
        http.requests.clear();
        final found = await container
            .read(linkFinderProvider)
            .find(
              WantedLink.of((await store.record('v3-a'))!),
              isInCompany: (_) => false,
              scope: CallScope(),
            );
        // Its download has failed when its pauses are over, with the link's own
        // reason (`download_manager_links_test.dart`).
        expect((found as NotNow).why, NotNowReason.timeUp);
        expect(http.requests, isEmpty);
        expect(calls.stremioCalls, isEmpty);
      });

      test('the first episode\'s link said nothing of its height: the next '
          'one is the one that suits this device, not the highest', () async {
        final (type, id, videos) = show;
        final loaded = await open(type, id, videos: videos);
        final said = StreamResult(
          url: 'https://${Uri.parse(addonA.id.id).host}/old.mkv',
          source: 'Look',
          providerName: addonA.name,
        );
        final search = container
            .read(linkFinderProvider)
            .find(
              WantedLink.of(
                _record(
                  loaded.item,
                  episode: loaded.item.episodes![1],
                  link: LinkPattern.of(said).toLink(),
                ),
              ),
              isInCompany: (_) => false,
              scope: CallScope(),
            );
        await until(() => calls.stremioCalls.isNotEmpty);
        answer({
          addonA: [('highest', 2160), ('fits', 1080), ('low', 720)],
        });
        for (final call in calls.nuvioCalls) {
          unawaited(call.close());
        }
        final found = await search as LinkFound;
        expect(Uri.parse(found.link.url).path, '/fits.mkv');
      });

      test('its details are asked for while nobody waits, first of the add-on '
          'that listed it, and a kept answer of its links will do for a first '
          'one', () async {
        final loaded = await open('movie', 'own:film');
        await runtime.close();
        // As after a new start: nothing of it is kept.
        final fresh = StremioRuntime(
          scheduler: scheduler,
          http: http,
          clearance: const AppClearanceAccess(),
          ramClass: RamClass.mid,
        )..setAddons([addonA, listing]);
        addTearDown(fresh.close);
        runtime = fresh;
        container.invalidate(stremioRuntimeProvider);
        scheduler.runs.clear();
        http.requests.clear();
        unawaited(look(loaded, isDead: false));
        await until(() => calls.stremioCalls.isNotEmpty);
        expect(calls.stremioCalls.single.again, isFalse);
        expect(http.requests.single.url.host, 'list.test');
        expect(scheduler.runs.map((call) => call.priority).toSet(), {
          CallPriority.background,
        });
      });

      test('a show that has more episodes by now: the one that was '
          'saved', () async {
        final (type, id, videos) = young;
        final before = await open(type, id, videos: videos);
        container.invalidate(stremioRuntimeProvider);
        runtime = StremioRuntime(
          scheduler: scheduler,
          http: http,
          clearance: const AppClearanceAccess(),
          ramClass: RamClass.mid,
        )..setAddons([addonA, listing]);
        addTearDown(runtime.close);
        await open(
          type,
          id,
          videos: [...videos, video('own:young:1:2', season: 1, episode: 2)],
        );
        unawaited(look(before));
        await until(() => calls.stremioCalls.isNotEmpty);
        expect(calls.stremioCalls.single.request.videoId, 'own:young:1:1');
      });

      test('nobody answers, in time or at all: that says nothing', () {
        fakeAsync((async) {
          LinkSearch? came;
          final loaded = stremioLoaded();
          AppLinkFinder(
                providers: (_, _) async => const SearchableProviders([]),
                ofProvider: (_, _, {required scope}) async => const [],
                ofAddons: addonLinksOf(
                  meta: (_, {required scope}) async {
                    final StremioOrigin(:meta, :addon) =
                        loaded.origin as StremioOrigin;
                    return (meta: meta, addon: addon);
                  },
                  calls: () => calls,
                  languageName: () => languageNameOf,
                  heights: () async => null,
                ),
                ofDebrid: (
                  _, {
                  required isEpisode,
                  required wantsSeason,
                  required isSent,
                  required isAsked,
                  required scope,
                }) async => const DebridNothing(),
                addonBy: (_) => null,
                episodeLinks: () => null,
                check: BenchCheck(),
                sites: _sites,
                isOnline: () async => true,
                choice: () async => const StreamWish(atMost: 1080),
              )
              .find(
                WantedLink.of(
                  _record(loaded.item, link: _saved(oldOf(addonA, 'old'))),
                ),
                isInCompany: (_) => false,
                scope: CallScope(),
              )
              .then((it) => came = it);
          async.elapse(const Duration(seconds: 24));
          expect(came, isNull);
          expect(calls.stremioCalls, hasLength(1));
          async.elapse(const Duration(seconds: 2));
          expect((came! as NotNow).why, NotNowReason.timeUp);
          expect(calls.stremioCalls.single.scope.isCancelled, isTrue);
        });
      });

      test('its add-ons still load, or this start leaves them out: that says '
          'nothing', () async {
        final loaded = await open('movie', 'own:film');
        view = const SearchableProviders([], safeStart: true);
        final search = await look(loaded);
        expect((search as NotNow).why, NotNowReason.noExtensions);
        expect(calls.stremioCalls, isEmpty);

        final desk = _Desk()
          ..view = const SearchableProviders([], stremioPending: true);
        final early = await desk.find(
          WantedLink.of(
            _record(loaded.item, link: _saved(oldOf(addonA, 'old'))),
          ),
        );
        expect((early as NotNow).why, NotNowReason.noExtensions);
      });

      test('no log names the add-on that described it', () async {
        talker.cleanHistory();
        final loaded = await open('movie', 'own:film');
        final record = _record(
          loaded.item,
          link: LinkPattern.of(oldOf(addonA, 'old')).toLink(),
        );
        expect('${WantedLink.of(record)}', isNot(contains(kPlantedToken)));
        final search = look(loaded);
        await until(() => calls.stremioCalls.isNotEmpty);
        calls.stremioCalls.single.fail(StateError('no $kPlantedToken'));
        for (final call in calls.nuvioCalls) {
          unawaited(call.close());
        }
        await search;
        for (final line in talker.history) {
          expect(line.generateTextMessage(), isNot(contains(kPlantedToken)));
        }
      });
    });

    test('a title that AniList alone knows: nobody is asked, and there is '
        'none', () async {
      final item = MultimediaItem(
        title: 'Known there',
        url: 'anilist:21',
        posterUrl: '',
        contentType: MultimediaContentType.anime,
        source: 'anilist',
        tmdbId: 21,
      );
      final search = await container
          .read(linkFinderProvider)
          .find(
            WantedLink.of(_record(item, link: _saved(oldOf(addonA, 'old')))),
            isInCompany: (_) => false,
            scope: CallScope(),
          );
      expect(search, isA<NoLinkFound>());
      expect(calls.stremioCalls, isEmpty);
    });

    test('nobody is on who could be asked: there is none, and Retry comes to '
        'the old link at once', () async {
      calls.switchOn();
      expect(await find(isAsked: true), isA<NoLinkFound>());
    });
  });

  group('which link it takes', () {
    late _Desk desk;
    setUp(() => desk = _Desk());

    test('by itself, one of the same height, and never a higher one', () async {
      final links = [
        _link('uhd', height: 2160),
        _link('hd', height: 720),
        _link('same'),
      ];
      expect(await desk.takes(links, bytes: 0), 'same');
      expect(desk.checked, ['same']);
    });

    test('by itself no poorer one: that is for a person to ask', () async {
      final links = [_link('uhd', height: 2160), _link('hd', height: 720)];
      expect(await desk.takes(links), 'none');
      expect(await desk.takes(links, isAsked: true), 'hd');
      expect(desk.checked, isNot(contains('uhd')));
    });

    test("by itself one of another height only when it is the very same file, "
        "and that isn't even looked into when nobody knows how large the old "
        'one was', () async {
      final links = [_link('other', height: null), _link('hd', height: 720)];
      desk.says['hd'] = _of(1000);
      expect(await desk.takes(links), 'hd');
      desk.checked.clear();
      expect(await desk.takes(links, size: null), 'none');
      expect(desk.checked, isEmpty);
    });

    test('one that never had a link: like the one that was picked, or poorer, '
        'and never higher', () async {
      Future<String> of(List<StreamResult> links) {
        desk.onProvider = (_) => links;
        return desk.nameOf(
          WantedLink.of(
            _record(
              _film(),
              link: LinkPattern.of(_link('x', height: 720)).toLink(),
            ),
          ),
        );
      }

      final uhd = _link('uhd', height: 2160), sd = _link('sd', height: 480);
      expect(await of([uhd, sd, _link('hd', height: 720)]), 'hd');
      expect(await of([uhd, sd]), 'sd');
      expect(await of([uhd]), 'none');
    });

    test(
      'nobody knows what it was like: as high as the setting says',
      () async {
        desk
          ..choice = const StreamWish(atMost: 720)
          ..onProvider = (_) => [
            _link('uhd', height: 2160),
            _link('hd', height: 720),
          ];
        final wanted = WantedLink.of(_record(_film()), isAsked: true);
        expect(await desk.nameOf(wanted), 'hd');
        desk.choice = const StreamWish();
        expect(await desk.nameOf(wanted), 'uhd');
      },
    );

    test('from the same source first, but none that is poorer before an equal '
        'one of another', () async {
      final links = [_link('b', provider: 'Beta'), _link('a')];
      expect(await desk.takes(links), 'a');
      final poorer = [_link('sd', height: 480), _link('b', provider: 'Beta')];
      expect(await desk.takes(poorer, isAsked: true), 'b');
      expect(await desk.takes([poorer.first], isAsked: true), 'sd');
    });

    test('not the dead one again, but its address with another key', () async {
      final dead = _link('a', headers: {'X-Key': 'made-up-1'});
      final again = _link('a', headers: {'X-Key': 'made-up-2'});
      expect(await desk.takes([dead], dead: dead, isAsked: true), 'none');
      expect(desk.checked, isEmpty);
      expect(await desk.takes([again], dead: dead), 'a');
    });

    test('what can never be saved is not asked for, and nothing '
        'twice', () async {
      final links = [
        const StreamResult(
          url: 'magnet:?xt=urn:btih:0',
          source: 'x',
          quality: 1080,
        ),
        const StreamResult(
          url: 'https://cdn.site.test/a.mpd',
          source: 'x',
          quality: 1080,
        ),
        _link('a'),
        _link('a'),
        _link('b'),
      ];
      desk.says['a'] = _fails(DownloadProblem.linkExpired);
      expect(await desk.takes(links), 'b');
      expect(desk.checked, ['a', 'b']);
    });

    test('three are tried, and no more', () async {
      for (final name in ['a', 'b', 'c']) {
        desk.says[name] = _fails(DownloadProblem.linkExpired);
      }
      expect(
        await desk.takes([
          for (final name in ['a', 'b', 'c', 'd']) _link(name),
        ]),
        'none',
      );
      expect(desk.checked, ['a', 'b', 'c']);
    });

    group('for the next episode, with room for a thousand bytes:', () {
      /// The one picked first was in 4K.
      Future<String> takes(
        Map<String, LinkAnswer> says, {
        int? room = 1000,
        Map<String, int> heights = const {},
      }) {
        desk
          ..checked.clear()
          ..says.addAll(says)
          ..onProvider = (_) => [
            for (final name in says.keys)
              _link(name, height: heights[name] ?? 2160),
          ];
        return desk.nameOf(
          WantedLink.of(
            _record(
              _film(),
              link: LinkPattern.of(_link('x', height: 2160)).toLink(),
              total: null,
              bytes: null,
            ),
            room: room,
          ),
        );
      }

      test('the next lower one that fits, whatever order its extension has '
          'them in', () async {
        final says = {
          'sd': _of(10),
          'silent': _of(10),
          'hd': _of(800),
          'uhd': _of(1001),
          'full': _of(1000),
        };
        const heights = {'sd': 480, 'silent': 0, 'hd': 720, 'full': 1080};
        expect(await takes(says, heights: heights), 'full');
        expect(desk.checked, ['uhd', 'full']);
        expect(desk.check.rooms, [1000, 1000]);
        expect(await takes(says, heights: heights, room: 999), 'hd');
        expect(await takes(says, heights: heights, room: 1001), 'uhd');
        expect(await takes(says, heights: heights, room: null), 'uhd');
      });

      test('those that are too large take nobody\'s turn, but not for '
          'ever', () async {
        final large = {for (var k = 0; k < 6; k++) 'large$k': _of(2000)};
        expect(await takes({...large, 'fits': _of(1)}), 'fits');
        final more = {for (var k = 0; k < 20; k++) 'large$k': _of(2000)};
        expect(await takes({...more, 'fits': _of(1)}), 'large0');
        expect(desk.checked, hasLength(9), reason: 'six, and three');
      });

      test('none fits: the first, and the download says so', () async {
        expect(await takes({'a': _of(3000), 'b': _of(2000)}), 'a');
      });

      test('a busy one before one that can not fit', () async {
        expect(
          await takes({
            'a': _of(3000),
            'busy': _fails(DownloadProblem.siteBusy),
          }),
          'busy',
        );
      });

      test('a stream counts as large as it says that it may be', () async {
        expect(await takes({'a': _stream(1000), 'b': _of(1)}), 'a');
        expect(await takes({'a': _stream(1001), 'b': _of(1)}), 'b');
        expect(await takes({'a': _stream(1001)}), 'a', reason: 'the only one');
      });

      test('one that does not say how large it is, is taken', () async {
        expect(await takes({'a': const LinkAnswer(), 'b': _of(1)}), 'a');
      });
    });

    test('with a part there the same file goes on, and another one needs room '
        'for all of it', () async {
      desk.says.addAll({'a': _of(1000), 'b': _of(1200), 'c': _of(700)});
      expect(await desk.takes([_link('a')], room: 1), 'a');
      final others = [_link('b'), _link('c')];
      expect(await desk.takes(others, room: 1200), 'b');
      expect(await desk.takes(others, room: 1199), 'c');
    });

    test('and one that says no height can be that file: it is tried before the '
        'lower ones', () async {
      desk.says['same'] = _of(1000);
      final links = [
        for (final height in [360, 480, 576, 720])
          _link('p$height', height: height),
        _link('same', height: null),
      ];
      expect(await desk.takes(links, isAsked: true), 'same');
      expect(await desk.takes(links, isAsked: true, bytes: 0), 'p720');
    });

    test(
      'one that says no height is too large: those above the limit come last '
      'all the same',
      () async {
        desk
          ..says['silent'] = _of(1001)
          ..onProvider = (_) => [
            _link('silent', height: null),
            _link('uhd', height: 2160),
            _link('hd', height: 720),
          ];
        final wanted = WantedLink.of(
          _record(
            _film(),
            link: LinkPattern.of(_link('first', height: null)).toLink(),
            total: null,
            bytes: null,
          ),
          room: 1000,
        );
        expect(await desk.nameOf(wanted), 'hd');
      },
    );

    test('its extension has no other as high: the next lower one, whatever '
        'order it has them in', () async {
      final links = [
        _link('sd', height: 480),
        _link('hd', height: 720),
        _link('full'),
      ];
      expect(await desk.takes(links, height: 2160, isAsked: true), 'full');
    });

    test('nobody has said what it is to be like: the best one that the device '
        'can show', () async {
      desk.onProvider = (_) => [
        _link('silent', height: null),
        _link('sd', height: 480),
        _link('uhd', height: 2160),
        _link('full'),
      ];
      final wanted = WantedLink.of(_record(_film()), isAsked: true);
      desk.choice = const StreamWish();
      expect(await desk.nameOf(wanted), 'uhd');
      desk.choice = const StreamWish(showsAtMost: {'avc1': 1080, 'av01': 0});
      expect(await desk.nameOf(wanted), 'full');
      desk.choice = const StreamWish(atMost: 480, showsAtMost: {'avc1': 1080});
      expect(await desk.nameOf(wanted), 'sd');
    });

    test(
      'a check goes by what the download has chosen: a stream with a part by '
      'all of it while that has room, any other with the room of '
      'today',
      () async {
        WantedLink dead({
          required int room,
          int? bytes = 400,
          bool isStream = true,
        }) => WantedLink.of(
          _record(
            _film(),
            link: SavedLink.of(
              _link('dead'),
              siteOf: _sites.siteOf,
              isStream: isStream,
              choice: const StreamWish(atMost: 2160, room: 9000),
            )!.toLink(),
            bytes: bytes,
          ),
          room: room,
        );
        desk.onProvider = (_) => [_link('a')];
        await desk.find(dead(room: 1000));
        await desk.find(dead(room: 999));
        await desk.find(dead(room: 1000, bytes: 0));
        await desk.find(dead(room: 1000, isStream: false));
        expect(
          [for (final wish in desk.check.wishes) (wish!.atMost, wish.room)],
          [(2160, 9000), (2160, 999), (2160, 1000), (2160, 1000)],
        );
      },
    );

    test('with a part there, the same file before one that is only as '
        'high', () async {
      desk.says
        ..['cut'] = _of(1100)
        ..['same'] = _of(1000);
      final links = [_link('cut'), _link('same')];
      expect(await desk.takes(links), 'same');
      expect(await desk.takes(links.sublist(0, 1)), 'cut');
      desk.checked.clear();
      expect(await desk.takes(links, bytes: 0), 'cut');
      expect(desk.checked, ['cut'], reason: 'nothing is there to go on with');
    });

    test('of links that say no height, by itself only the same file, or one '
        'whose size nobody says: the part is not thrown away for '
        'another', () async {
      desk.says
        ..['other'] = _of(900)
        ..['stream'] = _stream(1000)
        ..['same'] = _of(1000);
      StreamResult of(String name) => _link(name, height: null);
      Future<String> takes(
        List<String> names, {
        bool isAsked = false,
        int? bytes = 400,
      }) => desk.takes(
        [for (final name in names) of(name)],
        height: null,
        isAsked: isAsked,
        bytes: bytes,
      );
      expect(await takes(['other', 'stream']), 'none');
      expect(await takes(['other', 'stream', 'same']), 'same');
      expect(await takes(['other', 'silent']), 'silent');
      expect(await takes(['other'], isAsked: true), 'other');
      expect(await takes(['other'], bytes: 0), 'other');
    });

    test('no height is known: they are tried as they come, whether they say '
        'theirs or not', () async {
      final wanted = WantedLink.of(_record(_film()));
      desk
        ..choice = const StreamWish()
        ..onProvider = (_) => [_link('hd'), _link('silent', height: null)];
      expect(await desk.nameOf(wanted), 'hd');
    });

    test('the first episode\'s link said no height: of the next one\'s, those '
        'over the limit come last, but its own source first', () async {
      final wanted = WantedLink.of(
        _record(
          _film(),
          link: LinkPattern.of(_link('first', height: null)).toLink(),
          total: null,
          bytes: null,
        ),
      );
      Future<String> takes(List<StreamResult> links) {
        desk.onProvider = (_) => links;
        return desk.nameOf(wanted);
      }

      final [high, fits, low] = [
        _link('high', height: 2160),
        _link('fits'),
        _link('low', height: 720),
      ];
      expect(await takes([high, fits, low]), 'fits');
      expect(await takes([high, low]), 'low');
      expect(await takes([high]), 'high');
      final other = _link('other', provider: 'Beta');
      expect(await takes([other, high]), 'high');
      desk.choice = const StreamWish();
      expect(await takes([high, fits, low]), 'high');
    });

    test('its link has died and said no height: the same file is tried first, '
        'over the limit too', () async {
      desk.says
        ..['same'] = _of(1000)
        ..['a'] = _of(900)
        ..['b'] = _of(900)
        ..['c'] = _of(900);
      expect(
        await desk.takes([
          _link('same', height: 2160),
          for (final name in ['a', 'b', 'c']) _link(name),
        ], height: null),
        'same',
      );
    });

    test('no clip in the place of a film that is gone', () async {
      desk.says['a'] = _of(499);
      expect(await desk.takes([_link('a')]), 'none');
      expect(await desk.takes([_link('a')], isAsked: true), 'none');
      desk.says['a'] = _of(500);
      expect(await desk.takes([_link('a')]), 'a');
      // A lower one is smaller by nature.
      final low = [_link('low', height: 360)];
      desk.says['low'] = _of(50);
      expect(await desk.takes(low, isAsked: true), 'low');
      desk.says['low'] = _of(49);
      expect(await desk.takes(low, isAsked: true), 'none');
    });

    group('streams:', () {
      final dead = _link('dead');
      WantedLink wanted({int? size = 1000, int? bytes = 400}) => WantedLink.of(
        _record(
          _film(),
          link: SavedLink.of(
            dead,
            siteOf: _sites.siteOf,
            isStream: true,
          )!.toLink(),
          total: size,
          bytes: bytes,
        ),
      );
      Future<String> takes(List<StreamResult> links, {int? bytes = 400}) {
        desk.onProvider = (_) => links;
        return desk.nameOf(wanted(bytes: bytes));
      }

      test('how large one was is only a guess', () {
        expect((wanted().size, wanted().guess), (null, 1000));
      });

      test('whoever finds one says so', () async {
        desk
          ..says['a'] = _stream(900)
          ..onProvider = (_) => [_link('a')];
        final found = await desk.find(wanted()) as LinkFound;
        expect((found.isStream, found.bytes), (true, 900));
      });

      test('with parts of one there, another before a film', () async {
        desk.says
          ..['film'] = _of(1000)
          ..['a'] = _stream(700);
        final links = [_link('film'), _link('a')];
        expect(await takes(links), 'a');
        expect(await takes(links.sublist(0, 1)), 'film');
        expect(await takes(links, bytes: 0), 'film');
      });

      test('one never is the very same file as a film, whatever its '
          'guess', () async {
        desk.says['hd'] = _stream(1000);
        expect(await desk.takes([_link('hd', height: 720)]), 'none');
        desk.says
          ..['a'] = _stream(1000)
          ..['b'] = _of(1000);
        expect(await desk.takes([_link('a'), _link('b')]), 'b');
      });

      test('a guess may be far off, but a clip is still one', () async {
        desk.says['a'] = _stream(50);
        expect(await takes([_link('a')]), 'a');
        expect(await desk.takes([_link('a')]), 'a');
        desk.says['a'] = _stream(49);
        expect(await takes([_link('a')]), 'none');
        expect(await desk.takes([_link('a')]), 'none');
        desk.says['a'] = _of(49);
        expect(await takes([_link('a')]), 'none');
      });
    });

    test('one whose site is busy only when there is no other', () async {
      desk.says['busy'] = _fails(DownloadProblem.siteBusy);
      expect(await desk.takes([_link('busy'), _link('a')]), 'a');
      expect(await desk.takes([_link('busy')]), 'busy');
      desk.says['a'] = _fails(DownloadProblem.linkExpired);
      expect(await desk.takes([_link('busy'), _link('a')]), 'busy');
    });

    test('a busy one that is poorer, never by itself', () async {
      desk.says['hd'] = _fails(DownloadProblem.siteBusy);
      final links = [_link('hd', height: 720)];
      expect(await desk.takes(links), 'none');
      expect(await desk.takes(links, isAsked: true), 'hd');
    });

    test('the internet went meanwhile: that says nothing', () async {
      desk.says['a'] = _fails(DownloadProblem.noNetwork);
      expect(await desk.takes([_link('a'), _link('b')]), 'noInternet');
      expect(desk.checked, ['a']);
    });
  });

  group('debrid', () {
    const magnet = 'magnet:?xt=urn:btih:$kPlantedToken&dn=Film+1080p.mkv';
    late _Desk desk;
    setUp(() => desk = _Desk()..onProvider = (_) => [_link('a')]);

    /// What debrid makes of a torrent: the link called [name].
    DebridAnswer makes(String name) => DebridDirect(
      DebridLink(url: 'https://cdn.site.test/$name.mkv?token=$kPlantedToken'),
    );

    /// A download whose link, made by debrid, is dead.
    WantedLink madeByIt({
      Episode? episode,
      bool isAsked = false,
      String? filename = 'Film 1080p.mkv',
    }) => WantedLink.of(
      _record(
        episode == null ? _film() : _series,
        episode: episode,
        link: _saved(
          _link('dead')
              .copyWith(madeFrom: (magnet: magnet, filename: filename)),
        ),
      ),
      isAsked: isAsked,
    );

    test('is asked first for what it had made, for that torrent and that file '
        'alone, and nobody else is', () async {
      desk.onDebrid = (_) => makes('again');
      final found = await desk.find(madeByIt()) as LinkFound;
      expect(Uri.parse(found.link.url).pathSegments, ['again.mkv']);
      expect(found.link.madeFrom, (magnet: magnet, filename: 'Film 1080p.mkv'));
      expect(found.link.quality, 1080);
      expect(await desk.nameOf(madeByIt(episode: _episode(2))), 'again');
      expect(await desk.nameOf(madeByIt(filename: null)), 'again');
      expect(desk.sent, [
        (magnet, 'Film 1080p.mkv', false),
        (magnet, 'Film 1080p.mkv', true),
        (magnet, null, false),
      ]);
      expect(desk.ways.toSet(), {
        (wantsSeason: false, isSent: false, isAsked: false),
      });
      expect(desk.asked, isEmpty);
    });

    test('is told that a download waits for it already, and is not given up '
        'for being busy then', () async {
      final record = _record(
        _film(),
        link: DebridFetch.on(
          _saved(
            _link('dead').copyWith(madeFrom: (magnet: magnet, filename: null)),
          ),
          const DebridFetch(sinceMs: 1),
        ),
      );
      desk.onDebrid = (_) => const DebridNothing(DebridWhy.busy);
      expect(await desk.nameOf(WantedLink.of(record)), 'debridFetches');
      expect(desk.ways.single, (
        wantsSeason: false,
        isSent: true,
        isAsked: false,
      ));
      desk.isOnline = false;
      expect(await desk.nameOf(WantedLink.of(record)), 'noInternet');
      expect(desk.asked, isEmpty);
    });

    test('makes the same file again, for which there is no room by now: the '
        'others are asked, once somebody has pressed Retry', () async {
      WantedLink wanted({int? bytes, bool isAsked = true}) => WantedLink.of(
        _record(
          _film(),
          link: _saved(
            _link('dead').copyWith(madeFrom: (magnet: magnet, filename: null)),
          ),
          bytes: bytes,
        ),
        room: 999,
        isAsked: isAsked,
      );
      desk
        ..onDebrid = ((_) => makes('again'))
        ..says['again'] = _of(1000)
        ..onProvider = (_) => [_link('hd', height: 720)];
      expect(await desk.nameOf(wanted()), 'hd');
      expect(await desk.nameOf(wanted(isAsked: false)), 'again');
      expect(await desk.nameOf(wanted(bytes: 400)), 'again');
      desk.onProvider = (_) => const [];
      expect(await desk.nameOf(wanted()), 'again');
      expect(desk.sent, hasLength(4));
    });

    test('has it no more, or makes one that is dead too: the others are '
        'asked', () async {
      expect(await desk.nameOf(madeByIt()), 'a');
      desk
        ..onDebrid = ((_) => makes('again'))
        ..says['again'] = _fails(DownloadProblem.linkExpired);
      expect(await desk.nameOf(madeByIt()), 'a');
      // The very address that is dead.
      desk
        ..onDebrid = ((_) => makes('dead'))
        ..checked.clear();
      expect(await desk.nameOf(madeByIt()), 'a');
      expect(desk.checked, ['a']);
    });

    for (final why in [DebridWhy.off, DebridWhy.signIn, DebridWhy.account]) {
      test('can not, for the account (${why.name}): the person hears that, and '
          'the others are asked at Retry', () async {
        desk.onDebrid = (_) => DebridNothing(why);
        expect(await desk.nameOf(madeByIt()), 'debrid: ${why.name}');
        expect(desk.asked, isEmpty);
        expect(await desk.nameOf(madeByIt(isAsked: true)), 'a');
        desk.onProvider = (_) => const [];
        expect(
          await desk.nameOf(madeByIt(isAsked: true)),
          'debrid: ${why.name}',
        );
      });
    }

    test('fetches it: that is waited for, and nobody else is asked', () async {
      desk.onDebrid = (_) => const DebridNothing(DebridWhy.fetching);
      for (final isAsked in [false, true]) {
        final said = await desk.find(madeByIt(isAsked: isAsked)) as DebridCant;
        expect(said.why, DebridWhy.fetching);
        expect(said.torrent, isNull);
        expect('$said', isNot(contains(kPlantedToken)));
      }
      expect(desk.asked, isEmpty);
    });

    test('is down, or the internet is gone: that says nothing', () async {
      desk.onDebrid = (_) => const DebridNothing(DebridWhy.busy);
      expect(await desk.nameOf(madeByIt()), 'timeUp');
      desk.isOnline = false;
      expect(await desk.nameOf(madeByIt()), 'noInternet');
      expect(desk.asked, isEmpty);
    });

    test('never hears of a download that it had no part in', () async {
      desk
        ..onDebrid = ((_) => makes('again'))
        ..onProvider = (_) => [_torrent('Series S01E02 1080p')];
      final plain = _link('dead');
      for (final link in [
        _saved(plain),
        LinkPattern.of(plain).toLink(),
        null,
      ]) {
        for (final isAsked in [false, true]) {
          final record = _record(_series, episode: _episode(2), link: link);
          expect(
            await desk.nameOf(WantedLink.of(record, isAsked: isAsked)),
            'none',
          );
        }
      }
      expect(desk.sent, isEmpty);
    });

    group('and the next episode of one that it had made:', () {
      /// The episode, in the place of the one that debrid had made from a torrent
      /// called [name].
      WantedLink next({
        String name = 'Series S01E01 1080p Hindi',
        int? height = 1080,
        StreamResult? fetched,
        int? room,
        bool isAsked = false,
      }) {
        final first = _torrent(name, height: height);
        final link = LinkPattern.of(
          _link(
            'first',
            height: height,
          ).copyWith(madeFrom: (magnet: first.url, filename: null)),
        ).toLink();
        return WantedLink.of(
          _record(
            _series,
            episode: _episode(2),
            link: fetched == null
                ? link
                : DebridFetch.on(
                    link,
                    DebridFetch(sinceMs: 1, torrent: fetched),
                  ),
          ),
          room: room,
          isAsked: isAsked,
        );
      }

      test('a torrent goes there with its file name', () async {
        final torrent = _torrent('Series S01E02 1080p Hindi');
        desk
          ..onDebrid = ((_) => makes('made'))
          ..onProvider = (_) => [torrent];
        final found = await desk.find(next()) as LinkFound;
        expect(Uri.parse(found.link.url).pathSegments, ['made.mkv']);
        expect(found.link.madeFrom, (
          magnet: torrent.url,
          filename: 'Series S01E02 1080p Hindi',
        ));
        expect(desk.sent, [(torrent.url, 'Series S01E02 1080p Hindi', true)]);
        expect(desk.ways.single, (
          wantsSeason: true,
          isSent: false,
          isAsked: false,
        ));
        // Somebody has pressed Retry.
        desk.ways.clear();
        expect(await desk.nameOf(next(isAsked: true)), 'made');
        expect(desk.ways.single, (
          wantsSeason: true,
          isSent: false,
          isAsked: true,
        ));
      });

      test('one that is too large for the room: no other torrent as high goes '
          'there for that, and a link that needs no debrid will do', () async {
        final torrents = [
          for (final name in ['x264', 'x265', 'AV1'])
            _torrent('Series S01E02 1080p Hindi $name'),
        ];
        desk
          ..says['made'] = _of(1001)
          ..onDebrid = ((_) => makes('made'))
          ..onProvider = (_) => torrents;
        final wanted = next(room: 1000);
        expect(await desk.nameOf(wanted), 'made');
        expect(
          [for (final (magnet, _, _) in desk.sent) magnet],
          [torrents.first.url],
        );
        desk.onProvider = (_) => [...torrents, _link('hd', height: 720)];
        expect(await desk.nameOf(wanted), 'hd');
        expect(desk.sent, hasLength(2));
      });

      group('and a season of nothing but torrents steps down:', () {
        /// A torrent for each of [heights], and how large it is, and [others].
        void has(
          Map<int?, int> heights, {
          List<StreamResult> others = const [],
        }) {
          final torrents = {
            for (final height in heights.keys)
              height: _torrent('S01E02 $height Hindi', height: height),
          };
          desk
            ..sent.clear()
            ..onProvider = ((_) => [...torrents.values, ...others])
            ..onDebrid = (magnet) {
              final MapEntry(key: height) = torrents.entries.firstWhere(
                (it) => it.value.url == magnet,
              );
              return makes('made$height');
            };
          for (final MapEntry(key: height, value: bytes) in heights.entries) {
            desk.says['made$height'] = _of(bytes);
          }
        }

        test('the next lower one that fits, whatever order they come '
            'in', () async {
          has({480: 300, 1080: 3000, 720: 1000});
          expect(await desk.nameOf(next(room: 1000)), 'made720');
          expect(desk.sent, hasLength(2));
          has({480: 300, 1080: 3000, 720: 1001});
          expect(await desk.nameOf(next(room: 1000)), 'made480');
          expect(desk.sent, hasLength(3));
        });

        test('two lower ones go to the account and no third, and then the '
            'download says so with the first', () async {
          has({1080: 5000, 720: 4000, 480: 3000, 360: 1});
          expect(await desk.nameOf(next(room: 1000)), 'made1080');
          expect(desk.sent, hasLength(3));
        });

        test('a link that needs no debrid is still tried after them', () async {
          has(
            {1080: 5000, 720: 4000, 480: 3000},
            others: [_link('sd', height: 360)],
          );
          expect(await desk.nameOf(next(room: 1000)), 'sd');
          expect(desk.sent, hasLength(3));
        });

        test('one that says no height goes there for none, and none goes '
            'there for it', () async {
          has({1080: 5000, null: 1});
          expect(await desk.nameOf(next(room: 1000)), 'made1080');
          expect(desk.sent, hasLength(1));
          has({null: 5000, 720: 1}, others: [_link('hd')]);
          desk.says['hd'] = _of(5000);
          final wanted = next(
            name: 'Series S01E01 Hindi',
            height: null,
            room: 1000,
          );
          expect(await desk.nameOf(wanted), 'madenull');
          expect(desk.sent, hasLength(1));
          expect(desk.checked, contains('hd'));
        });

        test('a second one is lower than the first', () async {
          final torrents = [
            _torrent('S01E02 1080 Hindi'),
            _torrent('S01E02 720 Hindi A', height: 720),
            _torrent('S01E02 720 Hindi B', height: 720),
            _torrent('S01E02 480 Hindi', height: 480),
          ];
          desk
            ..onProvider = ((_) => torrents)
            ..onDebrid = ((magnet) =>
                makes('t${torrents.indexWhere((it) => it.url == magnet)}'))
            ..says['t0'] = _of(5000)
            ..says['t1'] = _of(4000)
            ..says['t2'] = _of(1)
            ..says['t3'] = _of(300);
          expect(await desk.nameOf(next(room: 1000)), 't3');
          expect(desk.sent, hasLength(3));
        });

        test('a link as high that needs no debrid comes first, but not one in '
            'another language', () async {
          for (final (source, takes) in [
            ('Server', 'hd'),
            ('Server Hindi', 'hd'),
            ('Server French', 'made720'),
          ]) {
            has(
              {1080: 5000, 720: 700},
              others: [_link('hd', height: 720, source: source)],
            );
            expect(await desk.nameOf(next(room: 1000)), takes, reason: source);
            expect(desk.sent, hasLength(takes == 'hd' ? 1 : 2));
          }
        });

        test('they take no try from a link that needs no debrid', () async {
          final dead = _torrent('S01E02 1080 Hindi dead');
          has({1080: 5000, 720: 1, 480: 1}, others: [_link('sd', height: 360)]);
          final all = desk.onProvider, makesAll = desk.onDebrid;
          desk
            ..onProvider = ((scope) async => [dead, ...await all(scope)])
            ..onDebrid = (magnet) => desk.sent.length == 2
                ? makesAll(magnet)
                : const DebridNothing();
          expect(await desk.nameOf(next(room: 1000)), 'sd');
          expect(desk.sent, hasLength(4));
        });

        test('the account refuses the lower one: no other goes there, a link '
            'without debrid is tried, and else the room is the word', () async {
          for (final others in [
            [_link('sd', height: 360)],
            <StreamResult>[],
          ]) {
            has({1080: 5000, 720: 700, 480: 300}, others: others);
            final makesAll = desk.onDebrid;
            desk.onDebrid = (magnet) => desk.sent.length > 1
                ? const DebridNothing(DebridWhy.account)
                : makesAll(magnet);
            expect(
              await desk.nameOf(next(room: 1000)),
              others.isEmpty ? 'made1080' : 'sd',
            );
            expect(desk.sent, hasLength(2));
          }
        });

        test('debrid is busy for the lower one: it is asked again later, if '
            'there is no other', () async {
          for (final (others, takes) in [
            ([_link('sd', height: 480)], 'sd'),
            (<StreamResult>[], 'timeUp'),
            // It may be larger than the busy one.
            ([_link('any', height: null)], 'timeUp'),
          ]) {
            has({1080: 5000, 720: 700}, others: others);
            final makesAll = desk.onDebrid;
            desk.onDebrid = (magnet) => desk.sent.length > 1
                ? const DebridNothing(DebridWhy.busy)
                : makesAll(magnet);
            desk.says['any'] = _of(5000);
            final wanted = next(room: 1000);
            expect(await desk.nameOf(wanted), takes);
            if (takes == 'sd') continue;
            desk.sent.clear();
            final said = await desk.find(wanted) as NotNow;
            expect(said.tooLarge!.bytes, 5000);
          }
        });

        test('debrid was busy for one that is as high as the one that is too '
            'large: that one would not fit either', () async {
          final busy = _torrent('S01E02 1080 Hindi busy');
          has({1080: 5000});
          final all = desk.onProvider, makesAll = desk.onDebrid;
          desk
            ..onProvider = ((scope) async => [busy, ...await all(scope)])
            ..onDebrid = (magnet) => magnet == busy.url
                ? const DebridNothing(DebridWhy.busy)
                : makesAll(magnet);
          expect(await desk.nameOf(next(room: 1000)), 'made1080');
          expect(desk.sent, hasLength(2));
        });

        test('none goes there while the drive is as good as full', () async {
          has({1080: 5000, 720: 1});
          expect(await desk.nameOf(next(room: 499)), 'made1080');
          expect(desk.sent, hasLength(1));
          has({1080: 5000, 720: 1});
          expect(await desk.nameOf(next(room: 500)), 'made720');
          // The first one was of 4K: a tenth of it is more than a film.
          const gb = 1000 * 1000 * 1000;
          has({2160: 40 * gb, 1080: 2 * gb});
          final wanted = next(
            name: 'Series S01E01 2160p Hindi',
            height: 2160,
            room: 3 * gb,
          );
          expect(await desk.nameOf(wanted), 'made1080');
        });

        group('the one that debrid had to fetch is too large:', () {
          final first = _torrent('S01E02 1080 Hindi');

          test('a lower one, and none as high', () async {
            has({1080: 5000, 720: 700});
            final all = desk.onProvider;
            desk.onProvider = (scope) async => [
              _torrent('S01E02 1080 Hindi B'),
              ...await all(scope),
            ];
            final wanted = next(room: 1000, fetched: first);
            expect(await desk.nameOf(wanted), 'made720');
            expect(desk.sent, hasLength(2));
          });

          test('debrid fetches the lower one in its place', () async {
            has({1080: 5000, 720: 700});
            final makesAll = desk.onDebrid;
            desk.onDebrid = (magnet) => desk.sent.length > 1
                ? const DebridNothing(DebridWhy.fetching)
                : makesAll(magnet);
            final said =
                await desk.find(next(room: 1000, fetched: first)) as DebridCant;
            expect(said.why, DebridWhy.fetching);
            expect(said.torrent!.quality, 720);
          });

          test('there is no other: the room is the word', () async {
            has({1080: 5000});
            final wanted = next(room: 1000, fetched: first);
            expect(await desk.nameOf(wanted), 'made1080');
            expect(desk.sent, hasLength(1));
          });
        });

        test('debrid has to fetch the lower one: the download waits for '
            'that one', () async {
          has({1080: 5000, 720: 700});
          final makesAll = desk.onDebrid;
          desk.onDebrid = (magnet) => desk.sent.length > 1
              ? const DebridNothing(DebridWhy.fetching)
              : makesAll(magnet);
          final said = await desk.find(next(room: 1000)) as DebridCant;
          expect(said.why, DebridWhy.fetching);
          expect(said.torrent!.quality, 720);
        });

        test('with room for it the first one is it', () async {
          has({1080: 5000, 720: 700});
          expect(await desk.nameOf(next(room: 5000)), 'made1080');
          expect(await desk.nameOf(next()), 'made1080');
          expect(desk.sent, hasLength(2));
        });
      });

      test('only one that is no higher and speaks the same', () async {
        final right = _torrent('Series S01E02 720p Hindi', height: 720);
        desk
          ..onDebrid = ((_) => makes('made'))
          ..onProvider = (_) => [
            _torrent('Series S01E02 2160p Hindi', height: 2160),
            _torrent('Series S01E02 1080p French'),
            _torrent('Series S01E02 1080p'),
            right,
          ];
        expect(await desk.nameOf(next()), 'made');
        expect([for (final (magnet, _, _) in desk.sent) magnet], [right.url]);
        // Several languages are as good.
        final several = _torrent('Series S01E02 1080p DUAL');
        desk
          ..sent.clear()
          ..onProvider = (_) => [right, several];
        expect(await desk.nameOf(next()), 'made');
        expect([for (final (magnet, _, _) in desk.sent) magnet], [several.url]);
        // The first one said none: any will do.
        final french = _torrent('Series S01E02 1080p French');
        desk
          ..sent.clear()
          ..onProvider = (_) => [french];
        expect(await desk.nameOf(next(name: 'Series S01E01 1080p')), 'made');
        expect([for (final (magnet, _, _) in desk.sent) magnet], [french.url]);
      });

      test('the first that it fetches is the one, and no other is '
          'sent', () async {
        final one = _torrent('Series S01E02 1080p Hindi A');
        final two = _torrent('Series S01E02 1080p Hindi B');
        desk
          ..onDebrid = ((_) => const DebridNothing(DebridWhy.fetching))
          ..onProvider = (_) => [one, two];
        final said = await desk.find(next()) as DebridCant;
        expect(said.why, DebridWhy.fetching);
        expect(said.torrent!.url, one.url);
        expect(desk.sent, hasLength(1));

        // At the next look it is asked for that one, before anybody else.
        desk
          ..asked.clear()
          ..onDebrid = ((magnet) => makes(magnet == one.url ? 'made' : 'no'));
        final wanted = next(fetched: said.torrent);
        expect(wanted.fetched!.url, one.url);
        expect('$wanted', 'WantedLink(hidden)');
        final found = await desk.find(wanted) as LinkFound;
        expect(found.link.madeFrom!.magnet, one.url);
        expect(desk.asked, isEmpty);
        // It gave that up: another one, and not the same again.
        desk
          ..sent.clear()
          ..ways.clear()
          ..onDebrid = (magnet) =>
              magnet == two.url ? makes('made') : const DebridNothing();
        expect(await desk.nameOf(wanted), 'made');
        expect(
          [for (final (magnet, _, _) in desk.sent) magnet],
          [one.url, two.url],
        );
        expect(desk.ways, [
          (wantsSeason: true, isSent: true, isAsked: false),
          (wantsSeason: true, isSent: false, isAsked: false),
        ]);
      });

      /// The torrent [one] that the person has picked, for a film or an episode.
      WantedLink picked(
        StreamResult one, {
        bool isFilm = false,
        bool isAsked = false,
        bool isSentAnew = false,
      }) => WantedLink.of(
        _record(
          isFilm ? _film() : _series,
          episode: isFilm ? null : _episode(2),
          link: DebridFetch.on(
            LinkPattern.of(one).toLink(),
            DebridFetch(sinceMs: 1, torrent: one, isChosen: true),
          ),
        ),
        isAsked: isAsked,
        isSentAnew: isSentAnew,
      );

      test(
        'of one that the person has picked no other is sent in its place, but '
        'a link without debrid will do',
        () async {
          final one = _torrent('Series S01E02 1080p Hindi A');
          final two = _torrent('Series S01E02 1080p Hindi B');
          desk.onProvider = (_) => [one, two];
          for (final isFilm in [false, true]) {
            for (final isAsked in [false, true]) {
              desk.sent.clear();
              expect(
                await desk.nameOf(
                  picked(one, isFilm: isFilm, isAsked: isAsked),
                ),
                'none',
              );
              expect(
                [for (final (magnet, _, _) in desk.sent) magnet],
                [one.url],
              );
            }
          }
          desk.onProvider = (_) => [two, _link('a')];
          expect(await desk.nameOf(picked(one)), 'a');
        },
      );

      test(
        'one that the person has picked goes there once more when they press '
        'Retry, and not at each look after it',
        () async {
          final one = _torrent('Series S01E02 1080p Hindi A');
          desk.onDebrid = (_) => const DebridNothing(DebridWhy.fetching);
          for (final isSentAnew in [true, false]) {
            await desk.find(picked(one, isAsked: true, isSentAnew: isSentAnew));
          }
          expect(desk.ways, [
            (wantsSeason: true, isSent: false, isAsked: true),
            (wantsSeason: true, isSent: true, isAsked: true),
          ]);
        },
      );

      test('one that it had to fetch still names its add-on, though the row '
          'has no address of that', () async {
        final torrent = _torrent('Series S01E02 1080p Hindi');
        desk
          ..onDebrid = ((_) => const DebridNothing(DebridWhy.fetching))
          ..onProvider = (_) => [torrent.copyWith(finder: _byAddon)];
        final said = await desk.find(next()) as DebridCant;
        final row = DebridFetch.on(
          DownloadLink(const {}),
          DebridFetch(sinceMs: 1, torrent: said.torrent),
        );
        expect(jsonEncode(row.data), isNot(contains('addon.site.test')));
        final read = DebridFetch.read(row)!;
        expect(read.torrent!.finder, isNull);
        expect(read.addonRef, stremioAddonRef(_byAddon));

        desk.onDebrid = (_) => makes('made');
        final found = await desk.find(next(fetched: said.torrent)) as LinkFound;
        expect(found.streamAddonUrl, _byAddon.id);
      });

      test('three are sent, and no more', () async {
        desk.onProvider = (_) => [
          for (var k = 0; k < 5; k++) _torrent('Series S01E02 1080p Hindi $k'),
        ];
        expect(await desk.nameOf(next()), 'none');
        expect(desk.sent, hasLength(3));
      });

      test('a link that needs no debrid will do too', () async {
        desk.onDebrid = (_) => const DebridNothing(DebridWhy.busy);
        final torrent = _torrent('Series S01E02 1080p Hindi');
        desk.onProvider = (_) => [torrent, _link('a')];
        expect(await desk.nameOf(next()), 'a');
        desk.onProvider = (_) => [torrent];
        expect(await desk.nameOf(next()), 'timeUp');
      });

      test('the account takes no more: that is the word', () async {
        desk
          ..onDebrid = ((_) => const DebridNothing(DebridWhy.account))
          ..onProvider = (_) => [
            _torrent('Series S01E02 1080p Hindi A'),
            _torrent('Series S01E02 1080p Hindi B'),
          ];
        expect(await desk.nameOf(next()), 'debrid: account');
        expect(desk.sent, hasLength(1));
      });
    });
  });

  test("the app's debrid service hears which file it is, how it is wanted, and "
      'nothing else', () async {
    final service = _Debrid();
    final container = ProviderContainer(
      overrides: [
        debridServiceProvider.overrideWithValue(service),
        linkCheckProvider.overrideWithValue(BenchCheck()),
        streamChoiceProvider.overrideWithValue(
          () async => const StreamWish(atMost: 1080),
        ),
      ],
    );
    addTearDown(container.dispose);
    const madeFrom = (magnet: 'magnet:?dn=x', filename: 'Series.S01E02.mkv');
    final found = await container
        .read(linkFinderProvider)
        .find(
          WantedLink.of(
            _record(
              _series,
              episode: _episode(2),
              link: _saved(_link('dead').copyWith(madeFrom: madeFrom)),
            ),
            isAsked: true,
          ),
          isInCompany: (_) => false,
          scope: CallScope(),
        );
    expect((found as LinkFound).link.url, 'https://cdn.site.test/new.mkv');
    expect(service.asked, [
      (
        magnet: madeFrom.magnet,
        name: madeFrom.filename,
        isEpisode: true,
        wantsSeason: false,
        isSent: false,
        isAsked: true,
      ),
    ]);
  });

  group('the app waits until it knows the providers', () {
    late StreamController<SearchableProviders> views;
    late ProviderContainer container;
    late FakeEpisodeLinks sources;
    setUp(() {
      views = StreamController();
      sources = FakeEpisodeLinks();
      container = ProviderContainer(
        overrides: [
          searchableProvidersProvider.overrideWith((ref) => views.stream),
        ],
      );
      // It ends only when nobody listens any more.
      addTearDown(views.close);
      addTearDown(container.dispose);
    });

    Future<LinkSearch> find() =>
        AppLinkFinder(
          providers: container.read(_providersProvider),
          ofProvider: (_, _, {required scope}) async => [_link('a')],
          ofAddons: (title, wanted, {required scope}) async => null,
          ofDebrid: (
            _, {
            required isEpisode,
            required wantsSeason,
            required isSent,
            required isAsked,
            required scope,
          }) async => const DebridNothing(),
          addonBy: (_) => null,
          episodeLinks: () => sources,
          check: BenchCheck(),
          sites: _sites,
          isOnline: () async => true,
          choice: () async => const StreamWish(atMost: 1080),
          loadWithin: const Duration(milliseconds: 200),
        ).find(
          WantedLink.of(_record(_film())),
          isInCompany: (_) => false,
          scope: CallScope(),
        );

    test('and asks as soon as it does', () async {
      final search = find();
      views.add(_view(SearchableState.pending));
      await pumpEventQueue();
      views.add(_view(SearchableState.ready));
      expect(await search, isA<LinkFound>());
    });

    test('but not for ever', () async {
      views.add(_view(SearchableState.pending));
      final search = await find();
      expect((search as NotNow).why, NotNowReason.noExtensions);
    });
  });

  test('no log shows an address', () async {
    talker.cleanHistory();
    final desk = _Desk()
      ..onProvider = (_) => throw const FormatException('no $kPlantedToken');
    await desk.nameOf(WantedLink.of(_record(_film())));
    expect(talker.history, isNotEmpty);
    for (final line in talker.history) {
      expect(line.generateTextMessage(), isNot(contains(kPlantedToken)));
    }
  });
}
