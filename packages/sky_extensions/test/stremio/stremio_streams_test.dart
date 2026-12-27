// The streams fan-out and an add-on's own links (plan 2G-6): who is asked,
// the events, each add-on's walk (its budget, its ids, the alias race), the
// dedupe and the ranking, the IMDb lookup, cancels, and an add-on's own links.
//
// Ported from v2, with the rig's fake port as their transport and v2's hosts
// made `.invalid` ones:
// - test/core/addons/addon_stream_budget_test.dart (4), under fake_async;
// - addon_imdb_fallback_test.dart's case through the service (1);
// - addon_stream_title_test.dart's case through the service (1);
// - test/features/addons/addon_own_links_test.dart (11: none involves
//   debrid, which stays with the player, Ruling 2G-10).
//
// The resolver is tested directly, as the runtime makes it: over a runtime
// rig's enabled add-ons and IMDb lookup, its scheduler, and a fetcher on its
// fake port. Timing cases run under fake_async with answers under 16 KiB,
// which parse in place.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/stremio/stremio_streams.dart'
    show StremioStreamResolver;

import 'stremio_rig.dart';
import 'stremio_runtime_rig.dart';

/// A resolver as the runtime makes one, over a runtime rig: the runtime's
/// enabled add-ons and IMDb lookup, the rig's scheduler and log, and a
/// fetcher on the rig's fake port.
final class _Rig {
  _Rig({int laneLimit = 1, Clock? clock})
    : r = runtimeRig(laneLimit: laneLimit, clock: clock),
      _clock = clock;

  final RuntimeRig r;
  final Clock? _clock;

  /// What the resolver is told of the runtime's close.
  bool closed = false;

  late final StremioStreamResolver resolver = StremioStreamResolver(
    scheduler: r.rig.scheduler,
    fetcher: r.rig.fetcher.real,
    enabledAddons: () => r.runtime.enabledAddons,
    resolveImdbId: r.runtime.resolveImdbId,
    isClosed: () => closed,
    log: r.rig.log.call,
    clock: _clock,
  );

  StremioRuntime get runtime => r.runtime;
  FakeStremioHttp get http => r.http;
  RigLog get log => r.rig.log;
  RecordingScheduler get scheduler => r.rig.scheduler;

  /// Registers [addons], each with its parsed manifest, switched on.
  void register(List<RigAddon> addons) =>
      runtime.setAddons([for (final addon in addons) addonOf(addon)]);

  /// The resolver's streams for [request], under [scope] (a fresh one unless
  /// given).
  Stream<StremioStreamsProgress> streams(
    StremioStreamRequest request, {
    CallScope? scope,
    CallPriority priority = CallPriority.sources,
    Set<ExtensionId>? only,
    bool forceRefresh = false,
  }) => resolver.streams(
    request,
    scope: scope ?? CallScope(),
    priority: priority,
    only: only,
    forceRefresh: forceRefresh,
  );

  /// The resolver's own links of [addon] for [request], handed to the rig.
  Future<List<StremioStream>> ownLinks(
    StremioAddon addon,
    StremioStreamRequest request, {
    CallScope? scope,
    bool forceRefresh = false,
    void Function()? onFailed,
  }) => r.pending(
    resolver.ownLinks(
      addon,
      request,
      scope: scope ?? CallScope(),
      forceRefresh: forceRefresh,
      onFailed: onFailed,
    ),
  );

  void closeIn(FakeAsync async) => r.closeIn(async);
}

/// A fan-out's events, as they come, and whether its stream closed.
final class _Events {
  _Events(Stream<StremioStreamsProgress> stream) {
    subscription = stream.listen(events.add, onDone: () => closed = true);
  }

  late final StreamSubscription<StremioStreamsProgress> subscription;
  final events = <StremioStreamsProgress>[];
  bool closed = false;

  StremioStreamsProgress get last => events.last;
}

/// A snapshot as a line: loading or done, the add-ons over and asked, the
/// gap, each status, then the links' names, best first.
String _line(StremioStreamsProgress p) {
  final gap = p.gap == null ? '' : ' ${p.gap!.name}';
  final head =
      '${p.isLoading ? 'loading' : 'done'} '
      '${p.completedCount}/${p.totalCount}$gap';
  final statuses = p.statuses.map(_status).join(', ');
  final names = [for (final stream in p.streams) stream.name ?? '?'];
  return '$head: $statuses | ${names.join(' ')}'.trimRight();
}

/// A status as `<label> <outcome>`, with the count of new links, or the
/// failure's kind.
String _status(StremioAddonStatus s) {
  final count = s.outcome == StremioQueryOutcome.links ? ' ${s.linkCount}' : '';
  final failure = s.failure == null ? '' : ' (${s.failure!.kind})';
  return '${s.addon.label} ${s.outcome.name}$count$failure';
}

/// A streams answer of [streams].
Map<String, Object?> _answer(List<Map<String, Object?>> streams) => {
  'streams': streams,
};

/// A direct link named [name], at [url] (a file named after it unless
/// given), with [title].
Map<String, Object?> _link(String name, {String? url, String? title}) => {
  'name': name,
  'url': url ?? 'https://files.invalid/${Uri.encodeComponent(name)}.mp4',
  'title': ?title,
};

/// The names of [streams], in order.
List<String?> _names(List<StremioStream> streams) => [
  for (final stream in streams) stream.name,
];

/// A stream add-on at `https://<host>/manifest.json`, for films and shows,
/// taking every id unless [idPrefixes] say otherwise.
RigAddon _streamAddon(
  String host, {
  String? name,
  List<String> types = const ['movie', 'series'],
  List<String> idPrefixes = const [],
}) => rigAddonAt(
  host,
  name: name,
  resources: const ['stream'],
  types: types,
  idPrefixes: idPrefixes,
);

/// v2's budget-test add-on (addon_stream_budget_test.dart): streams for
/// shows by three types, at a synthetic host.
RigAddon _v2StreamAddon(String label) =>
    RigAddon('https://$label.invalid/manifest.json', {
      'id': 'test.$label',
      'name': label,
      'version': '1.0.0',
      'types': ['series'],
      'resources': [
        {
          'name': 'stream',
          'types': ['series', 'tv', 'show'],
        },
      ],
    });

/// v2's budget-test request: an episode with four id candidates, the
/// longest walk (`kitsu:40724:1:3`, `kitsu:1:3`, `tt5592146:1:3`,
/// `tmdb:71446:1:3`).
const _kitsuEpisode = StremioStreamRequest(
  type: 'series',
  contentId: 'kitsu:40724',
  videoId: 'kitsu:40724:1:3',
  season: 1,
  episode: 3,
  imdbId: 'tt5592146',
  tmdbId: 71446,
);

/// A film by its IMDb id alone: one candidate.
const _tt1 = StremioStreamRequest(type: 'movie', contentId: 'tt1');

/// A film by its IMDb and TMDB ids: two candidates, `tt1` and `tmdb:5`.
const _tt1AndTmdb = StremioStreamRequest(
  type: 'movie',
  contentId: 'tt1',
  tmdbId: 5,
);

/// A synthetic scraper token (base64 of `Provider::https://movies.invalid/x/`,
/// as stremio_ids_test.dart has it).
const _qrs = 'qrs:UHJvdmlkZXI6Omh0dHBzOi8vbW92aWVzLmludmFsaWQveC8=';

/// Holds every request [addon] may be sent for [request], each of its ids by
/// each of [types], on [never], which never completes.
void _holdAll(
  FakeStremioHttp http,
  RigAddon addon,
  StremioStreamRequest request,
  List<String> types,
  Completer<FakeStremioAnswer> never,
) {
  for (final id in request.idCandidates) {
    for (final type in types) {
      http.route(addon.resource('stream', type, id), (_) => never.future);
    }
  }
}

/// An [ExtensionTimedOut] after [seconds].
Matcher _timedOutAfter(int seconds) => isA<ExtensionTimedOut>().having(
  (failure) => failure.after,
  'after',
  Duration(seconds: seconds),
);

/// v2's bridge (addon_own_links_test.dart), installed at [path]: a catalog,
/// its titles' meta and their streams, for its own `qrs:` ids and IMDb's.
RigAddon _bridgeAt(
  String path, {
  List<String> prefixes = const ['qrs:', 'tt'],
}) => RigAddon('https://bridge.invalid/$path/manifest.json', {
  'id': 'com.bridge',
  'name': 'Bridge',
  'version': '1.0.0',
  'types': ['movie', 'series', 'other'],
  'idPrefixes': prefixes,
  'resources': ['catalog', 'meta', 'stream'],
  'catalogs': <Object?>[],
});

/// v2's Cinemeta shape: it describes titles and serves no links.
const _cinemetaShape = RigAddon('https://cinemeta.invalid/manifest.json', {
  'id': 'com.linvo.cinemeta',
  'name': 'Cinemeta',
  'version': '1.0.0',
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
  'resources': ['catalog', 'meta'],
  'catalogs': <Object?>[],
});

/// v2's episode of a bridge title, with the IMDb id it came with.
const _episode = StremioStreamRequest(
  type: 'other',
  contentId: 'qrs:show',
  videoId: 'qrs:s1e1',
  season: 1,
  episode: 1,
  imdbId: 'tt6468322',
  title: 'Money Heist',
  year: 2017,
);

/// v2's bridge title known by the add-on's own id alone.
const _vvaan = StremioStreamRequest(
  type: 'other',
  contentId: 'qrs:vvaan',
  title: 'The Vvaan',
  year: 2026,
);

/// A direct link at [url].
Map<String, Object?> _direct(String url) => {'url': url};

/// A link that only opens elsewhere, and one to a trailer.
const _donate = {'externalUrl': 'https://donate.invalid/'};
const _trailer = {'ytId': 'abcdefghijk'};

/// The addresses of [requests].
List<String> _urls(Iterable<ExtensionHttpRequest> requests) => [
  for (final request in requests) '${request.url}',
];

void main() {
  group('who is asked', () {
    test('the enabled add-ons that serve streams, in their order: a '
        'catalog-only add-on is never asked, nor one switched off or with no '
        'manifest', () async {
      final s = _Rig(laneLimit: 4);
      final catalogs = rigAddonAt(
        'catalogs.invalid',
        resources: const ['catalog', 'meta'],
        idPrefixes: const [],
      );
      final first = _streamAddon('first.invalid');
      final off = _streamAddon('off.invalid');
      final bare = _streamAddon('bare.invalid');
      final second = _streamAddon('second.invalid');
      s.runtime.setAddons([
        addonOf(catalogs),
        addonOf(first),
        addonOf(off, enabled: false),
        bareAddonOf(bare),
        addonOf(second),
      ]);
      for (final addon in [catalogs, first, off, bare, second]) {
        s.http.json(
          addon.resource('stream', 'movie', 'tt1'),
          _answer([_link(addon.manifest['name']! as String)]),
        );
      }

      final scope = CallScope();
      final events = await s.streams(_tt1, scope: scope).toList();

      expect(events.last.statuses.map((status) => status.addon), [
        first.id,
        second.id,
      ]);
      expect(s.http.requests.map((q) => q.url.host), [
        'first.invalid',
        'second.invalid',
      ]);
      // The caller's scope keeps nothing of a fan-out that is over.
      expect(scope.debugChildCount, 0);
    });

    test('only narrows them; with forceRefresh it asks past their kept '
        'answers', () async {
      final s = _Rig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final b = _streamAddon('b.invalid');
      s.register([a, b]);
      s.http.json(a.resource('stream', 'movie', 'tt1'), _answer([_link('a')]));
      s.http.json(b.resource('stream', 'movie', 'tt1'), _answer([_link('b')]));
      await s.streams(_tt1).toList();
      expect(s.http.requests, hasLength(2));

      final kept = await s.streams(_tt1, only: {b.id}).toList();
      expect(kept.last.statuses.map((status) => status.addon), [b.id]);
      expect(_names(kept.last.streams), ['b']);
      expect(s.http.requests, hasLength(2), reason: 'kept: nothing is sent');

      final fresh = await s
          .streams(_tt1, only: {b.id}, forceRefresh: true)
          .toList();
      expect(fresh.last.statuses.map((status) => status.addon), [b.id]);
      expect(_names(fresh.last.streams), ['b']);
      expect(s.http.requests.map((q) => q.url.host), [
        'a.invalid',
        'b.invalid',
        'b.invalid',
      ]);
    });
  });

  group('the events', () {
    test('N + 2 in order: every status pending first, one as each add-on '
        'finishes, then the last; the statuses by add-on, in their order, '
        'two of one name apart', () {
      fakeAsync((async) {
        final s = _Rig(laneLimit: 4, clock: async.getClock(DateTime(2026)));
        final a = _streamAddon('a.invalid', name: 'Same');
        final b = _streamAddon('b.invalid', name: 'Same');
        final c = _streamAddon('c.invalid', name: 'Other');
        s.register([a, b, c]);
        s.http.json(
          a.resource('stream', 'movie', 'tt1'),
          _answer([_link('a')]),
          delay: const Duration(seconds: 3),
        );
        s.http.json(
          b.resource('stream', 'movie', 'tt1'),
          _answer([_link('b')]),
          delay: const Duration(seconds: 1),
        );
        s.http.json(
          c.resource('stream', 'movie', 'tt1'),
          _answer([]),
          delay: const Duration(seconds: 2),
        );

        final e = _Events(s.streams(_tt1));
        async.elapse(const Duration(seconds: 3));

        expect(e.closed, isTrue);
        expect(e.events.map(_line), [
          'loading 0/3: stremio:a.invalid pending, stremio:b.invalid pending, '
              'stremio:c.invalid pending |',
          'loading 1/3: stremio:a.invalid pending, stremio:b.invalid links 1, '
              'stremio:c.invalid pending | b',
          'loading 2/3: stremio:a.invalid pending, stremio:b.invalid links 1, '
              'stremio:c.invalid empty | b',
          'loading 3/3: stremio:a.invalid links 1, stremio:b.invalid links 1, '
              'stremio:c.invalid empty | b a',
          'done 3/3: stremio:a.invalid links 1, stremio:b.invalid links 1, '
              'stremio:c.invalid empty | b a',
        ]);
        expect(e.last.statuses.map((status) => status.addonName), [
          'Same',
          'Same',
          'Other',
        ]);
        expect(e.events.map((p) => p.progress), [0, 1 / 3, 2 / 3, 1, 1]);
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('every event names the ids the add-ons are asked by, with the IMDb '
        'id once the lookup has found it', () async {
      final s = _Rig(laneLimit: 4);
      s.register([_streamAddon('a.invalid')]);
      s.http.json(imdbSearch('movie', 'Found Here'), {
        'metas': [
          {'id': 'tt0000123', 'type': 'movie', 'name': 'Found Here'},
        ],
      });

      final known = await s.streams(_tt1AndTmdb).toList();
      expect(
        {for (final event in known) event.ids.join(', ')},
        {'tt1, tmdb:5'},
      );

      final looked = await s
          .streams(
            const StremioStreamRequest(
              type: 'movie',
              contentId: 'qrs:x',
              title: 'Found Here',
            ),
          )
          .toList();
      expect(looked.first.ids, ['qrs:x']);
      expect(looked.last.ids, ['tt0000123', 'qrs:x']);
    });

    test('no add-on that serves streams: one event, noStreamAddons, and the '
        'stream closes, asking nothing', () async {
      final s = _Rig();
      s.register([
        rigAddonAt('catalogs.invalid', resources: const ['catalog', 'meta']),
      ]);

      final events = await s.streams(_tt1).toList();

      expect(events, hasLength(1));
      expect(events.single.gap, StremioStreamsGap.noStreamAddons);
      expect(events.single.isLoading, isFalse);
      expect(events.single.totalCount, 0);
      expect(events.single.statuses, isEmpty);
      expect(events.single.streams, isEmpty);
      expect(s.http.requests, isEmpty);
      expect(s.scheduler.calls, isEmpty);
    });

    test('no id to ask by, and no IMDb lookup to find one: one event, '
        'noIdCandidates, and the stream closes, asking nothing', () async {
      final s = _Rig();
      s.register([_streamAddon('a.invalid')]);

      final events = await s
          .streams(const StremioStreamRequest(type: 'movie', contentId: ''))
          .toList();

      expect(events, hasLength(1));
      expect(events.single.gap, StremioStreamsGap.noIdCandidates);
      expect(events.single.isLoading, isFalse);
      expect(s.http.requests, isEmpty);
      expect(s.scheduler.calls, isEmpty);
    });

    test('no id even after the IMDb lookup: the first snapshot, then a last '
        'one with noIdCandidates, no add-on asked', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      s.http.json(imdbSearch('movie', 'Nothing Here'), {'metas': <Object?>[]});

      final events = await s
          .streams(
            const StremioStreamRequest(
              type: 'movie',
              contentId: '',
              title: 'Nothing Here',
            ),
          )
          .toList();

      expect(events.map(_line), [
        'loading 0/1: stremio:a.invalid pending |',
        'done 0/1 noIdCandidates: stremio:a.invalid pending |',
      ]);
      expect(_urls(s.http.requests), [
        '${imdbSearch('movie', 'Nothing Here')}',
        '${imdbSearch('series', 'Nothing Here')}',
      ]);
    });

    test('every add-on asked and none gave a link: the last event has '
        'noLinks', () async {
      final s = _Rig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final b = _streamAddon('b.invalid');
      s.register([a, b]);
      // a answers 404, nothing there; b answers an empty list.
      s.http.json(b.resource('stream', 'movie', 'tt1'), _answer([]));

      final events = await s.streams(_tt1).toList();

      expect(events, hasLength(4));
      expect(
        _line(events.last),
        'done 2/2 noLinks: stremio:a.invalid empty, stremio:b.invalid empty |',
      );
    });
  });

  group("each add-on's walk", () {
    test(
      "is one call on the http lane, at the priority asked, in 55 s, with "
      'no exclusive key; its requests are stream requests a person waits '
      "on unless in the background, filed under the add-on's label",
      () async {
        final s = _Rig(laneLimit: 4);
        final a = _streamAddon('a.invalid');
        s.register([a]);
        s.http.json(
          a.resource('stream', 'movie', 'tt1'),
          _answer([_link('a')]),
        );
        s.http.json(
          a.resource('stream', 'movie', 'tt2'),
          _answer([_link('b')]),
        );

        await s.streams(_tt1).toList();
        await s
            .streams(
              const StremioStreamRequest(type: 'movie', contentId: 'tt2'),
              priority: CallPriority.background,
            )
            .toList();

        expect(
          s.scheduler.calls.map(
            (call) => (
              call.extension,
              call.lane,
              call.priority,
              call.timeout,
              call.exclusiveKey,
            ),
          ),
          [
            (
              a.id,
              ExtensionLane.http,
              CallPriority.sources,
              const Duration(seconds: 55),
              null,
            ),
            (
              a.id,
              ExtensionLane.http,
              CallPriority.background,
              const Duration(seconds: 55),
              null,
            ),
          ],
        );
        expect(
          s.http.requests.map(
            (q) => (
              q.personWaiting,
              q.checkSource,
              q.timeout,
              q.headers['Accept'],
            ),
          ),
          [
            (
              true,
              'stremio:a.invalid',
              const Duration(seconds: 45),
              'application/json',
            ),
            (
              false,
              'stremio:a.invalid',
              const Duration(seconds: 45),
              'application/json',
            ),
          ],
        );
      },
    );

    test('asked ahead of time, an add-on behind a check has nothing, and a '
        'person who asks after that asks it again', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      // A site whose check opens for a person alone.
      s.http.route(
        a.resource('stream', 'movie', 'tt1'),
        (request) => request.personWaiting
            ? FakeStremioAnswer.json(_answer([_link('found')]))
            : FakeStremioAnswer.text(
                '<title>Just a moment...</title>',
                status: 403,
                headers: const {
                  'cf-mitigated': ['challenge'],
                  'content-type': ['text/html'],
                  'server': ['cloudflare'],
                },
              ),
      );

      final ahead = await s
          .streams(_tt1, priority: CallPriority.background)
          .toList();
      expect(ahead.last.streams, isEmpty);

      final asked = await s.streams(_tt1).toList();
      expect([for (final link in asked.last.streams) link.name], ['found']);
    });

    test('a healthy add-on costs one request (v2)', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final light = _v2StreamAddon('light');
        s.register([light]);
        s.http.json(
          light.resource('stream', 'series', 'kitsu:40724:1:3'),
          _answer([
            _link('direct link', url: 'https://files.invalid/video.mp4'),
          ]),
        );

        final e = _Events(s.streams(_kitsuEpisode));
        async.flushMicrotasks();

        expect(e.closed, isTrue);
        expect(
          s.http.requests,
          hasLength(1),
          reason:
              'the first id by the first type wins at once: no alias is '
              'asked of a healthy add-on',
        );
        expect(e.last.streams, hasLength(1));
        expect(e.last.statuses.single.outcome, StremioQueryOutcome.links);
        expect(e.last.gap, isNull);
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('a slow scrape, 22 s, lands within the defaults (v2)', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final qrs = _v2StreamAddon('qrs');
        s.register([qrs]);
        s.http.json(
          qrs.resource('stream', 'series', 'kitsu:40724:1:3'),
          _answer([
            _link('MovieUrn 1080p', url: 'https://files.invalid/mugen.mp4'),
          ]),
          delay: const Duration(seconds: 22),
        );

        final e = _Events(s.streams(_kitsuEpisode));
        async.elapse(const Duration(seconds: 21, milliseconds: 999));
        expect(e.closed, isFalse);
        async.elapse(const Duration(milliseconds: 1));

        expect(e.closed, isTrue);
        expect(s.http.requests, hasLength(1));
        expect(e.last.streams, hasLength(1));
        expect(e.last.statuses.single.outcome, StremioQueryOutcome.links);
        expect(e.last.gap, isNull);
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('a hanging add-on stops at its budget, not after its chain: at most '
        '4 requests, each given 45 s or what is left of 55 s, and it ends '
        'failed at 55 s, its last request cancelled (v2)', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final hang = _v2StreamAddon('hang');
        s.register([hang]);
        // The whole chain, 4 ids by 3 types, held.
        _holdAll(s.http, hang, _kitsuEpisode, const [
          'series',
          'tv',
          'show',
        ], Completer<FakeStremioAnswer>());

        final e = _Events(s.streams(_kitsuEpisode));
        async.elapse(const Duration(seconds: 54, milliseconds: 999));
        expect(e.closed, isFalse);
        async.elapse(const Duration(milliseconds: 1));

        expect(e.closed, isTrue);
        expect(s.http.requests.length, lessThanOrEqualTo(4));
        expect(s.http.requests.map((q) => q.timeout), [
          const Duration(seconds: 45),
          const Duration(seconds: 10),
        ]);
        final status = e.last.statuses.single;
        expect(status.outcome, StremioQueryOutcome.failed);
        expect(status.failure, _timedOutAfter(55));
        expect(status.failure!.extension, hang.id);
        expect(s.http.sent.last.cancelledWhileHeld, isTrue);
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('every add-on is asked, and the fast ones are not held up by the '
        'slow one (v2)', () {
      fakeAsync((async) {
        // A low device's lane: four slots.
        final s = _Rig(laneLimit: 4, clock: async.getClock(DateTime(2026)));
        final addons = [
          for (final label in ['slow', 'fast', 'also']) _v2StreamAddon(label),
        ];
        s.register(addons);
        for (final addon in addons) {
          final label = addon.manifest['name']! as String;
          s.http.json(
            addon.resource('stream', 'series', 'kitsu:40724:1:3'),
            _answer([_link(label)]),
            delay: label == 'slow'
                ? const Duration(milliseconds: 400)
                : Duration.zero,
          );
        }

        final e = _Events(s.streams(_kitsuEpisode));
        async.elapse(const Duration(milliseconds: 400));

        expect(e.closed, isTrue);
        expect(s.http.requests.map((q) => q.url.host).toSet(), {
          'slow.invalid',
          'fast.invalid',
          'also.invalid',
        });
        expect(e.last.streams, hasLength(3));
        expect(
          e.last.statuses.where(
            (status) => status.outcome == StremioQueryOutcome.links,
          ),
          hasLength(3),
        );
        final firstWithLinks = e.events.indexWhere((p) => p.streams.isNotEmpty);
        expect(firstWithLinks, greaterThanOrEqualTo(0));
        expect(
          e.events[firstWithLinks].completedCount,
          lessThan(3),
          reason: 'links come before every add-on has finished',
        );
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('an id the add-on does not take is skipped; the first id with links '
        'ends the walk; an add-on with no type for the title asks '
        'nothing', () async {
      final s = _Rig(laneLimit: 4);
      final ttOnly = _streamAddon('tt.invalid', idPrefixes: const ['tt']);
      final any = _streamAddon('any.invalid');
      final shows = _streamAddon('shows.invalid', types: const ['series']);
      s.register([ttOnly, any, shows]);
      // An opaque film: tt9, tmdb:3, then qrs:x.
      const request = StremioStreamRequest(
        type: 'movie',
        contentId: 'qrs:x',
        imdbId: 'tt9',
        tmdbId: 3,
      );
      s.http.json(
        any.resource('stream', 'movie', 'tmdb:3'),
        _answer([_link('any')]),
      );

      final events = await s.streams(request).toList();

      expect(
        _line(events.last),
        'done 3/3: stremio:tt.invalid empty, stremio:any.invalid links 1, '
        'stremio:shows.invalid unsupported | any',
      );
      expect(_urls(s.http.requests), [
        '${ttOnly.resource('stream', 'movie', 'tt9')}',
        '${any.resource('stream', 'movie', 'tt9')}',
        '${any.resource('stream', 'movie', 'tmdb:3')}',
      ]);
    });

    test('an add-on that takes none of the ids was never asked: that is no '
        'failure, and not an empty answer', () async {
      final s = _Rig(laneLimit: 4);
      final kitsu = _streamAddon('kitsu.invalid', idPrefixes: const ['kitsu:']);
      final ttOnly = _streamAddon('tt.invalid', idPrefixes: const ['tt']);
      s.register([kitsu, ttOnly]);
      s.http.json(ttOnly.resource('stream', 'movie', 'tt1'), _answer(const []));

      final last = (await s.streams(_tt1AndTmdb).toList()).last;

      expect(
        _line(last),
        'done 2/2 noLinks: stremio:kitsu.invalid unsupported, '
        'stremio:tt.invalid empty |',
      );
      expect(last.statuses.first.failure, isNull);
      expect(s.http.requests, hasLength(1));
    });

    test('the first type is asked alone, and a failure there ends the id with '
        'no other type asked of the host; when it answers none, the others '
        'race, and when they too answer none with a failure, that failure '
        'ends the id; links after a failure are links, and a walk that only '
        'failed is failed with its last failure', () async {
      final s = _Rig(laneLimit: 4);
      final down = _v2StreamAddon('down');
      final later = _v2StreamAddon('later');
      s.register([down, later]);
      // A show by its IMDb and TMDB ids: tt1, then tmdb:7.
      const request = StremioStreamRequest(
        type: 'series',
        contentId: 'tt1',
        tmdbId: 7,
      );
      s.http.json(down.resource('stream', 'series', 'tt1'), {}, status: 500);
      s.http.json(down.resource('stream', 'series', 'tmdb:7'), {}, status: 502);
      s.http.json(later.resource('stream', 'series', 'tt1'), _answer([]));
      s.http.json(later.resource('stream', 'tv', 'tt1'), _answer([]));
      s.http.json(later.resource('stream', 'show', 'tt1'), {}, status: 500);
      s.http.json(
        later.resource('stream', 'series', 'tmdb:7'),
        _answer([_link('later')]),
      );

      final events = await s.streams(request).toList();

      expect(
        _line(events.last),
        'done 2/2: stremio:down.invalid failed (error), '
        'stremio:later.invalid links 1 | later',
      );
      expect(
        events.last.statuses.first.failure,
        failedWith('HTTP 502 from down.invalid'),
      );
      expect(
        [for (final q in s.http.requests) q.url.path]
            .where((path) => path.contains('/tv/') || path.contains('/show/')),
        ['/stream/tv/tt1.json', '/stream/show/tt1.json'],
        reason: 'only later was raced, and only for tt1',
      );
    });

    test('when the first type answers none, the other types race: the first '
        'to answer some wins, and the others are cancelled once it has', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final shows = _v2StreamAddon('shows');
        s.register([shows]);
        const request = StremioStreamRequest(type: 'series', contentId: 'tt1');
        s.http.json(shows.resource('stream', 'series', 'tt1'), _answer([]));
        final never = Completer<FakeStremioAnswer>();
        s.http.route(
          shows.resource('stream', 'tv', 'tt1'),
          (_) => never.future,
        );
        s.http.json(
          shows.resource('stream', 'show', 'tt1'),
          _answer([_link('won')]),
          delay: const Duration(seconds: 2),
        );

        final e = _Events(s.streams(request));
        async.elapse(const Duration(seconds: 1));
        expect(
          [for (final q in s.http.requests) q.url.path],
          [
            '/stream/series/tt1.json',
            '/stream/tv/tt1.json',
            '/stream/show/tt1.json',
          ],
        );
        final loser = s.http.sentTo(shows.resource('stream', 'tv', 'tt1'));
        expect(loser.single.cancelledWhileHeld, isFalse);
        async.elapse(const Duration(seconds: 1));

        expect(e.closed, isTrue);
        expect(_names(e.last.streams), ['won']);
        expect(e.last.statuses.single.outcome, StremioQueryOutcome.links);
        expect(loser.single.cancelledWhileHeld, isTrue);
        expect(s.http.requests, hasLength(3));
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('the racers are given what is left of the budget, not the first '
        "type's time", () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final shows = _v2StreamAddon('shows');
        s.register([shows]);
        const request = StremioStreamRequest(type: 'series', contentId: 'tt1');
        s.http.json(
          shows.resource('stream', 'series', 'tt1'),
          _answer([]),
          delay: const Duration(seconds: 20),
        );
        final never = Completer<FakeStremioAnswer>();
        for (final type in ['tv', 'show']) {
          s.http.route(
            shows.resource('stream', type, 'tt1'),
            (_) => never.future,
          );
        }

        final e = _Events(s.streams(request));
        async.elapse(const Duration(seconds: 20));
        expect(s.http.requests.map((q) => q.timeout), [
          const Duration(seconds: 45),
          const Duration(seconds: 35),
          const Duration(seconds: 35),
        ]);
        async.elapse(const Duration(seconds: 35));

        expect(e.closed, isTrue);
        expect(e.last.statuses.single.failure, _timedOutAfter(55));
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('when the racers answer none and fail, the last of their failures '
        'ends the id', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final shows = _v2StreamAddon('shows');
        s.register([shows]);
        const request = StremioStreamRequest(type: 'series', contentId: 'tt1');
        s.http.json(shows.resource('stream', 'series', 'tt1'), _answer([]));
        s.http.json(
          shows.resource('stream', 'tv', 'tt1'),
          {},
          status: 500,
          delay: const Duration(seconds: 1),
        );
        s.http.json(
          shows.resource('stream', 'show', 'tt1'),
          {},
          status: 502,
          delay: const Duration(seconds: 2),
        );

        final e = _Events(s.streams(request));
        async.elapse(const Duration(seconds: 2));

        expect(e.closed, isTrue);
        expect(
          e.last.statuses.single.failure,
          failedWith('HTTP 502 from shows.invalid'),
        );
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('after a walk ends, every request it stopped waiting on saw its '
        'scope cancelled', () {
      fakeAsync((async) {
        final s = _Rig(laneLimit: 4, clock: async.getClock(DateTime(2026)));
        // A loser held behind a winner; and a walk that runs out of budget
        // on held requests, the first ended by its own 45 s, the second
        // still waiting when the budget ends.
        final shows = _v2StreamAddon('shows');
        final hang = _v2StreamAddon('hang');
        s.register([shows, hang]);
        const request = StremioStreamRequest(
          type: 'series',
          contentId: 'tt1',
          tmdbId: 7,
        );
        final never = Completer<FakeStremioAnswer>();
        s.http.json(shows.resource('stream', 'series', 'tt1'), _answer([]));
        s.http.route(
          shows.resource('stream', 'tv', 'tt1'),
          (_) => never.future,
        );
        s.http.json(
          shows.resource('stream', 'show', 'tt1'),
          _answer([_link('won')]),
        );
        _holdAll(s.http, hang, request, const ['series'], never);

        final e = _Events(s.streams(request));
        async.elapse(const Duration(seconds: 55));

        expect(e.closed, isTrue);
        expect(s.http.sent, hasLength(5));
        for (final one in s.http.sent) {
          expect(
            one.answered || one.cancelledWhileHeld,
            isTrue,
            reason: '${one.request.url}',
          );
        }
        expect(
          [
            for (final one in s.http.sent)
              if (one.cancelledWhileHeld)
                '${one.request.url.host} '
                    '${Uri.decodeComponent(one.request.url.path)}',
          ],
          [
            'hang.invalid /stream/series/tt1.json',
            'shows.invalid /stream/tv/tt1.json',
            'hang.invalid /stream/series/tmdb:7.json',
          ],
        );
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('once the walk\'s clock says its budget is spent, it asks nothing '
        'more, and ends timed out', () {
      fakeAsync((async) {
        var jump = Duration.zero;
        final s = _Rig(
          clock: Clock(() => DateTime(2026).add(async.elapsed + jump)),
        );
        final a = _streamAddon('a.invalid');
        s.register([a]);
        s.http.json(
          a.resource('stream', 'movie', 'tt1'),
          _answer([]),
          delay: const Duration(seconds: 2),
        );

        final e = _Events(s.streams(_tt1AndTmdb));
        async.elapse(const Duration(seconds: 1));
        // The clock jumps past the budget, while the first request waits.
        jump = const Duration(minutes: 1);
        async.elapse(const Duration(seconds: 1));

        expect(e.closed, isTrue);
        expect(_urls(s.http.requests), [
          '${a.resource('stream', 'movie', 'tt1')}',
        ]);
        expect(e.last.statuses.single.failure, _timedOutAfter(55));
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test("an add-on whose stored address won't parse fails its walk as its "
        'own, typed, sending nothing, and logs it once, by label, though each '
        'of its ids fails; the others still answer', () async {
      final s = _Rig(laneLimit: 4);
      const url = 'https://broken.invalid:port/manifest.json';
      final broken = StremioAddon(
        id: ExtensionIds.stremio(url),
        manifestUrl: url,
        manifest: StremioManifest.parse(
          _streamAddon('broken.invalid').manifest,
        ),
      );
      final fine = _streamAddon('fine.invalid');
      s.runtime.setAddons([broken, addonOf(fine)]);
      s.http.json(
        fine.resource('stream', 'movie', 'tt1'),
        _answer([_link('fine')]),
      );

      final events = await s.streams(_tt1AndTmdb).toList();

      final status = events.last.statuses.first;
      expect(status.addon, broken.id);
      expect(status.outcome, StremioQueryOutcome.failed);
      expect(
        status.failure,
        failedWith("the add-on's address could not be read"),
      );
      expect(status.failure!.extension, broken.id);
      expect(_names(events.last.streams), ['fine']);
      expect(s.http.requests.map((q) => q.url.host), ['fine.invalid']);
      // Both its ids failed at the address: one warning, with no address.
      expect(s.log.warnings, [
        '${broken.id.label}: stream failed (its address could not be read)',
      ]);
      expect(s.log.warnings.single, isNot(contains('manifest.json')));
    });
  });

  group('a log that throws', () {
    test("does no harm: the walk of an address that won't parse still fails "
        'as its own, typed', () async {
      final s = _Rig();
      const url = 'https://broken.invalid:port/manifest.json';
      s.runtime.setAddons([
        StremioAddon(
          id: ExtensionIds.stremio(url),
          manifestUrl: url,
          manifest: StremioManifest.parse(
            _streamAddon('broken.invalid').manifest,
          ),
        ),
      ]);
      final resolver = StremioStreamResolver(
        scheduler: s.scheduler,
        fetcher: s.r.rig.fetcher.real,
        enabledAddons: () => s.runtime.enabledAddons,
        resolveImdbId: s.runtime.resolveImdbId,
        isClosed: () => false,
        log: (line, {warning = false}) => throw StateError('the log is down'),
      );

      final events = await resolver.streams(_tt1, scope: CallScope()).toList();

      expect(
        events.last.statuses.single.failure,
        failedWith("the add-on's address could not be read"),
      );
    });
  });

  group('a dead or slow add-on on a one-slot lane (Review Focus 1)', () {
    test("a dead add-on, then two healthy ones: the healthy ones' links come, "
        'and the dead one ends failed at its budget, 55 s', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final dead = _streamAddon('dead.invalid');
        final one = _streamAddon('one.invalid');
        final two = _streamAddon('two.invalid');
        s.register([dead, one, two]);
        _holdAll(s.http, dead, _tt1AndTmdb, const [
          'movie',
        ], Completer<FakeStremioAnswer>());
        s.http.json(
          one.resource('stream', 'movie', 'tt1'),
          _answer([_link('one')]),
        );
        s.http.json(
          two.resource('stream', 'movie', 'tt1'),
          _answer([_link('two')]),
        );

        final e = _Events(s.streams(_tt1AndTmdb));
        async.elapse(const Duration(seconds: 54, milliseconds: 999));
        expect(e.events, hasLength(1));
        expect(s.http.requests.map((q) => q.url.host), [
          'dead.invalid',
          'dead.invalid',
        ]);
        async.elapse(const Duration(milliseconds: 1));

        expect(e.closed, isTrue);
        expect(e.events.map(_line), [
          'loading 0/3: stremio:dead.invalid pending, stremio:one.invalid '
              'pending, stremio:two.invalid pending |',
          'loading 1/3: stremio:dead.invalid failed (timeout), '
              'stremio:one.invalid pending, stremio:two.invalid pending |',
          'loading 2/3: stremio:dead.invalid failed (timeout), '
              'stremio:one.invalid links 1, stremio:two.invalid pending | one',
          'loading 3/3: stremio:dead.invalid failed (timeout), '
              'stremio:one.invalid links 1, stremio:two.invalid links 1 | '
              'one two',
          'done 3/3: stremio:dead.invalid failed (timeout), '
              'stremio:one.invalid links 1, stremio:two.invalid links 1 | '
              'one two',
        ]);
        expect(e.last.statuses.first.failure, _timedOutAfter(55));
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test("a new title's streams, after the first's scope is cancelled, start "
        "their first request at once, and the dead add-on's held request saw "
        'its scope cancelled', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final dead = _streamAddon('dead.invalid');
        final healthy = _streamAddon('healthy.invalid');
        s.register([dead, healthy]);
        final never = Completer<FakeStremioAnswer>();
        for (final id in ['tt1', 'tt2']) {
          s.http.route(
            dead.resource('stream', 'movie', id),
            (_) => never.future,
          );
          s.http.json(
            healthy.resource('stream', 'movie', id),
            _answer([_link(id)]),
          );
        }

        final first = CallScope();
        final old = _Events(s.streams(_tt1, scope: first));
        async.elapse(const Duration(seconds: 5));
        expect(_urls(s.http.requests), [
          '${dead.resource('stream', 'movie', 'tt1')}',
        ]);

        first.cancel();
        final next = _Events(
          s.streams(
            const StremioStreamRequest(type: 'movie', contentId: 'tt2'),
          ),
        );
        async.flushMicrotasks();

        expect(_urls(s.http.requests), [
          '${dead.resource('stream', 'movie', 'tt1')}',
          '${dead.resource('stream', 'movie', 'tt2')}',
        ], reason: 'at once: no time has passed');
        expect(
          s.http
              .sentTo(dead.resource('stream', 'movie', 'tt1'))
              .single
              .cancelledWhileHeld,
          isTrue,
        );
        expect(old.closed, isTrue);
        expect(old.events, hasLength(1));
        expect(next.events, hasLength(1));
        s.closeIn(async);
      });
    });
  });

  group('the dedupe and the ranking', () {
    test('equal links from two installs of one add-on fold: the second gives '
        'only duplicates, and ends empty; an equal link from another add-on '
        'stays', () async {
      // One slot: the add-ons answer in their order.
      final s = _Rig();
      final manifest = _streamAddon('same.invalid').manifest;
      final a = RigAddon('https://same.invalid/a/manifest.json', manifest);
      final b = RigAddon('https://same.invalid/b/manifest.json', manifest);
      final other = _streamAddon('other.invalid');
      s.register([a, b, other]);
      for (final addon in [a, b, other]) {
        s.http.json(
          addon.resource('stream', 'movie', 'tt1'),
          _answer([_link('x'), _link('y')]),
        );
      }

      final events = await s.streams(_tt1).toList();

      expect(
        _line(events.last),
        'done 3/3: stremio:same.invalid links 2, stremio:same.invalid empty, '
        'stremio:other.invalid links 2 | x y x y',
      );
      expect(events.last.statuses.map((status) => status.addon), [
        a.id,
        b.id,
        other.id,
      ]);
      // Ranked by score, then by name: other.invalid's first.
      expect(events.last.streams.map((stream) => stream.addon), [
        other.id,
        other.id,
        a.id,
        a.id,
      ]);
    });

    test('each snapshot is ranked as rankStremioStreams ranks the links so '
        'far, with the title and the year', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid', name: 'Alpha');
      final b = _streamAddon('b.invalid', name: 'Beta');
      s.register([a, b]);
      final aBody = _answer([
        _link('Glass Onion 720p'),
        _link('Glass Onion CAM'),
      ]);
      final bBody = _answer([
        _link('Knives Out 2160p'),
        _link('Glass Onion 2160p'),
      ]);
      s.http.json(a.resource('stream', 'movie', 'tt1'), aBody);
      s.http.json(b.resource('stream', 'movie', 'tt1'), bBody);
      const request = StremioStreamRequest(
        type: 'movie',
        contentId: 'tt1',
        title: 'Glass Onion',
        year: 2022,
      );

      final events = await s.streams(request).toList();

      final fromA = stremioStreamsParser(
        a.id,
        'Alpha',
        manifestId: 'invalid.rig.a',
      )(aBody)!;
      final fromB = stremioStreamsParser(
        b.id,
        'Beta',
        manifestId: 'invalid.rig.b',
      )(bBody)!;
      List<String?> ranked(List<StremioStream> all) =>
          _names(rankStremioStreams(all, title: 'Glass Onion', year: 2022));
      expect(_names(events[1].streams), ranked(fromA));
      expect(_names(events[2].streams), ranked([...fromA, ...fromB]));
      expect(_names(events.last.streams), [
        'Glass Onion 2160p',
        'Glass Onion 720p',
        'Glass Onion CAM',
        'Knives Out 2160p',
      ]);
    });

    test('the sources sheet opens on a link to the film asked for (v2)', () async {
      final s = _Rig();
      const bridge = RigAddon('https://qrsverse.invalid/manifest.json', {
        'id': 'qrsverse',
        'name': 'QRSVerse Bridge',
        'version': '1.0.0',
        'types': ['movie'],
        'resources': ['stream'],
      });
      s.register([bridge]);
      // v2's four links, as QRSVerse sent them for The Vvaan (2026).
      s.http.json(
        bridge.resource('stream', 'movie', 'tt34498564'),
        _answer([
          _link(
            'The Twilight Saga: Breaking Dawn - Part 2\nFourKHDPod - 2160p',
            url: 'https://files.invalid/v',
            title:
                'PodCloud [QSL Server] BLURAY DOLBYVISION HDR HEVC DDP5 ATMOS '
                'X265 [32.97 GB]',
          ),
          _link(
            'The Younger Generation (1929) Dual Audio {Hindi-English} BluRay '
            '720p [850MB] | 1080p [1.5GB] x264\nLyraMovies - 1080p',
            url: 'https://files.invalid/v',
            title:
                'Q-Cloud[QSL Server] The.Younger.Generation.(1929).BluRay.'
                '1080p.x264.Hindi.Eng.AAC.2.0.1LyraMovies.tw.mkv[1.5 GB]',
          ),
          _link(
            'The Vvaan (2026) V2 HQ-HDTC Hindi (LiNE) 1080p 720p & 480p '
            '[x264/HEVC] | Full Movie\nHDpod4u',
            url: 'https://files.invalid/v',
            title: 'PodCloud [QSL Server] HEVC [1.2 GB] 1080p',
          ),
          _link(
            'Vvan - Force of the Forrest\nTurretTvProvider - 720p',
            url: 'https://files.invalid/v',
            title: 'Turret TV (Use VLC) - Hindi',
          ),
        ]),
      );

      final events = await s
          .streams(
            const StremioStreamRequest(
              type: 'movie',
              contentId: 'tt34498564',
              imdbId: 'tt34498564',
              title: 'The Vvaan: Force of the Forrest',
              year: 2026,
            ),
          )
          .toList();

      expect(events.last.streams.first.name, startsWith('The Vvaan (2026)'));
      expect(events.last.streams, hasLength(4));
    });
  });

  group('the IMDb lookup', () {
    test('an empty qrs: answer still yields links through the looked-up tt '
        'id (v2)', () async {
      final s = _Rig();
      const bridge = RigAddon('https://qrs.invalid/manifest.json', {
        'id': 'qrs',
        'name': 'QRSVerse Bridge',
        'version': '1',
        'types': ['movie', 'series', 'other'],
        'resources': [
          {
            'name': 'stream',
            'types': ['movie', 'series', 'other'],
          },
        ],
      });
      s.register([bridge]);
      const title = 'Demon Slayer: Kimetsu no Yaiba -To the Hashira Training';
      s.http.json(imdbSearch('movie', title), {
        'metas': [
          {'id': 'tt30395619', 'type': 'movie', 'name': title},
        ],
      });
      for (final type in ['other', 'movie', 'series']) {
        s.http.json(bridge.resource('stream', type, _qrs), _answer([]));
        s.http.json(
          bridge.resource('stream', type, 'tt30395619'),
          _answer([
            _link('TurretTv 1080p', url: 'https://cdn.invalid/hashira.mp4'),
          ]),
        );
      }

      final events = await s
          .streams(
            const StremioStreamRequest(
              type: 'other',
              contentId: _qrs,
              title: title,
            ),
          )
          .toList();

      expect(events.last.streams, hasLength(1));
      expect(events.last.statuses.single.outcome, StremioQueryOutcome.links);
      expect(
        s.http.requests.any((q) => q.url.path.contains('tt30395619')),
        isTrue,
      );
    });

    test('it comes after the first snapshot, at the priority asked, and at '
        '12 s it gives up and the walks go on', () {
      fakeAsync((async) {
        final s = _Rig(clock: async.getClock(DateTime(2026)));
        final a = _streamAddon('a.invalid');
        s.register([a]);
        s.http.hold(imdbSearch('movie', 'Slow Title'));
        s.http.json(
          a.resource('stream', 'movie', 'qrs:x'),
          _answer([_link('a')]),
        );

        final e = _Events(
          s.streams(
            const StremioStreamRequest(
              type: 'movie',
              contentId: 'qrs:x',
              title: 'Slow Title',
            ),
            priority: CallPriority.onScreen,
          ),
        );
        async.flushMicrotasks();
        expect(e.events.map(_line), [
          'loading 0/1: stremio:a.invalid pending |',
        ]);
        expect(_urls(s.http.requests), [
          '${imdbSearch('movie', 'Slow Title')}',
        ]);
        expect(s.scheduler.calls.single.priority, CallPriority.onScreen);
        async.elapse(const Duration(seconds: 11, milliseconds: 999));
        expect(s.http.requests, hasLength(1));
        async.elapse(const Duration(milliseconds: 1));

        expect(_urls(s.http.requests), [
          '${imdbSearch('movie', 'Slow Title')}',
          '${a.resource('stream', 'movie', 'qrs:x')}',
        ]);
        expect(s.http.sent.first.cancelledWhileHeld, isTrue);
        expect(e.closed, isTrue);
        expect(_names(e.last.streams), ['a']);
        expect(async.pendingTimers, isEmpty);
        s.closeIn(async);
      });
    });

    test('an id it finds is the one every walk asks first', () async {
      final s = _Rig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final b = _streamAddon('b.invalid');
      s.register([a, b]);
      s.http.json(imdbSearch('movie', 'Found'), {
        'metas': [
          {'id': 'tt5000005', 'type': 'movie', 'name': 'Found'},
        ],
      });
      for (final addon in [a, b]) {
        s.http.json(
          addon.resource('stream', 'movie', 'tt5000005'),
          _answer([_link(addon.manifest['name']! as String)]),
        );
      }

      final events = await s
          .streams(
            const StremioStreamRequest(
              type: 'movie',
              contentId: 'qrs:found',
              title: 'Found',
            ),
          )
          .toList();

      expect(_urls(s.http.requests), [
        '${imdbSearch('movie', 'Found')}',
        '${a.resource('stream', 'movie', 'tt5000005')}',
        '${b.resource('stream', 'movie', 'tt5000005')}',
      ]);
      expect(events.last.streams, hasLength(2));
    });

    test('it runs only for an opaque id with a title and no IMDb id', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      for (final request in const [
        StremioStreamRequest(type: 'movie', contentId: 'tt1', title: 'T'),
        StremioStreamRequest(
          type: 'movie',
          contentId: 'qrs:a',
          imdbId: 'tt2',
          title: 'T',
        ),
        StremioStreamRequest(type: 'movie', contentId: 'qrs:b'),
        StremioStreamRequest(type: 'movie', contentId: 'qrs:c', title: '  '),
      ]) {
        await s.streams(request).toList();
      }

      expect(
        s.http.requests.where((q) => q.url.host == 'v3-cinemeta.strem.io'),
        isEmpty,
      );
      // Each by its own ids alone (nothing there goes on to the next id).
      expect(
        [for (final q in s.http.requests) Uri.decodeComponent(q.url.path)],
        [
          '/stream/movie/tt1.json',
          '/stream/movie/tt2.json',
          '/stream/movie/qrs:a.json',
          '/stream/movie/qrs:b.json',
          '/stream/movie/qrs:c.json',
        ],
      );
    });

    test('a failed lookup is passed over: the walks go on by the ids there '
        'are', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      s.http.json(imdbSearch('movie', 'Broken'), {}, status: 500);
      s.http.json(
        a.resource('stream', 'movie', 'qrs:x'),
        _answer([_link('a')]),
      );

      final events = await s
          .streams(
            const StremioStreamRequest(
              type: 'movie',
              contentId: 'qrs:x',
              title: 'Broken',
            ),
          )
          .toList();

      expect(_names(events.last.streams), ['a']);
      expect(events.last.statuses.single.outcome, StremioQueryOutcome.links);
    });
  });

  group('cancels', () {
    test('the requests start only when the stream is listened to', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      s.http.json(a.resource('stream', 'movie', 'tt1'), _answer([_link('a')]));

      final stream = s.streams(_tt1);
      await pumpEventQueue();
      expect(s.http.requests, isEmpty);
      await stream.toList();
      expect(s.http.requests, hasLength(1));
    });

    test('cancelling the subscription cancels every walk and request, and '
        "gives nothing more; the caller's scope is left alone, and keeps "
        'nothing', () async {
      final s = _Rig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final b = _streamAddon('b.invalid');
      s.register([a, b]);
      s.http.hold(a.resource('stream', 'movie', 'tt1'));
      s.http.hold(b.resource('stream', 'movie', 'tt1'));
      final scope = CallScope();

      final e = _Events(s.streams(_tt1, scope: scope));
      await pumpEventQueue();
      expect(s.http.sent.map((one) => one.cancelledWhileHeld), [false, false]);
      await e.subscription.cancel();
      await pumpEventQueue();

      expect(s.http.sent.map((one) => one.cancelledWhileHeld), [true, true]);
      expect(e.events, hasLength(1));
      expect(scope.isCancelled, isFalse);
      expect(scope.debugChildCount, 0);
      expect(s.log.warnings, isEmpty);
    });

    test("cancelling the caller's scope cancels them too, and closes the "
        'stream with no further event', () async {
      final s = _Rig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final b = _streamAddon('b.invalid');
      s.register([a, b]);
      s.http.hold(a.resource('stream', 'movie', 'tt1'));
      s.http.json(b.resource('stream', 'movie', 'tt1'), _answer([_link('b')]));
      final scope = CallScope();

      final e = _Events(s.streams(_tt1, scope: scope));
      await pumpEventQueue();
      expect(e.events, hasLength(2));
      scope.cancel();
      await pumpEventQueue();

      expect(s.http.sent.first.cancelledWhileHeld, isTrue);
      expect(e.closed, isTrue);
      expect(e.events, hasLength(2));
    });

    test("a walk that ends in the same turn as the listener's cancel of the "
        'scope gives nothing after the cancel', () async {
      // One slot: a answers at once; then shows, which has no type to ask a
      // film by, so its walk ends as soon as it starts.
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      final shows = _streamAddon('shows.invalid', types: const ['series']);
      s.register([a, shows]);
      s.http.json(a.resource('stream', 'movie', 'tt1'), _answer([_link('a')]));
      final scope = CallScope();
      final events = <StremioStreamsProgress>[];
      var closed = false;

      final subscription = s.streams(_tt1, scope: scope).listen((progress) {
        events.add(progress);
        // On the first walk's snapshot.
        if (progress.completedCount == 1) scope.cancel();
      }, onDone: () => closed = true);
      await pumpEventQueue();

      expect(closed, isTrue);
      expect(events.map(_line), [
        'loading 0/2: stremio:a.invalid pending, stremio:shows.invalid '
            'pending |',
        'loading 1/2: stremio:a.invalid links 1, stremio:shows.invalid '
            'pending | a',
      ]);
      await subscription.cancel();
    });

    test("a fan-out that is over keeps nothing on the caller's scope, even "
        'before a paused listener has had its events', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      s.http.json(a.resource('stream', 'movie', 'tt1'), _answer([_link('a')]));
      final scope = CallScope();

      final e = _Events(s.streams(_tt1, scope: scope));
      e.subscription.pause();
      await pumpEventQueue();
      expect(s.http.requests, hasLength(1));
      expect(e.events, isEmpty);
      expect(scope.debugChildCount, 0);

      e.subscription.resume();
      await pumpEventQueue();
      expect(e.closed, isTrue);
      expect(e.events, hasLength(3));
    });

    test('a cancel during an alias race reaches every request in it, and the '
        "walk gives its slot back at once", () async {
      final s = _Rig();
      final shows = _v2StreamAddon('shows');
      s.register([shows]);
      const request = StremioStreamRequest(type: 'series', contentId: 'tt1');
      s.http.json(shows.resource('stream', 'series', 'tt1'), _answer([]));
      s.http.hold(shows.resource('stream', 'tv', 'tt1'));
      s.http.hold(shows.resource('stream', 'show', 'tt1'));

      final e = _Events(s.streams(request));
      await pumpEventQueue();
      expect(s.http.sent, hasLength(3));
      await e.subscription.cancel();
      await pumpEventQueue();

      expect(
        [for (final one in s.http.sent.skip(1)) one.cancelledWhileHeld],
        [true, true],
      );
      expect(s.scheduler.stats.running(ExtensionLane.http), 0);
    });

    test('a cancel during the IMDb lookup ends it there: its request is '
        'cancelled, and no walk starts', () async {
      final s = _Rig();
      s.register([_streamAddon('a.invalid')]);
      s.http.hold(imdbSearch('movie', 'Held'));
      final scope = CallScope();

      final e = _Events(
        s.streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: 'qrs:x',
            title: 'Held',
          ),
          scope: scope,
        ),
      );
      await pumpEventQueue();
      scope.cancel();
      await pumpEventQueue();

      expect(s.http.sent.single.cancelledWhileHeld, isTrue);
      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(s.scheduler.calls, hasLength(1), reason: "the lookup's own call");
    });

    test('a cancel that lands as the IMDb lookup answers ends it there: no '
        'walk starts', () async {
      final s = _Rig();
      s.register([_streamAddon('a.invalid')]);
      s.http.json(imdbSearch('movie', 'Kept'), {
        'metas': [
          {'id': 'tt5000005', 'type': 'movie', 'name': 'Kept'},
        ],
      });
      // Kept for 12 h: the fan-out's lookup reads it, with no call to wait on,
      // and answers after the cancel.
      expect(
        await s.runtime.resolveImdbId('Kept', 'movie', scope: CallScope()),
        'tt5000005',
      );
      final calls = s.scheduler.calls.length;
      final scope = CallScope();

      final e = _Events(
        s.streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: 'qrs:kept',
            title: 'Kept',
          ),
          scope: scope,
        ),
      );
      scope.cancel();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1), reason: 'the first, made before');
      expect(s.scheduler.calls, hasLength(calls), reason: 'no walk starts');
    });

    test('an already cancelled scope gives nothing and asks nothing', () async {
      final s = _Rig();
      s.register([_streamAddon('a.invalid')]);

      final events = await s
          .streams(_tt1, scope: CallScope()..cancel())
          .toList();

      expect(events, isEmpty);
      expect(s.http.requests, isEmpty);
    });

    test('once the runtime is closed, the stream closes with no event, and '
        'own links are refused as cancelled', () async {
      final s = _Rig();
      final a = _streamAddon('a.invalid');
      s.register([a]);
      s.closed = true;

      expect(await s.streams(_tt1).toList(), isEmpty);
      final failure = await failureOf(s.ownLinks(addonOf(a), _tt1));
      expect(failure, isA<ExtensionCancelled>());
      expect(failure.extension, a.id);
      expect(s.http.requests, isEmpty);
    });

    test('a fan-out whose walk is cancelled from elsewhere, as when the '
        'runtime closes, ends with no further event', () async {
      final s = _Rig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      s.register([a]);
      s.http.hold(a.resource('stream', 'movie', 'tt1'));

      final e = _Events(s.streams(_tt1));
      await pumpEventQueue();
      s.r.rig.fetcher.close();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(s.http.sent.single.cancelledWhileHeld, isTrue);
    });
  });

  // Ruling 2G-31 (the 2G-6 re-review's P9): a walk queued behind other work
  // when the runtime closes starts after the close. One whose add-on asks
  // nothing (no type, no id, an address that won't parse) gave a snapshot
  // after it, and its own links none rather than a cancel. A closed check at
  // the walk's top ends it cancelled.
  group('a walk that starts after the runtime closed', () {
    test('P9: a fan-out whose walks wait behind other work gives no snapshot '
        'after the close', () async {
      final r = runtimeRig();
      // No type to ask a film by: its walk asks nothing.
      final shows = _streamAddon('shows.invalid', types: const ['series']);
      final a = _streamAddon('a.invalid');
      r.runtime.setAddons([addonOf(shows), addonOf(a)]);
      // The lane's one slot is taken by a catalog call: the walks wait.
      r.http.hold(rigAddon.resource('catalog', 'movie', 'top'));
      // It ends cancelled at the close: nothing here reads it.
      r.runtime
          .catalog(
            addonOf(rigAddon),
            const StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
            scope: CallScope(),
          )
          .ignore();
      await pumpEventQueue();
      final e = _Events(r.runtime.streams(_tt1, scope: CallScope()));
      await pumpEventQueue();
      expect(e.events, hasLength(1));
      expect(
        r.rig.scheduler.calls,
        hasLength(2),
        reason:
            "the catalog's, then the first walk's, queued; the second "
            'waits at the walk gate',
      );
      await r.runtime.close();
      await pumpEventQueue();
      expect(e.closed, isTrue);
      expect(e.events, hasLength(1), reason: 'no snapshot after the close');
      expect(
        r.http.requests.where((q) => q.url.path.contains('/stream/')),
        isEmpty,
      );
    });

    test("P9b: an add-on's own links, its walk waiting behind other work, "
        'end cancelled at the close, not with none', () async {
      final r = runtimeRig();
      final shows = _streamAddon('shows.invalid', types: const ['series']);
      r.runtime.setAddons([addonOf(shows)]);
      r.http.hold(rigAddon.resource('catalog', 'movie', 'top'));
      // It ends cancelled at the close: nothing here reads it.
      r.runtime
          .catalog(
            addonOf(rigAddon),
            const StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
            scope: CallScope(),
          )
          .ignore();
      await pumpEventQueue();
      final links = r.pending(
        r.runtime.ownLinks(addonOf(shows), _tt1AndTmdb, scope: CallScope()),
      );
      await pumpEventQueue();
      await r.runtime.close();
      expect(await failureOf(links), isA<ExtensionCancelled>());
    });
  });

  group("the title's own add-on (v2)", () {
    test('is the install that described it, when it serves its streams', () {
      final s = _Rig();
      s.register([_bridgeAt('a')]);
      final bridge = s.runtime.enabledAddons.single;

      final describing = s.resolver.describingAddon(addonId: 'com.bridge');

      expect(describing, same(bridge));
      expect(
        s.resolver.ownStreamAddon(describing, type: 'other', id: 'qrs:show'),
        same(bridge),
      );
    });

    test('is none for a title Cinemeta described: it serves no links', () {
      final s = _Rig();
      s.register([_cinemetaShape, _bridgeAt('a')]);

      final describing = s.resolver.describingAddon(
        addonId: 'com.linvo.cinemeta',
      );

      expect(describing?.manifestUrl, _cinemetaShape.manifestUrl);
      expect(
        s.resolver.ownStreamAddon(describing, type: 'other', id: 'tt6468322'),
        isNull,
      );
    });

    test('is none when its streams are for other ids', () {
      final s = _Rig();
      s.register([
        _bridgeAt('b', prefixes: const ['tt']),
      ]);

      final describing = s.resolver.describingAddon(addonId: 'com.bridge');

      expect(describing, isNotNull);
      expect(
        s.resolver.ownStreamAddon(describing, type: 'other', id: 'qrs:show'),
        isNull,
      );
    });

    test('of two installs of one add-on, is the one whose catalog listed the '
        'title, its address normalised; else the first', () {
      final s = _Rig();
      s.register([_bridgeAt('a'), _bridgeAt('b')]);
      final [first, second] = s.runtime.enabledAddons;

      expect(
        s.resolver.describingAddon(
          addonId: 'com.bridge',
          addonUrl: 'stremio://bridge.invalid/b/manifest.json',
        ),
        same(second),
      );
      expect(
        s.resolver.describingAddon(addonId: 'com.bridge'),
        same(first),
        reason: 'opened from Continue Watching: the first install',
      );
    });

    test('is matched by its address when its manifest has no id; an install '
        'switched off is never it, and no add-on is nobody', () {
      final s = _Rig();
      const idless = RigAddon('https://idless.invalid/manifest.json', {
        'name': 'Id-less',
        'resources': ['stream'],
        'types': ['movie'],
      });
      s.runtime.setAddons([
        addonOf(_bridgeAt('off'), enabled: false),
        addonOf(idless),
      ]);

      expect(s.resolver.describingAddon(addonId: 'com.bridge'), isNull);
      expect(
        s.resolver.describingAddon(addonId: idless.manifestUrl)?.manifestUrl,
        idless.manifestUrl,
      );
      expect(s.resolver.describingAddon(addonId: ''), isNull);
      expect(s.resolver.ownStreamAddon(null, type: 'movie', id: 'tt1'), isNull);
    });
  });

  group("the own add-on's links (v2)", () {
    final bridge = _bridgeAt('a');

    test('come from that install alone, asked by the ids it published, with '
        'nothing looked up by name', () async {
      final s = _Rig();
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:s1e1'),
        _answer([_direct('https://cdn.invalid/a.m3u8')]),
      );

      final links = await s.ownLinks(addonOf(bridge), _episode);

      expect(links.map((link) => link.url), ['https://cdn.invalid/a.m3u8']);
      expect(_urls(s.http.requests), [
        '${bridge.resource('stream', 'other', 'qrs:s1e1')}',
      ]);
    });

    test('are kept, and with forceRefresh the add-on is asked past the kept '
        'answers, by both kinds of ids', () async {
      final s = _Rig();
      final own = bridge.resource('stream', 'other', 'qrs:s1e1');
      final universal = bridge.resource('stream', 'other', 'tt6468322:1:1');
      s.http.json(own, _answer([_donate]));
      s.http.json(universal, _answer([_direct('https://cdn.invalid/1.mkv')]));
      await s.ownLinks(addonOf(bridge), _episode);
      await s.ownLinks(addonOf(bridge), _episode);
      expect(_urls(s.http.requests), ['$own', '$universal']);

      final fresh = await s.ownLinks(
        addonOf(bridge),
        _episode,
        forceRefresh: true,
      );
      expect(fresh.single.url, 'https://cdn.invalid/1.mkv');
      expect(_urls(s.http.requests).skip(2), ['$own', '$universal']);
    });

    test('drop what only opens elsewhere', () async {
      final s = _Rig();
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:s1e1'),
        _answer([
          _donate,
          _direct('https://cdn.invalid/1.m3u8'),
          _trailer,
          _direct('https://cdn.invalid/2.mp4'),
        ]),
      );

      final links = await s.ownLinks(addonOf(bridge), _episode);

      expect(links.map((link) => link.url), [
        'https://cdn.invalid/1.m3u8',
        'https://cdn.invalid/2.mp4',
      ]);
    });

    test('fall back to the IMDb id the title came with when its own ids have '
        'none, still with no title', () async {
      final s = _Rig();
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:s1e1'),
        _answer([_donate]),
      );
      s.http.json(
        bridge.resource('stream', 'other', 'tt6468322:1:1'),
        _answer([_direct('https://cdn.invalid/imdb.mkv')]),
      );

      final links = await s.ownLinks(addonOf(bridge), _episode);

      expect(links.map((link) => link.url), ['https://cdn.invalid/imdb.mkv']);
      expect(_urls(s.http.requests), [
        '${bridge.resource('stream', 'other', 'qrs:s1e1')}',
        '${bridge.resource('stream', 'other', 'tt6468322:1:1')}',
      ]);
      expect(s.scheduler.calls, hasLength(2), reason: 'two walks, no lookup');
    });

    test('go on to the IMDb id when an own id failed and a later one gave '
        'only links that open elsewhere: only a walk that gave no link at '
        'all ends them', () async {
      final s = _Rig();
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:s1e1'),
        {},
        status: 500,
      );
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:show'),
        _answer([_donate]),
      );
      s.http.json(
        bridge.resource('stream', 'other', 'tt6468322:1:1'),
        _answer([_direct('https://cdn.invalid/imdb.mkv')]),
      );

      final links = await s.ownLinks(addonOf(bridge), _episode);

      expect(links.map((link) => link.url), ['https://cdn.invalid/imdb.mkv']);
      expect(_urls(s.http.requests), [
        '${bridge.resource('stream', 'other', 'qrs:s1e1')}',
        '${bridge.resource('stream', 'other', 'qrs:show')}',
        '${bridge.resource('stream', 'other', 'tt6468322:1:1')}',
      ]);
    });

    test('are none when the add-on fails', () async {
      final s = _Rig();
      for (final id in ['qrs:s1e1', 'qrs:show']) {
        s.http.json(bridge.resource('stream', 'other', id), {}, status: 500);
      }

      var failures = 0;
      final links = await s.ownLinks(
        addonOf(bridge),
        _episode,
        onFailed: () => failures++,
      );
      expect(links, isEmpty);
      expect(failures, 1);
    });

    test("put the title's links before another film's the add-on mixed "
        'in', () async {
      final s = _Rig();
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:vvaan'),
        _answer([
          _link(
            'FourKHDPod 4K',
            title: 'The Twilight Saga Breaking Dawn Part 2 2160p',
            url: 'https://cdn.invalid/twilight.mkv',
          ),
          _link(
            'MovieUrn 1080p',
            title: 'The Vvaan (2026) 1080p',
            url: 'https://cdn.invalid/vvaan.mkv',
          ),
        ]),
      );

      final links = await s.ownLinks(addonOf(bridge), _vvaan);

      expect(links.map((link) => link.url), [
        'https://cdn.invalid/vvaan.mkv',
        'https://cdn.invalid/twilight.mkv',
      ]);
    });

    test('a host that is down is asked once, not again by IMDb id', () async {
      final s = _Rig();
      for (final id in ['qrs:s1e1', 'qrs:show']) {
        s.http.fail(bridge.resource('stream', 'other', id));
      }
      s.http.json(
        bridge.resource('stream', 'other', 'tt6468322:1:1'),
        _answer([_direct('https://cdn.invalid/imdb.mkv')]),
      );

      final links = await s.ownLinks(addonOf(bridge), _episode);

      expect(links, isEmpty);
      final asked = [
        for (final q in s.http.requests) Uri.decodeComponent(q.url.path),
      ];
      expect(asked, isNotEmpty);
      expect(asked, everyElement(startsWith('/a/stream/other/qrs:')));
    });

    test("nothing is looked up by name: a title with only the add-on's own id "
        'is asked by that id alone', () async {
      final s = _Rig();

      final links = await s.ownLinks(addonOf(bridge), _vvaan);

      expect(links, isEmpty);
      expect(
        s.http.requests.where((q) => q.url.host == 'v3-cinemeta.strem.io'),
        isEmpty,
      );
      expect(s.http.requests, isNotEmpty);
      expect([
        for (final q in s.http.requests) Uri.decodeComponent(q.url.path),
      ], everyElement(endsWith('/qrs:vvaan.json')));
    });

    test('each ask is one walk on the http lane, at the priority asked, in '
        '55 s, a person waiting', () async {
      final s = _Rig();
      s.http.json(
        bridge.resource('stream', 'other', 'qrs:s1e1'),
        _answer([_direct('https://cdn.invalid/a.m3u8')]),
      );

      await s.ownLinks(addonOf(bridge), _episode);

      final call = s.scheduler.calls.single;
      expect(
        (call.extension, call.lane, call.priority, call.timeout),
        (
          bridge.id,
          ExtensionLane.http,
          CallPriority.sources,
          const Duration(seconds: 55),
        ),
      );
      expect(s.http.requests.single.personWaiting, isTrue);
    });

    test('an add-on not active, or serving no streams, gives none, asking '
        'nothing', () async {
      final s = _Rig();
      final catalogs = rigAddonAt(
        'catalogs.invalid',
        resources: const ['catalog', 'meta'],
        idPrefixes: const [],
      );

      expect(
        await s.ownLinks(addonOf(bridge, enabled: false), _episode),
        isEmpty,
      );
      expect(await s.ownLinks(bareAddonOf(bridge), _episode), isEmpty);
      expect(await s.ownLinks(addonOf(catalogs), _episode), isEmpty);
      expect(s.http.requests, isEmpty);
      expect(s.scheduler.calls, isEmpty);
    });

    test('a cancel ends them as cancelled, not as none', () async {
      final s = _Rig();
      s.http.hold(bridge.resource('stream', 'other', 'qrs:s1e1'));
      final scope = CallScope();

      final links = s.ownLinks(addonOf(bridge), _episode, scope: scope);
      await pumpEventQueue();
      scope.cancel();

      expect(await failureOf(links), isA<ExtensionCancelled>());
      await pumpEventQueue();
      expect(s.http.sent.single.cancelledWhileHeld, isTrue);
    });
  });

  group('a key in the path', () {
    test('no log line, status failure or label holds it: across a 500, a page '
        'that is not JSON, a port failure that names the address, a block, '
        "malformed JSON, and an address that won't parse", () async {
      final s = _Rig(laneLimit: 4);
      final keyed = addonOf(rigKeyedAddon);
      const brokenUrl = 'https://broken.invalid:port/$rigKey/manifest.json';
      final broken = StremioAddon(
        id: ExtensionIds.stremio(brokenUrl),
        manifestUrl: brokenUrl,
        manifest: keyed.manifest,
      );
      s.runtime.setAddons([keyed, broken]);
      final failing = <void Function(Uri url)>[
        (url) => s.http.answer(url, FakeStremioAnswer(status: 500)),
        (url) => s.http.text(url, '<html>$rigKey</html>', headers: htmlHeaders),
        (url) => s.http.fail(url, 'connection to $url refused'),
        (url) => s.http.answer(
          url,
          FakeStremioAnswer.text(
            '<title>Attention Required! | Cloudflare</title> Sorry, you have '
            'been blocked',
            status: 403,
            headers: {
              'content-type': ['text/html'],
              'server': ['cloudflare'],
            },
          ),
        ),
        (url) => s.http.text(url, '{"streams": [', headers: jsonHeaders),
      ];
      final texts = <String>[];
      for (final (i, fail) in failing.indexed) {
        final id = 'tt${100 + i}';
        fail(rigKeyedAddon.resource('stream', 'movie', id));
        final events = await s
            .streams(StremioStreamRequest(type: 'movie', contentId: id))
            .toList();
        expect(
          events.last.statuses.map((status) => status.outcome),
          everyElement(StremioQueryOutcome.failed),
        );
        for (final status in events.last.statuses) {
          texts
            ..add(status.addon.label)
            ..add(status.addonName)
            ..add(status.failure!.message)
            ..add('${status.failure}');
        }
      }
      expect(await s.ownLinks(broken, _tt1), isEmpty);

      texts
        ..addAll([for (final line in s.log.lines) line.line])
        ..addAll([for (final q in s.http.requests) '$q'])
        ..addAll([for (final q in s.http.requests) ?q.checkSource]);
      // The keyed add-on's five failures, by the fetcher; and the broken
      // address, once in each of the five fan-outs and once for its own
      // links, by the resolver.
      expect(s.log.warnings, hasLength(failing.length * 2 + 1));
      expect(texts, hasLength(greaterThan(40)));
      expect(texts.where((text) => text.contains(rigKey)), isEmpty);
    });
  });

  group('through the runtime', () {
    test("streams asks the runtime's enabled add-ons and looks up through its "
        "IMDb lookup; the answers are the runtime's to keep, and to "
        'drop', () async {
      final r = runtimeRig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final off = _streamAddon('off.invalid');
      r.runtime.setAddons([addonOf(a), addonOf(off, enabled: false)]);
      r.http.json(imdbSearch('movie', 'Found'), {
        'metas': [
          {'id': 'tt5000005', 'type': 'movie', 'name': 'Found'},
        ],
      });
      r.http.json(
        a.resource('stream', 'movie', 'tt5000005'),
        _answer([_link('a')]),
      );
      const request = StremioStreamRequest(
        type: 'movie',
        contentId: 'qrs:found',
        title: 'Found',
      );
      Future<List<StremioStreamsProgress>> ask() =>
          r.runtime.streams(request, scope: CallScope()).toList();

      final events = await ask();
      expect(_line(events.last), 'done 1/1: stremio:a.invalid links 1 | a');
      expect(_urls(r.http.requests), [
        '${imdbSearch('movie', 'Found')}',
        '${a.resource('stream', 'movie', 'tt5000005')}',
      ]);

      await ask();
      expect(r.http.requests, hasLength(2), reason: 'both kept');
      r.runtime.invalidate(addonOf(a));
      await ask();
      expect(r.http.requests, hasLength(3), reason: "only a's dropped");
      r.runtime.clearCache();
      await ask();
      expect(r.http.requests, hasLength(5));
    });

    test("describingAddon, ownStreamAddon and ownLinks go by the runtime's "
        'enabled add-ons', () async {
      final r = runtimeRig();
      final bridge = _bridgeAt('a');
      r.runtime.setAddons([addonOf(bridge)]);
      r.http.json(
        bridge.resource('stream', 'other', 'qrs:s1e1'),
        _answer([_direct('https://cdn.invalid/a.m3u8')]),
      );

      final own = r.runtime.ownStreamAddon(
        r.runtime.describingAddon(addonId: 'com.bridge'),
        type: 'other',
        id: 'qrs:show',
      );
      expect(own, same(r.runtime.enabledAddons.single));
      final links = await r.runtime.ownLinks(
        own!,
        _episode,
        scope: CallScope(),
      );
      expect(links.map((link) => link.url), ['https://cdn.invalid/a.m3u8']);

      r.runtime.setAddons([addonOf(bridge, enabled: false)]);
      expect(r.runtime.describingAddon(addonId: 'com.bridge'), isNull);
    });

    test('close ends a fan-out in flight with no further event, its request '
        'cancelled; then streams closes with no event, and ownLinks is '
        'refused as cancelled', () async {
      final r = runtimeRig();
      final a = _streamAddon('a.invalid');
      r.runtime.setAddons([addonOf(a)]);
      r.http.hold(a.resource('stream', 'movie', 'tt1'));

      final e = _Events(r.runtime.streams(_tt1, scope: CallScope()));
      await pumpEventQueue();
      expect(e.events, hasLength(1));
      await r.runtime.close();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(r.http.sent.single.cancelledWhileHeld, isTrue);
      expect(
        await r.runtime.streams(_tt1, scope: CallScope()).toList(),
        isEmpty,
      );
      final failure = await failureOf(
        r.runtime.ownLinks(addonOf(a), _tt1, scope: CallScope()),
      );
      expect(failure, isA<ExtensionCancelled>());
      expect(failure.extension, a.id);
      expect(r.http.requests, hasLength(1));
    });

    test('close during the IMDb lookup, for a title with no other id, ends '
        'the stream with no further event', () async {
      final r = runtimeRig();
      final a = _streamAddon('a.invalid');
      r.runtime.setAddons([addonOf(a)]);
      r.http.hold(imdbSearch('movie', 'Held'));

      final e = _Events(
        r.runtime.streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: '',
            title: 'Held',
          ),
          scope: CallScope(),
        ),
      );
      await pumpEventQueue();
      expect(e.events, hasLength(1));
      await r.runtime.close();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(r.http.sent.single.cancelledWhileHeld, isTrue);
    });

    test('close during the IMDb lookup, for a title with an id, ends the '
        'stream with no further event, and starts no walk', () async {
      final r = runtimeRig(laneLimit: 4);
      final a = _streamAddon('a.invalid');
      final b = _streamAddon('b.invalid');
      r.runtime.setAddons([addonOf(a), addonOf(b)]);
      r.http.hold(imdbSearch('movie', 'Held'));

      final e = _Events(
        r.runtime.streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: 'qrs:x',
            title: 'Held',
          ),
          scope: CallScope(),
        ),
      );
      await pumpEventQueue();
      expect(r.rig.scheduler.calls, hasLength(1), reason: "the lookup's");
      await r.runtime.close();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(r.rig.scheduler.calls, hasLength(1), reason: 'no walk starts');
      expect(r.http.requests, hasLength(1));
    });

    test('close as the IMDb lookup answers ends the stream with no further '
        'event, and starts no walk', () async {
      final r = runtimeRig();
      final a = _streamAddon('a.invalid');
      r.runtime.setAddons([addonOf(a)]);
      r.http.json(imdbSearch('movie', 'Kept'), {
        'metas': [
          {'id': 'tt5000005', 'type': 'movie', 'name': 'Kept'},
        ],
      });
      // Kept for 12 h: the fan-out's lookup reads it, with no call to wait on,
      // and answers after the close.
      expect(
        await r.runtime.resolveImdbId('Kept', 'movie', scope: CallScope()),
        'tt5000005',
      );
      final calls = r.rig.scheduler.calls.length;

      final e = _Events(
        r.runtime.streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: 'qrs:kept',
            title: 'Kept',
          ),
          scope: CallScope(),
        ),
      );
      await r.runtime.close();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(r.rig.scheduler.calls, hasLength(calls), reason: 'no walk starts');
    });

    test("a cancel of the IMDb lookup from elsewhere, as the scheduler's "
        'close, ends the stream with no further event, and starts no '
        'walk', () async {
      final r = runtimeRig();
      final a = _streamAddon('a.invalid');
      r.runtime.setAddons([addonOf(a)]);
      // The lane's one slot is taken, so the lookup's call waits in its queue.
      r.http.hold(rigAddon.resource('catalog', 'movie', 'top'));
      unawaited(
        r.pending(
          r.runtime.catalog(
            addonOf(rigAddon),
            const StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
            scope: CallScope(),
          ),
        ),
      );
      await pumpEventQueue();

      final e = _Events(
        r.runtime.streams(
          const StremioStreamRequest(
            type: 'movie',
            contentId: 'qrs:x',
            title: 'Queued',
          ),
          scope: CallScope(),
        ),
      );
      await pumpEventQueue();
      expect(
        r.rig.scheduler.calls,
        hasLength(2),
        reason: "the catalog's, then the lookup's, queued",
      );
      await r.rig.scheduler.close();
      await pumpEventQueue();

      expect(e.closed, isTrue);
      expect(e.events, hasLength(1));
      expect(r.rig.scheduler.calls, hasLength(2), reason: 'no walk starts');
    });
  });

  // The final review's I4, ruled in 2G-33: walks hold their slots for up to
  // 55 s, so on a low device's four slots, four slow add-ons held the lane and
  // on-screen work waited behind them. One gate per runtime lets at most
  // max(1, limit - 1) walks hold `http` slots at once, the limit read from
  // the scheduler at each start: a walk waiting at it holds no slot, and a
  // cancel of its resolution takes it out at once.
  group('the walk gate', () {
    final dead = [for (var i = 0; i < 4; i++) _streamAddon('dead$i.invalid')];
    final metaAddon = rigAddonAt('meta.invalid', resources: ['meta']);

    /// A runtime rig on [laneLimit] slots, under fake time from [start],
    /// with the four dead add-ons registered, each holding its stream request
    /// for good, and the meta add-on answering at once.
    RuntimeRig deadRig(FakeAsync async, DateTime start, {int laneLimit = 4}) {
      final r = runtimeRig(laneLimit: laneLimit, clock: async.getClock(start));
      r.runtime.setAddons([
        for (final addon in dead) addonOf(addon),
        addonOf(metaAddon),
      ]);
      for (final addon in dead) {
        r.http.hold(addon.resource('stream', 'movie', 'tt1'));
      }
      r.http.json(metaAddon.resource('meta', 'movie', 'tt1'), metaBody('tt1'));
      return r;
    }

    /// When an on-screen meta asked now answers, under [start]'s fake time.
    DateTime? Function() askMeta(
      RuntimeRig r,
      FakeAsync async,
      DateTime start,
    ) {
      DateTime? answeredAt;
      unawaited(
        r
            .pending(
              r.runtime.meta(
                'movie',
                'tt1',
                addonUrl: metaAddon.manifestUrl,
                scope: CallScope(),
              ),
            )
            .then(
              (_) => answeredAt = start.add(async.elapsed),
              onError: (Object _) {},
            ),
      );
      async.flushMicrotasks();
      return () => answeredAt;
    }

    /// The dead add-ons asked so far, by host.
    List<String> deadAsked(RuntimeRig r) => [
      for (final one in r.http.sent)
        if (one.request.url.host.startsWith('dead')) one.request.url.host,
    ];

    test('four hanging stream add-ons on a lane of four: an on-screen meta '
        'asked at 1 s answers at once', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        final r = deadRig(async, start);
        final e = _Events(r.runtime.streams(_tt1, scope: CallScope()));
        async.elapse(const Duration(seconds: 1));
        expect(deadAsked(r), [
          'dead0.invalid',
          'dead1.invalid',
          'dead2.invalid',
        ], reason: 'the fourth walk waits at the gate');
        final answeredAt = askMeta(r, async, start);
        expect(
          answeredAt(),
          start.add(const Duration(seconds: 1)),
          reason: 'at once, not when a walk gives its slot back at 45 s',
        );
        // The first walks give their slots back at 45 s, and the fourth goes.
        async.elapse(const Duration(seconds: 45));
        expect(deadAsked(r), hasLength(4));
        async.elapse(const Duration(seconds: 50));
        expect(e.closed, isTrue);
        expect(e.last.statuses.map((s) => s.outcome).toSet(), {
          StremioQueryOutcome.failed,
        });
        r.closeIn(async);
      });
    });

    test('two resolutions together share the one gate', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        final r = deadRig(async, start);
        final first = _Events(
          r.runtime.streams(
            _tt1,
            scope: CallScope(),
            only: {dead[0].id, dead[1].id},
          ),
        );
        final second = _Events(
          r.runtime.streams(
            _tt1,
            scope: CallScope(),
            only: {dead[2].id, dead[3].id},
          ),
        );
        async.elapse(const Duration(seconds: 1));
        expect(deadAsked(r), hasLength(3));
        final answeredAt = askMeta(r, async, start);
        expect(answeredAt(), start.add(const Duration(seconds: 1)));
        unawaited(first.subscription.cancel());
        unawaited(second.subscription.cancel());
        r.closeIn(async);
      });
    });

    test("a fan-out and an add-on's own links share the one gate", () {
      fakeAsync((async) {
        final start = DateTime(2026);
        final r = deadRig(async, start);
        final e = _Events(
          r.runtime.streams(
            _tt1,
            scope: CallScope(),
            only: {dead[0].id, dead[1].id, dead[2].id},
          ),
        );
        unawaited(
          r
              .pending(
                r.runtime.ownLinks(addonOf(dead[3]), _tt1, scope: CallScope()),
              )
              .then((_) {}, onError: (Object _) {}),
        );
        async.elapse(const Duration(seconds: 1));
        expect(deadAsked(r), hasLength(3));
        final answeredAt = askMeta(r, async, start);
        expect(answeredAt(), start.add(const Duration(seconds: 1)));
        unawaited(e.subscription.cancel());
        r.closeIn(async);
      });
    });

    test('a walk waiting at the gate holds no slot, and is not yet given to '
        'the scheduler', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        final r = deadRig(async, start);
        final e = _Events(r.runtime.streams(_tt1, scope: CallScope()));
        async.flushMicrotasks();
        expect(r.rig.scheduler.stats.running(ExtensionLane.http), 3);
        expect(r.rig.scheduler.stats.queued(ExtensionLane.http), 0);
        expect(r.rig.scheduler.calls.map((call) => call.extension), [
          dead[0].id,
          dead[1].id,
          dead[2].id,
        ]);
        unawaited(e.subscription.cancel());
        r.closeIn(async);
      });
    });

    test('a cancel of a resolution takes its waiting walks out of the gate at '
        'once: none is ever sent', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        final r = deadRig(async, start);
        final holding = _Events(
          r.runtime.streams(
            _tt1,
            scope: CallScope(),
            only: {dead[0].id, dead[1].id, dead[2].id},
          ),
        );
        final scope = CallScope();
        final waiting = _Events(
          r.runtime.streams(_tt1, scope: scope, only: {dead[3].id}),
        );
        Object? ownOutcome;
        final ownScope = CallScope();
        unawaited(
          r
              .pending(
                r.runtime.ownLinks(addonOf(dead[3]), _tt1, scope: ownScope),
              )
              .then(
                (links) => ownOutcome = links,
                onError: (Object error) => ownOutcome = error,
              ),
        );
        async.elapse(const Duration(seconds: 1));
        expect(waiting.events, hasLength(1));

        scope.cancel();
        ownScope.cancel();
        async.flushMicrotasks();
        expect(waiting.closed, isTrue);
        expect(
          waiting.events,
          hasLength(1),
          reason: 'nothing after the cancel',
        );
        expect(ownOutcome, isA<ExtensionCancelled>());

        // The walks holding the gate give it back at 45 s: no waiting walk is
        // left to take it.
        async.elapse(const Duration(seconds: 60));
        expect(holding.closed, isTrue);
        expect(deadAsked(r), hasLength(3));
        expect(r.rig.scheduler.calls.map((call) => call.extension), [
          dead[0].id,
          dead[1].id,
          dead[2].id,
        ]);
        r.closeIn(async);
      });
    });

    test("a walk cancelled while it waits in the scheduler's queue gives its "
        'place at the gate back', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        // One slot, held by a catalog call: a walk let through waits in the
        // scheduler's queue, never running.
        final r = deadRig(async, start, laneLimit: 1);
        r.http.hold(rigAddon.resource('catalog', 'movie', 'top'));
        r.runtime
            .catalog(
              addonOf(rigAddon),
              const StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
              scope: CallScope(),
            )
            .ignore();
        async.flushMicrotasks();
        final scope = CallScope();
        final queued = _Events(
          r.runtime.streams(_tt1, scope: scope, only: {dead[0].id}),
        );
        async.flushMicrotasks();
        expect(r.rig.scheduler.calls.map((call) => call.extension), [
          rigAddon.id,
          dead[0].id,
        ]);
        scope.cancel();
        async.flushMicrotasks();
        expect(queued.closed, isTrue);
        // Its place is back: the next walk goes through the gate at once.
        final next = _Events(
          r.runtime.streams(_tt1, scope: CallScope(), only: {dead[1].id}),
        );
        async.flushMicrotasks();
        expect(r.rig.scheduler.calls.map((call) => call.extension), [
          rigAddon.id,
          dead[0].id,
          dead[1].id,
        ]);
        unawaited(next.subscription.cancel());
        r.closeIn(async);
      });
    });

    test("the lane's limit is read at each start: a raised limit lets more "
        'walks through', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        // Two slots: one walk at a time, one slot kept.
        final r = deadRig(async, start, laneLimit: 2);
        final first = _Events(
          r.runtime.streams(
            _tt1,
            scope: CallScope(),
            only: {dead[0].id, dead[1].id},
          ),
        );
        async.flushMicrotasks();
        expect(deadAsked(r), ['dead0.invalid']);
        r.rig.scheduler.resize(
          const LaneLimits(js: 1, cloudstream: 1, http: 4),
        );
        final second = _Events(
          r.runtime.streams(_tt1, scope: CallScope(), only: {dead[2].id}),
        );
        async.flushMicrotasks();
        expect(deadAsked(r), [
          'dead0.invalid',
          'dead1.invalid',
          'dead2.invalid',
        ]);
        unawaited(first.subscription.cancel());
        unawaited(second.subscription.cancel());
        r.closeIn(async);
      });
    });

    test('the most urgent waiting walk goes first, then the first to come', () {
      fakeAsync((async) {
        final start = DateTime(2026);
        final r = runtimeRig(laneLimit: 2, clock: async.getClock(start));
        final quick = _streamAddon('quick.invalid');
        final later = [
          for (final host in ['b1', 's1', 'b2']) _streamAddon('$host.invalid'),
        ];
        r.runtime.setAddons([
          addonOf(quick),
          for (final a in later) addonOf(a),
        ]);
        final release = r.http.hold(quick.resource('stream', 'movie', 'tt1'));
        for (final addon in later) {
          r.http.hold(addon.resource('stream', 'movie', 'tt1'));
        }
        final holding = _Events(
          r.runtime.streams(_tt1, scope: CallScope(), only: {quick.id}),
        );
        async.flushMicrotasks();
        // Waiting in this order: background, sources, background.
        for (final (addon, priority) in [
          (later[0], CallPriority.background),
          (later[1], CallPriority.sources),
          (later[2], CallPriority.background),
        ]) {
          unawaited(
            r
                .pending(
                  r.runtime.ownLinks(
                    addonOf(addon),
                    _tt1,
                    scope: CallScope(),
                    priority: priority,
                  ),
                )
                .then((_) {}, onError: (Object _) {}),
          );
        }
        async.flushMicrotasks();
        expect(r.http.sent.map((one) => one.request.url.host), [
          'quick.invalid',
        ]);
        release.complete(FakeStremioAnswer.json(_answer([_link('Q')])));
        async.flushMicrotasks();
        expect(holding.closed, isTrue);
        expect(r.http.sent.map((one) => one.request.url.host), [
          'quick.invalid',
          's1.invalid',
        ]);
        unawaited(holding.subscription.cancel());
        r.closeIn(async);
      });
    });
  });
}
