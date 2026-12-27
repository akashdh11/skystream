// Batch 2, parts C and D: a score, or the tag of a filler episode, that comes when the
// card is there already takes its place within the card, and so does a name (pull
// request 150). No card grows, shrinks or moves by it, whatever stands on it.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart' show NfArtwork;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show AniZipEpisode, EpisodeKind;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/playback/filler_marks.dart' show FillerMarks;
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/domain/episode_names.dart';
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';

import 'support/episode_card_support.dart';

/// Cards of every length: a name of one line and of two, a text of none, one and
/// more lines, and nothing, a length, a day or both under the name.
final _episodes = [
  for (final (at, (name, text, runtime, airDate)) in [
    ('Short', longText, 52, '2026-08-07'),
    ('Short', longText, 52, null),
    ('Short', longText, null, null),
    ('Short', 'Fog.', null, null),
    ('Short', null, null, null),
    (
      'A name that needs both of the lines it may have on a phone',
      longText,
      52,
      null,
    ),
    (
      'A name that needs both of the lines it may have on a phone',
      longText,
      null,
      null,
    ),
    (
      'A name that needs both of the lines it may have on a phone',
      null,
      null,
      '2026-08-07',
    ),
    // Still to come: it says when.
    ('Short', longText, null, '2027-01-16'),
  ].indexed)
    Episode(
      name: name,
      url: 'https://site.test/$at',
      season: 1,
      episode: at + 1,
      description: text,
      runtime: runtime,
      airDate: airDate,
    ),
];

final _scores = {for (final episode in _episodes) episode.episode: 8.4};

List<EpisodeLook> _looks({
  Map<int, double> scores = const {},
  FillerMarks fillers = FillerMarks.none,
  List<EpisodeLook> before = const [],
}) => episodeLooksOf(
  TitleShelfState(
    TitleKind.series,
    seasons: const [1],
    shown: EpisodeShelf.of(_episodes),
  ),
  watched: null,
  plan: PlayThis(_episodes.first),
  l10n: en,
  now: cardDay,
  scores: scores,
  fillers: fillers,
  before: before,
);

final _fillers = FillerMarks({
  for (final episode in _episodes) (1, episode.episode): EpisodeKind.filler,
});

/// The same cards without a name, and what names them all: every other one with a
/// name of two lines, in the letters of the tests, which are as wide as high.
final _bare = [
  for (final episode in _episodes)
    Episode(
      name: 'Episode ${episode.episode}',
      url: episode.url,
      season: 1,
      episode: episode.episode,
      description: episode.description,
      runtime: episode.runtime,
      airDate: episode.airDate,
    ),
];

final _names = namesIn(
  [
    for (final episode in _bare)
      AniZipEpisode(
        number: episode.episode,
        nameEnglish: episode.episode.isOdd ? 'A name that is late' : 'Short',
      ),
  ],
  here: {1: _bare},
  title: 'Hollow Peak',
  year: null,
  now: cardDay,
);

List<EpisodeLook> _bareLooks({
  EpisodeNames names = EpisodeNames.none,
  Map<int, double> scores = const {},
  List<EpisodeLook> before = const [],
}) => episodeLooksOf(
  TitleShelfState(
    TitleKind.series,
    seasons: const [1],
    shown: EpisodeShelf.of(_bare),
  ),
  watched: null,
  plan: PlayThis(_bare.first),
  l10n: en,
  now: cardDay,
  names: names,
  scores: scores,
  before: before,
);

/// The title of the card of episode [number], and whether all of it is to be seen.
({String text, bool isWhole}) _title(WidgetTester tester, int number) {
  final at = find.descendant(
    of: partOf(number, 'title'),
    matching: find.byType(RichText),
    matchRoot: true,
  );
  final drawn = tester.renderObject<RenderParagraph>(at.first);
  return (
    text: drawn.text.toPlainText().replaceAll(RegExp('[\u2066-\u2069]'), ''),
    isWhole: !drawn.didExceedMaxLines,
  );
}

Map<Object?, Rect> _rects(WidgetTester tester) => {
  for (final card in builtCards(tester))
    card.look.episode.episode: tester.getRect(find.byWidget(card)),
};

/// The facts that the card of episode [number] shows, or null.
String? _shown(WidgetTester tester, int number) => tester
    .widgetList<Text>(partOf(number, 'facts'))
    .firstOrNull
    ?.data
    ?.replaceAll(RegExp('[\u2066-\u2069]'), '');

void main() {
  setUpAll(initializeDateFormatting);

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('no card moves by it: ${preset.name}, text $scale times as '
          'large', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final page = await pumpCards(
          tester,
          _looks(),
          preset: preset,
          isTvGrid: preset == FormFactorPreset.tv,
        );
        // All of them are built.
        await resize(
          tester,
          Size(
            tester.view.physicalSize.width / tester.view.devicePixelRatio,
            4000,
          ),
        );
        final before = _rects(tester);
        expect(before, hasLength(_episodes.length));
        final old = {
          for (final number in before.keys)
            number: _shown(tester, number! as int),
        };

        page.show(
          () => page.looks = _looks(scores: _scores, before: page.looks),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(_rects(tester), before);
        for (final number in before.keys) {
          final now = _shown(tester, number! as int);
          expect(
            now == old[number] || now!.startsWith('★ 8.4'),
            isTrue,
            reason: 'card $number says $now',
          );
        }
        if (scale == 1) {
          // Where there is a line of facts, the score has its place in it.
          for (final number in [1, 2, 6]) {
            expect(_shown(tester, number), startsWith('★ 8.4 · 52 min'));
          }
        }

        page.show(
          () => page.looks = _looks(
            scores: _scores,
            fillers: _fillers,
            before: page.looks,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(_rects(tester), before);
        if (scale == 1) {
          for (final number in [1, 2, 6]) {
            expect(partOf(number, 'tag'), findsOneWidget);
            expect(_shown(tester, number), '★ 8.4 · 52 min');
          }
        }
      });
    }
  }

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('nor by a name: ${preset.name}, text $scale times as large', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final page = await pumpCards(
          tester,
          _bareLooks(),
          preset: preset,
          isTvGrid: preset == FormFactorPreset.tv,
        );
        await resize(
          tester,
          Size(
            tester.view.physicalSize.width / tester.view.devicePixelRatio,
            4000,
          ),
        );
        final before = _rects(tester);
        expect(before, hasLength(_bare.length));
        for (final scores in [const <int, double>{}, _scores]) {
          page.show(
            () => page.looks = _bareLooks(
              names: _names,
              scores: scores,
              before: page.looks,
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(_rects(tester), before);
          for (final number in before.keys.cast<int>()) {
            final (:text, :isWhole) = _title(tester, number);
            expect(
              text,
              startsWith(number.isOdd ? '$number. A name that' : '$number. S'),
            );
            // With nothing else on the card there is room for all of it.
            if (scale == 1 && number == 5) expect(isWhole, isTrue);
          }
        }
      });
    }
  }

  testWidgets(
    'a picture that was found is asked for without the headers of the '
    "episode's own source",
    (tester) async {
      final own = Episode(
        name: 'Episode 1',
        url: 'https://site.test/1',
        season: 1,
        episode: 1,
        headers: const {'Referer': 'https://site.test/'},
      );
      final names = namesIn(
        const [AniZipEpisode(number: 1, imageUrl: 'https://art.test/1.jpg')],
        here: {
          1: [own],
        },
        title: 'Hollow Peak',
        year: null,
        now: cardDay,
      );
      await pumpCards(
        tester,
        episodeLooksOf(
          TitleShelfState(
            TitleKind.series,
            seasons: const [1],
            shown: EpisodeShelf.of([own]),
          ),
          watched: null,
          plan: null,
          l10n: en,
          now: cardDay,
          names: names,
        ),
      );
      final picture = tester.widget<NfArtwork>(find.byType(NfArtwork));
      expect((picture.url, picture.headers), ('https://art.test/1.jpg', null));
    },
  );

  testWidgets('a card that comes with it has the room it needs', (
    tester,
  ) async {
    await pumpCards(tester, _looks(scores: _scores));
    for (final card in builtCards(tester)) {
      expect(_shown(tester, card.look.episode.episode), startsWith('★ 8.4'));
    }
  });

  testWidgets(
    'and one that comes with its tag has it at the start of the line, '
    'in every width and text',
    (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final scale in [1.0, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await pumpCards(
            tester,
            _looks(scores: _scores, fillers: _fillers),
            preset: preset,
            isTvGrid: preset == FormFactorPreset.tv,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Filler'), findsAtLeast(1));
          for (final card in builtCards(tester)) {
            final number = card.look.episode.episode;
            final tag = tester.getRect(partOf(number, 'tag'));
            final facts = tester.getRect(partOf(number, 'facts'));
            expect(tag.left, tester.getRect(partOf(number, 'title')).left);
            expect(facts.left, greaterThan(tag.right));
            expect(facts.top, greaterThanOrEqualTo(tag.top));
            expect(
              tester.getRect(find.byWidget(card)).expandToInclude(tag),
              tester.getRect(find.byWidget(card)),
            );
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    },
  );
}
