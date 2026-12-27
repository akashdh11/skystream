// The search for subtitles online, as a page of the options panel: what is
// asked of the sources and when, where the focus is, and what a pick does.
//
// The app's own search runs here, over sources of the test. Only the fetching
// of a file, which needs a network and a folder, is the test's.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfChip, NfSkeleton, NfTextField, TvTextEntry;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo, TrackRef, TrackType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        focusedStopId,
        press,
        skipGoldens;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/widgets/quiet_row.dart' show nameInParts;
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/subtitle_languages_provider.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/subtitle_search_target.dart';
import 'package:skystream/features/player/domain/subtitle_source_fault.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_row_tile.dart'
    show PanelOptionTile;
import 'package:skystream/features/player/presentation/screen/panel/subtitle_search_page.dart';

import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/app_golden.dart' show loadAppTestFonts;
import 'panel_tab_stage.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phoneLandscape;
const _desktop = FormFactorPreset.desktop;

const _episode = SubtitleSearchTarget(
  title: 'The Show',
  imdbId: 'tt0903747',
  tmdbId: 1396,
  season: 2,
  episode: 5,
  isFilm: false,
);
const _next = SubtitleSearchTarget(
  title: 'The Show',
  imdbId: 'tt0903747',
  tmdbId: 1396,
  season: 2,
  episode: 6,
);
const _file = SubtitleSearchTarget(title: 'Home.Video.2019.mkv');

const _refused = SubtitleSourceFault(
  'SubDL',
  ServiceRefused(ServiceRefusal.key),
);

const _go = 'player.panel.search.go';
const _field = 'player.panel.search.field';
String _chip(String name) => 'player.panel.search.language.$name';
String _result(String id, {String source = 'One'}) =>
    'player.panel.results.$source.$id';

OnlineSubtitle _found(String id, {String source = 'One'}) => OnlineSubtitle(
  id: id,
  name: 'The.Show.$id.srt',
  language: 'en',
  source: source,
  downloadUrl: 'https://a.test/$id',
);

typedef _Asked = ({
  String query,
  String? imdbId,
  int? tmdbId,
  int? season,
  int? episode,
  bool? isFilm,
  String? language,
});

/// A source that notes what it is asked, and answers by [answers].
class _Source extends SubtitleProvider {
  _Source(this.name, [FutureOr<List<OnlineSubtitle>> Function(int)? answers])
    : _answers = answers ?? ((n) => [_found('$n')]);

  @override
  final String name;
  final FutureOr<List<OnlineSubtitle>> Function(int count) _answers;
  final List<_Asked> asked = [];

  @override
  String get idPrefix => name;

  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    asked.add((
      query: query,
      imdbId: imdbId,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      isFilm: isFilm,
      language: language,
    ));
    return _answers(asked.length);
  }

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async => null;
}

/// The app's search, but for the fetching: [fetch] answers for it, and
/// [fetchedFor] notes of which episode, and at which rate.
class _Search extends SubtitleSearch {
  _Search(this.fetch, this.fetchedFor);

  final Future<String?> Function(OnlineSubtitle subtitle) fetch;
  final List<(int?, int?, double?)> fetchedFor;

  @override
  Future<String?> downloadAndPrepare(
    OnlineSubtitle subtitle, {
    int? season,
    int? episode,
    double? frameRate,
  }) {
    fetchedFor.add((season, episode, frameRate));
    return fetch(subtitle);
  }
}

class _Entry implements TvTextEntry {
  _Entry(this.answer);

  String? answer;

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async => answer;
}

void main() {
  late Preferences prefs;
  late SideCarSubtitles files;
  late List<(int?, int?, double?)> fetchedFor;

  /// Opens the page the way a person does, from the Subtitles tab.
  Future<PanelTabStage> open(
    WidgetTester tester,
    FormFactorPreset preset, {
    SubtitleSearchTarget? target,
    required List<_Source> sources,
    Future<String?> Function(OnlineSubtitle subtitle)? fetch,
    Map<String, Object> kept = const {},
    String? written,
    Locale? locale,
    List<String>? languages,
    bool takesFiles = false,
    bool focusOnOpen = true,
    bool settle = true,
    double text = 1,
  }) async {
    prefs = await testPreferences(kept);
    fetchedFor = [];
    SubtitleSearch.debugProviders = sources;
    addTearDown(() => SubtitleSearch.debugProviders = null);
    files = SideCarSubtitles(
      fetch: (_, _) async =>
          utf8.encode('1\n00:00:01,000 --> 00:00:04,000\nHello\n'),
    );
    addTearDown(files.dispose);
    final stage =
        PanelTabStage(
            PanelData(subtitleTarget: target),
            capabilities: FakePlayerEngine.everything.copyWith(
              externalSubtitles: takesFiles,
            ),
          )
          ..sideCars = files
          ..entry = _Entry(written)
          ..focusOnOpen = focusOnOpen
          ..preferences = prefs
          ..overrides = [
            subtitleSearchProvider.overrideWith(
              () => _Search(fetch ?? (_) async => '/tmp/found.srt', fetchedFor),
            ),
            if (languages != null)
              subtitleLanguagesProvider.overrideWithValue(languages),
          ];
    stage.actions = EngineTrackActions(stage.playback, sideCars: files);
    await stage.pump(
      tester,
      preset,
      tab: PlayerPanelTab.subtitles,
      locale: locale,
      text: text,
    );
    const row = 'player.panel.subtitles.search';
    for (var i = 0; focusedStopId() != row; i++) {
      expect(i, lessThan(6), reason: 'the row is within reach');
      await pressAndSettle(tester, 'D');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }
    return stage;
  }

  Iterable<String> results(WidgetTester tester) => tester
      .widgetList<PanelOptionTile>(find.byType(PanelOptionTile))
      .map((tile) => tile.row.title);

  /// What a screen reader is told as it changes.
  String news(WidgetTester tester) => tester
      .widget<Semantics>(
        find.descendant(
          of: find.byType(SubtitleSearchPage),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.liveRegion == true,
          ),
        ),
      )
      .properties
      .label!;

  final words = find.descendant(
    of: find.byType(NfTextField),
    matching: find.byType(EditableText),
  );

  group('What is asked:', () {
    testWidgets('with ids it searches as it opens, for this episode', (
      tester,
    ) async {
      final source = _Source('One');
      await open(tester, _tv, target: _episode, sources: [source]);
      expect(source.asked.single, (
        query: 'The Show',
        imdbId: 'tt0903747',
        tmdbId: 1396,
        season: 2,
        episode: 5,
        isFilm: false,
        language: 'en',
      ));
      expectFocus(_chip('en'));
      await pressAndSettle(tester, 'D');
      expectFocus(_result('1'));
    });

    testWidgets('a title alone waits for a person', (tester) async {
      final source = _Source('One');
      await open(tester, _tv, target: _file, sources: [source]);
      expect(source.asked, isEmpty);
      expect(
        find.text('Search for a title to find subtitles for it.'),
        findsOneWidget,
      );
      expectFocus(_go);
      await pressAndSettle(tester, 'O');
      expect(source.asked.single.query, _file.title);
      expect(source.asked.single.imdbId, isNull);
    });

    testWidgets('with no title the focus comes to the field, and a TV asks '
        'for the words', (tester) async {
      final source = _Source('One');
      await open(tester, _tv, sources: [source], written: 'Night Train');
      expectFocus(_field);
      await pressAndSettle(tester, 'O');
      expect(source.asked.single.query, 'Night Train');
      expectFocus(_go);
      await pressAndSettle(tester, 'D');
      expectFocus(_chip('en'));
    });

    testWidgets('other words leave the ids out, and the title brings them '
        'back', (tester) async {
      final source = _Source('One');
      await open(tester, _desktop, target: _episode, sources: [source]);
      for (final (text, id) in [
        ('Another Show', null),
        ('  The Show ', 'tt0903747'),
      ]) {
        await tester.enterText(words, text);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(source.asked.last.query, text.trim());
        expect(source.asked.last.imdbId, id);
        expect(source.asked.last.tmdbId, id == null ? null : 1396);
        expect(source.asked.last.episode, 5);
      }
    });
  });

  testWidgets('An empty field searches for nothing', (tester) async {
    final source = _Source('One');
    await open(tester, _desktop, target: _episode, sources: [source]);
    expect(source.asked, hasLength(1));
    for (final (text, count) in [('  ', 1), ('Night Train', 2)]) {
      await tester.enterText(words, text);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(source.asked, hasLength(count), reason: '"$text"');
    }
  });

  testWidgets('Tab goes round the page, and never into the tab under it', (
    tester,
  ) async {
    await open(tester, _desktop, target: _episode, sources: [_Source('One')]);
    final been = <String?>{};
    for (var i = 0; i < 16; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      been.add(focusedStopId());
    }
    expect(been, containsAll([_field, _go, _chip('en'), _result('1')]));
    expect(
      been.where(
        (stop) =>
            stop == null ||
            stop.startsWith('player.panel.subtitles.') ||
            stop.startsWith('player.panel.tabs.'),
      ),
      isEmpty,
    );
  });

  testWidgets('Under a thumb no keyboard comes up by itself, also without a '
      'title', (tester) async {
    for (final target in [_file, null]) {
      await open(
        tester,
        _phone,
        sources: [_Source('One')],
        target: target,
        focusOnOpen: false,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsNothing, reason: '$target');
      // A finger is down for a frame at least, in which the app sees that it is
      // one: the keys above were a keyboard's.
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Search online')),
      );
      await tester.pump();
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsOneWidget);
      expect(focusedStopId(), isNot(_field), reason: '$target');
      expect(tester.testTextInput.isVisible, isFalse, reason: '$target');
      await tester.tap(find.byType(NfTextField));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue, reason: 'asked for');
      for (var i = 0; find.byKey(PlayerKeys.panel).evaluate().isNotEmpty; i++) {
        expect(i, lessThan(4));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(tester.testTextInput.isVisible, isFalse, reason: 'it goes too');
    }
  });

  group('As the film goes on into the next episode', () {
    testWidgets('it searches for that one, and the focus stays in the '
        'page', (tester) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        _tv,
        target: _episode,
        sources: [source],
      );
      await pressAndSettle(tester, 'D');
      expectFocus(_result('1'));
      stage.data.value = const PanelData();
      await tester.pumpAndSettle();
      expect(source.asked, hasLength(1), reason: 'nobody knows what comes');
      stage.data.value = const PanelData(subtitleTarget: _next);
      await tester.pumpAndSettle();
      expect([for (final asked in source.asked) asked.episode], [5, 6]);
      expect(source.asked.last.imdbId, 'tt0903747');
      expect(results(tester), ['The.Show.2.srt']);
      expectFocus(_chip('en'));
    });

    testWidgets('a file for the last one is dropped on its way', (
      tester,
    ) async {
      final slow = Completer<String?>();
      final stage = await open(
        tester,
        _tv,
        target: _episode,
        sources: [_Source('One')],
        fetch: (_) => slow.future,
      );
      await press(tester, 'D O');
      stage.data.value = const PanelData(subtitleTarget: _next);
      await tester.pumpAndSettle();
      slow.complete('/tmp/slow.srt');
      await tester.pumpAndSettle();
      expect(files.tracks, isEmpty);
      expect(find.byType(NfTextField), findsOneWidget);
    });

    testWidgets('what a person wrote stays, and is searched for in it', (
      tester,
    ) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        _desktop,
        target: _episode,
        sources: [source],
      );
      await tester.enterText(words, 'Another Show');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      stage.data.value = const PanelData(subtitleTarget: _next);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(words).controller.text,
        'Another Show',
      );
      expect(source.asked.last.query, 'Another Show');
      expect(source.asked.last.imdbId, isNull);
      expect(source.asked.last.episode, 6);
    });
  });

  testWidgets('on a phone held sideways the field and a row fit over the '
      'keyboard, and a search puts it away', (tester) async {
    final source = _Source('One');
    await open(tester, _phone, target: _file, sources: [source]);
    await tester.tap(words);
    const keyboard = 220.0;
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboard * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final height =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.getRect(words).bottom, lessThan(height - keyboard));
    expect(find.byType(NfChip), findsNothing);

    await tester.tap(find.byMaterialTooltip('Search'));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(NfChip), findsWidgets);
    expect(source.asked.single.query, _file.title);
    expect(results(tester), ['The.Show.1.srt']);
  });

  group('The languages:', () {
    List<String> chips(WidgetTester tester) => [
      for (final chip in tester.widgetList<NfChip>(find.byType(NfChip)))
        chip.label,
    ];

    testWidgets("are the app's, English and those searched last; the last one "
        'is searched in', (tester) async {
      final source = _Source('One');
      await open(
        tester,
        _desktop,
        target: _episode,
        sources: [source],
        kept: {PrefKeys.playerSubtitleSearchLanguages.name: 'vi,ta'},
        locale: const Locale('hi'),
      );
      expect(chips(tester).take(4), [
        'English',
        'Hindi',
        'Vietnamese',
        'Tamil',
      ]);
      expect(source.asked.single.language, 'vi');
    });

    testWidgets('begin with the one that subtitles are wanted in', (
      tester,
    ) async {
      final source = _Source('One');
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [source],
        languages: ['ta', 'en'],
      );
      expect(chips(tester).take(2), ['Tamil', 'English']);
      expect(source.asked.single.language, 'ta');
      expectFocus(_chip('ta'));
    });

    testWidgets('a chip searches again in its language, which is kept', (
      tester,
    ) async {
      final source = _Source('One');
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [source],
        kept: {PrefKeys.playerSubtitleSearchLanguages.name: 'ta'},
      );
      expectFocus(_chip('ta'));
      await pressAndSettle(tester, 'L O');
      expectFocus(_chip('en'));
      expect([for (final asked in source.asked) asked.language], ['ta', 'en']);
      expect(prefs.peek(PrefKeys.playerSubtitleSearchLanguages), 'en,ta');
      await pressAndSettle(tester, 'O');
      expect(source.asked, hasLength(2), reason: 'it is searched in already');
    });

    testWidgets('the others are in a list, and the one picked gets a chip', (
      tester,
    ) async {
      final source = _Source('One');
      await open(tester, _desktop, target: _episode, sources: [source]);
      await tester.tap(find.text('All languages'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bengali'));
      await tester.pumpAndSettle();
      expect(source.asked.last.language, 'bn');
      expect(chips(tester), ['English', 'Bengali', 'All languages']);
      expect(prefs.peek(PrefKeys.playerSubtitleSearchLanguages), 'bn');
      expect(results(tester), ['The.Show.2.srt']);
    });

    testWidgets('with a remote the list has the focus, on the one searched in, '
        'and Back leaves it alone', (tester) async {
      final source = _Source('One');
      await open(tester, _tv, target: _episode, sources: [source]);
      expectFocus(_chip('en'));
      await pressAndSettle(tester, 'R O');
      expectFocus('player.panel.languages.en');
      expect(results(tester).take(3), ['English', 'Hindi', 'Bengali']);

      await pressAndSettle(tester, 'B');
      expect(find.byType(SubtitleSearchPage), findsOneWidget);
      expect(results(tester), ['The.Show.1.srt']);
      expectFocus(_chip('en'));
      expect(source.asked, hasLength(1));

      await pressAndSettle(tester, 'R O D D O');
      expect(source.asked.last.language, 'bn');
      expectFocus(_chip('bn'));
      expect(results(tester), ['The.Show.2.srt']);
      await pressAndSettle(tester, 'B');
      expect(find.byType(SubtitleSearchPage), findsNothing);
    });
  });

  testWidgets('rows that stand still while it searches', (tester) async {
    final late = Completer<List<OnlineSubtitle>>();
    await open(
      tester,
      _phone,
      target: _episode,
      sources: [_Source('One', (_) => late.future)],
      settle: false,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NfSkeleton), findsWidgets);
    expect(tester.binding.hasScheduledFrame, isFalse);
    late.complete([_found('1')]);
    await tester.pumpAndSettle();
    expect(find.byType(NfSkeleton), findsNothing);
    expect(results(tester), ['The.Show.1.srt']);
  });

  testWidgets('a source that is late adds its own below, and moves nothing', (
    tester,
  ) async {
    final late = Completer<List<OnlineSubtitle>>();
    await open(
      tester,
      _tv,
      target: _episode,
      sources: [
        _Source('Two', (_) => late.future),
        _Source('One', (_) => [_found('1'), _found('2')]),
      ],
    );
    await pressAndSettle(tester, 'D D');
    expectFocus(_result('2'));
    final at = tester.getRect(find.text(nameInParts('The.Show.2.srt')));
    late.complete([_found('3', source: 'Two')]);
    await tester.pumpAndSettle();
    expect(results(tester), [
      'The.Show.1.srt',
      'The.Show.2.srt',
      'The.Show.3.srt',
    ]);
    expectFocus(_result('2'));
    expect(tester.getRect(find.text(nameInParts('The.Show.2.srt'))), at);
  });

  testWidgets('finding nothing blames no account', (tester) async {
    // Searching takes none, and whoever is sent to Settings for one leaves the
    // film for nothing.
    final blame = RegExp(
      r'(OpenSubtitles|SubDL|SubSource).*Settings'
      r'|Settings.*(OpenSubtitles|SubDL|SubSource)',
      caseSensitive: false,
      dotAll: true,
    );
    expect(
      'Add an OpenSubtitles, SubDL or SubSource key in Settings to search',
      matches(blame),
    );
    final source = _Source('One', (_) => []);
    await open(tester, _phone, target: _episode, sources: [source]);
    expect(source.asked, hasLength(3), reason: 'ids, title, whole season');
    expect(
      find.text(
        lookupAppLocalizations(const Locale('en')).noSubtitlesFoundTryAnother,
      ),
      findsOneWidget,
    );
    expect(find.textContaining(blame), findsNothing);
  });

  testWidgets('a note over what it found is no stop', (tester) async {
    await open(
      tester,
      _tv,
      target: _episode,
      sources: [
        _Source('One', (n) => n < 3 ? [] : [_found('season')]),
      ],
    );
    expect(
      find.textContaining('These are for the whole season'),
      findsOneWidget,
    );
    expectFocus(_chip('en'));
    await pressAndSettle(tester, 'D');
    expectFocus(_result('season'));
    await pressAndSettle(tester, 'U');
    expectFocus(_chip('en'));
  });

  group('a key that is refused says so over what another source found,', () {
    const noKey =
        "SubDL doesn't accept your key. "
        'Enter it again under Settings, Accounts.';
    List<_Source> sources() => [
      _Source('One', (_) => [_found('1')]),
      _Source('SubDL', (_) => throw _refused),
    ];

    testWidgets('and is no stop', (tester) async {
      await open(tester, _tv, target: _episode, sources: sources());
      expect(find.text(noKey), findsOneWidget);
      expect(news(tester), '1 result\n$noKey');
      expectFocus(_chip('en'));
      await pressAndSettle(tester, 'D');
      expectFocus(_result('1'));
      await pressAndSettle(tester, 'U');
      expectFocus(_chip('en'));
    });

    testWidgets('which a screen reader hears once, and not again with every '
        'source that comes later', (tester) async {
      final late = Completer<List<OnlineSubtitle>>();
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [...sources(), _Source('Two', (_) => late.future)],
      );
      expect(news(tester), '1 result\n$noKey');
      // Within a second the words would still have it: see [SearchNews].
      await tester.pump(const Duration(seconds: 1));
      late.complete([_found('2')]);
      await tester.pumpAndSettle();
      expect(news(tester), '2 results');
      expect(find.text(noKey), findsOneWidget);
    });

    testWidgets('in the largest text too', (tester) async {
      await open(
        tester,
        FormFactorPreset.phonePortrait,
        target: _episode,
        sources: sources(),
        text: 2,
      );
      expect(find.text(noKey), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(results(tester), ['The.Show.1.srt']);
    });

    // Not with the focus on a row: the list holds that one where it is anyway.
    for (final (preset, text) in [
      (_tv, 1.0),
      (_tv, 2.0),
      (FormFactorPreset.phonePortrait, 1.0),
    ]) {
      testWidgets('but under it when it comes late, and moves nothing '
          '(${preset.name}, text ×$text)', (tester) async {
        final late = Completer<List<OnlineSubtitle>>();
        await open(
          tester,
          preset,
          target: _episode,
          sources: [
            _Source('One', (_) => [_found('1'), _found('2')]),
            _Source('SubDL', (_) => late.future),
          ],
          text: text,
        );
        expect(news(tester), '2 results');
        final first = tester.getRect(find.text(nameInParts('The.Show.1.srt')));

        await tester.pump(const Duration(milliseconds: 1100));
        late.completeError(_refused);
        await tester.pumpAndSettle();
        expect(news(tester), '2 results\n$noKey');
        expect(tester.getRect(find.text(nameInParts('The.Show.1.srt'))), first);
        await tester.scrollUntilVisible(
          find.text(noKey),
          80,
          scrollable: find
              .ancestor(
                of: find.text(nameInParts('The.Show.1.srt')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(
          tester.getTopLeft(find.text(noKey)).dy,
          greaterThan(
            tester.getBottomLeft(find.text(nameInParts('The.Show.2.srt'))).dy,
          ),
        );
        expect(tester.takeException(), isNull);
        if (preset != _tv) return;
        await pressAndSettle(tester, 'D');
        expectFocus(_result('1'));
      });
    }
  });

  testWidgets('says when it had to look further, over what it found', (
    tester,
  ) async {
    await open(
      tester,
      _phone,
      target: _episode,
      sources: [
        _Source('One', (n) => n < 3 ? [] : [_found('season')]),
      ],
    );
    expect(
      find.textContaining('These are for the whole season'),
      findsOneWidget,
    );
    expect(results(tester), ['The.Show.season.srt']);
  });

  group('Where only files of another title are found', () {
    OnlineSubtitle called(String name) => OnlineSubtitle(
      id: name,
      name: name,
      language: 'en',
      source: 'One',
      downloadUrl: 'https://a.test/file',
    );
    final others = [
      called('No release info'),
      called('Green.Lantern.Emerald.Knights.2011.DVDRip.XviD'),
    ];

    testWidgets('it says so over them, and one can be picked', (tester) async {
      final asked = <OnlineSubtitle>[];
      await open(
        tester,
        _phone,
        target: _episode,
        sources: [_Source('One', (n) => n < 3 ? [] : others)],
        fetch: (subtitle) async {
          asked.add(subtitle);
          return '/tmp/found.srt';
        },
      );
      expect(find.textContaining('whole season'), findsNothing);
      expect(find.text('No results for “The Show”'), findsOneWidget);
      expect(news(tester), 'No results for “The Show”');
      expect(results(tester), [for (final other in others) other.name]);

      // What is written since is no search yet.
      await tester.enterText(words, 'Green Lantern');
      await tester.pumpAndSettle();
      expect(find.text('No results for “The Show”'), findsOneWidget);

      await tester.tap(find.text(nameInParts(others.last.name)));
      await tester.pumpAndSettle();
      expect(asked, [others.last]);
    });

    testWidgets('those of the title that come later stand over them, and the '
        'one with the focus stays where it is', (tester) async {
      final late = Completer<List<OnlineSubtitle>>();
      final many = [
        for (var i = 1; i <= 20; i++) called('Green.Lantern.S01E$i.720p'),
      ];
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [
          _Source('One', (n) => n < 3 ? [] : many),
          _Source('Two', (n) => n < 3 ? [] : late.future),
        ],
      );
      await pressAndSettle(tester, 'D D D D D D D D D D');
      expectFocus(_result(many[9].id));
      final name = find.text(nameInParts(many[9].name));
      final at = tester.getRect(name);
      late.complete([_found('S02E06', source: 'Two')]);
      await tester.pumpAndSettle();
      expectFocus(_result(many[9].id));
      expect(tester.getRect(name), at);

      await pressAndSettle(tester, 'U U U U U U U U U U');
      expectFocus(_result('S02E06', source: 'Two'));
      expect(find.textContaining('whole season'), findsOneWidget);
    });
  });

  group('A pick', () {
    testWidgets('goes back to the tab, with the file on and the focus on it', (
      tester,
    ) async {
      final stage = await open(
        tester,
        _tv,
        target: _episode,
        sources: [_Source('One')],
      );
      stage.engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.video, 'v'),
          label: '1080p',
          frameRate: 25,
        ),
      ]);
      await pressAndSettle(tester, 'D O');
      expect(find.byType(NfTextField), findsNothing);
      expect(fetchedFor, [
        (2, 5, 25.0),
      ], reason: 'one file of a whole season, at the rate of the film');
      expect(files.active?.label, 'The.Show.1.srt');
      expectFocus('player.panel.subtitles.file.${files.active!.id}');
    });

    testWidgets('goes to an engine that reads files, and the focus to the row '
        'that it lists', (tester) async {
      final stage = await open(
        tester,
        _tv,
        target: _episode,
        sources: [_Source('One')],
        takesFiles: true,
      );
      stage.engine.canReadSubtitles = false;
      await pressAndSettle(tester, 'D O');
      expect(find.text("Couldn't load · Try again"), findsOneWidget);
      expectFocus(_result('1'));
      stage.engine.canReadSubtitles = true;
      await pressAndSettle(tester, 'O');
      expect(find.byType(NfTextField), findsNothing);
      expect(stage.engine.tracks.single.label, 'The.Show.1.srt');
      expect(files.tracks, isEmpty);
      expectFocus('player.panel.subtitles.track.The.Show.1.srt');
    });

    testWidgets('that fails says so on its row, and can be pressed again', (
      tester,
    ) async {
      final fetched = <String>[];
      var there = false;
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [
          _Source('One', (_) => [_found('1'), _found('2')]),
        ],
        fetch: (subtitle) async {
          fetched.add(subtitle.id);
          return there ? '/tmp/found.srt' : throw Exception('gone');
        },
      );
      await pressAndSettle(tester, 'D D O');
      expect(find.text("Couldn't load · Try again"), findsOneWidget);
      expectFocus(_result('2'));
      there = true;
      await pressAndSettle(tester, 'O');
      expect(fetched, ['2', '2']);
      expect(files.active?.label, 'The.Show.2.srt');
    });

    testWidgets('that its source refuses for today says that', (tester) async {
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [
          _Source('SubDL', (_) => [_found('1')]),
        ],
        fetch: (_) => throw const SubtitleSourceFault(
          'SubDL',
          ServiceNotChecked(ServiceSilence.tooOften),
        ),
      );
      await pressAndSettle(tester, 'D O');
      const said = 'SubDL asks for a pause. Try again later.';
      expect(find.text(said), findsOneWidget);
      expect(news(tester), said);
    });

    testWidgets('shows that it loads; another one pressed meanwhile is the '
        'one that counts', (tester) async {
      final slow = Completer<String?>();
      await open(
        tester,
        _tv,
        target: _episode,
        sources: [
          _Source('One', (_) => [_found('1'), _found('2')]),
        ],
        fetch: (subtitle) =>
            subtitle.id == '1' ? slow.future : Future.value('/tmp/found.srt'),
      );
      await pressAndSettle(tester, 'D');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final tile = tester.widget<PanelOptionTile>(
        find.byType(PanelOptionTile).first,
      );
      expect(tile.row.busy, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(seconds: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(files.active?.label, 'The.Show.2.srt');
      slow.complete('/tmp/slow.srt');
      await tester.pumpAndSettle();
      expect(files.tracks, hasLength(1));
    });
  });

  testWidgets('a screen reader hears what comes of it', (tester) async {
    final late = Completer<List<OnlineSubtitle>>();
    final fetched = Completer<String?>();
    await open(
      tester,
      _phone,
      target: _episode,
      sources: [_Source('One', (n) => n == 1 ? late.future : const [])],
      fetch: (_) => fetched.future,
      languages: ['en', 'hi'],
      kept: {PrefKeys.playerSubtitleSearchLanguages.name: 'en,hi'},
      settle: false,
    );
    expect(news(tester), 'Loading…');
    late.complete([_found('1'), _found('2')]);
    await tester.pumpAndSettle();
    expect(news(tester), '2 results');
    await tester.tap(find.text(nameInParts('The.Show.1.srt')));
    await tester.pump();
    expect(news(tester), 'Loading…');
    fetched.completeError(Exception('gone'));
    await tester.pumpAndSettle();
    expect(news(tester), "Couldn't load · Try again");
    await tester.tap(find.text('Hindi'));
    await tester.pumpAndSettle();
    expect(news(tester), startsWith('No subtitles found.'));
  });

  testWidgets('Back goes to the row that opened it', (tester) async {
    final stage = await open(
      tester,
      _tv,
      target: _episode,
      sources: [_Source('One')],
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus('player.panel.subtitles.search');
    expect(stage.told, isEmpty);
  });

  testWidgets('Escape does so out of the field too', (tester) async {
    await open(tester, _desktop, sources: [_Source('One')]);
    expectFocus(_field);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus('player.panel.subtitles.search');
  });

  group('Pictures:', () {
    setUpAll(loadAppTestFonts);

    for (final (name, preset, locale) in [
      ('tv', _tv, null),
      ('phone', _phone, null),
      ('phone_upright', FormFactorPreset.phonePortrait, null),
      ('desktop', _desktop, null),
      ('phone_ar', _phone, const Locale('ar')),
    ]) {
      testWidgets('golden: search, $name', skip: skipGoldens, (tester) async {
        await open(
          tester,
          preset,
          target: _episode,
          locale: locale,
          sources: [
            _Source(
              'One',
              (_) => [_found('S02E05.1080p.WEB'), _found('S02E05.720p')],
            ),
            _Source('Two', (_) => [_found('S02E05.BluRay', source: 'Two')]),
          ],
        );
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/player_panel_search_$name.png'),
        );
      });
    }
  });
}
