// One episode's card on a title page (plan 4C, Task 4C-2; 4C-R5 to R7): what it
// shows in each standing, its one button, and what a screen reader hears.
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderCustomPaint, RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart'
    show NfArtwork, NfColors, NfIcons, NfStateLayer, NfStates;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        findStop,
        press,
        skipGoldens,
        tabTo;
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';

import '../../support/app_golden.dart';
import '../../support/contrast.dart' show contrastOf;
import 'support/episode_card_support.dart';

const _colors = NfColors();

/// About as light as the colour of a picture ever is under a page.
const _tint = Color(0xFF201406);

/// An episode in each standing, 1 to 7: untouched, the one Play plays, under
/// way, both, watched, the last watched, and one that isn't out.
final _everyStanding = [
  lookAt(1),
  lookAt(2, isPlays: true),
  lookAt(3, standing: underWay),
  lookAt(4, standing: underWay, isPlays: true),
  lookAt(5, standing: const EpisodeWatched()),
  lookAt(6, standing: const EpisodeLastWatched()),
  lookAt(7, standing: EpisodeUpcoming(DateTime(2027, 1, 16)), hasFacts: false),
];

void main() {
  setUpAll(loadAppTestFonts);
  // The page's own languages bring it; the words are made before any page is.
  setUpAll(initializeDateFormatting);

  /// The glyph on episode [number]'s picture, or null.
  IconData? disc(WidgetTester tester, int number) {
    final icon = find.descendant(
      of: partOf(number, 'disc'),
      matching: find.byType(Icon),
    );
    return icon.evaluate().isEmpty ? null : tester.widget<Icon>(icon).icon;
  }

  /// What lies over episode [number]'s picture.
  RenderCustomPaint over(WidgetTester tester, int number) => tester
      .renderObjectList<RenderCustomPaint>(
        find.descendant(
          of: findStop('title-episode-1-$number'),
          matching: find.byType(CustomPaint),
        ),
      )
      .firstWhere((paint) => paint.size == const Size(128, 72));

  testWidgets('shows each standing in its own way', (tester) async {
    await pumpCards(tester, _everyStanding);
    await resize(tester, const Size(390, 1400));
    expect(
      [for (var n = 1; n <= 7; n++) _everyStanding[n - 1].status],
      [
        null,
        null,
        '21 min left',
        '21 min left',
        'Watched',
        'Last watched',
        'Airs Jan 16, 2027',
      ],
    );
    for (var n = 1; n <= 7; n++) {
      final status = _everyStanding[n - 1].status;
      final line = partOf(n, 'status');
      if (status == null) {
        expect(line, findsNothing, reason: 'episode $n');
      } else {
        expect(tester.widget<Text>(line).data, status);
      }
    }
    expect(
      [for (var n = 1; n <= 7; n++) disc(tester, n)],
      [null, NfIcons.play, null, NfIcons.play, null, null, NfIcons.clock],
    );
    Color? fill(int n) =>
        (tester.widget<DecoratedBox>(partOf(n, 'fill')).decoration
                as BoxDecoration)
            .color;
    expect(
      [for (var n = 1; n <= 7; n++) fill(n) == _colors.surface1],
      [false, true, false, true, false, false, false],
    );
    expect(tester.widget<Text>(partOf(5, 'title')).style!.color, _colors.text2);
    expect(tester.widget<Text>(partOf(6, 'title')).style!.color, _colors.text1);
    expect(partOf(7, 'facts'), findsNothing);
  });

  // Plan 7C, F8: the layers of the hover, the focus and the press each take some
  // of the contrast away, and text-3 has none to give.
  for (final state in <WidgetState?>[
    null,
    WidgetState.hovered,
    WidgetState.focused,
    WidgetState.pressed,
  ]) {
    testWidgets(
      'its text has 4.5:1 ${state?.name ?? 'at rest'}, on the page, on '
      'the card Play plays and on a ticked one, black or with a picture\'s '
      'colour under it',
      (tester) async {
        await pumpCards(
          tester,
          [lookAt(1), lookAt(2, isPlays: true), lookAt(3, isTicked: true)],
          preset: FormFactorPreset.desktop,
          isTinted: true,
        );
        final layer = state == null
            ? null
            : NfStateLayer.colorFor(
                {state},
                content: _colors.text1,
                alphas: const NfStates(),
              );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        for (final number in [1, 2, 3]) {
          final text = partOf(number, 'text');
          switch (state) {
            case WidgetState.hovered:
              await mouse.moveTo(tester.getCenter(text));
            case WidgetState.focused:
              await tabTo(tester, 'title-episode-1-$number');
            case WidgetState.pressed:
              await mouse.moveTo(tester.getCenter(text));
              await mouse.down(tester.getCenter(text));
            default:
          }
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final ink = tester.widget<Text>(text).style!.color!;
          final fill =
              (tester.widget<DecoratedBox>(partOf(number, 'fill')).decoration
                      as BoxDecoration)
                  .color;
          expect(
            ink,
            state == null && fill == null ? _colors.text3 : _colors.text2,
          );
          for (final ground in [_colors.base, _tint]) {
            final page = fill == null ? ground : Color.alphaBlend(fill, ground);
            expect(
              contrastOf(
                ink,
                layer == null ? page : Color.alphaBlend(layer, page),
              ),
              greaterThanOrEqualTo(4.5),
              reason: 'episode $number on $ground',
            );
          }
          if (state == WidgetState.pressed) await mouse.cancel();
        }
      },
    );
  }

  testWidgets('has a bar as long as what was seen, from where people begin to '
      'read, and a full one under a wash once it is watched', (tester) async {
    final looks = [
      lookAt(1),
      lookAt(2, standing: underWay),
      lookAt(3, standing: const EpisodeWatched()),
    ];
    // Along the picture's lower edge; 31 of 52 minutes.
    Rect bar(double from, double to) => Rect.fromLTRB(from, 68, to, 72);
    const seen = 128 * 31 / 52;
    final wash = _colors.base.withValues(alpha: 0.4);
    await pumpCards(tester, looks);
    for (final color in [_colors.barTrackArt, _colors.accent, wash]) {
      expect(
        over(tester, 1),
        isNot(
          paints..something(
            (method, arguments) =>
                method == #drawRect && (arguments[1] as Paint).color == color,
          ),
        ),
      );
    }
    expect(
      over(tester, 2),
      paints
        ..rect(color: _colors.surface3)
        ..rect(rect: bar(0, 128), color: _colors.barTrackArt)
        ..rect(rect: bar(0, seen), color: _colors.accent),
    );
    expect(
      over(tester, 3),
      paints
        // The picture's own ground.
        ..rect(color: _colors.surface3)
        ..rect(rect: const Rect.fromLTWH(0, 0, 128, 72), color: wash)
        ..rect(rect: bar(0, 128), color: _colors.barTrackArt)
        ..rect(rect: bar(0, 128), color: _colors.accent),
    );

    await pumpCards(tester, looks, locale: const Locale('ar'));
    expect(
      over(tester, 2),
      paints
        ..rect(color: _colors.surface3)
        ..rect(rect: bar(0, 128), color: _colors.barTrackArt)
        ..rect(rect: bar(128 - seen, 128), color: _colors.accent),
    );
  });

  testWidgets('its standing takes the last line of its text, so a mark changes '
      'no height; with no text it has no empty line', (tester) async {
    for (final (preset, lines) in [
      (FormFactorPreset.phonePortrait, 3),
      (FormFactorPreset.tabletPortrait, 2),
    ]) {
      await pumpCards(tester, [
        lookAt(1),
        lookAt(2, text: null),
        lookAt(3, text: null, hasFacts: false),
      ], preset: preset);
      final page = tester.state<CardsPageState>(find.byType(CardsPage));
      double height(int n) =>
          tester.getSize(findStop('title-episode-1-$n')).height;
      final before = height(1);
      expect(tester.widget<Text>(partOf(1, 'text')).maxLines, lines);
      expect(partOf(2, 'text'), findsNothing);
      expect(partOf(3, 'facts'), findsNothing);
      page.show(
        () => page.looks = [
          lookAt(1, standing: const EpisodeWatched()),
          ...page.looks.skip(1),
        ],
      );
      await tester.pump();
      expect(tester.widget<Text>(partOf(1, 'text')).maxLines, lines - 1);
      // A line of the standing is as high as one of the text, but for the gap.
      expect(height(1), closeTo(before, 3), reason: '$preset');
    }
  });

  testWidgets('with no picture it has a glyph, and asks for none', (
    tester,
  ) async {
    await pumpCards(tester, [lookAt(1)]);
    expect(find.byIcon(NfIcons.film), findsOneWidget);
    expect(find.byType(NfArtwork), findsNothing);
  });

  testWidgets(
    'no glyph lies under another: the episode that plays next has the '
    'button alone where its picture is missing',
    (tester) async {
      await pumpCards(tester, [
        lookAt(1, isPlays: true),
        lookAt(2, picture: 'https://img.example/2.png', isPlays: true),
        lookAt(3, picture: 'https://img.example/3.png'),
      ]);
      expect(disc(tester, 1), NfIcons.play);
      expect(find.byIcon(NfIcons.film), findsNothing);
      expect(
        [
          for (final art in tester.widgetList<NfArtwork>(
            find.byType(NfArtwork),
          ))
            art.marksFailure,
        ],
        [false, true],
      );
    },
  );

  testWidgets(
    'a press on its picture, on its text or on its empty end plays it',
    (tester) async {
      final page = await pumpCards(tester, [lookAt(1, text: null)]);
      final card = tester.getRect(findStop('title-episode-1-1'));
      for (final (n, at) in [
        card.topLeft + const Offset(40, 40),
        tester.getCenter(partOf(1, 'title')),
        card.bottomRight - const Offset(12, 12),
      ].indexed) {
        await tester.tapAt(at);
        await tester.pumpAndSettle();
        expect(page.played, hasLength(n + 1));
      }
      expect(page.played.first.episode, 1);
    },
  );

  group('its menu is asked for', () {
    const stop = 'title-episode-1-1';

    testWidgets('by a hold, a right click and the keys, at the pointer or at '
        'the card, and none of them plays it', (tester) async {
      final page = await pumpCards(
        tester,
        looksOf(2),
        preset: FormFactorPreset.desktop,
      );
      final at = tester.getCenter(findStop(stop));
      await tester.longPressAt(at);
      await tester.pumpAndSettle();
      await tester.tapAt(
        at,
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(page.asked, [(1, at), (1, at)]);
      page.asked.clear();
      await tabTo(tester, stop);
      await press(tester, 'M');
      expect(page.asked, [(1, null)]);
      expect(page.played, isEmpty);
    });

    testWidgets('by the ⋯ on its picture, which a pointer or the keyboard '
        'brings', (tester) async {
      final page = await pumpCards(
        tester,
        looksOf(2),
        preset: FormFactorPreset.desktop,
      );
      final more = find.byMaterialTooltip('More options').hitTestable();
      expect(more, findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(partOf(1, 'title')));
      await tester.pumpAndSettle();
      expect(more, findsOneWidget);
      expect(
        tester.getRect(partOf(1, 'picture')).contains(tester.getCenter(more)),
        isTrue,
      );
      await tester.tap(more, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(page.asked.map((it) => it.$1), [1]);
      expect(page.played, isEmpty);

      await mouse.moveTo(Offset.zero);
      await tabTo(tester, 'title-episode-1-2');
      await tester.pumpAndSettle();
      expect(
        tester.getRect(partOf(2, 'picture')).contains(tester.getCenter(more)),
        isTrue,
      );
    });
  });

  testWidgets('what the person waits for takes the place of how it stands, and '
      'is read out as it comes', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final page = await pumpCards(tester, [lookAt(1, standing: underWay)]);
      final before = tester.getRect(findStop('title-episode-1-1'));
      page.show(
        () => page.looks = [
          lookAt(1, standing: underWay, waitsFor: 'Loading Season 2…'),
        ],
      );
      await tester.pump();
      expect(find.text('Loading Season 2…'), findsOneWidget);
      expect(find.text('21 min left'), findsNothing);
      expect(tester.getRect(findStop('title-episode-1-1')), before);
      expect(
        tester.getSemantics(findStop('title-episode-1-1')),
        isSemantics(isButton: true, isLiveRegion: true),
      );
      expect(
        find.semantics.byLabel(RegExp('^Loading Season 2…')),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  group('a screen reader hears', () {
    testWidgets('one button that says all of it, and the text as its hint', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await pumpCards(tester, [
          lookAt(12, name: 'The Lighthouse', standing: underWay, text: 'Fog.'),
        ]);
        expect(
          tester.getSemantics(findStop('title-episode-1-12')),
          isSemantics(
            label:
                'Episode 12, The Lighthouse, Watching, 21 minutes left, Rated '
                '8.4, 52 minutes, August 7, 2026',
            hint: 'Fog.',
            isButton: true,
            hasTapAction: true,
            isLiveRegion: false,
          ),
        );
        expect(find.semantics.byLabel(RegExp('min left|★')), findsNothing);
      } finally {
        semantics.dispose();
      }
    });
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('fits what is long, at twice the text size too, $width wide', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final looks = [
        lookAt(1, name: 'Long ' * 60, text: 'Word ' * 1000, standing: underWay),
        lookAt(2, name: 'Unbroken' * 40, isPlays: true),
        lookAt(3, name: 'कीर्ति की पहली सुबह और ऊँची चढ़ाई', text: 'क्षितिज'),
      ];
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await pumpCards(tester, looks);
        await resize(tester, Size(width, 844));
        expect(tester.takeException(), isNull);
        final title = tester.widget<Text>(partOf(1, 'title'));
        expect((title.maxLines, title.overflow), (2, TextOverflow.ellipsis));
        // The time that is left stands at its end.
        final status = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: partOf(1, 'status'),
            matching: find.byType(RichText),
          ),
        );
        expect(status.didExceedMaxLines, isFalse, reason: 'at $scale');
        expect(
          tester.getRect(partOf(1, 'text')).right,
          lessThanOrEqualTo(width - 20),
        );
      }
    });
  }

  testWidgets('from right to left what an extension wrote keeps its own '
      'direction', (tester) async {
    await pumpCards(tester, [
      lookAt(1, name: 'Who goes there?', text: 'A knock at the door.'),
    ], locale: const Locale('ar'));
    for (final (part, text) in [
      ('title', '1. Who goes there?'),
      ('text', 'A knock at the door.'),
    ]) {
      expect(
        tester.widget<Text>(partOf(1, part)).data,
        '\u2068$text\u2069',
        reason: part,
      );
    }
  });

  for (final (name, preset) in [
    ('phone', FormFactorPreset.phonePortrait),
    ('tablet', FormFactorPreset.tabletPortrait),
    ('desktop', FormFactorPreset.desktop),
  ]) {
    testWidgets('golden: episode cards, $name', (tester) async {
      await pumpCards(tester, [
        ..._everyStanding,
        lookAt(8, text: null),
        lookAt(9, text: null, hasFacts: false),
      ], preset: preset);
      if (name == 'phone') {
        await resize(tester, const Size(390, 1240));
      }
      await expectLater(
        find.byType(CardsPage),
        matchesGoldenFile('goldens/episode_cards_$name.png'),
      );
    }, skip: skipGoldens);
  }

  test('two looks are one when all they show is', () {
    final EpisodeLook(:episode, :title, :spoken, :standing) = lookAt(1);
    EpisodeLook look({String? said, Episode? of}) => EpisodeLook(
      episode: of ?? episode,
      shown: of ?? episode,
      title: title,
      spoken: said ?? spoken,
      standing: standing,
    );
    expect(look(), look());
    expect(look(said: 'Another'), isNot(look()));
    expect(look(of: lookAt(1).episode), isNot(look()));
  });
}
