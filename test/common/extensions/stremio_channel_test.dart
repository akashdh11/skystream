// A Stremio channel from a card to the history (plan 6G, 6G-5b): what it is on
// its card and its page, who is asked for its links, what the player writes,
// and what the trackers hear. Its add-on and Cinemeta are made up, over a fake
// HTTP port; the runtime, the title service, the player's recorder and the
// history's store are the app's.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_browse_items.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/home/watched_words.dart' show isLiveRow;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/common/tracking/watch_tracker.dart'
    show watchTrackerProvider;
import 'package:skystream/core/storage/storage_service.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart';
import 'package:skystream/features/accounts/domain/sync_ids.dart'
    show numberingOf;
import 'package:skystream/features/accounts/domain/tracker_report.dart'
    show WatchEvent;
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/features/title/application/title_play.dart';

import '../../app/support/test_preferences.dart';
import '../../features/title/support/page_support.dart';
import '../../features/title/support/title_fakes.dart';
import '../../support/fake_extension_http.dart';
import '../../support/fake_watch_tracker.dart';

const _addonUrl = 'https://channels.test/manifest.json';

/// What every title here is called, a show in Cinemeta among them.
const _name = 'Rig News';

final _addon = StremioAddon(
  id: ExtensionIds.stremio(_addonUrl),
  manifestUrl: StremioAddress.normalize(_addonUrl),
  manifest: StremioManifest.parse({
    'id': 'test.channels',
    'name': 'Channels',
    'version': '1.0.0',
    'resources': ['meta', 'stream'],
    'types': ['tv', 'channel'],
  }),
);

/// The details of the title [id] of [type], as the add-on answers them.
Map<String, Object?> _details(
  String type,
  String id, {
  List<Map<String, Object?>> videos = const [],
  Map<String, Object?> more = const {},
}) => {
  'meta': {'id': id, 'type': type, 'name': _name, 'videos': videos, ...more},
};

/// Three videos, whose numbers are for no one to keep in a channel.
const _videos = [
  {'id': 'v:3', 'title': 'Third', 'season': 1, 'episode': 3},
  {'id': 'v:2', 'title': 'Second', 'season': 1, 'episode': 2},
  {'id': 'v:1', 'title': 'First', 'season': 1, 'episode': 1},
];

/// The same without a number.
final _unnumbered = [
  for (final video in _videos) {'id': video['id'], 'title': video['title']},
];

/// The app over [http] and a store of its own, with nobody signed in.
final class _App {
  _App._(this._db, Preferences prefs) : history = HistoryStore(_db) {
    container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4096,
          ),
        ),
        preferencesProvider.overrideWithValue(prefs),
        watchTrackerProvider.overrideWithValue(FakeWatchTracker()),
        stremioRuntimeProvider.overrideWith((ref) {
          final runtime = StremioRuntime(
            scheduler: ref.read(extensionSchedulerProvider),
            http: http,
            clearance: const AppClearanceAccess(),
            ramClass: ref.read(deviceFactsProvider).ramClass,
          );
          ref.onDispose(() => unawaited(runtime.close()));
          return runtime;
        }),
        storageServiceProvider.overrideWithValue(
          StorageService(history: history, episodeWatch: _episodes),
        ),
      ],
    );
    container.read(stremioRuntimeProvider).setAddons([_addon]);
  }

  static Future<_App> open() async {
    final app = _App._(AppDatabase.memory(), await testPreferences());
    addTearDown(() async {
      app.container.dispose();
      await app._db.close();
    });
    await Future.wait([app.history.warm(), app._episodes.warm()]);
    return app;
  }

  final AppDatabase _db;
  final HistoryStore history;
  final http = FakeExtensionHttp();
  late final _episodes = EpisodeWatchStore(_db);
  late final ProviderContainer container;

  /// The add-on answers [details] for the title [id] of [type].
  void answers(String type, String id, Map<String, Object?> details) =>
      http.answer(
        StremioAddress.resourceUrl(
          _addonUrl,
          resource: 'meta',
          type: type,
          id: id,
        ),
        jsonEncode(details),
      );

  /// Cinemeta has a show and a film called [_name].
  void knowsAShow() {
    for (final type in ['series', 'movie']) {
      http.answer(
        StremioAddress.resourceUrl(
          StremioBuiltIns.cinemetaUrl,
          resource: 'catalog',
          type: type,
          id: 'top',
          extra: const {'search': _name},
        ),
        jsonEncode({
          'metas': [
            {'id': 'tt7000001', 'type': type, 'name': _name},
          ],
        }),
      );
    }
  }

  /// The title [target] opens, as its page loads it.
  Future<LoadedTitle> load(TitleTarget target) async {
    final service = container.read(titleServiceProvider);
    final ready = service.resolve(target, const SearchableProviders([]));
    final title = await service.load(
      target,
      ready as ResolutionReady,
      scope: CallScope(),
    );
    return title!;
  }

  /// The hosts that are asked for the links of [title], or of its [episode],
  /// and the paths the add-on is asked at.
  Future<({Set<String> hosts, List<String> paths})> askedFor(
    LoadedTitle title,
    Episode? episode,
  ) async {
    http.requests.clear();
    await container
        .read(stremioRuntimeProvider)
        .streams(stremioRequestOf(title, episode)!, scope: CallScope())
        .drain<void>();
    final urls = [for (final request in http.requests) request.url];
    return (
      hosts: {for (final url in urls) url.host},
      paths: [
        for (final url in urls)
          if (url.host == 'channels.test') Uri.decodeComponent(url.path),
      ],
    );
  }

  /// [title] plays, and the player writes what it writes of a live channel.
  Future<void> plays(LoadedTitle title) async {
    final launch = providerLaunchOf(SourcesRequest(title: title));
    PlaybackProgressRecorder(
      read: container.read,
      item: launch.item,
      episode: launch.episode,
      videoUrl: launch.videoUrl,
      token: 1,
    ).recordLivestream();
    await pumpEventQueue();
  }
}

/// The trackers that are told anything of a play of [item] and [episode], with
/// somebody signed in at each. Nobody is asked over the network for it.
Set<Tracker> _toldOf(MultimediaItem item, Episode? episode) {
  Never unasked() => throw StateError('a tracker was asked');
  final teller = TrackerTeller(
    session: (_) => unasked(),
    trakt: unasked,
    simkl: unasked,
    mal: unasked,
    aniList: unasked,
  );
  return {
    for (final tracker in Tracker.values)
      for (final event in WatchEvent.values)
        if (teller.canTell(
          tracker,
          event,
          item,
          episode,
          progress: 1,
          numbering: numberingOf(item, episode),
        ))
          tracker,
  };
}

/// The title of [details] as its page loads it.
LoadedTitle _loaded(Map<String, Object?> details) {
  final meta = parseStremioMeta(details)!;
  return LoadedTitle(
    meta.toMultimediaItem(addonUrl: _addon.manifestUrl, addonName: _addon.name),
    StremioOrigin(meta: meta, addon: _addon),
  );
}

void main() {
  // A test may open the app twice, each time with a store of its own.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test('a channel is live on its card, in what a card opens, and on its '
      'page', () async {
    final app = await _App.open();
    for (final type in ['tv', 'channel']) {
      final id = 'rig:$type';
      app.answers(type, id, _details(type, id));
      final preview = StremioMetaPreview(id: id, type: type, name: _name);
      final card = stremioBrowseItemOf(
        preview,
        addonRef: stremioAddonRef(_addon.id),
      );
      expect(card.type, MultimediaContentType.livestream, reason: type);
      expect(preview.toMultimediaItem().contentType, card.type);

      final title = await app.load(card.target);
      expect(title.item.contentType, card.type, reason: type);
      expect(titleKindOf(title), TitleKind.live);
      expect(title.item.episodes, isNull);
    }
  });

  // Not as Specials, though each entry's season is 0.
  test("a list without numbers is its page's season 1, whole and in the "
      "add-on's order", () async {
    for (final (type, videos) in [('channel', _videos), ('tv', _unnumbered)]) {
      final title = _loaded(_details(type, 'rig:list', videos: videos));
      final episodes = title.item.episodes!;
      expect([for (final entry in episodes) entry.url], ['v:3', 'v:2', 'v:1']);
      expect({for (final entry in episodes) entry.season}, {0});
      final page = await openTmdb(FakeTitleService(), title);
      expect(page.shelf, isShelf(episodes, seasons: const [1]), reason: type);
    }
  });

  test('nobody looks a channel up by its name, where a show of that name is '
      'looked up', () async {
    final app = await _App.open()
      ..knowsAShow();

    // A live one: by its own id, as the type its add-on gave it.
    final live = _loaded(_details('tv', 'rig:live'));
    var asked = await app.askedFor(live, null);
    expect(asked.hosts, {'channels.test'});
    expect(asked.paths.first, '/stream/tv/rig:live.json');

    // A channel's video: by the video's id.
    final channel = _loaded(_details('channel', 'rig:ch', videos: _videos));
    asked = await app.askedFor(channel, channel.item.episodes![1]);
    expect(asked.hosts, {'channels.test'});
    expect(asked.paths.first, '/stream/channel/v:2.json');

    // An entry without a number, which may be a copy of a live channel.
    final copies = _loaded(_details('tv', 'rig:two', videos: _unnumbered));
    asked = await app.askedFor(copies, copies.item.episodes!.first);
    expect(asked.hosts, {'channels.test'});
    expect(asked.paths.first, '/stream/tv/v:3.json');

    // A show, which is what the name is for. Each in an app of its own, which
    // has no answer kept from the other.
    for (final type in ['tv', 'series']) {
      final app = await _App.open()
        ..knowsAShow();
      final show = _loaded(_details(type, 'rig:show', videos: _videos));
      final asked = await app.askedFor(show, show.item.episodes!.first);
      expect(asked.hosts, {
        'channels.test',
        Uri.parse(StremioBuiltIns.cinemetaUrl).host,
      }, reason: type);
      expect(asked.paths.join(' '), contains('tt7000001:1:1'), reason: type);
    }
  });

  test('no tracker is told of a channel whose details name an IMDb id, or of '
      'a live one', () {
    const ids = {'imdb_id': 'tt7000001', 'moviedb_id': 7001};
    for (final (type, videos, told) in [
      ('channel', _videos, const <Tracker>{}),
      ('channel', const <Map<String, Object?>>[], const <Tracker>{}),
      ('tv', const <Map<String, Object?>>[], const <Tracker>{}),
      ('series', _videos, {...Tracker.values}),
    ]) {
      final item = _loaded(
        _details(type, 'rig:$type', videos: videos, more: ids),
      ).item;
      expect(
        _toldOf(item, item.episodes?.first),
        told,
        reason: '$type with ${videos.length} videos',
      );
    }
  });

  // v2 wrote every `tv` title as a series, which its add-on's type still opens.
  test('what v2 saved of a channel as a series opens live, and its next play '
      'writes it so, in the same row', () async {
    const id = 'rig:old';
    const series = 'series';
    final row = HistoryEntry(
      titleUrl: id,
      title: _name,
      posterUrl: '',
      contentType: series,
      provider: 'Channels',
      source: kStremioItemSource,
      addonUrl: _addon.manifestUrl,
      addonType: 'tv',
      positionMs: 60000,
      durationMs: 3600000,
      lastEpisodeUrl: id,
      season: 1,
      episode: 1,
      updatedAtMs: 1000,
    );
    final bookmark = Bookmark(
      url: id,
      title: _name,
      posterUrl: '',
      contentType: series,
      provider: 'Channels',
      addedAtMs: 1000,
      source: kStremioItemSource,
      addonType: 'tv',
      addonRef: stremioAddonRef(_addon.id),
    );
    for (final (from, saved) in [
      ('history', SavedTitle.ofHistory(row)),
      ('a bookmark', SavedTitle.ofBookmark(bookmark)),
    ]) {
      final app = await _App.open();
      app.answers('tv', id, _details('tv', id));
      await app.history.saveProgress(row);

      final target = savedTitleTarget(saved)!;
      expect((target as StremioTitle).type, 'tv', reason: from);
      final title = await app.load(target);
      expect(titleKindOf(title), TitleKind.live, reason: from);

      await app.plays(title);
      final written = (await app.history.recent()).single;
      expect(written.titleUrl, id, reason: from);
      expect(
        isLiveRow(written),
        isTrue,
        reason: '$from: ${written.contentType}',
      );
      expect((written.positionMs, written.durationMs), (0, 0));
      expect((written.lastEpisodeUrl, written.episode), (null, null));
      expect((written.addonType, written.source), ('tv', kStremioItemSource));
    }
  });
}
