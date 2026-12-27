// Plan 3E (Task 3E-8; Ruling 3E-16, with M6 and M9): the provider-section
// grid's source, over Home's sources. Page 0 is the seed Home handed over,
// when there is one, with more when it holds the feed's 40; else the whole
// section, read once, its first 40. A later page slices the section, read
// once and kept for the source's life, 40 at a time, and asks nothing more.
// A request with background set reads at background priority. A section the
// provider no longer lists is unavailable at page 0, and ends the list at a
// later page (Ruling 3E-48); a failure passes as the runtime typed it, but a
// site's check that a person can pass, which has its host (plan 3S). The
// scope it is handed is never cancelled.
//
// A CloudStream section then goes on with its extension's own pages (28 December
// 2026), driven here as the page's controller drives them (_Pager).
//
// Every case runs over FakeHomeSources. Every package, provider, title and
// address is made up.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCancelled,
        ExtensionFailed,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut,
        kHomeFeedMaxItems;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/provider_section_source.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/home/home_providers.dart' show HomeProvider;
import 'package:skystream/common/home/home_sources.dart' show HomeSources;
import 'package:skystream/common/home/section_paging.dart';

import '../home/support/home_fakes.dart';

/// Alpha's section `Popular` of [count] titles, `Popular 1` up.
List<BrowseItem> _popular(int count) =>
    homeSection('Popular', count, of: alphaBase).items;

/// The titles of [items], in order.
List<String> _titles(List<BrowseItem> items) => [
  for (final item in items) item.title,
];

/// The titles `Popular <from>` to `Popular <to>`.
List<String> _named(int from, int to) => [
  for (var i = from; i <= to; i++) 'Popular $i',
];

/// The page [page] of a grid, [loaded] titles before it, under [scope], with
/// [background] set or not.
GridRequest _request(
  int page,
  int loaded, {
  bool background = false,
  CallScope? scope,
}) => GridRequest(
  page: page,
  loaded: loaded,
  filter: null,
  scope: scope ?? CallScope(),
  background: background,
);

/// Alpha's section `Popular` over [sources], with [seed] when given.
ProviderSectionGridSource _source(
  HomeSources sources, {
  List<BrowseItem>? seed,
  SectionPaging? paging,
  HomeProvider provider = alphaBase,
  String section = 'Popular',
  String? name = 'Popular',
  HostChecks? checks,
}) => ProviderSectionGridSource(
  provider: provider,
  section: section,
  name: name,
  seed: seed,
  paging: paging,
  sources: sources,
  checks: checks ?? FakeHostChecks(),
);

/// The titles `Popular <from>` to `Popular <to>` of CloudStream's provider.
List<BrowseItem> _cs(int from, int to) =>
    homeSection('Popular', to, of: homeCs).items.sublist(from - 1);

/// A grid's list as its controller keeps it: what has landed, and how much the
/// source was sent for it.
final class _Pager {
  _Pager(this.source, {this.pages = 0, this.sent = 0, List<BrowseItem>? items})
    : items = [...?items];

  final ProviderSectionGridSource source;
  final List<BrowseItem> items;
  int pages;
  int sent;
  bool more = true;

  /// The titles that the next page brings.
  Future<List<String>> next() async {
    final batch = await source.fetch(
      GridRequest(
        page: pages,
        loaded: items.length,
        filter: null,
        scope: CallScope(),
        sent: sent,
        holds: (title) => items.any((item) => item.target == title),
      ),
    );
    pages++;
    sent += batch.sent;
    items.addAll(batch.items);
    more = batch.more;
    return _titles(batch.items);
  }
}

/// What [sources] was asked for: each read's page and its request.
List<(int, int?)> _reads(FakeHomeSources sources) => [
  for (final read in sources.sectionReads) (read.page, read.request),
];

void main() {
  test('page 0 is the seed when there is one, more when it holds 40; a later '
      'page slices the section, read once', () async {
    expect(kProviderSectionPageSize, 40);
    expect(kHomeFeedMaxItems, 40);
    final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(100);
    final seed = _popular(40);
    final source = _source(sources, seed: seed);

    final first = await source.fetch(_request(0, 0));
    expect(first.items, seed);
    expect(first.more, isTrue, reason: "the feed's 40: the section may go on");
    expect(sources.sectionReads, isEmpty, reason: 'the seed is page 0');

    final second = await source.fetch(_request(1, 40));
    expect(_titles(second.items), _named(41, 80));
    expect(second.more, isTrue);
    expect(sources.sectionReads, hasLength(1));
    expect(sources.sectionReads.single.provider, alphaBase);
    expect(sources.sectionReads.single.key, 'Popular');

    final third = await source.fetch(_request(2, 80));
    expect(_titles(third.items), _named(81, 100));
    expect(third.more, isFalse, reason: 'no title remains');
    // Page 0 asked again, as a refresh asks it, is the seed again.
    expect((await source.fetch(_request(0, 0))).items, seed);
    expect(sources.sectionReads, hasLength(1), reason: 'read once');

    // A seed short of 40 is the whole section the feed held: no more.
    final short = _source(sources, seed: _popular(12));
    final only = await short.fetch(_request(0, 0));
    expect(_titles(only.items), _named(1, 12));
    expect(only.more, isFalse);
    expect(sources.sectionReads, hasLength(1));
  });

  test('with no seed page 0 reads the whole section once and gives its first '
      '40, and a later page asks nothing more', () async {
    final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(95);
    final source = _source(sources);

    final first = await source.fetch(_request(0, 0));
    expect(_titles(first.items), _named(1, 40));
    expect(first.more, isTrue);
    expect(sources.sectionReads, hasLength(1));
    expect(sources.sectionReads.single.key, 'Popular');

    final second = await source.fetch(_request(1, 40));
    expect(_titles(second.items), _named(41, 80));
    expect(second.more, isTrue);
    final third = await source.fetch(_request(2, 80));
    expect(_titles(third.items), _named(81, 95));
    expect(third.more, isFalse);
    expect(sources.sectionReads, hasLength(1), reason: 'read once');

    // A section of exactly 40 is one page, and one of none an empty one.
    for (final (count, what) in [(40, 'exactly 40'), (0, 'none')]) {
      final short = FakeHomeSources()
        ..sectionItems['Popular'] = _popular(count);
      final page = await _source(short).fetch(_request(0, 0));
      expect(page.items, hasLength(count), reason: what);
      expect(page.more, isFalse, reason: what);
    }
  });

  test('a request with background set reads the section at background '
      'priority, and one without at onScreen', () async {
    for (final background in [true, false]) {
      final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(60);
      await _source(sources).fetch(_request(0, 0, background: background));
      expect(
        sources.sectionReads.single.priority,
        background ? CallPriority.background : CallPriority.onScreen,
        reason: 'background: $background',
      );
    }
    // A seeded source reads at its first later page's priority.
    final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(60);
    final seeded = _source(sources, seed: _popular(40));
    await seeded.fetch(_request(0, 0, background: true));
    expect(sources.sectionReads, isEmpty);
    await seeded.fetch(_request(1, 40, background: true));
    expect(sources.sectionReads.single.priority, CallPriority.background);
  });

  test('a section the provider no longer lists is unavailable at page 0, and '
      'ends the list at a later page; a failure passes as the runtime typed '
      'it', () async {
    final sources = FakeHomeSources();
    await expectLater(
      _source(sources).fetch(_request(0, 0)),
      throwsA(isA<GridUnavailable>()),
    );
    // Gone by the time a seeded grid asks its next page, or a grid back from
    // the kept lists its next: the end of the list, quietly, at what the
    // grid shows (Ruling 3E-48).
    for (final (source, page, loaded) in [
      (_source(sources, seed: _popular(40)), 1, 40),
      (_source(sources), 2, 80),
    ]) {
      final ended = await source.fetch(_request(page, loaded));
      expect([ended.items, ended.more], [isEmpty, false], reason: '$page');
    }

    // A failure passes as it is, and nothing is kept: the next ask reads
    // again.
    final timedOut = ExtensionTimedOut(
      alphaBase.plugin,
      const Duration(seconds: 30),
    );
    sources
      ..sectionItems['Popular'] = _popular(60)
      ..sectionError = timedOut;
    final failing = _source(sources);
    await expectLater(failing.fetch(_request(0, 0)), throwsA(same(timedOut)));
    final failed = ExtensionFailed(alphaBase.plugin, 'the site is down');
    sources.sectionError = failed;
    await expectLater(
      _source(sources, seed: _popular(40)).fetch(_request(1, 40)),
      throwsA(same(failed)),
    );
    sources.sectionError = null;
    final retried = await failing.fetch(_request(0, 0));
    expect(_titles(retried.items), _named(1, 40));
    expect(sources.sectionReads, hasLength(6));
  });

  test("its title is the target's name, else its section, its subtitle the "
      "provider's name, with no filter and one caption line", () {
    final sources = FakeHomeSources();
    final named = _source(sources, provider: alphaSub, name: 'Most popular');
    expect(named.title, 'Most popular');
    expect(named.subtitle, 'Alpha One');
    expect(named.filters, isEmpty);
    expect(named.initialFilter, isNull);
    expect(named.captionLines, 1);
    final unnamed = _source(sources, provider: alphaSub, name: null);
    expect(unnamed.title, 'Popular');
    expect(unnamed.subtitle, 'Alpha One');
  });

  test('it is equal by provider, section, name and seed, and its toString '
      'names them and counts the seed, any address cut to its host', () {
    final seed = _popular(3);
    final source = _source(FakeHomeSources(), seed: seed);
    // Another seed of the same titles, over other sources: equal.
    final same = _source(FakeHomeSources(), seed: [...seed]);
    expect(source, same);
    expect(source.hashCode, same.hashCode);
    for (final (other, what) in [
      (_source(FakeHomeSources()), 'no seed'),
      (_source(FakeHomeSources(), seed: _popular(4)), 'another seed'),
      (_source(FakeHomeSources(), seed: seed, provider: alphaSub), 'provider'),
      (_source(FakeHomeSources(), seed: seed, section: 'Other'), 'section'),
      (_source(FakeHomeSources(), seed: seed, name: null), 'name'),
    ]) {
      expect(source, isNot(other), reason: what);
    }
    expect(
      '$source',
      'ProviderSectionGridSource(skystream:dev.skystream.home.alpha, Popular, '
          'name: Popular, seed: 3)',
    );
    final addressed = _source(
      FakeHomeSources(),
      section: 'https://site.test/list?token=s3cr3t',
      name: null,
    );
    expect('$addressed', isNot(contains('s3cr3t')));
    expect('$addressed', contains('site.test'));
  });

  // Plan 3S, Task 3S-16: Home's View all.
  test("a read that its provider's site wants a check for fails with the "
      "check's own host, for Verify, while a person can pass it", () async {
    final sources = FakeHomeSources()
      ..sectionError = ExtensionNeedsPerson(alphaSub.plugin, 'www.site.test');
    final checks = FakeHostChecks();
    final source = _source(sources, checks: checks, provider: alphaSub);
    Future<Object?> failure() async {
      try {
        await source.fetch(_request(0, 0));
      } on Object catch (failure) {
        return failure;
      }
      return null;
    }

    HostCheck check(String host, HostCheckState state, int minute, String of) {
      final at = DateTime(2026, 12, 23, 9, minute);
      return HostCheck(
        host: host,
        state: state,
        since: at,
        metAt: at,
        sources: {of},
      );
    }

    final own = checkSourceOfProvider(alphaSub.plugin, alphaSub.provider);
    checks.checks.addAll([
      check('site.test', HostCheckState.needsPerson, 1, own),
      check('other.test', HostCheckState.needsPerson, 2, 'js:another'),
    ]);
    expect(
      await failure(),
      isA<GridFetchFailed>()
          .having((it) => it.reason, 'reason', FailureReason.needsCheck)
          .having((it) => it.host, 'host', 'site.test'),
    );
    // One that has cleared, or that nobody can pass, is as before.
    for (final state in [HostCheckState.cleared, HostCheckState.blocked]) {
      checks.checks[0] = check('site.test', state, 1, own);
      expect(await failure(), isA<ExtensionNeedsPerson>(), reason: '$state');
    }
  });

  // Neither a SkyStream nor a CloudStream provider says that a check stopped it:
  // Home reads the app's checks for that, and so does its View all.
  test(
    "any failure, or nothing at all, is the site's check when the read met "
    'one that a person can pass, and an older one explains nothing',
    () async {
      final now = DateTime(2026, 12, 23, 9);
      await withClock(Clock.fixed(now), () async {
        for (final provider in [alphaBase, alphaSub]) {
          final plugin = provider.plugin;
          final own = checkSourceOfProvider(plugin, provider.provider);
          HostCheck check(HostCheckState state, DateTime met, {String? of}) =>
              HostCheck(
                host: 'site.test',
                state: state,
                since: met,
                metAt: met,
                sources: {of ?? own},
              );
          final before = now.subtract(const Duration(seconds: 1));
          for (final (error, empty) in [
            (ExtensionFailed(plugin, 'A made-up failure.'), false),
            (ExtensionTimedOut(plugin, const Duration(seconds: 30)), false),
            (StateError('made up'), false),
            (null, false),
            (null, true),
          ]) {
            final sources = FakeHomeSources()..sectionError = error;
            if (empty) sources.sectionItems['Popular'] = const [];
            final checks = FakeHostChecks();
            final source = _source(sources, checks: checks, provider: provider);
            Future<Object?> outcome() async {
              try {
                return (await source.fetch(_request(0, 0))).items.length;
              } on Object catch (failure) {
                return failure;
              }
            }

            final why = '${provider.id}: $error, empty: $empty';
            for (final state in [
              HostCheckState.needsPerson,
              HostCheckState.checking,
            ]) {
              checks.checks
                ..clear()
                ..add(check(state, now));
              expect(
                await outcome(),
                isA<GridFetchFailed>()
                    .having(
                      (it) => it.reason,
                      'reason',
                      FailureReason.needsCheck,
                    )
                    .having((it) => it.host, 'host', 'site.test'),
                reason: '$why, $state',
              );
            }
            // An old one, another provider's, one that has cleared: as before.
            for (final other in [
              check(HostCheckState.needsPerson, before),
              check(HostCheckState.needsPerson, now, of: 'js:another'),
              check(HostCheckState.cleared, now),
            ]) {
              checks.checks
                ..clear()
                ..add(other);
              expect(
                await outcome(),
                error ?? (empty ? 0 : isA<GridUnavailable>()),
                reason: '$why, $other',
              );
            }
          }
          // A read that was let go of stays one.
          final sources = FakeHomeSources()
            ..sectionError = ExtensionCancelled(plugin);
          final checks = FakeHostChecks()
            ..checks.add(check(HostCheckState.needsPerson, now));
          await expectLater(
            _source(
              sources,
              checks: checks,
              provider: provider,
            ).fetch(_request(0, 0)),
            throwsA(isA<ExtensionCancelled>()),
          );
        }
      });
    },
  );

  test("it never cancels the request's scope", () async {
    final sources = FakeHomeSources()..sectionItems['Popular'] = _popular(60);
    final seeded = _source(sources, seed: _popular(40));
    final unseeded = _source(sources);
    for (final (source, page, loaded, what) in [
      (seeded, 0, 0, 'the seed'),
      (seeded, 1, 40, "a seeded grid's read"),
      (unseeded, 0, 0, 'a read'),
      (unseeded, 1, 40, 'a slice'),
    ]) {
      final scope = CallScope();
      final reads = sources.sectionReads.length;
      await source.fetch(_request(page, loaded, scope: scope));
      expect(scope.isCancelled, isFalse, reason: what);
      if (sources.sectionReads.length > reads) {
        // Asked under the request's own scope, which the seam never cancels.
        expect(sources.sectionReads.last.scope, same(scope), reason: what);
      }
    }
    // Nor when the section is gone, or its read fails.
    final gone = CallScope();
    await expectLater(
      _source(FakeHomeSources()).fetch(_request(0, 0, scope: gone)),
      throwsA(isA<GridUnavailable>()),
    );
    expect(gone.isCancelled, isFalse);
    final failing = CallScope();
    sources.sectionError = ExtensionFailed(alphaBase.plugin, 'down');
    await expectLater(
      _source(sources).fetch(_request(0, 0, scope: failing)),
      throwsA(isA<ExtensionFailed>()),
    );
    expect(failing.isCancelled, isFalse);
  });

  group("a CloudStream section goes on with its extension's own pages:", () {
    const goesOn = (request: 3, hasNext: true);

    test('what the seed left of the first page, then a page a call, until the '
        'extension says that none follows', () async {
      final sources = FakeHomeSources()
        ..sectionItems['Popular'] = _cs(1, 60)
        ..sectionPages['Popular'] = [_cs(61, 85), _cs(86, 140)]
        ..sectionRequest = 3;
      final pager = _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 40), paging: goesOn),
      );
      expect(await pager.next(), _named(1, 40));
      expect(pager.more, isTrue);
      expect(sources.sectionReads, isEmpty);
      expect(await pager.next(), _named(41, 60));
      expect(pager.more, isTrue);
      expect(await pager.next(), _named(61, 85));
      expect(pager.more, isTrue);
      expect(await pager.next(), _named(86, 140), reason: 'as it gave it');
      expect(pager.more, isFalse);
      expect(_reads(sources), [(1, 3), (2, 3), (3, 3)]);
    });

    test('a first page that Home showed whole is not asked again', () async {
      final sources = FakeHomeSources()
        ..sectionItems['Popular'] = _cs(1, 20)
        ..sectionPages['Popular'] = [_cs(21, 40)];
      final pager = _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 20), paging: goesOn),
      );
      expect(await pager.next(), _named(1, 20));
      expect(pager.more, isTrue);
      expect(await pager.next(), _named(21, 40));
      expect(pager.more, isFalse);
      expect(_reads(sources), [(2, 3)]);

      // One whose extension said that it is all: nothing is asked.
      final all = _Pager(
        _source(
          sources,
          provider: homeCs,
          seed: _cs(1, 20),
          paging: (request: 3, hasNext: false),
        ),
      );
      await all.next();
      expect(all.more, isFalse);
      expect(sources.sectionReads, hasLength(1));
    });

    test("a stored rail doesn't know: the first page tells, and its request is "
        'known from then on', () async {
      final sources = FakeHomeSources()
        ..sectionItems['Popular'] = _cs(1, 20)
        ..sectionPages['Popular'] = [_cs(21, 40), _cs(41, 60)]
        ..sectionRequest = 5;
      final pager = _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 20)),
      );
      await pager.next();
      expect(pager.more, isTrue);
      expect(await pager.next(), _named(21, 40), reason: 'in one go');
      expect(await pager.next(), _named(41, 60));
      expect(pager.more, isFalse);
      expect(_reads(sources), [(1, null), (2, 5), (3, 5)]);

      // And one with no page after it ends quietly at what it shows.
      sources.sectionPages['Popular'] = [];
      final short = _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 20)),
      );
      await short.next();
      expect(await short.next(), isEmpty);
      expect(short.more, isFalse);
    });

    test(
      'a title that the list has, or that comes twice, is left out',
      () async {
        final sources = FakeHomeSources()
          ..sectionItems['Popular'] = _cs(1, 20)
          ..sectionPages['Popular'] = [
            [..._cs(15, 30), ..._cs(28, 30)],
            _cs(29, 45),
          ];
        final pager = _Pager(
          _source(sources, provider: homeCs, seed: _cs(1, 20), paging: goesOn),
        );
        await pager.next();
        expect(await pager.next(), _named(21, 30));
        expect(await pager.next(), _named(31, 45));
      },
    );

    test('one that gives its first page for every other ends after one '
        'call', () async {
      final sources = FakeHomeSources()
        ..sectionItems['Popular'] = _cs(1, 20)
        ..sectionPages['Popular'] = [_cs(1, 20), _cs(1, 20)]
        ..alwaysHasNext = true;
      final pager = _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 20), paging: goesOn),
      );
      await pager.next();
      expect(await pager.next(), isEmpty);
      expect(pager.more, isFalse);
      expect(_reads(sources), [(2, 3)]);
    });

    test("its own error at the second page is the end; at a later one, or a "
        "network's at any, it is the page's failure, and Retry asks for the "
        'same page', () async {
      final plugin = homeCs.plugin;
      final own = ExtensionFailed(plugin, 'no such page');
      final offline = ExtensionNetworkFailed(plugin, 'home.test');
      FakeHomeSources made() => FakeHomeSources()
        ..sectionItems['Popular'] = _cs(1, 20)
        ..sectionPages['Popular'] = [_cs(21, 40), _cs(41, 60)];
      _Pager over(FakeHomeSources sources) => _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 20), paging: goesOn),
      );

      final without = made();
      final ended = over(without);
      await ended.next();
      without.sectionError = own;
      expect(await ended.next(), isEmpty);
      expect(ended.more, isFalse);

      final sources = made();
      final pager = over(sources);
      await pager.next();
      sources.sectionError = offline;
      await expectLater(pager.next(), throwsA(same(offline)));
      sources.sectionError = null;
      expect(await pager.next(), _named(21, 40));
      sources.sectionError = own;
      await expectLater(pager.next(), throwsA(same(own)));
      sources.sectionError = null;
      expect(await pager.next(), _named(41, 60));
      expect(_reads(sources), [(2, 3), (2, 3), (3, 3), (3, 3)]);
    });

    test('a list that comes back with a source built anew goes on at the page '
        'after its last', () async {
      final sources = FakeHomeSources()
        ..sectionItems['Popular'] = _cs(1, 60)
        ..sectionPages['Popular'] = [_cs(61, 80), _cs(81, 100)];
      final before = _Pager(
        _source(sources, provider: homeCs, seed: _cs(1, 40), paging: goesOn),
      );
      for (var i = 0; i < 3; i++) {
        await before.next();
      }
      expect(before.items, hasLength(80));
      sources.sectionReads.clear();

      final after = _Pager(
        _source(sources, provider: homeCs, paging: goesOn),
        pages: before.pages,
        sent: before.sent,
        items: before.items,
      );
      expect(await after.next(), _named(81, 100));
      expect(after.more, isFalse);
      expect(_reads(sources), [(3, 3)]);
    });
  });
}
