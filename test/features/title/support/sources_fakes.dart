// What the sources panel's tests share (plan 2J, Task 2J-9): a SourcesCalls
// whose calls the test answers, loaded titles of each system, the streams
// and statuses the runtimes give, and a host that opens a loaded title's
// page, whose Play and episodes open the panel, or, on a provider's title,
// the player (plan 4A, Task 4A-4). Plan 2I (Task 2I-6) adds
// debrid's settings and a service whose resolves the test answers. Every
// address is synthetic, and every debrid key made up: no debrid service is
// asked.
import 'dart:async';

import 'package:dio/dio.dart' show Dio;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridAnswer,
        DebridCancelled,
        DebridConfig,
        DebridDirect,
        DebridLink,
        DebridNothing,
        DebridProgress,
        DebridProvider,
        DebridService,
        DebridSettings,
        DebridStep,
        DebridWhy,
        debridServiceProvider,
        debridSettingsProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/own_links.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/core/network/link_probe_service.dart'
    show
        LinkProbeService,
        LinkTestOutcome,
        LinkTestResult,
        linkProbeServiceProvider;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/title/application/other_player.dart'
    show OtherPlayer;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/presentation/sources_panel_header.dart'
    show SourcesPanelHeader;
import 'package:skystream/features/title/title.dart';

import '../../../support/app_golden.dart';
import '../../../support/search_fakes.dart' show FakeSearchHostChecks;
import '../../developer/support/fakes.dart';
import 'title_fakes.dart';
import 'watch_fakes.dart';

// -- The calls -----------------------------------------------------------------

/// One `providerStreams` call a [FakeSourcesCalls] was asked; the test
/// answers it.
final class FakeProviderCall {
  FakeProviderCall(this.origin, this.url, this.scope);

  final ProviderOrigin origin;
  final String url;
  final CallScope scope;
  final _answer =
      Completer<({List<StreamResult> streams, bool screenTookPlay})>();

  /// Whether the test has answered it.
  bool get answered => _answer.isCompleted;

  /// Answers [streams], or that a plugin's own screen took Play.
  void answer(List<StreamResult> streams, {bool screenTookPlay = false}) =>
      _answer.complete((streams: streams, screenTookPlay: screenTookPlay));

  /// Fails with [failure].
  void fail(Object failure) => _answer.completeError(failure);
}

/// One fan-out a [FakeSourcesCalls] was asked, Stremio's or Nuvio's: the test
/// sends its snapshots, and closes it.
class FakeFanOut<P> {
  FakeFanOut(this.scope, this.only, this.again, this.priority);

  final CallScope scope;

  /// The members it was narrowed to, or null for all.
  final Set<ExtensionId>? only;

  /// Whether it was asked past the kept answers: Stremio's `forceRefresh`,
  /// Nuvio's `fresh`.
  final bool again;

  /// What it was asked at.
  final CallPriority priority;

  /// Whether its subscription was cancelled.
  bool cancelled = false;

  late final StreamController<P> _controller = StreamController<P>(
    onCancel: () => cancelled = true,
  );

  /// Whether it is listened to.
  bool get listened => _controller.hasListener;

  /// Sends [progress], as the runtime does.
  void send(P progress) => _controller.add(progress);

  /// Fails with [error], as a runtime that breaks would.
  void fail(Object error) => _controller.addError(error);

  /// Closes it, as the runtime does at its end.
  Future<void> close() => _controller.close();
}

/// A Stremio fan-out a [FakeSourcesCalls] was asked.
final class FakeStremioCall extends FakeFanOut<StremioStreamsProgress> {
  FakeStremioCall(
    this.request,
    super.scope,
    super.only,
    super.again,
    super.priority,
  );

  final StremioStreamRequest request;
}

/// A Nuvio fan-out a [FakeSourcesCalls] was asked.
final class FakeNuvioCall extends FakeFanOut<NuvioStreamsProgress> {
  FakeNuvioCall(
    this.request,
    super.scope,
    super.only,
    super.again,
    super.priority,
  );

  final NuvioStreamRequest request;
}

/// [SourcesCalls], faked: every call is kept, in order, for the test to
/// answer. Nuvio's [nuvioActive] and [hasTmdbKey] are the test's to set. A
/// test may extend it to make a call throw.
class FakeSourcesCalls implements SourcesCalls {
  FakeSourcesCalls({this.nuvioActive = true, this.hasTmdbKey = false});

  @override
  bool nuvioActive;

  @override
  bool hasTmdbKey;

  /// How many scrapers are on while [nuvioActive], and how many add-ons.
  int scrapers = 1;
  int addons = 0;

  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get registriesChanged => _changes.stream;

  @override
  int countFor(ExtensionSystem system, {TmdbKind? kind}) =>
      starting.containsKey(system)
      ? 0
      : switch (system) {
          ExtensionSystem.stremio => addons,
          ExtensionSystem.nuvio => nuvioActive ? scrapers : 0,
          ExtensionSystem.skystream || ExtensionSystem.cloudstream => 0,
        };

  /// What those that are on and aren't counted can be asked for.
  Map<ExtensionSystem, FindersOn> others = const {};

  @override
  FindersOn findersOn(ExtensionSystem system) =>
      countFor(system) > 0 ? FindersOn.links : others[system] ?? FindersOn.none;

  /// Who is on, by their ids: nobody, unless a test says it.
  final ids = <ExtensionSystem, Set<ExtensionId>>{};

  @override
  Set<ExtensionId> idsOn(ExtensionSystem system) => ids[system] ?? const {};

  /// Switches so many scrapers and add-ons on, as Settings does, and [others],
  /// who don't have links for the title. [ids] are those that are on then, for a
  /// test that asks who.
  void switchOn({
    int scrapers = 0,
    int addons = 0,
    Map<ExtensionSystem, FindersOn> others = const {},
    Set<ExtensionId> ids = const {},
  }) {
    this.ids
      ..clear()
      ..addAll({
        for (final system in ExtensionSystem.values)
          system: {
            for (final id in ids)
              if (id.system == system) id,
          },
      });
    this.scrapers = scrapers;
    this.addons = addons;
    this.others = others;
    nuvioActive = scrapers > 0;
    _changes.add(null);
  }

  /// The systems that don't know yet what is installed, each with what ends the
  /// wait for it: none of them, unless a test puts one here.
  final starting = <ExtensionSystem, Completer<void>>{};

  @override
  Future<void>? untilReady(ExtensionSystem system) => starting[system]?.future;

  /// [system] doesn't know what is installed until it has [started].
  void startSlowly(ExtensionSystem system) => starting[system] = Completer();

  /// Tells [system] what is installed.
  void started(ExtensionSystem system) {
    starting.remove(system)!.complete();
    _changes.add(null);
  }

  final providerCalls = <FakeProviderCall>[];
  final stremioCalls = <FakeStremioCall>[];
  final nuvioCalls = <FakeNuvioCall>[];

  /// Every call's scope, in the order they were asked.
  List<CallScope> get scopes => [
    for (final call in providerCalls) call.scope,
    for (final call in stremioCalls) call.scope,
    for (final call in nuvioCalls) call.scope,
  ];

  @override
  Future<({List<StreamResult> streams, bool screenTookPlay})> providerStreams(
    ProviderOrigin origin,
    String url, {
    required CallScope scope,
  }) {
    final call = FakeProviderCall(origin, url, scope);
    providerCalls.add(call);
    return call._answer.future;
  }

  @override
  Stream<StremioStreamsProgress> stremioStreams(
    StremioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool forceRefresh = false,
  }) {
    final call = FakeStremioCall(request, scope, only, forceRefresh, priority);
    stremioCalls.add(call);
    return call._controller.stream;
  }

  @override
  Stream<NuvioStreamsProgress> nuvioStreams(
    NuvioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool fresh = false,
  }) {
    final call = FakeNuvioCall(request, scope, only, fresh, priority);
    nuvioCalls.add(call);
    return call._controller.stream;
  }
}

/// One call of a Stremio title's own add-on that [FakeOwnLinks] was asked; the
/// test answers it.
final class FakeOwnAsk {
  FakeOwnAsk(this.addon, this.request, this.scope, this.priority);

  final StremioAddon addon;
  final StremioStreamRequest request;
  final CallScope scope;
  final CallPriority priority;
  final _answer = Completer<List<StremioStream>?>();

  /// Whether it is under way: neither answered nor ended.
  bool get runs => !_answer.isCompleted && !scope.isCancelled;

  /// Answers [links], or null as it fails.
  void answer(List<StremioStream>? links) => _answer.complete(links);
}

/// [OwnLinks], faked: no title's own add-on has its links, unless a test gives
/// [own], and as many add-ons as [addons] have links for it.
final class FakeOwnLinks implements OwnLinks {
  FakeOwnLinks({this.own, this.addons = 1});

  StremioAddon? own;
  int addons;

  /// Every call, in the order they were asked.
  final asks = <FakeOwnAsk>[];

  /// What it was asked for an add-on by: the one that described the title, or
  /// null before that is known.
  final describers = <StremioAddon?>{};

  /// What it was asked how many add-ons have links for.
  final counted = <StremioStreamRequest>[];

  @override
  StremioAddon? addonOf(
    StremioTitle title, {
    StremioAddon? describedBy,
    String? type,
  }) {
    describers.add(describedBy);
    return own;
  }

  @override
  int countFor(StremioStreamRequest request) {
    counted.add(request);
    return addons;
  }

  @override
  Future<List<StremioStream>?> find(
    StremioAddon addon,
    StremioStreamRequest request, {
    required CallScope scope,
    required CallPriority priority,
  }) {
    final ask = FakeOwnAsk(addon, request, scope, priority);
    asks.add(ask);
    return Future.any([
      ask._answer.future,
      scope.whenCancelled.then((_) => null),
    ]);
  }
}

// -- The titles ----------------------------------------------------------------

/// SkyStream's plugin of the tests, and its sub-provider.
const skyPlugin = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');

/// CloudStream's plugin of the tests, and its provider.
const csPlugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Alpha');

/// [count] episodes of season [season], numbered from 1, at addresses of
/// [host].
List<Episode> episodesAt(String host, int count, {int season = 1}) => [
  for (var i = 1; i <= count; i++)
    Episode(
      name: 'Episode $i',
      url: '$host/s${season}e$i',
      season: season,
      episode: i,
    ),
];

/// A SkyStream title as its page loads it: stamped `<package>` for the base
/// provider, or `<package>::<sub>` for [sub], and typed [type], a film as a
/// plugin that says nothing has it.
LoadedTitle skyLoaded({
  String? sub,
  MultimediaContentType type = MultimediaContentType.movie,
  List<Episode> episodes = const [],
  int? tmdbId,
  String? imdbId,
  String title = 'Glass Harbor',
}) => LoadedTitle(
  MultimediaItem(
    title: title,
    url: 'https://site.test/title/dune',
    posterUrl: '',
    year: 2021,
    contentType: type,
    episodes: episodes,
    provider: sub == null ? skyPlugin.id : '${skyPlugin.id}::$sub',
    tmdbId: tmdbId,
    imdbId: imdbId,
  ),
  ProviderOrigin(plugin: skyPlugin, provider: sub),
);

/// A CloudStream title as its page loads it: stamped with its provider's id
/// by the runtime, its episodes `cs3data:` tokens.
LoadedTitle csLoaded({
  List<Episode>? episodes,
  int? tmdbId,
  String? imdbId,
}) => LoadedTitle(
  MultimediaItem(
    title: 'Arrival',
    url: 'https://alpha.test/arrival',
    posterUrl: '',
    year: 2016,
    episodes:
        episodes ??
        [Episode(name: 'Arrival', url: 'cs3data:eyJ1cmwiOiIxIn0', season: 1)],
    provider: CloudStreamProviderId.format(csPlugin, 'Alpha'),
    tmdbId: tmdbId,
    imdbId: imdbId,
  ),
  const ProviderOrigin(plugin: csPlugin, provider: 'Alpha'),
);

/// A Stremio add-on at [url], named [name], that answers meta and streams.
StremioAddon stremioAddon(String url, String name) => StremioAddon(
  id: ExtensionIds.stremio(url),
  manifestUrl: StremioAddress.normalize(url),
  manifest: StremioManifest.parse({
    'id': 'test.${Uri.parse(url).host}',
    'name': name,
    'version': '1.0.0',
    'resources': ['meta', 'stream'],
    'types': ['movie', 'series'],
  }),
);

/// The add-on that describes the tests' Stremio titles, and two that serve
/// their streams, one at an address that holds a key.
final cinema = stremioAddon('https://meta.test/manifest.json', 'Cinema');
final addonA = stremioAddon('https://a.test/manifest.json', 'Addon A');
final addonB = stremioAddon('https://b.test/k3y/manifest.json', 'Addon B');

/// A Stremio title as its page loads it: the meta's item with the address
/// and the name of the add-on that described it. A series of [videos], or a
/// film without them.
LoadedTitle stremioLoaded({
  String type = 'movie',
  String id = 'tt0816692',
  int? moviedbId,
  String? defaultVideoId,
  List<StremioVideo> videos = const [],
  StremioAddon? addon,
}) {
  final meta = StremioMeta(
    id: id,
    type: type,
    name: 'Glass Harbor',
    imdbIdField: id.startsWith('tt') ? id : null,
    yearField: 2014,
    videos: videos,
    moviedbId: moviedbId,
    defaultVideoId: defaultVideoId,
  );
  return LoadedTitle(
    meta.toMultimediaItem(addonUrl: cinema.manifestUrl, addonName: cinema.name),
    StremioOrigin(meta: meta, addon: addon ?? cinema),
  );
}

/// A TMDB title as its page loads it (plan 3K, Task 3K-2), built by hand as
/// `tmdbItemOf` makes it from details that give its kind, id, title and IMDb
/// id alone: keyed by its history key, `source` `tmdb`, with no poster, no
/// provider and no episodes, and its origin with [seasons]. [syncData] is an
/// AniList title's id, as an AniList title opens a TMDB one.
///
/// TMDB's stand-in's film 1 by default. A series' is
/// `tmdbLoaded(kind: TmdbKind.tv, id: 1001, title: 'Stand-in Series 1001',
/// imdbId: 'tt910001001', seasons: const [1, 2])`.
LoadedTitle tmdbLoaded({
  TmdbKind kind = TmdbKind.movie,
  int id = 1,
  String title = 'Stand-in Film 1',
  String? imdbId = 'tt900000001',
  List<int> seasons = const [],
  Map<String, String>? syncData,
}) => LoadedTitle(
  MultimediaItem(
    title: title,
    url: tmdbTitleKey(kind, id),
    posterUrl: '',
    contentType: switch (kind) {
      TmdbKind.movie => MultimediaContentType.movie,
      TmdbKind.tv => MultimediaContentType.series,
    },
    tmdbId: id,
    imdbId: imdbId,
    source: kTmdbItemSource,
    syncData: syncData,
  ),
  TmdbOrigin(kind: kind, id: id, seasons: seasons),
);

/// [count] episodes of season [season] of the TMDB series [tvId], numbered
/// from 1, as a TMDB series' page is answered them (plan 3K, Task 3K-4a):
/// built by hand as `tmdbEpisodesOf` makes them from a season that gives
/// each one's season, number and name alone. Each is named
/// `Stand-in Episode <n>`, as TMDB's stand-in names its episodes, and
/// addressed by its history key (`tmdbEpisodeKey`), with no still, overview
/// or air date.
///
/// The list is unmodifiable, as `tmdbEpisodesOf`'s is (Task 3K-3's fix
/// round; Ruling 3K-31): a page that changed a season's list in place fails
/// its tests as it would fail in the app.
///
/// TMDB's stand-in's series 1001 has two seasons of three:
/// `tmdbEpisodesAt(1001, 1, 3)` is its first.
List<Episode> tmdbEpisodesAt(int tvId, int season, int count) =>
    List.unmodifiable([
      for (var n = 1; n <= count; n++)
        Episode(
          name: 'Stand-in Episode $n',
          url: tmdbEpisodeKey(tvId, season, n),
          season: season,
          episode: n,
        ),
    ]);

/// An AniList title shown from AniList's own details, as its page loads it
/// (plan 3K, Task 3K-3), built by hand as `aniListItemOf` makes it from
/// details that give its id and title alone: addressed `anilist:<id>`, an
/// anime, with no poster, no ids, no provider and no episodes, and its origin
/// with [why] it has nothing to play.
///
/// The AniList stand-in's title 3 by default, which ani.zip maps to nothing
/// when the stand-in's `tmdbIdOf` gives it no TMDB id.
LoadedTitle aniListLoaded({
  int id = 3,
  String title = 'Stand-in Anime 3',
  AniListNoSources why = AniListNoSources.notLinked,
  List<Episode> episodes = const [],
}) => LoadedTitle(
  MultimediaItem(
    title: title,
    url: 'anilist:$id',
    posterUrl: '',
    contentType: MultimediaContentType.anime,
    episodes: episodes,
  ),
  AniListOrigin(id: id, why: why),
);

// -- The sources ---------------------------------------------------------------

/// A provider's stream at [url].
StreamResult providerStream(
  String url, {
  String source = 'Auto',
  String providerName = 'Unknown',
}) => StreamResult(url: url, source: source, providerName: providerName);

/// A Stremio stream of [addon] at [url], or a torrent's with no address,
/// with [subtitles].
StremioStream stremioStream(
  StremioAddon addon,
  String? url, {
  String name = '1080p',
  String? infoHash,
  String? filename,
  List<StremioSubtitle> subtitles = const [],
}) => StremioStream(
  addon: addon.id,
  addonName: addon.name,
  url: url,
  infoHash: infoHash,
  filename: filename,
  name: name,
  title: 'Glass Harbor $name',
  subtitles: subtitles,
);

/// [addon]'s torrent of the tests' film, with subtitles in English and
/// Hindi: the player's language table names them "English" and "Hindi",
/// where the runtime alone only capitalises their codes.
StremioStream stremioTorrent(StremioAddon addon, {int height = 2160}) =>
    stremioStream(
      addon,
      null,
      name: '${height}p',
      infoHash: '0123456789abcdef0123456789abcdef01234567',
      subtitles: const [
        StremioSubtitle(id: 'en', url: 'https://subs.test/en.srt', lang: 'eng'),
        StremioSubtitle(id: 'hi', url: 'https://subs.test/hi.srt', lang: 'hin'),
      ],
    );

/// The links of [streams], an add-on's or a scraper's, as the panel numbers
/// them: from 1, in the order they came.
List<SourceLink> linksOf(List<Object> streams) => [
  for (final (index, stream) in streams.indexed)
    switch (stream) {
      final StremioStream stream => SourceLink.stremio(index + 1, stream),
      final NuvioStream stream => SourceLink.nuvio(index + 1, stream),
      _ => throw ArgumentError.value(stream),
    },
];

/// The pick of [picked] in a panel that shows [shown]: it first, then the
/// others in their order (4A-R10).
SourcesPick pickOf(SourceLink picked, List<SourceLink> shown) =>
    SourcesPick(picked, [
      picked,
      for (final link in shown)
        if (!identical(link, picked)) link,
    ]);

/// The pick of [stream] in a panel that shows no other.
SourcesPick onlyPick(Object stream) {
  final links = linksOf([stream]);
  return pickOf(links.single, links);
}

/// The stop of the panel's card of the link that came as the [number]th.
String linkStop(int number) => 'sources.$number';

/// The open sources panels, one that opens or leaves among them.
final Finder sourcesPanels = find.byType(
  SourcesPanelHeader,
  skipOffstage: false,
);

/// [addon]'s part of a Stremio fan-out.
StremioAddonStatus stremioStatus(
  StremioAddon addon,
  StremioQueryOutcome outcome, {
  ExtensionFailure? failure,
}) => StremioAddonStatus(
  addon: addon.id,
  addonName: addon.name,
  outcome: outcome,
  failure: failure,
);

/// Nuvio's scrapers of the tests.
final scraperOne = ExtensionIds.nuvio('https://repo.test/manifest.json', 's1');
final scraperTwo = ExtensionIds.nuvio('https://repo.test/manifest.json', 's2');

/// A Nuvio stream at [url], found by [scraper].
NuvioStream nuvioStream(
  ExtensionId scraper,
  String url, {
  String quality = '1080p',
}) => NuvioStream(
  url: url,
  title: 'Glass Harbor',
  quality: quality,
  scraper: scraper,
  scraperName: scraper == scraperOne ? 'Scraper One' : 'Scraper Two',
);

/// [scraper]'s part of a Nuvio fan-out.
NuvioScraperStatus nuvioStatus(
  ExtensionId scraper,
  NuvioRunOutcome outcome, {
  ExtensionFailure? failure,
}) => NuvioScraperStatus(
  scraper: scraper,
  name: scraper == scraperOne ? 'Scraper One' : 'Scraper Two',
  outcome: outcome,
  failure: failure,
);

// -- Debrid --------------------------------------------------------------------

/// Debrid set up, with a made-up key; and debrid off.
const debridOn = DebridConfig(
  provider: DebridProvider.realDebrid,
  apiKey: 'made-up-key',
);
const debridOff = DebridConfig();

/// The direct link the tests' debrid answers with.
const debridLink = DebridLink(
  url: 'https://cdn.debrid.test/dl/Glass.Harbor.2014.2160p.mkv',
  filename: 'Glass.Harbor.2014.2160p.mkv',
  sizeBytes: 4123456789,
);

/// Debrid's settings, whose first read gives [config], once [read] has
/// completed when it is given, and [readTime] has passed since the read
/// started when it is given.
final class FakeDebridSettings extends DebridSettings {
  FakeDebridSettings(this.config, {this.read, this.readTime});

  final DebridConfig config;

  /// What the first read waits for, or null for an answer at once.
  final Future<void>? read;

  /// How long the first read takes from its start, as a slow secure store's
  /// does, or null for no time.
  final Duration? readTime;

  @override
  Future<DebridConfig> build() async {
    if (read case final read?) await read;
    if (readTime case final time?) await Future<void>.delayed(time);
    return config;
  }
}

/// [DebridService], faked: each resolve waits until the test answers it, and
/// its magnet is kept.
final class FakeDebridService extends Fake implements DebridService {
  /// The magnets it was asked to resolve, in order.
  final asked = <String>[];

  /// What each of them was asked with, and whoever waits for it.
  final asks = <DebridAsk>[];

  @override
  Future<DebridLink?> resolveMagnet(
    String magnet, {
    String? preferredFilename,
  }) async {
    final answer = await unrestrict(
      magnet,
      fileName: preferredFilename,
      scope: CallScope(),
    );
    return answer is DebridDirect ? answer.link : null;
  }

  @override
  Future<DebridAnswer> unrestrict(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) => _ask(magnet, DebridAsk._(fileName, isEpisode, scope, onStep));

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
  }) => _ask(
    magnet,
    DebridAsk._(
      fileName,
      isEpisode,
      scope,
      onStep,
      toSave: (wantsSeason: wantsSeason, isSent: isSent, isAsked: isAsked),
    ),
  );

  Future<DebridAnswer> _ask(String magnet, DebridAsk ask) {
    asked.add(magnet);
    asks.add(ask);
    return Future.any([
      ask._answer.future,
      ask.scope.whenCancelled.then((_) => const DebridCancelled()),
    ]);
  }

  /// Tells the last that asked that its torrent is at [step], as Real-Debrid
  /// does, with [percent] of it fetched.
  void step(DebridStep step, [int? percent]) => asks.last._onStep?.call((
    step: step,
    service: DebridProvider.realDebrid,
    percent: percent,
  ));

  /// Answers the last that asked with [link], or with none for null.
  void answer(DebridLink? link) => asks.last._answer.complete(
    link == null ? const DebridNothing() : DebridDirect(link),
  );

  /// Answers the last that asked that it has none, and [why].
  void refuse(DebridWhy? why) => asks.last._answer.complete(DebridNothing(why));
}

/// One torrent that the fake service was asked for.
final class DebridAsk {
  DebridAsk._(
    this.fileName,
    this.isEpisode,
    this.scope,
    this._onStep, {
    this.toSave,
  });

  final String? fileName;
  final bool isEpisode;
  final CallScope scope;

  /// How a file that is to be saved was asked for; null for one that plays.
  final ({bool wantsSeason, bool isSent, bool isAsked})? toSave;
  final void Function(DebridProgress progress)? _onStep;
  final _answer = Completer<DebridAnswer>();
}

/// The overrides that set debrid as [config] says, over [service]; the
/// settings' first read waits for [read] when it is given, and takes
/// [readTime] from its start when that is.
List<Override> debridOverrides(
  DebridConfig config,
  FakeDebridService service, {
  Future<void>? read,
  Duration? readTime,
}) => [
  debridSettingsProvider.overrideWith(
    () => FakeDebridSettings(config, read: read, readTime: readTime),
  ),
  debridServiceProvider.overrideWithValue(service),
];

// -- The page ------------------------------------------------------------------

/// The overrides that put [calls] under the sources panels, with the
/// player's language table, which names a Stremio stream's subtitles, as
/// start-up gives it (Ruling 2I-6). [checks] are the site checks met, none
/// without them.
List<Override> sourcesOverrides(
  FakeSourcesCalls calls, {
  FakeSearchHostChecks? checks,
  FakeOwnLinks? own,
}) => [
  sourcesCallsProvider.overrideWithValue(calls),
  ownLinksProvider.overrideWithValue(own ?? FakeOwnLinks()),
  linkProbeServiceProvider.overrideWithValue(_EveryLinkWorks()),
  hostChecksProvider.overrideWithValue(checks ?? FakeSearchHostChecks()),
  appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
  subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
  // The highest is the best, unless a test brings its own order.
  heightOrderProvider.overrideWithValue(() async => null),
];

/// The app's tests of links, each of which finds at once that its link works.
/// A card whose link is still tested turns, so a page with one never settles.
final class _EveryLinkWorks extends LinkProbeService {
  _EveryLinkWorks() : super(Dio());

  @override
  Future<LinkTestResult> test(
    String url, {
    Map<String, String>? headers,
    required CallScope scope,
  }) async => const LinkTestResult(LinkTestOutcome.works);
}

/// The target whose page loads [loaded], and the view in which it is ready.
({TitleTarget target, SearchableProviders view}) targetOf(LoadedTitle loaded) =>
    switch (loaded.origin) {
      ProviderOrigin(:final plugin, :final provider) => (
        target: ProviderTitle(
          plugin,
          loaded.item.url,
          provider: provider,
          name: loaded.item.title,
        ),
        view: viewOf([
          if (plugin.system == ExtensionSystem.skystream)
            skyEntry(plugin.id, sub: provider)
          else
            csEntry('Alpha', provider: provider),
        ]),
      ),
      // As a card has it that its catalog listed.
      StremioOrigin(:final meta, :final addon) => (
        target: StremioTitle(
          meta.type,
          meta.id,
          addonRef: stremioAddonRef(addon.id),
          name: loaded.item.title,
        ),
        view: viewOf(const []),
      ),
      TmdbOrigin(:final kind, :final id) => (
        target: TmdbTitle(kind, id, name: loaded.item.title),
        view: viewOf(const []),
      ),
      AniListOrigin(:final id) => (
        target: AniListTitle(id, name: loaded.item.title),
        view: viewOf(const []),
      ),
      SavedOrigin(:final target) => (target: target, view: viewOf(const [])),
    };

/// Makes a phone's window as high as three or four episodes under the page's
/// top need, so that all are built, and none has to be scrolled to.
Future<void> makeTall(WidgetTester tester) async {
  tester.view.physicalSize =
      const Size(390, 1600) * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpAndSettle();
}

/// Makes the window higher by as much as Available Sources needs on the page of
/// a TMDB or an AniList title, so that what stands under it is built, and can
/// be tapped, as on a page without it: the section itself, and the room that
/// its page keeps over it for a text that is cut.
void makeRoomForSources(WidgetTester tester, {double textScale = 1}) {
  final room = 480 * textScale * tester.view.devicePixelRatio;
  tester.view.physicalSize += Offset(0, room);
  addTearDown(tester.view.resetPhysicalSize);
}

/// Pumps the page that loads [loaded] as the shell hosts it, over [calls],
/// [navigator] and [more], and lets it load: its Play, a film's, or its
/// episodes, a series', then open its sources panel, or, on a provider's
/// title, the player.
///
/// A TMDB series with seasons asks for the one Play is in, which is answered
/// [firstSeason]. What was watched is [history]'s and [marks]' to say.
Future<void> pumpLoadedTitle(
  WidgetTester tester, {
  required LoadedTitle loaded,
  required FakeSourcesCalls calls,
  FakeNavigator? navigator,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  List<Override> more = const [],
  List<Episode> firstSeason = const [],
  FakeHistory? history,
  FakeMarks? marks,
  OtherPlayer? otherPlayer,
  FakeOwnLinks? own,
}) async {
  final (:target, :view) = targetOf(loaded);
  final service = FakeTitleService();
  await pumpAppScreen(
    tester,
    TitleScreen(target: target),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...titleOverrides(
        service: service,
        views: Stream.value(view),
        history: history,
        marks: marks,
        otherPlayer: otherPlayer,
      ),
      ...sourcesOverrides(calls, own: own),
      appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
      ...more,
    ],
  );
  await tester.pump();
  service.loads.single.answer(loaded);
  await letLand(tester);
  if (loaded.origin case TmdbOrigin(kind: TmdbKind.tv, seasons: [_, ...])) {
    service.episodeLoads.single.answer(firstSeason);
    await letLand(tester);
  }
  // The title's fade, and on a TV its first stop's focus.
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}
