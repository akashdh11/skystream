// Plan 4E, 4E-R5: several episodes saved at once from the bar of those that are
// ticked. The person picks a link for the first; the others are queued behind it
// without one, each to find its own when its turn is near. Every address is
// synthetic, and nothing is fetched.
import 'dart:async';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfButton, NfMenuRow, NfToolbar;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show StremioQueryOutcome, StremioStreamsProgress, StremioVideo;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart' show DebridWhy;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/application/several_downloads.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show titleSelectStop;
import 'package:skystream/features/title/presentation/selection_bar.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_title_downloads.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

final _l10n = AppLocalizationsEn();

const _download = '$selectionBar.download';
const _queued = DownloadState(phase: DownloadPhase.queued);
const _saved = DownloadState(phase: DownloadPhase.done);
const _failed = DownloadState(
  phase: DownloadPhase.failed,
  problem: DownloadProblem.noLink,
);

const _first = StreamResult(
  url: 'https://cdn.test/one.mkv',
  source: 'One',
  quality: 1080,
);
const _second = StreamResult(url: 'https://cdn.test/two.mkv', source: 'Two');
const _torrent = StreamResult(
  url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
  source: 'One',
);

/// Two seasons of three, of which the last isn't out yet.
LoadedTitle _series() => skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: [
    ...episodesOf(3),
    ...episodesOf(2, season: 2),
    Episode(
      name: 'Episode 3',
      url: 'https://site.test/s2e3',
      season: 2,
      episode: 3,
      airDate: '2999-01-01',
    ),
  ],
);

/// A series' page on which episodes are ticked and saved.
class _Page {
  _Page(this.page, this.downloads);

  final OpenPage page;
  final FakeTitleDownloads downloads;

  WidgetTester get tester => page.tester;

  static Future<_Page> open(
    WidgetTester tester, {
    LoadedTitle? title,
    Map<int, DownloadState> states = const {},
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    void Function(OpenPage page)? prepare,
    List<Override> more = const [],
  }) async {
    final loaded = title ?? _series();
    final given = FakeTitleDownloads();
    for (final MapEntry(key: at, value: state) in states.entries) {
      given.put(
        DownloadId.of(playedItemOf(loaded), loaded.item.episodes![at]),
        state,
      );
    }
    final page = await openTitle(
      tester,
      loaded,
      downloads: given,
      preset: preset,
      window: preset == FormFactorPreset.phonePortrait
          ? const Size(390, 1600)
          : null,
      prepare: prepare,
      more: more,
    );
    await page.land();
    final opened = _Page(page, given);
    await opened.rest();
    return opened;
  }

  List<Episode> get episodes => page.loaded.item.episodes!;

  /// Never `pumpAndSettle`: a spinner is never still.
  Future<void> rest() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(String stop) async {
    await tester.tap(findStop(stop));
    await rest();
  }

  Future<void> tick(List<int> numbers) async {
    for (final n in numbers) {
      await tap('title-episode-1-$n');
    }
  }

  Future<void> button(String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NfAlert),
        matching: find.widgetWithText(NfButton, label),
      ),
    );
    await rest();
  }

  Future<void> send(List<StreamResult> links) async {
    page.calls.providerCalls.last.answer(links);
    await rest();
  }

  /// The panel's search for the first episode ends with one link.
  Future<void> sendStremio() async {
    final call = page.calls.stremioCalls.last;
    call.send(
      StremioStreamsProgress(
        statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
        streams: [stremioStream(addonA, 'https://cdn.test/a.mkv')],
        ids: const ['tt1:1:1'],
        isLoading: false,
      ),
    );
    await call.close();
    await rest();
  }

  bool get isSelecting => findStop('$selectionBar.close').evaluate().isNotEmpty;

  /// What was asked to be saved: each episode's address, and by which link: its
  /// own, or one like it.
  List<(String, String?, String?)> get asked => [
    for (final request in downloads.requests)
      (
        Uri.parse(request.episode!.url).path,
        request.link?.source,
        request.like?.source,
      ),
  ];

  /// Lets a toast go.
  Future<void> quiet() => tester.pump(const Duration(seconds: 10));
}

/// A Stremio series of three, with one add-on.
Future<_Page> _openStremio(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final page = await _Page.open(
    tester,
    title: stremioLoaded(
      type: 'series',
      moviedbId: 1396,
      videos: const [
        StremioVideo(id: 'tt1:1:1', title: 'One', season: 1, episode: 1),
        StremioVideo(id: 'tt1:1:2', title: 'Two', season: 1, episode: 2),
        StremioVideo(id: 'tt1:1:3', title: 'Three', season: 1, episode: 3),
      ],
    ),
    preset: preset,
    prepare: (page) => page.calls.switchOn(addons: 1, scrapers: 0),
  );
  await letLand(tester);
  return page;
}

/// Goes to the first episode with the remote, and begins selecting with it.
Future<void> _selectFirst(_Page page) async {
  final tester = page.tester;
  for (var i = 0; i < 6 && focusedStopId() != 'title-episode-1-1'; i++) {
    await press(tester, 'D');
    await page.rest();
  }
  await press(tester, 'M');
  await page.rest();
  await tester.tap(find.widgetWithText(NfMenuRow, 'Select'));
  await page.rest();
}

void main() {
  setUpAll(loadAppTestFonts);

  // What the quality setting asks: Wi-Fi's, or mobile data's.
  const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(network, (_) async => ['wifi']),
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(network, null),
  );

  group('from a provider', () {
    testWidgets('the first of them is asked for its link, whatever was ticked '
        'first, and the others are queued behind it, to find one like '
        'that', (tester) async {
      final page = await _Page.open(tester);
      await page.tap(titleSelectStop);
      await page.tick([3, 1, 2]);
      await page.tap(_download);
      expect(page.page.calls.providerCalls, hasLength(1));
      expect(page.page.calls.providerCalls.single.url, page.episodes[0].url);
      await page.send([_first]);
      expect(find.textContaining('S1 E1'), findsWidgets);
      expect(
        find.text('Then 2 more episodes, each from a source like this one'),
        findsOneWidget,
      );
      expect(page.downloads.requests, isEmpty);
      expect(page.isSelecting, isTrue);

      await page.button(_l10n.downloadNow);
      expect(page.asked, [
        ('/s1e1', 'One', null),
        ('/s1e2', null, 'One'),
        ('/s1e3', null, 'One'),
      ]);
      expect(page.isSelecting, isFalse);
      expect(find.text('Downloading 3 episodes'), findsOneWidget);
      // Nobody is asked for the links of the others now.
      expect(page.page.calls.providerCalls, hasLength(1));
      await page.quiet();
    });

    testWidgets('those that are saved, on their way or not out yet are passed '
        'over, and one that failed is begun anew', (tester) async {
      final page = await _Page.open(
        tester,
        states: {0: _saved, 1: _failed, 3: _queued},
      );
      await page.tap(titleSelectStop);
      await page.tap('$selectionBar.all');
      await page.tap('$selectionBar.all');
      expect(find.text('6 selected'), findsOneWidget);
      await page.tap(_download);
      expect(page.page.calls.providerCalls.single.url, page.episodes[1].url);
      await page.send([_first]);
      await page.button(_l10n.downloadNow);
      expect(page.asked, [
        ('/s1e2', 'One', null),
        ('/s1e3', null, 'One'),
        ('/s2e2', null, 'One'),
      ]);
      await page.quiet();
    });

    testWidgets('one alone is saved as from its own control, and ends '
        'selecting', (tester) async {
      final page = await _Page.open(tester);
      await page.tap(titleSelectStop);
      await page.tick([2]);
      await page.tap(_download);
      await page.send([_first]);
      expect(find.textContaining('more episode'), findsNothing);
      await page.button(_l10n.downloadNow);
      expect(page.asked, [('/s1e2', 'One', null)]);
      expect(page.isSelecting, isFalse);
      expect(find.text('Downloading 1 episode'), findsOneWidget);
      await page.quiet();
    });

    testWidgets('one alone from a torrent that debrid still fetches: the toast '
        'says that, and not that it is downloading', (tester) async {
      final debrid = FakeDebridService();
      final page = await _Page.open(
        tester,
        more: debridOverrides(debridOn, debrid),
      );
      page.downloads.onCheck = (_) =>
          const DownloadCheck(problem: DownloadProblem.unsupported);
      await page.tap(titleSelectStop);
      await page.tick([2]);
      await page.tap(_download);
      await page.send([_torrent]);
      await page.button(_l10n.downloadNow);
      debrid.refuse(DebridWhy.fetching);
      await page.rest();
      expect(page.asked, [('/s1e2', 'One', null)]);
      expect(page.isSelecting, isFalse);
      expect(find.text('Your debrid service is fetching this'), findsOneWidget);
      expect(find.textContaining('Downloading'), findsNothing);
      await page.quiet();
    });

    testWidgets('with nothing to save Download is off, and Cancel saves none '
        'and leaves them ticked', (tester) async {
      final page = await _Page.open(tester, states: {0: _saved});
      await page.tap(titleSelectStop);
      await page.tap(_download);
      await page.tick([1]);
      await page.tap(_download);
      expect(page.page.calls.providerCalls, isEmpty);
      await page.tick([2, 3]);
      await page.tap(_download);
      await page.send([_first]);
      await page.button('Cancel');
      expect(page.downloads.requests, isEmpty);
      expect(page.isSelecting, isTrue);
      expect(find.text('3 selected'), findsOneWidget);
    });

    testWidgets('another link than the first pick is the one the others go '
        'by', (tester) async {
      final page = await _Page.open(tester);
      page.downloads.onCheck = (link) => DownloadCheck(
        problem: link.source == 'One' ? DownloadProblem.linkExpired : null,
      );
      await page.tap(titleSelectStop);
      await page.tick([1, 2]);
      await page.tap(_download);
      await page.send([_first, _second]);
      expect(
        find.text('${_l10n.titleSelectSource} · First of 2'),
        findsOneWidget,
      );
      await page.tap('pick-link.0');
      await page.button(_l10n.selectAnotherSource);
      await page.tap('pick-link.0');
      await page.button(_l10n.downloadNow);
      expect(page.asked, [('/s1e1', 'Two', null), ('/s1e2', null, 'Two')]);
      await page.quiet();
    });

    testWidgets('without a link for the first it is said which that is, and '
        'they stay ticked', (tester) async {
      final page = await _Page.open(tester);
      await page.tap(titleSelectStop);
      await page.tick([1, 2]);
      await page.tap(_download);
      await page.send(const []);
      expect(find.text('No sources found'), findsOneWidget);
      expect(
        find.textContaining('First of 2 · Hollow Peak · S1 E1'),
        findsOneWidget,
      );
      await page.button('Close');
      expect(page.downloads.requests, isEmpty);
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('the others are queued also when the first had been begun '
        'elsewhere', (tester) async {
      final page = await _Page.open(tester);
      page.downloads.onStart = (request) =>
          request.link == null ? null : DownloadStart.alreadyThere;
      await page.tap(titleSelectStop);
      await page.tick([1, 2]);
      await page.tap(_download);
      await page.send([_first]);
      await page.button(_l10n.downloadNow);
      expect(page.asked, [('/s1e1', 'One', null), ('/s1e2', null, 'One')]);
      expect(page.isSelecting, isFalse);
      expect(find.text('Downloading 2 episodes'), findsOneWidget);
      await page.quiet();
    });

    testWidgets('one alone that had been begun elsewhere shows how that one is '
        'doing, and nothing says that debrid fetches it', (tester) async {
      final debrid = FakeDebridService();
      final page = await _Page.open(
        tester,
        more: debridOverrides(debridOn, debrid),
      );
      page.downloads
        ..onCheck = ((_) =>
            const DownloadCheck(problem: DownloadProblem.unsupported))
        ..onStart = (request) {
          page.downloads.put(
            DownloadId.of(request.item, request.episode),
            const DownloadState(phase: DownloadPhase.running),
          );
          return null;
        };
      await page.tap(titleSelectStop);
      await page.tick([2]);
      await page.tap(_download);
      await page.send([_torrent]);
      await page.button(_l10n.downloadNow);
      debrid.refuse(DebridWhy.fetching);
      await page.rest();
      expect(page.isSelecting, isFalse);
      expect(
        find.descendant(
          of: find.byType(NfAlert),
          matching: find.text('Downloading'),
        ),
        findsOneWidget,
      );
      expect(find.text('Your debrid service is fetching this'), findsNothing);
      await page.quiet();
    });

    testWidgets('it is said when not all of them could be queued', (
      tester,
    ) async {
      final page = await _Page.open(tester);
      page.downloads.onStart = (_) =>
          page.downloads.requests.length > 2 ? DownloadStart.noSpace : null;
      await page.tap(titleSelectStop);
      await page.tick([1, 2, 3]);
      await page.tap(_download);
      await page.send([_first]);
      await page.button(_l10n.downloadNow);
      expect(page.asked, hasLength(3));
      expect(
        find.text('Only 2 of 3 episodes could be added to your downloads.'),
        findsOneWidget,
      );
      await page.quiet();
    });

    testWidgets('the others are queued also when the page has gone', (
      tester,
    ) async {
      final page = await _Page.open(tester);
      final gate = Completer<DownloadStart?>();
      page.downloads.onStart = (request) =>
          request.link == null ? gate.future : null;
      await page.tap(titleSelectStop);
      await page.tick([1, 2, 3]);
      await page.tap(_download);
      await page.send([_first]);
      await page.button(_l10n.downloadNow);
      expect(page.asked, hasLength(2), reason: 'one after the other');
      page.page.isOpen.value = false;
      await page.rest();
      gate.complete();
      await page.rest();
      expect(page.asked, hasLength(3));
      expect(find.text('Downloading 3 episodes'), findsOneWidget);
      await page.quiet();
    });
  });

  testWidgets('without downloads to offer there is no such button', (
    tester,
  ) async {
    final bare = await openTitle(
      tester,
      _series(),
      window: const Size(390, 1600),
    );
    await bare.land();
    await tester.tap(findStop(titleSelectStop));
    await tester.pumpAndSettle();
    expect(findStop('$selectionBar.watched'), findsOneWidget);
    expect(findStop(_download), findsNothing);
  });

  testWidgets("a Stremio series: the panel says that the first of them is "
      'picked for, and one press there saves them all', (tester) async {
    final page = await _openStremio(tester);
    await page.tap(titleSelectStop);
    await page.tick([1, 3]);
    await page.tap(_download);
    await page.sendStremio();
    expect(find.textContaining('First of 2'), findsOneWidget);
    final card = tester.widget<SourceCard>(find.byType(SourceCard));
    await page.tap('sources.${card.row.id}');
    await page.rest();
    expect(find.byType(SourceList), findsNothing);
    final [first, other] = page.downloads.requests;
    expect(first.link!.url, 'https://cdn.test/a.mkv');
    expect(first.episode!.episode, 1);
    expect(first.item.streamAddonUrl, addonA.id.id);
    expect(other.like!.providerName, first.link!.providerName);
    expect(other.link, isNull);
    expect(other.episode!.episode, 3);
    // Whichever add-on it is then found at.
    expect(other.item.streamAddonUrl, isNull);
    expect(page.isSelecting, isFalse);
    expect(find.text('Downloading 2 episodes'), findsOneWidget);
    expect(find.textContaining('Download started'), findsNothing);
    await page.quiet();
  });

  testWidgets('a panel that is closed without a pick saves nothing, and they '
      'stay ticked', (tester) async {
    final page = await _openStremio(tester);
    await page.tap(titleSelectStop);
    await page.tick([1, 3]);
    await page.tap(_download);
    await page.sendStremio();
    await page.tap('sources-close');
    expect(find.byType(SourceList), findsNothing);
    expect(page.downloads.requests, isEmpty);
    expect(find.text('2 selected'), findsOneWidget);
  });

  group('on a TV', () {
    for (final (count, keys, last) in const [(2, 'RO', 2), (1, '', 1)]) {
      testWidgets(
        'after a pick in the panel for $count the focus is on the last '
        'episode',
        (tester) async {
          final page = await _openStremio(tester, preset: FormFactorPreset.tv);
          await _selectFirst(page);
          if (keys.isNotEmpty) await press(tester, keys);
          await press(tester, 'U');
          await press(tester, 'RR');
          expectFocus(_download);
          await press(tester, 'O');
          await page.rest();
          await page.sendStremio();
          final card = tester.widget<SourceCard>(find.byType(SourceCard));
          expectFocus('sources.${card.row.id}');
          await press(tester, 'O');
          await page.rest();
          await page.rest();
          expect(find.byType(SourceList), findsNothing);
          expect(page.downloads.requests, hasLength(count));
          expect(page.isSelecting, isFalse);
          expectFocus('title-episode-1-$last');
          await page.quiet();
        },
      );
    }

    testWidgets('it stands after Unwatched, and the focus is on the last '
        'episode afterwards', (tester) async {
      final page = await _Page.open(tester, preset: FormFactorPreset.tv);
      await _selectFirst(page);
      await press(tester, 'RO');
      await press(tester, 'U');
      expectFocus('$selectionBar.watched');
      await press(tester, 'RR');
      expectFocus(_download);
      await press(tester, 'O');
      await page.rest();
      await page.send([_first]);
      expectFocus('alert.go');
      await press(tester, 'O');
      await page.rest();
      expect(page.asked, [('/s1e1', 'One', null), ('/s1e2', null, 'One')]);
      expect(page.isSelecting, isFalse);
      expectFocus('title-episode-1-2');
      await page.quiet();
    });

    testWidgets("it is in a held episode's menu too, off where there is "
        'nothing to save', (tester) async {
      final page = await _Page.open(
        tester,
        preset: FormFactorPreset.tv,
        states: {0: _saved},
      );
      await _selectFirst(page);
      // Off it says why.
      NfMenuRow row() =>
          tester.widget(find.widgetWithText(NfMenuRow, 'Downloaded'));
      await press(tester, 'M');
      await page.rest();
      expect(row().onPressed, isNull);
      await press(tester, 'B');
      await page.rest();
      await press(tester, 'ROM');
      await page.rest();
      await tester.tap(find.widgetWithText(NfMenuRow, 'Download'));
      await page.rest();
      expect(page.page.calls.providerCalls.single.url, page.episodes[1].url);
      await page.send([_first]);
      await press(tester, 'O');
      await page.rest();
      expect(page.asked, [('/s1e2', 'One', null)]);
      expectFocus('title-episode-1-2');
      await page.quiet();
    });
  });

  group('a Download that is off says why', () {
    Future<_Page> openSome(
      WidgetTester tester, {
      required FormFactorPreset preset,
    }) => _Page.open(tester, preset: preset, states: {0: _saved, 1: _queued});

    String word(WidgetTester tester) => tester
        .widget<NfToolbar>(find.byType(NfToolbar))
        .actions
        .singleWhere((action) => action.id == 'download')
        .label;

    testWidgets('on a TV in its place, where the focus can go and a press does '
        'nothing', (tester) async {
      final page = await openSome(tester, preset: FormFactorPreset.tv);
      await _selectFirst(page);
      expect(word(tester), 'Downloaded');
      await press(tester, 'URR');
      expectFocus(_download);
      expect(
        find.descendant(of: findStop(_download), matching: find.byType(Text)),
        findsOneWidget,
        reason: 'the word stands there, not the sign alone',
      );
      await press(tester, 'O');
      await page.rest();
      expect(page.page.calls.providerCalls, isEmpty);
      expect(page.isSelecting, isTrue);
      expectFocus(_download);
      // One that is saved and one that waits for its turn.
      await press(tester, 'DROU');
      expect(word(tester), 'In progress');
      // With one more that can be saved it says what it does.
      await press(tester, 'DROU');
      expect(word(tester), 'Download');
      await press(tester, 'RR');
      expectFocus(_download);
    });

    testWidgets('with nothing ticked it is passed over, as those beside it', (
      tester,
    ) async {
      await openSome(tester, preset: FormFactorPreset.tv);
      for (var i = 0; i < 6 && focusedStopId() != 'title-episode-1-1'; i++) {
        await press(tester, 'D');
      }
      await press(tester, 'U');
      for (var i = 0; i < 6 && focusedStopId() != titleSelectStop; i++) {
        await press(tester, 'R');
      }
      await press(tester, 'O');
      expect(find.text('0 selected'), findsOneWidget);
      expect(word(tester), 'Download');
      await press(tester, 'U');
      expectFocus('$selectionBar.all');
      await press(tester, 'RRR');
      expectFocus('$selectionBar.all');
    });

    testWidgets('of episodes that are not out yet', (tester) async {
      final page = await _Page.open(
        tester,
        title: skyLoaded(
          title: 'Hollow Peak',
          type: MultimediaContentType.series,
          episodes: [
            for (var n = 1; n <= 3; n++)
              Episode(
                name: 'Episode $n',
                url: 'https://site.test/s1e$n',
                season: 1,
                episode: n,
                airDate: n == 1 ? null : '2999-01-01',
              ),
          ],
        ),
        states: {0: _saved},
      );
      await page.tap(titleSelectStop);
      await page.tick([1, 2]);
      expect(word(tester), 'Not out yet');
      await page.tick([1]);
      expect(word(tester), 'Not out yet');
      await page.tick([1, 2]);
      expect(word(tester), 'Downloaded');
    });
  });

  test('1,200 are queued in their order, each once', () async {
    final downloads = FakeTitleDownloads();
    final all = episodesOf(1200);
    final item = playedItemOf(
      skyLoaded(type: MultimediaContentType.series, episodes: all),
    );
    final queued = await queueLike(
      _first,
      all.sublist(1),
      downloads: downloads,
      item: (_) => item,
    );
    expect(queued, 1199);
    expect(
      [for (final request in downloads.requests) request.episode!.episode],
      [for (var n = 2; n <= 1200; n++) n],
    );
  });
}
