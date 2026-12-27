// Plan 4D (Task 4D-10; 4D-R15; contract 3): the links of another episode of a
// TMDB title, as the player asks for them when one ends or Next is pressed.
// Each sentence of `EpisodeLinks.find` has its test here.
//
// The add-ons, the scrapers and debrid are stand-ins that the test answers, on
// a fake clock. Every address and key is synthetic.
import 'dart:async';

import 'package:clock/clock.dart' show Clock, clock, withClock;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show SubtitleLanguageName, subtitleLanguageNameProvider;
import 'package:skystream/common/sources/episode_link_finder.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderOf, heightOrderProvider;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/settings/settings.dart'
    show QualityPreference;

import '../../features/title/support/sources_fakes.dart';

/// The series, as the player has it: with no page's origin.
final _series = tmdbLoaded(
  kind: TmdbKind.tv,
  id: 1001,
  title: 'Stand-in Series 1001',
  imdbId: 'tt910001001',
  seasons: const [1, 2],
).item;

final _episodes = tmdbEpisodesAt(1001, 1, 4);

/// What played until now, by default: Addon A's, in 1080p.
final _playing = StreamResult(
  url: 'https://a.test/now.mkv',
  source: '1080p',
  providerName: 'Addon A',
  finder: addonA.id,
  quality: 1080,
);

/// One call to the finder, and what came of it.
final class _Call {
  _Call(this.scope, Future<List<StreamResult>> going) {
    unawaited(
      going.then(
        (links) => answer = links,
        onError: (Object error) => thrown = error,
      ),
    );
  }

  final CallScope scope;
  List<StreamResult>? answer;
  Object? thrown;

  bool get isOver => answer != null || thrown != null;

  /// The answer's addresses, in order.
  List<String> get urls => [for (final link in answer!) link.url];
}

/// The finder over stand-ins, on [time].
final class _Finder {
  _Finder(
    this.time, {
    FakeSourcesCalls? calls,
    DebridConfig debrid = debridOff,
    DebridService? service,
    SubtitleLanguageName languageName = languageNameOf,
    HeightOrder? heights,
  }) : calls = calls ?? FakeSourcesCalls() {
    container = ProviderContainer(
      overrides: [
        sourcesCallsProvider.overrideWithValue(this.calls),
        subtitleLanguageNameProvider.overrideWithValue(languageName),
        debridSettingsProvider.overrideWith(() => FakeDebridSettings(debrid)),
        debridServiceProvider.overrideWithValue(service ?? this.debrid),
        heightOrderProvider.overrideWithValue(() async => heights),
      ],
    );
  }

  final FakeAsync time;
  final FakeSourcesCalls calls;
  final debrid = FakeDebridService();
  late final ProviderContainer container;
  late final finder = EpisodeLinkFinder(container.read);

  /// Asks for the links of [episode] of [item], the series' second by default.
  _Call find({
    MultimediaItem? item,
    Episode? episode,
    StreamResult? playing,
    bool ahead = false,
    bool again = false,
    CallScope? scope,
  }) {
    final own = scope ?? CallScope();
    final call = _Call(
      own,
      finder.find(
        item ?? _series,
        episode: episode ?? _episodes[1],
        playing: playing,
        ahead: ahead,
        again: again,
        scope: own,
      ),
    );
    time.flushMicrotasks();
    return call;
  }

  /// The last fan-out of the add-ons says that each of [addons] has answered
  /// with its links, and that one with null is still out.
  void addons(Map<StremioAddon, List<StremioStream>?> addons, {int? of}) {
    final call = of == null ? calls.stremioCalls.last : calls.stremioCalls[of];
    call.send(
      StremioStreamsProgress(
        statuses: [
          for (final MapEntry(key: addon, value: links) in addons.entries)
            stremioStatus(addon, switch (links) {
              null => StremioQueryOutcome.pending,
              [] => StremioQueryOutcome.empty,
              _ => StremioQueryOutcome.links,
            }),
        ],
        streams: [for (final links in addons.values) ...?links],
        ids: const ['tt910001001:1:2'],
        isLoading: addons.values.contains(null),
      ),
    );
    time.flushMicrotasks();
  }

  /// The same of the scrapers.
  void scrapers(Map<ExtensionId, List<NuvioStream>?> scrapers, {int? of}) {
    final call = of == null ? calls.nuvioCalls.last : calls.nuvioCalls[of];
    call.send(
      NuvioStreamsProgress(
        statuses: [
          for (final MapEntry(key: scraper, value: links) in scrapers.entries)
            nuvioStatus(scraper, switch (links) {
              null => NuvioRunOutcome.running,
              [] => NuvioRunOutcome.empty,
              _ => NuvioRunOutcome.links,
            }),
        ],
        streams: [for (final links in scrapers.values) ...?links],
        isLoading: scrapers.values.contains(null),
      ),
    );
    time.flushMicrotasks();
  }

  /// Everyone of the last fan-outs has answered: Addon A with [links], and
  /// nobody else has any.
  void everyone(List<StremioStream> links) {
    addons({addonA: links});
    scrapers({scraperOne: []});
  }

  /// Whether nothing of the calls so far goes on: every fan-out has ended, and
  /// no timer runs.
  void expectNothingGoesOn() {
    time.flushMicrotasks();
    expect(calls.scopes.map((scope) => scope.isCancelled), everyElement(true));
    expect([
      for (final call in calls.stremioCalls) call.cancelled,
      for (final call in calls.nuvioCalls) call.cancelled,
    ], everyElement(true));
    expect(time.pendingTimers, isEmpty);
  }
}

/// [body] with a finder on a fake clock.
void _with(
  void Function(_Finder f) body, {
  FakeSourcesCalls? calls,
  DebridConfig debrid = debridOff,
  DebridService? service,
  SubtitleLanguageName languageName = languageNameOf,
  HeightOrder? heights,
}) => fakeAsync((time) {
  final f = _Finder(
    time,
    calls: calls,
    debrid: debrid,
    service: service,
    languageName: languageName,
    heights: heights,
  );
  body(f);
  f.container.dispose();
  time.flushMicrotasks();
});

/// A link of [addon] in [height] lines, at an address that says both.
StremioStream _of(StremioAddon addon, int height, [String mark = '']) =>
    stremioStream(
      addon,
      'https://${Uri.parse(addon.id.id).host}/$height$mark.mkv',
      name: '${height}p',
    );

/// A magnet of a scraper's.
const _magnet = 'magnet:?xt=urn:btih:89abcdef0123456789abcdef0123456789abcdef';

void main() {
  group('who is asked', () {
    test("the add-ons and the scrapers, by the title's ids and the episode's "
        'season and number, at once, as for a person', () {
      _with((f) {
        f.find();
        final stremio = f.calls.stremioCalls.single;
        final nuvio = f.calls.nuvioCalls.single;
        expect(stremio.request.type, 'series');
        expect(stremio.request.idCandidates, [
          'tt910001001:1:2',
          'tmdb:1001:1:2',
        ]);
        expect((nuvio.request.tmdbId, nuvio.request.type), ('1001', 'tv'));
        expect((nuvio.request.season, nuvio.request.episode), (1, 2));
        expect(stremio.priority, CallPriority.sources);
        expect(nuvio.priority, CallPriority.sources);
        expect((stremio.only, stremio.again), (null, false));
        expect((nuvio.only, nuvio.again), (null, false));
      });
    });

    test('nobody for a title without ids, or for one that is not a TMDB '
        "title's: there are none, at once", () {
      _with((f) {
        for (final item in [
          MultimediaItem(
            title: 'Bare',
            url: 'tmdb:tv:1001',
            posterUrl: '',
            source: kTmdbItemSource,
          ),
          MultimediaItem(
            title: 'Blank',
            url: 'tmdb:tv:1001',
            posterUrl: '',
            source: kTmdbItemSource,
            imdbId: ' ',
          ),
          skyLoaded(tmdbId: 5, imdbId: 'tt5').item,
          stremioLoaded().item,
        ]) {
          expect(f.find(item: item).answer, isEmpty, reason: item.title);
        }
        expect(f.calls.scopes, isEmpty);
        expect(f.time.pendingTimers, isEmpty);
      });
    });

    test('nobody is on: there are none, at once', () {
      _with(calls: FakeSourcesCalls(nuvioActive: false), (f) {
        final call = f.find(playing: _playing);
        f.calls.stremioCalls.single.send(
          const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
        );
        f.time.flushMicrotasks();
        expect(call.answer, isEmpty);
        f.expectNothingGoesOn();
      });
    });
  });

  group('the order', () {
    test('the closest to what was playing first; without that, the best', () {
      for (final (playing, first) in [
        (_playing, 'https://a.test/1080.mkv'),
        (null, 'https://b.test/2160.mkv'),
      ]) {
        _with((f) {
          final call = f.find(playing: playing);
          f.scrapers({
            scraperOne: [nuvioStream(scraperOne, 'https://n.test/720.mkv')],
          });
          f.addons({
            addonB: [_of(addonB, 2160), _of(addonB, 1080)],
            addonA: [_of(addonA, 720), _of(addonA, 1080)],
          });
          expect(call.urls.first, first);
          expect(call.urls, hasLength(5));
          if (playing != null) {
            // The rest of its source, and what is higher after all others.
            expect(call.urls[1], 'https://a.test/720.mkv');
            expect(call.urls.last, 'https://b.test/2160.mkv');
          }
        });
      }
    });

    test('the best goes by the height that suits this device; what played '
        'goes before it', () {
      for (final (playing, order) in [
        (null, 'b/1080 a/2160 a/720'),
        (_playing, 'a/720 b/1080 a/2160'),
      ]) {
        _with(heights: heightOrderOf(QualityPreference.automatic), (f) {
          final call = f.find(playing: playing);
          f.scrapers({scraperOne: const []});
          f.addons({
            addonA: [_of(addonA, 2160), _of(addonA, 720)],
            addonB: [_of(addonB, 1080)],
          });
          f.time.elapse(EpisodeLinkFinder.findersLimit);
          expect(
            [
              for (final url in call.urls)
                url.replaceAll(RegExp(r'https://|\.test|\.mkv'), ''),
            ].join(' '),
            order,
          );
        });
      }
    });

    test("the best first as the panel has it: an add-on's link that names "
        'another title goes after the others', () {
      _with((f) {
        final call = f.find(
          item: tmdbLoaded(
            kind: TmdbKind.tv,
            id: 1001,
            title: 'Glass Harbor',
          ).item,
        );
        StremioStream named(String title, int height) => StremioStream(
          addon: addonA.id,
          addonName: addonA.name,
          url: 'https://a.test/$height.mkv',
          name: '${height}p',
          title: '$title S01E02 ${height}p',
        );
        f.everyone([named('Copper Meadow', 2160), named('Glass Harbor', 720)]);
        expect(call.urls, [
          'https://a.test/720.mkv',
          'https://a.test/2160.mkv',
        ]);
      });
    });

    test('a link that opens another app is not among them', () {
      _with((f) {
        final call = f.find();
        f.everyone([
          StremioStream(
            addon: addonA.id,
            addonName: addonA.name,
            externalUrl: 'https://elsewhere.test/watch',
            name: 'Elsewhere',
          ),
          _of(addonA, 720),
        ]);
        expect(call.urls, ['https://a.test/720.mkv']);
      });
    });
  });

  group('it answers', () {
    test("at once when what was playing's source has brought a link that is no "
        'higher, and ends whoever is still out', () {
      _with((f) {
        final call = f.find(playing: _playing);
        f.addons({addonA: null, addonB: null});
        f.scrapers({scraperOne: null});
        expect(call.isOver, isFalse);
        f.addons({
          addonA: [_of(addonA, 2160), _of(addonA, 1080)],
          addonB: null,
        });
        expect(call.urls, [
          'https://a.test/1080.mkv',
          'https://a.test/2160.mkv',
        ]);
        f.expectNothingGoesOn();
      });
    });

    test('when everyone has answered, where that source is the last one', () {
      _with((f) {
        final call = f.find(playing: _playing);
        f.addons({
          addonB: [_of(addonB, 1080)],
          addonA: null,
        });
        f.scrapers({scraperOne: []});
        f.time.elapse(const Duration(seconds: 20));
        expect(call.isOver, isFalse);
        f.addons({
          addonB: [_of(addonB, 1080)],
          addonA: [_of(addonA, 720)],
        });
        expect(call.urls, [
          'https://a.test/720.mkv',
          'https://b.test/1080.mkv',
        ]);
        f.expectNothingGoesOn();
      });
    });

    test('when everyone has answered, where that source has nothing, has '
        'failed or is not asked', () {
      for (final said in [
        {addonA: <StremioStream>[]},
        const <StremioAddon, List<StremioStream>>{},
      ]) {
        _with((f) {
          final call = f.find(playing: _playing);
          f.addons({
            ...said,
            addonB: [_of(addonB, 1080)],
          });
          expect(call.isOver, isFalse, reason: 'a scraper may be out');
          f.scrapers({scraperOne: null});
          expect(call.isOver, isFalse);
          f.scrapers({scraperOne: []});
          expect(call.urls, ['https://b.test/1080.mkv']);
          f.expectNothingGoesOn();
        });
      }
    });

    test('not for a link of its source that is higher, nor for one of another '
        'source at its height: the rest is waited for', () {
      _with((f) {
        final call = f.find(playing: _playing);
        f.scrapers({scraperOne: null});
        f.addons({
          addonA: [_of(addonA, 2160)],
          addonB: null,
        });
        expect(call.isOver, isFalse);
        f.addons({
          addonA: [_of(addonA, 2160)],
          addonB: [_of(addonB, 1080)],
        });
        expect(call.isOver, isFalse);
        f.scrapers({
          scraperOne: [nuvioStream(scraperOne, 'https://n.test/1.mkv')],
        });
        expect(call.urls.last, 'https://a.test/2160.mkv');
        expect(call.urls, hasLength(3));
      });
    });

    test('after 25 s with what there is, and with nothing where there is '
        'nothing', () {
      for (final has in [true, false]) {
        _with((f) {
          final call = f.find(playing: _playing);
          f.addons({
            addonB: has ? [_of(addonB, 1080)] : null,
            addonA: null,
          });
          f.time.elapse(const Duration(milliseconds: 24999));
          expect(call.isOver, isFalse);
          f.time.elapse(const Duration(milliseconds: 1));
          expect(call.urls, [if (has) 'https://b.test/1080.mkv']);
          f.expectNothingGoesOn();
        });
      }
    });

    test('within the same 25 s while a system is still starting', () {
      _with(calls: FakeSourcesCalls(nuvioActive: false), (f) {
        // Made in here, or its end would come on the real clock.
        f.calls.starting[ExtensionSystem.stremio] = Completer();
        final call = f.find();
        expect(f.calls.stremioCalls, isEmpty);
        f.time.elapse(const Duration(seconds: 4));
        expect(call.isOver, isFalse);
        f.calls.started(ExtensionSystem.stremio);
        f.time.flushMicrotasks();
        f.addons({addonA: null});
        f.time.elapse(const Duration(seconds: 21));
        expect(call.answer, isEmpty);
        f.expectNothingGoesOn();
      });
    });

    test('by a stand-in for what was playing: its source and the height to '
        'look for, without a label or a release', () {
      _with((f) {
        final call = f.find(
          playing: StreamResult(
            url: _playing.url,
            source: '',
            providerName: _playing.providerName,
            finder: _playing.finder,
            quality: 720,
          ),
        );
        f.addons({
          addonA: [_of(addonA, 1080)],
          addonB: null,
        });
        expect(call.isOver, isFalse, reason: '1080p is too high here');
        f.addons({
          addonA: [_of(addonA, 1080)],
          addonB: [_of(addonB, 480)],
        });
        f.scrapers({scraperOne: []});
        expect(call.urls, [
          'https://b.test/480.mkv',
          'https://a.test/1080.mkv',
        ]);
      });
    });
  });

  group('whoever waits stops', () {
    test('before it: nobody is asked', () {
      _with((f) {
        expect(f.find(scope: CallScope()..cancel()).answer, isEmpty);
        expect(f.calls.scopes, isEmpty);
        expect(f.time.pendingTimers, isEmpty);
      });
    });

    test('during it: it ends at once, empty, whatever has come, and so does '
        'every call', () {
      _with((f) {
        final call = f.find(playing: _playing);
        f.addons({
          addonB: [_of(addonB, 1080)],
          addonA: null,
        });
        call.scope.cancel();
        f.time.flushMicrotasks();
        expect(call.answer, isEmpty);
        f.expectNothingGoesOn();
      });
    });

    test(
      'while debrid is asked: it ends at once, empty, and so does debrid',
      () {
        _with(debrid: debridOn, (f) {
          final call = f.find();
          f.everyone([stremioTorrent(addonA)]);
          expect(f.debrid.asks, hasLength(1));
          expect(call.isOver, isFalse);
          call.scope.cancel();
          f.time.flushMicrotasks();
          expect(call.answer, isEmpty);
          expect(f.debrid.asks.single.scope.isCancelled, isTrue);
        });
      },
    );

    test('after it: the answer stays, and nothing is left on the scope', () {
      _with((f) {
        final call = f.find();
        f.everyone([_of(addonA, 1080)]);
        expect(call.scope.debugChildCount, 0);
        call.scope.cancel();
        f.time.flushMicrotasks();
        expect(call.urls, ['https://a.test/1080.mkv']);
      });
    });
  });

  group('a torrent on top', () {
    test('goes through debrid, as an episode, and stays right after the direct '
        'link, which says what it was made from', () {
      _with(debrid: debridOn, (f) {
        final call = f.find();
        f.everyone([stremioTorrent(addonA), _of(addonA, 720)]);
        expect(call.isOver, isFalse);
        expect(f.debrid.asks.single.isEpisode, isTrue);
        f.debrid.answer(debridLink);
        f.time.flushMicrotasks();
        final [direct, torrent, last] = call.answer!;
        expect(direct.url, debridLink.url);
        expect(direct.quality, 2160);
        expect(direct.finder, addonA.id);
        expect(direct.madeFrom?.magnet, f.debrid.asked.single);
        expect(torrent.url, startsWith('magnet:'));
        expect(torrent.madeFrom, isNull);
        expect(last.url, 'https://a.test/720.mkv');
        f.expectNothingGoesOn();
      });
    });

    test('alone does: one further down stays as it is', () {
      _with(debrid: debridOn, (f) {
        final call = f.find(playing: _playing);
        f.everyone([stremioTorrent(addonA), _of(addonA, 1080)]);
        expect(f.debrid.asked, isEmpty);
        expect(call.urls.first, 'https://a.test/1080.mkv');
        expect(call.urls.last, startsWith('magnet:'));
      });
    });

    test('plays as it is where debrid has nothing, is off or fails', () {
      final scraped = nuvioStream(scraperOne, _magnet);
      _with(debrid: debridOn, (f) {
        final call = f.find();
        f.addons({addonA: []});
        f.scrapers({
          scraperOne: [scraped],
        });
        f.debrid.answer(null);
        f.time.flushMicrotasks();
        expect(call.urls, [_magnet]);
      });
      _with(service: _DebridThatThrows(), (f) {
        final call = f.find();
        f.addons({addonA: []});
        f.scrapers({
          scraperOne: [scraped],
        });
        expect(call.urls, [_magnet]);
        f.expectNothingGoesOn();
      });
    });
  });

  test("two episodes asked for at once: neither gets the other's links", () {
    _with((f) {
      final second = f.find(playing: _playing);
      final third = f.find(playing: _playing, episode: _episodes[2]);
      expect(f.calls.stremioCalls.map((call) => call.request.episode), [2, 3]);
      f.addons(of: 1, {
        addonA: [_of(addonA, 1080, '-third')],
      });
      expect(third.urls, ['https://a.test/1080-third.mkv']);
      expect(second.isOver, isFalse);
      expect(f.calls.stremioCalls.first.scope.isCancelled, isFalse);
      f.addons(of: 0, {
        addonA: [_of(addonA, 1080, '-second')],
      });
      expect(second.urls, ['https://a.test/1080-second.mkv']);
      f.expectNothingGoesOn();
    });
  });

  // A person's install has a few finders, and the largest add-ons answer some
  // hundred links; a weak TV has a quarter of this Mac's speed. The two orders
  // are one step, whose time goes with the number of links: 26 ms for 20,000.
  test('forty finders with two hundred links each: no step of it takes '
      'long', () async {
    final addons = [
      for (var i = 0; i < 20; i++)
        stremioAddon('https://a$i.test/manifest.json', 'Addon $i'),
    ];
    final scrapers = [
      for (var i = 0; i < 20; i++)
        ExtensionIds.nuvio('https://repo.test/manifest.json', 's$i'),
    ];
    // The links are made before: that is the runtimes' work, in their workers.
    final fromAddons = {
      for (final addon in addons)
        addon: [
          for (var n = 0; n < 200; n++)
            _of(addon, const [2160, 1080, 720, 480][n % 4], '-$n'),
        ],
    };
    final fromScrapers = {
      for (final (i, scraper) in scrapers.indexed)
        scraper: [
          for (var n = 0; n < 200; n++)
            nuvioStream(
              scraper,
              'https://n$i.test/$n.mkv',
              quality: const ['4K', '1080p', '720p', 'Unknown'][n % 4],
            ),
        ],
    };
    // As the runtimes tell it: everyone each time, and every link so far.
    final news = [
      for (var i = 1; i <= addons.length; i++)
        (
          StremioStreamsProgress(
            statuses: [
              for (final (n, addon) in addons.indexed)
                stremioStatus(
                  addon,
                  n < i
                      ? StremioQueryOutcome.links
                      : StremioQueryOutcome.pending,
                ),
            ],
            streams: [for (final one in addons.take(i)) ...fromAddons[one]!],
          ),
          NuvioStreamsProgress(
            statuses: [
              for (final (n, scraper) in scrapers.indexed)
                nuvioStatus(
                  scraper,
                  n < i ? NuvioRunOutcome.links : NuvioRunOutcome.running,
                ),
            ],
            streams: [
              for (final one in scrapers.take(i)) ...fromScrapers[one]!,
            ],
          ),
        ),
    ];
    final calls = FakeSourcesCalls();
    final container = ProviderContainer(
      overrides: [
        sourcesCallsProvider.overrideWithValue(calls),
        subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
        heightOrderProvider.overrideWithValue(() async => null),
      ],
    );
    addTearDown(container.dispose);
    final finder = EpisodeLinkFinder(container.read);

    final steps = <Duration>[];
    void timed(void Function() step) => steps.add(threadTime(step));
    late List<StreamResult> links;
    await runZoned(
      () async {
        final going = finder.find(
          _series,
          episode: _episodes[1],
          playing: StreamResult(
            url: 'https://gone.test/now.mkv',
            source: '1080p',
            providerName: 'Gone',
            quality: 1080,
            finder: addonB.id,
          ),
          scope: CallScope(),
        );
        for (final (stremio, nuvio) in news) {
          calls.stremioCalls.single.send(stremio);
          await pumpEventQueue(times: 1);
          calls.nuvioCalls.single.send(nuvio);
          await pumpEventQueue(times: 1);
        }
        links = await going;
      },
      zoneSpecification: ZoneSpecification(
        scheduleMicrotask: (self, parent, zone, step) =>
            parent.scheduleMicrotask(zone, () => timed(step)),
        createTimer: (self, parent, zone, duration, step) =>
            parent.createTimer(zone, duration, () => timed(step)),
      ),
    );
    expect(links, hasLength(8000));
    expect(links.first.quality, 1080);
    // What the two orders alone take of it, for whoever reads a failure.
    var id = 0;
    final all = [
      for (final streams in fromAddons.values)
        for (final stream in streams) SourceLink.stremio(++id, stream),
      for (final streams in fromScrapers.values)
        for (final stream in streams) SourceLink.nuvio(++id, stream),
    ];
    final ranking = threadTime(() => rankLinks(all, title: _series.title));
    final closest = threadTime(() => closestFirst(links, playing: _playing));
    steps.sort();
    expect(
      steps.last,
      lessThan(const Duration(milliseconds: 16)),
      reason:
          'the longest steps: ${steps.reversed.take(5).toList()}; '
          'rankLinks alone $ranking, closestFirst alone $closest',
    );
  });

  group('it never throws', () {
    test('one that breaks is one without links', () {
      _with((f) {
        final call = f.find();
        f.calls.nuvioCalls.single.fail(StateError('broken at $_magnet'));
        f.addons({
          addonA: [_of(addonA, 1080)],
        });
        expect(call.urls, ['https://a.test/1080.mkv']);
        f.expectNothingGoesOn();
      });
    });

    test('whatever else goes wrong, it is empty, and the log has the type '
        'alone: no address and no magnet', () {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      _with(languageName: (code) => throw StateError('no name at $_magnet'), (
        f,
      ) {
        final call = f.find();
        f.everyone([stremioTorrent(addonA)]);
        expect(call.thrown, isNull);
        expect(call.answer, isEmpty);
        f.expectNothingGoesOn();
      });
      _with(service: _DebridThatThrows(), (f) {
        f.find();
        f.scrapers({
          scraperOne: [nuvioStream(scraperOne, _magnet)],
        });
        f.addons({addonA: []});
        expect('${f.finder}', isNot(contains('magnet')));
      });
      final lines = [
        for (final line in talker.history) line.generateTextMessage(),
      ];
      expect(lines, hasLength(2));
      expect(lines, everyElement(contains('StateError')));
      for (final secret in ['magnet', 'btih', '://']) {
        expect(lines, everyElement(isNot(contains(secret))));
      }
    });
  });

  group('asked ahead', () {
    test(
      'both systems run in the background, and a torrent on top stays one',
      () {
        _with(debrid: debridOn, (f) {
          final call = f.find(ahead: true);
          expect(f.calls.stremioCalls.single.priority, CallPriority.background);
          expect(f.calls.nuvioCalls.single.priority, CallPriority.background);
          f.everyone([stremioTorrent(addonA)]);
          expect(call.answer!.single.url, startsWith('magnet:'));
          expect(f.debrid.asked, isEmpty);
          f.expectNothingGoesOn();
        });
      },
    );

    test('an empty answer is remembered nowhere: the person asks everyone', () {
      _with((f) {
        final early = f.find(ahead: true);
        f.everyone([]);
        expect(early.answer, isEmpty);
        final call = f.find();
        expect(f.calls.stremioCalls, hasLength(2));
        expect(f.calls.stremioCalls.last.priority, CallPriority.sources);
        f.everyone([_of(addonA, 1080)]);
        expect(call.urls, ['https://a.test/1080.mkv']);
      });
    });

    test("a person's call ends every one that is still out, whatever title it "
        'is for, and asks anew', () {
      _with((f) {
        final other = tmdbLoaded(kind: TmdbKind.tv, id: 7).item;
        final same = f.find(ahead: true);
        final elsewhere = f.find(ahead: true, item: other);
        final call = f.find();
        expect(same.answer, isEmpty);
        expect(elsewhere.answer, isEmpty);
        for (final i in [0, 1]) {
          expect(f.calls.stremioCalls[i].scope.isCancelled, isTrue);
          expect(f.calls.nuvioCalls[i].scope.isCancelled, isTrue);
        }
        expect(f.calls.stremioCalls, hasLength(3));
        expect(f.calls.stremioCalls.last.priority, CallPriority.sources);
        f.everyone([_of(addonA, 1080)]);
        expect(call.urls, ['https://a.test/1080.mkv']);
      });
    });

    test("it ends nobody else's", () {
      _with((f) {
        final call = f.find();
        f.find(ahead: true, episode: _episodes[2]);
        expect(call.isOver, isFalse);
        expect(f.calls.stremioCalls.first.scope.isCancelled, isFalse);
      });
    });

    test('its links are taken by the person, without asking twice: in the '
        'order for what plays by then, with debrid for the top', () {
      _with(debrid: debridOn, (f) {
        final early = f.find(ahead: true);
        f.everyone([stremioTorrent(addonA), _of(addonA, 1080)]);
        expect(early.urls.first, startsWith('magnet:'));
        final call = f.find();
        expect(f.calls.stremioCalls, hasLength(1));
        expect(f.debrid.asked, hasLength(1));
        f.debrid.answer(debridLink);
        f.time.flushMicrotasks();
        expect(call.urls.first, debridLink.url);
        expect(call.answer, hasLength(3));
      });
      _with(debrid: debridOn, (f) {
        f.find(ahead: true);
        f.everyone([stremioTorrent(addonA), _of(addonA, 1080)]);
        final call = f.find(playing: _playing);
        expect(call.urls.first, 'https://a.test/1080.mkv');
        expect(f.debrid.asked, isEmpty);
      });
    });

    group('one that was over before everybody had answered', () {
      StreamResult from(StremioAddon addon) => StreamResult(
        url: 'https://gone.test/now.mkv',
        source: '',
        providerName: addon.name,
        finder: addon.id,
        quality: 1080,
      );

      /// Over as soon as [addonA] has what plays, with [addonB] still out.
      void early(_Finder f) {
        final call = f.find(ahead: true, playing: from(addonA));
        f.addons({
          addonA: [_of(addonA, 1080)],
          addonB: null,
        });
        expect(call.urls, ['https://a.test/1080.mkv']);
      }

      test('is taken while the same source plays', () {
        _with(calls: FakeSourcesCalls(nuvioActive: false), (f) {
          early(f);
          expect(f.find(playing: from(addonA)).urls, [
            'https://a.test/1080.mkv',
          ]);
          expect(f.calls.stremioCalls, hasLength(1));
        });
      });

      test('is not once another plays, which never got to answer', () {
        _with(calls: FakeSourcesCalls(nuvioActive: false), (f) {
          early(f);
          final call = f.find(playing: from(addonB));
          expect(f.calls.stremioCalls, hasLength(2));
          f.addons({
            addonA: [_of(addonA, 1080)],
            addonB: [_of(addonB, 1080)],
          });
          expect(call.urls.first, 'https://b.test/1080.mkv');
        });
      });

      test('is once they had their 25 s: they get no second', () {
        _with(calls: FakeSourcesCalls(nuvioActive: false), (f) {
          f.find(ahead: true, playing: from(addonB));
          f.addons({
            addonA: [_of(addonA, 1080)],
            addonB: null,
          });
          f.time.elapse(EpisodeLinkFinder.findersLimit);
          expect(f.find(playing: from(addonB)).urls, [
            'https://a.test/1080.mkv',
          ]);
          expect(f.calls.stremioCalls, hasLength(1));
        });
      });
    });

    test('but for the same title and episode alone', () {
      _with((f) {
        f.find(ahead: true);
        f.everyone([_of(addonA, 1080)]);
        f.find(episode: _episodes[2]);
        expect(f.calls.stremioCalls, hasLength(2));
        f.find(item: tmdbLoaded(kind: TmdbKind.tv, id: 7).item);
        expect(f.calls.stremioCalls, hasLength(3));
        // It is still there for its own.
        expect(f.find().urls, ['https://a.test/1080.mkv']);
        expect(f.calls.stremioCalls, hasLength(3));
      });
    });

    test('its links are there once: when they were taken they are gone', () {
      _with((f) {
        f.find(ahead: true);
        f.everyone([_of(addonA, 1080)]);
        f.find();
        expect(f.calls.stremioCalls, hasLength(1));
        f.find();
        expect(f.calls.stremioCalls, hasLength(2));
      });
    });

    test('its links are there for ten minutes, and gone when the clock was set '
        'back', () {
      for (final (wait, isThere) in [
        (const Duration(minutes: 10), true),
        (const Duration(minutes: 10, seconds: 1), false),
      ]) {
        _with((f) {
          f.find(ahead: true);
          f.everyone([_of(addonA, 1080)]);
          f.time.elapse(wait);
          f.find();
          expect(f.calls.stremioCalls, hasLength(isThere ? 1 : 2));
        });
      }
      _with((f) {
        f.find(ahead: true);
        f.everyone([_of(addonA, 1080)]);
        final before = clock.now().subtract(const Duration(hours: 1));
        withClock(Clock(() => before), f.find);
        expect(f.calls.stremioCalls, hasLength(2));
      });
    });

    test('its links are gone when another begins, though it finds nothing', () {
      _with((f) {
        f.find(ahead: true);
        f.everyone([_of(addonA, 1080)]);
        f.find(ahead: true, episode: _episodes[2]);
        f.everyone([]);
        f.find();
        expect(f.calls.stremioCalls, hasLength(3));
      });
    });

    test('its links are gone when somebody asks again', () {
      _with((f) {
        f.find(ahead: true);
        f.everyone([_of(addonA, 1080, '-old')]);
        f.find(again: true);
        f.everyone([]);
        final call = f.find();
        expect(f.calls.stremioCalls, hasLength(3));
        f.everyone([_of(addonA, 1080, '-new')]);
        expect(call.urls, ['https://a.test/1080-new.mkv']);
      });
    });

    test(
      'one whose scope is cancelled is empty, and nothing of it is kept',
      () {
        _with((f) {
          final call = f.find(ahead: true, playing: _playing);
          f.addons({
            addonB: [_of(addonB, 1080)],
            addonA: null,
          });
          call.scope.cancel();
          f.time.flushMicrotasks();
          expect(call.answer, isEmpty);
          f.expectNothingGoesOn();
          f.find();
          expect(f.calls.stremioCalls, hasLength(2));
        });
      },
    );
  });

  group('asked again', () {
    test('everyone is asked past the kept answers, at once, and the new '
        'addresses come, what plays now among them', () {
      _with((f) {
        final call = f.find(again: true, playing: _playing);
        final stremio = f.calls.stremioCalls.single;
        final nuvio = f.calls.nuvioCalls.single;
        expect((stremio.again, nuvio.again), (true, true));
        expect(stremio.priority, CallPriority.sources);
        f.addons({
          addonA: [
            stremioStream(addonA, _playing.url),
            _of(addonA, 1080, '-new'),
          ],
        });
        expect(call.urls, [_playing.url, 'https://a.test/1080-new.mkv']);
      });
    });

    test('no torrent goes through debrid, the one on top neither', () {
      _with(debrid: debridOn, (f) {
        final call = f.find(again: true);
        f.everyone([stremioTorrent(addonA)]);
        expect(call.answer!.single.url, startsWith('magnet:'));
        expect(f.debrid.asked, isEmpty);
      });
    });
  });
}

/// Debrid's service, broken.
final class _DebridThatThrows extends Fake implements DebridService {
  @override
  Future<DebridAnswer> unrestrict(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) => throw StateError('no file for $magnet');
}
