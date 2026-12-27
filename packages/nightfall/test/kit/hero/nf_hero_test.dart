import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;
import 'package:nightfall/src/kit/hero/hero_scrim.dart'
    show heroShadeOf, sideShadeOf;
import 'package:nightfall/src/kit/hero/hero_shade.dart' show HeroShade;
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3C, Task 3C-8 (Rulings 3C-2, 3C-8, 3C-9 and 3C-37), and plan 3S, Tasks
// 3S-1a and 3S-1b: the hero's frame on each form factor, a card on a TV, its
// content over the art, its two backdrop slots at rest, the scrim and the
// dashes, and its focus structure, one stop on a TV, and its semantics. Plan
// 3E's Task 3E-13 adds the backdrops' decode scale (lever 2). What the words
// give up when they don't fit is in `nf_hero_words_test.dart`, and how they
// read over a white picture in `nf_hero_scrim_test.dart`.

const Color _text1 = Color(0xFFF5F5F5);

const Color _accent = Color(0xFFE6E6E6);

/// A dash of a slide that isn't the one that shows.
const Color _otherDash = Color.from(alpha: .65, red: 1, green: 1, blue: 1);

const String _provider = 'Nimbus';
const String _type = 'Movie';
const String _rating = '7.9';

/// Three slides with no art: what a test of the layout shows, with no
/// `NfArtworkScope` needed.
const List<NfHeroSlide> _plain = [
  NfHeroSlide(
    key: 'glass-harbor',
    title: 'Glass Harbor',
    provider: _provider,
    type: _type,
    rating: _rating,
  ),
  NfHeroSlide(
    key: 'lumen',
    title: 'Lumen',
    provider: _provider,
    type: _type,
    rating: _rating,
  ),
  NfHeroSlide(
    key: 'night-tide',
    title: 'Night Tide',
    provider: _provider,
    type: _type,
    rating: _rating,
  ),
];

const String _b0 = 'https://img.example/backdrop-0.png';
const String _b1 = 'https://img.example/backdrop-1.png';
const String _b2 = 'https://img.example/backdrop-2.png';
const String _logo = 'https://img.example/logo-0.png';
const Map<String, String> _h0 = {'Referer': 'https://nimbus.example/0'};
const Map<String, String> _h1 = {'Referer': 'https://nimbus.example/1'};
const Map<String, String> _h2 = {'Referer': 'https://nimbus.example/2'};
const Map<String, String> _logoHeaders = {'Referer': 'https://logos.example'};

/// The three slides with backdrops, each with headers of its own.
const List<NfHeroSlide> _withArt = [
  NfHeroSlide(
    key: 'glass-harbor',
    title: 'Glass Harbor',
    backdropUrl: _b0,
    backdropHeaders: _h0,
    provider: _provider,
    type: _type,
    rating: _rating,
  ),
  NfHeroSlide(
    key: 'lumen',
    title: 'Lumen',
    backdropUrl: _b1,
    backdropHeaders: _h1,
    provider: _provider,
    type: _type,
    rating: _rating,
  ),
  NfHeroSlide(
    key: 'night-tide',
    title: 'Night Tide',
    backdropUrl: _b2,
    backdropHeaders: _h2,
    provider: _provider,
    type: _type,
    rating: _rating,
  ),
];

/// A slide with a logo, as Explore's are.
const NfHeroSlide _logoSlide = NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  backdropUrl: _b0,
  logoUrl: _logo,
  logoHeaders: _logoHeaders,
  provider: _provider,
  type: _type,
  rating: _rating,
);

/// A slide whose logo is at [url].
NfHeroSlide _logoAt(String url) => NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  logoUrl: url,
  rating: _rating,
);

String _position(int number, int count) => '$number of $count';

void _none() {}

/// Play, More info and Bookmark: the three kinds.
List<NfHeroAction> _threeActions(int slide) => const [
  NfHeroAction(
    id: 'play',
    label: 'Play',
    onPressed: _none,
    kind: NfHeroActionKind.primary,
    icon: NfIcons.play,
  ),
  NfHeroAction(
    id: 'info',
    label: 'More info',
    onPressed: _none,
    icon: NfIcons.info,
  ),
  NfHeroAction(
    id: 'bookmark',
    label: 'Bookmark',
    onPressed: _none,
    kind: NfHeroActionKind.icon,
    icon: NfIcons.bookmark,
    selectedIcon: NfIcons.bookmarked,
  ),
];

/// More info alone, as Explore's hero has it.
List<NfHeroAction> _oneAction(int slide) => const [
  NfHeroAction(
    id: 'info',
    label: 'More info',
    onPressed: _none,
    icon: NfIcons.info,
  ),
];

/// Two labels too long for a phone's row at 200 % text, and Bookmark.
List<NfHeroAction> _longActions(int slide) => const [
  NfHeroAction(
    id: 'play',
    label: 'Resume episode 4',
    onPressed: _none,
    kind: NfHeroActionKind.primary,
    icon: NfIcons.play,
  ),
  NfHeroAction(
    id: 'info',
    label: 'More information',
    onPressed: _none,
    icon: NfIcons.info,
  ),
  NfHeroAction(
    id: 'bookmark',
    label: 'Bookmark',
    onPressed: _none,
    kind: NfHeroActionKind.icon,
    icon: NfIcons.bookmark,
    selectedIcon: NfIcons.bookmarked,
  ),
];

/// A hero `hero` of [slides], its content clear of a band [contentTopInset]
/// high over its art, its backdrops decoded at [backdropDecodeScale], with
/// the desktop queue under [queueLabel] when given.
Widget _hero({
  List<NfHeroSlide> slides = _plain,
  int initialSlide = 0,
  ValueChanged<int>? onOpen,
  List<NfHeroAction> Function(int slide)? actionsFor = _threeActions,
  double contentTopInset = 0,
  double backdropDecodeScale = 1,
  String? queueLabel,
}) => NfHero(
  id: 'hero',
  slides: slides,
  positionLabel: _position,
  actionsFor: actionsFor,
  onOpen: onOpen,
  initialSlide: initialSlide,
  contentTopInset: contentTopInset,
  backdropDecodeScale: backdropDecodeScale,
  queueLabel: queueLabel,
);

/// [hero] at the top start of the page, as a screen's first band.
Widget _page(Widget hero) =>
    Align(alignment: AlignmentDirectional.topStart, child: hero);

/// An `NfArtworkScope` over the navigator, of [cache].
Widget Function(Widget) _scope(FakeArtworkCacheManager cache) =>
    (navigator) => NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: cache,
      child: navigator,
    );

final Finder _art = find.byKey(const ValueKey<String>('nf.hero.art'));
final Finder _content = find.byKey(const ValueKey<String>('nf.hero.content'));
final Finder _titleBox = find.byKey(const ValueKey<String>('nf.hero.title'));
final Finder _metaRow = find.byKey(const ValueKey<String>('nf.hero.meta'));

/// The type and the provider in the line under the title, the two words it keeps
/// the longest.
final Finder _kept = find.descendant(
  of: _metaRow,
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Text && (widget.data == _type || widget.data == _provider),
  ),
);
final Finder _actionRow = find.byKey(const ValueKey<String>('nf.hero.actions'));
final Finder _shade = find.byKey(const ValueKey<String>('nf.hero.shade'));
final Finder _dashes = find.byKey(const ValueKey<String>('nf.hero.dashes'));

Finder _dash(int i) => find.byKey(ValueKey<String>('nf.hero.dash.$i'));

/// The words' box from the title's top to the buttons' foot. The content's own box
/// is as wide as the buttons may be, which go on past the words where there is room.
Rect _words(WidgetTester tester) {
  final content = tester.getRect(_content);
  final title = tester.getRect(_titleBox);
  return Rect.fromLTRB(title.left, content.top, title.right, content.bottom);
}

Finder _slot(int i) => find.byKey(ValueKey<String>('nf.hero.slot.$i'));

Finder _slotArtwork(int i) =>
    find.descendant(of: _slot(i), matching: find.byType(NfArtwork));

/// The art's control: the `NfInteractive` round the art's box.
Finder _artControl() =>
    find.ancestor(of: _art, matching: find.byType(NfInteractive)).first;

/// The art's ring: the `NfFocusRing` round the art's box.
Finder _artRing() =>
    find.ancestor(of: _art, matching: find.byType(NfFocusRing)).first;

/// How far the art's ring has grown in: 0 hidden, 1 all there.
double _ringProgress(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(
                  find
                      .descendant(
                        of: _artRing(),
                        matching: find.byType(CustomPaint),
                      )
                      .first,
                )
                .foregroundPainter!
            as NfRingPainter)
        .progress;

/// The colour of the [i]th dash.
Color? _dashColor(WidgetTester tester, int i) =>
    ((tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: _dash(i),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration)
            as BoxDecoration)
        .color;

/// The shade over the art.
HeroShade _shadeOf(WidgetTester tester) => tester.widget<HeroShade>(_shade);

/// Whether the [Text] [text] finds is cut short with an ellipsis. An `Icon`
/// draws through a `RichText` too, so [text] is the text's own finder.
bool _ellipsized(WidgetTester tester, Finder text) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

/// The title [Text] of the slide that shows.
Text _titleText(WidgetTester tester) => tester.widget<Text>(
  find.descendant(of: _titleBox, matching: find.byType(Text)),
);

/// The context [NfHero.heightOf] is read in: the hero's own.
BuildContext _heroContext(WidgetTester tester) =>
    tester.element(find.byType(NfHero));

void main() {
  group('the frame', () {
    testWidgets(
      'each window class draws its art from edge to edge, and a TV its card, the content over it at its board\'s place, and heightOf matches the laid-out height on phonePortrait, phoneLandscape, tabletPortrait, tabletLandscape, desktop, desktopNarrow and tv',
      (tester) async {
        // The hero's height, the content's inset from the art's start and its
        // width, how far its foot is above the art's, and the gaps down it:
        // from the title to the meta row, to the buttons, which a TV has none
        // of, and to the dashes (plan 3S, decisions 1, 2 and 6).
        const frames =
            <FormFactorPreset, (double, double, double, double, List<double>)>{
              // 60 % of 844 is 506: 500 at most.
              FormFactorPreset.phonePortrait: (500, 20, 350, 46, [12, 16, 18]),
              // Under 480 dp tall: 70 % of the height.
              FormFactorPreset.phoneLandscape: (273, 20, 420, 38, [10, 10, 10]),
              // Medium and expanded: 65 %, 620 at most.
              FormFactorPreset.tabletPortrait: (620, 32, 520, 50, [12, 16, 18]),
              FormFactorPreset.tabletLandscape: (
                542.1,
                32,
                520,
                50,
                [12, 16, 18],
              ),
              // Large: 72 %, 640 at most.
              FormFactorPreset.desktop: (640, 48, 580, 64, [14, 18, 20]),
              // Compact on a desktop: 60 % of 700, a desktop's gutters.
              FormFactorPreset.desktopNarrow: (420, 48, 404, 46, [12, 16, 18]),
              // A TV's card: its board's px, halved.
              FormFactorPreset.tv: (280, 32, 550, 38, [9, 9]),
            };
        for (final MapEntry(key: preset, value: frame) in frames.entries) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            final rtl = direction == TextDirection.rtl;
            final (height, start, width, lift, gaps) = frame;
            await pumpKit(
              tester,
              _page(_hero()),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            final hero = Rect.fromLTWH(0, 0, preset.logicalSize.width, height);
            final (inset, corners) = preset == FormFactorPreset.tv
                ? (48.0, const BorderRadius.all(Radius.circular(16)))
                : (0.0, BorderRadius.zero);
            final art = Rect.fromLTRB(
              inset,
              0,
              hero.right - inset,
              hero.bottom,
            );
            expect(
              tester.getRect(find.byType(NfHero)),
              rectMoreOrLessEquals(hero),
              reason: why,
            );
            expect(
              NfHero.heightOf(_heroContext(tester)),
              moreOrLessEquals(height),
              reason: why,
            );
            expect(
              tester.getRect(_art),
              rectMoreOrLessEquals(art),
              reason: why,
            );
            final content = _words(tester);
            expect(
              [
                rtl ? art.right - content.right : content.left - art.left,
                content.width,
                art.bottom - content.bottom,
              ],
              [
                moreOrLessEquals(start),
                moreOrLessEquals(width),
                moreOrLessEquals(lift),
              ],
              reason: why,
            );
            final parts = [
              for (final part in [
                _titleBox,
                _metaRow,
                if (preset != FormFactorPreset.tv) _actionRow,
                _dash(0),
              ])
                tester.getRect(part),
            ];
            expect(parts.first.top, content.top, reason: why);
            for (final (i, gap) in gaps.indexed) {
              expect(
                parts[i + 1].top - parts[i].bottom,
                moreOrLessEquals(gap),
                reason: '$why, gap $i',
              );
            }
            // The backdrop decodes for the art's box, never the window's, and
            // it, its ring and its clip have the art's corners.
            final backdrop = tester.widget<NfArtwork>(_slotArtwork(0));
            expect(backdrop.width, moreOrLessEquals(art.width), reason: why);
            expect(backdrop.height, moreOrLessEquals(art.height), reason: why);
            expect(
              tester.widget<NfFocusRing>(_artRing()).shape,
              RoundedRectangleBorder(borderRadius: corners),
              reason: why,
            );
            final clip = tester.widget<ClipRRect>(
              find.ancestor(of: _art, matching: find.byType(ClipRRect)).first,
            );
            expect(
              [clip.borderRadius, clip.clipBehavior],
              [corners, inset > 0 ? Clip.antiAlias : Clip.none],
              reason: why,
            );
          }
        }
      },
    );

    testWidgets(
      'on a TV the card lies a gutter in from each side of the width it is given: beside the 40 dp the rail takes, it is the board\'s 824 × 280 dp, 88 in, and heightOf is still 280',
      (tester) async {
        for (final direction in TextDirection.values) {
          final why = direction.name;
          await pumpKit(
            tester,
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 40),
              child: _page(_hero()),
            ),
            preset: FormFactorPreset.tv,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          final ltr = direction == TextDirection.ltr;
          expect(
            tester.getRect(find.byType(NfHero)),
            rectMoreOrLessEquals(Rect.fromLTWH(ltr ? 40 : 0, 0, 920, 280)),
            reason: why,
          );
          expect(
            tester.getRect(_art),
            rectMoreOrLessEquals(Rect.fromLTWH(ltr ? 88 : 48, 0, 824, 280)),
            reason: why,
          );
          final backdrop = tester.widget<NfArtwork>(_slotArtwork(0));
          expect([backdrop.width, backdrop.height], [824, 280], reason: why);
          expect(NfHero.heightOf(_heroContext(tester)), 280, reason: why);
        }
      },
    );

    testWidgets(
      'a window under 480 dp tall takes 70 % of its height, and one 480 dp tall its class\'s share',
      (tester) async {
        // Beyond the brief's list: the edges of the brief's frame.
        // 479 dp is short: 70 % of it, 335.3. At 480 the 844 dp window is
        // medium: 65 % of 480, 312.
        for (final (height, art) in const [(479.0, 335.3), (480.0, 312.0)]) {
          await pumpKit(
            tester,
            _page(_hero()),
            preset: FormFactorPreset.phoneLandscape,
          );
          tester.view.physicalSize = Size(844, height) * 3;
          await tester.pump();
          expect(
            tester.getRect(_art),
            rectMoreOrLessEquals(Rect.fromLTWH(0, 0, 844, art)),
            reason: '$height',
          );
          expect(
            NfHero.heightOf(_heroContext(tester)),
            moreOrLessEquals(art),
            reason: '$height',
          );
        }
      },
    );

    testWidgets(
      'at 200 % text on phonePortrait every part shows at its new height, its action labels ellipsize with their icons kept, and nothing overflows',
      (tester) async {
        await pumpKit(
          tester,
          _page(_hero(actionsFor: _longActions)),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        // At 200 %: a title line of 49, since the title grows by 30 % at the
        // most, a meta row of 36 and the 48 dp action row, in the same 500 dp.
        expect(tester.getSize(find.byType(NfHero)).height, 500);
        expect(NfHero.heightOf(_heroContext(tester)), 500);
        expect(
          [
            tester.getSize(_titleBox).height,
            tester.getSize(_metaRow).height,
            tester.getSize(_actionRow).height,
          ],
          [49, 36, 48],
        );
        expect(tester.getRect(_content).bottom, 500 - 46);
        expect(_titleText(tester).maxLines, 3);
        expect(_kept, findsNWidgets(2));
        // The labels end in an ellipsis, and the icons stay at their size,
        // inside their buttons, in a row that keeps to the gutters.
        for (final label in ['Resume episode 4', 'More information']) {
          final button = find.ancestor(
            of: find.text(label),
            matching: find.byType(NfButton),
          );
          expect(_ellipsized(tester, find.text(label)), isTrue, reason: label);
          final icon = find.descendant(of: button, matching: find.byType(Icon));
          expect(tester.widget<Icon>(icon).size, 20, reason: label);
          final inside = tester.getRect(button);
          final glyph = tester.getRect(icon);
          expect(
            glyph.left >= inside.left && glyph.right <= inside.right,
            isTrue,
            reason: label,
          );
        }
        expect(
          tester.getRect(find.byType(NfIconButton)).right,
          lessThanOrEqualTo(370),
        );
        // The rating's star grows with its text: 13 dp at 200 %, 26.
        final star = find.byIcon(NfIcons.starFilled);
        expect(
          [tester.widget<Icon>(star).size, tester.getSize(star)],
          [26, const Size(26, 26)],
        );
      },
    );

    testWidgets(
      'at 200 % text on phoneLandscape the title keeps two lines, and the meta row goes as needed, so the content fits the art less its lift',
      (tester) async {
        // At 100 % the content, 164 dp at its tallest, fits the 273 dp art
        // less the 38 under it: nothing drops.
        await pumpKit(
          tester,
          _page(_hero()),
          preset: FormFactorPreset.phoneLandscape,
        );
        expect(_titleText(tester).maxLines, 2);
        expect(_metaRow, findsOneWidget);

        // At 200 % it is 202 dp (98 + 10 + 36 + 10 + 48) in a room of 235, of
        // which this title's one line takes 153.
        await pumpKit(
          tester,
          _page(_hero()),
          preset: FormFactorPreset.phoneLandscape,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        expect(
          [
            _titleText(tester).maxLines,
            tester.getSize(_titleBox).height,
            _kept.evaluate().length,
          ],
          [2, 49, 2],
        );
        expect(
          _words(tester),
          rectMoreOrLessEquals(const Rect.fromLTWH(20, 82, 420, 153)),
        );
        expect(NfHero.heightOf(_heroContext(tester)), 273);

        // A window 310 dp tall: 70 % of it, 217 dp, leave a room of 179, which
        // 202 overflows, so the hero is as high as they need, 240.
        tester.view.physicalSize = const Size(844, 310) * 3;
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect([_titleText(tester).maxLines, _kept.evaluate().length], [2, 2]);
        expect(tester.getRect(_art).height, 240);
        expect(
          _words(tester),
          rectMoreOrLessEquals(const Rect.fromLTWH(20, 49, 420, 153)),
        );

        // A window 250 dp tall holds 226 of it, so the meta row goes too, and
        // the hero is as high as the title's two lines and the buttons need,
        // 194.
        tester.view.physicalSize = const Size(844, 250) * 3;
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          [
            _titleText(tester).maxLines,
            _metaRow.evaluate().length,
            _kept.evaluate().length,
            find.byType(NfButton).evaluate().length,
          ],
          [2, 0, 0, 2],
        );
        expect(
          _words(tester),
          rectMoreOrLessEquals(const Rect.fromLTWH(20, 49, 420, 107)),
        );
        expect(NfHero.heightOf(_heroContext(tester)), 194);
      },
    );

    testWidgets(
      'at 200 % text every preset keeps its parts, the title has a third line but on phoneLandscape and a TV, and nothing overflows',
      (tester) async {
        // Beyond the brief's list (Ruling 3C-56): the new lift costs no
        // preset a part. A TV never scales its text.
        const titleLines = {
          FormFactorPreset.phonePortrait: 3,
          FormFactorPreset.phoneLandscape: 2,
          FormFactorPreset.tabletPortrait: 3,
          FormFactorPreset.tabletLandscape: 3,
          FormFactorPreset.desktop: 3,
          FormFactorPreset.desktopNarrow: 3,
          FormFactorPreset.tv: 2,
        };
        for (final MapEntry(key: preset, value: lines) in titleLines.entries) {
          final why = preset.name;
          await pumpKit(tester, _page(_hero()), preset: preset, textScale: 2);
          expect(tester.takeException(), isNull, reason: why);
          expect(
            [
              _titleText(tester).maxLines,
              _kept.evaluate().length,
              find.byType(NfButton).evaluate().length,
            ],
            [lines, 2, preset == FormFactorPreset.tv ? 0 : 2],
            reason: why,
          );
          // Over the art the content stays inside it.
          expect(
            tester.getRect(_content).top,
            greaterThanOrEqualTo(tester.getRect(_art).top),
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'a content top inset keeps the title and the actions clear of a band over the art: the parts drop in order until the content fits under it, its foot where it was, and the hero grows rather than drop a button',
      (tester) async {
        // Plan 3E, Ruling 3E-47(a), and plan 3S, decisions 1 and 3: a screen's
        // band over the hero's art, as Home's pill in phone landscape. On
        // phoneLandscape the words and the buttons have the 273 dp art less
        // 38, 235, and at their tallest they are 164 dp (76 + 10 + 20 + 10 +
        // 48). An inset leaves that room less itself: 80 dp leaves 155, so the
        // title drops to one line, 126. 120 leaves 115, too little for the meta
        // row, and the hero is 11 dp taller for it, 284, still within three
        // quarters of the window's 390 dp (Task 3S-6). 140 would take 304, so
        // the meta row goes too, 96, and the hero is 1 dp taller for the rest:
        // 140 + 96 + 38.
        // Each inset: the hero's height, then the title's lines and the two words the meta row keeps.
        for (final (inset, height, parts) in [
          (0.0, 273.0, [2, 2]),
          (60.0, 273.0, [2, 2]),
          (80.0, 273.0, [1, 2]),
          (103.0, 273.0, [1, 2]),
          (120.0, 284.0, [1, 2]),
          (140.0, 274.0, [1, 0]),
        ]) {
          final why = 'an inset of $inset';
          await pumpKit(
            tester,
            _page(_hero(contentTopInset: inset)),
            preset: FormFactorPreset.phoneLandscape,
          );
          expect(tester.takeException(), isNull, reason: why);
          final content = tester.getRect(_content);
          expect(content.top, greaterThanOrEqualTo(inset), reason: why);
          // Its foot stays 38 dp above the art's bottom, over the dashes.
          expect(content.bottom, moreOrLessEquals(height - 38), reason: why);
          expect(
            [_titleText(tester).maxLines, _kept.evaluate().length],
            parts,
            reason: why,
          );
          for (final part in [_titleBox, _actionRow]) {
            expect(
              tester.getRect(part).top,
              greaterThanOrEqualTo(inset),
              reason: '$why: $part',
            );
          }
          expect(find.byType(NfButton), findsNWidgets(2), reason: why);
          // The art is as high as the hero, and heightOf says so when it is
          // told of the inset.
          expect(tester.getRect(_art).height, height, reason: why);
          expect(
            NfHero.heightOf(_heroContext(tester), contentTopInset: inset),
            height,
            reason: why,
          );
        }

        // A phone held upright has room for the band and the words: nothing
        // moves.
        await pumpKit(tester, _page(_hero()));
        final free = tester.getRect(_content);
        await pumpKit(tester, _page(_hero(contentTopInset: 103)));
        expect(tester.getRect(_content), free);
        expect(tester.getSize(find.byType(NfHero)).height, 500);
        expect(_titleText(tester).maxLines, 2);
      },
    );
  });

  group('the content', () {
    testWidgets(
      'a slide with a logo draws it contained in 300 × 140 dp over its meta row; without one, the title in display at 700 in two lines at most, in its own case',
      (tester) async {
        final cache = NeverAnsweringCacheManager();
        await pumpKit(
          tester,
          _page(_hero(slides: const [_logoSlide, ..._withArt])),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        final logo = find.descendant(
          of: _titleBox,
          matching: find.byType(NfArtwork),
        );
        final drawn = tester.widget<NfArtwork>(logo);
        // The board's box, whatever the window: the logo lies at its bottom
        // start, so a flat one stands on the line under it.
        expect(
          [
            drawn.url,
            drawn.kind,
            drawn.fit,
            drawn.alignment,
            drawn.headers,
            drawn.width,
            drawn.height,
          ],
          [
            _logo,
            ArtworkKind.logo,
            BoxFit.contain,
            AlignmentDirectional.bottomStart,
            _logoHeaders,
            300,
            140,
          ],
        );
        expect(tester.getRect(logo), tester.getRect(_titleBox));
        // On the meta row, 14 dp over it: 640 − 64 − 52 − 18 − 22 − 14.
        expect(
          tester.getRect(_titleBox),
          rectMoreOrLessEquals(const Rect.fromLTWH(48, 330, 300, 140)),
        );
        // The words start with it.
        expect(tester.getRect(_content).top, 330);
        // While it loads its place is empty, with no grey box on the art, and
        // no title is drawn.
        expect(
          find.descendant(of: logo, matching: find.byType(Image)),
          findsOneWidget,
        );
        expect(tester.renderObject(logo), paintsNothing);
        expect(find.text('Glass Harbor'), findsNothing);
        expect(cache.requests.map((r) => r.url), contains(_logo));
        expect(
          cache.requests.firstWhere((r) => r.url == _logo).headers,
          _logoHeaders,
        );

        // Without a logo: the title, in its own case.
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(tester, _page(_hero()), preset: preset);
          final type = NfType.forDevice(preset.device);
          final title = _titleText(tester);
          expect(
            [title.data, title.style, title.maxLines, title.overflow],
            [
              'Glass Harbor',
              type.display.copyWith(fontWeight: FontWeight.w700, color: _text1),
              2,
              TextOverflow.ellipsis,
            ],
            reason: preset.name,
          );
          // It starts at the top start of its box.
          expect(
            tester.getTopLeft(find.text('Glass Harbor')),
            tester.getTopLeft(_titleBox),
            reason: preset.name,
          );
        }
        // A long title keeps to two lines and ends in an ellipsis.
        final long = List.filled(8, 'The Long Way Round').join(' ');
        await pumpKit(
          tester,
          _page(
            _hero(
              slides: [NfHeroSlide(key: 'long', title: long)],
            ),
          ),
        );
        // Two lines of 37.4 dp, in the box of two whole lines, 76.
        expect(_ellipsized(tester, find.text(long)), isTrue);
        expect(tester.getSize(_titleBox).height, inInclusiveRange(74, 76));
      },
    );

    testWidgets(
      'a logo or a meta row that one slide alone has is drawn whole on it, wherever it comes among them, the others keep no room for it, and the shade goes by what each one shows',
      (tester) async {
        final cache = FakeArtworkCacheManager(
          files: {
            _logo: [await pngFile(tester, 400, 200)],
          },
        );
        const slides = [
          NfHeroSlide(key: 'glass-harbor', title: 'Glass Harbor'),
          NfHeroSlide(key: 'lumen', title: 'Lumen', logoUrl: _logo),
          NfHeroSlide(
            key: 'night-tide',
            title: 'Night Tide',
            provider: _provider,
            type: _type,
          ),
        ];
        for (final (preset, line, row) in const [
          (FormFactorPreset.phonePortrait, 37.4, 20.0),
          (FormFactorPreset.desktop, 48.4, 22.0),
          (FormFactorPreset.tv, 33.0, 17.0),
        ]) {
          for (final (slide, title, meta) in [
            (0, line, null),
            (1, 140.0, null),
            (2, line, row),
          ]) {
            final why = '${preset.name}, slide $slide';
            await pumpKit(
              tester,
              _page(_hero(slides: slides, initialSlide: slide)),
              preset: preset,
              around: _scope(cache),
            );
            await settle(tester);
            // The frame after the logo's first knows its height.
            await tester.pump();
            expect(
              tester.getSize(_titleBox).height,
              moreOrLessEquals(title, epsilon: 1.2),
              reason: why,
            );
            expect(
              find.descendant(of: _titleBox, matching: find.byType(RawImage)),
              slide == 1 ? findsOneWidget : findsNothing,
              reason: why,
            );
            expect(
              [
                for (final box in _metaRow.evaluate())
                  (box.renderObject! as RenderBox).size.height,
              ],
              [?meta],
              reason: why,
            );
            // The shade goes by the words that show, the logo's own height too.
            expect(
              _shadeOf(tester).words.title,
              moreOrLessEquals(
                tester.getRect(_titleBox).top - tester.getRect(_art).top,
                epsilon: 1.2,
              ),
              reason: why,
            );
          }
        }
      },
    );

    testWidgets(
      "the shade goes by the height a logo really has in its box, from the logo's first frame on: a flat one's is low",
      (tester) async {
        const slides = [
          NfHeroSlide(key: 'lumen', title: 'Lumen', logoUrl: _logo),
          NfHeroSlide(key: 'glass-harbor', title: 'Glass Harbor'),
        ];
        final cache = FakeArtworkCacheManager(
          files: {
            _logo: [await pngFile(tester, 400, 80)],
          },
        );
        await pumpKit(
          tester,
          _page(_hero(slides: slides)),
          around: _scope(cache),
        );
        // Not there yet: the words begin under it.
        final before = _shadeOf(tester).words;
        expect(before.title, before.small);
        await settle(tester);
        await tester.pump();
        final box = tester.getSize(_titleBox);
        final after = _shadeOf(tester).words;
        // A fifth as high as it is wide, however high its box is.
        expect(
          after.small - after.title,
          moreOrLessEquals(box.width / 5, epsilon: 1),
        );
        expect(after.small - after.title, lessThan(box.height - 20));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets(
      'a logo that fails gives way to the slide\'s title in display, with no grey box and no broken picture, and is not asked for again',
      (tester) async {
        // Plan 3S, Task 3S-1a: the first slide's logo has no precache to fail
        // before it shows. The fake has no file for it, so its load fails (a
        // 404).
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          final why = preset.name;
          final cache = FakeArtworkCacheManager(
            files: {
              _logo: [await pngFile(tester, 400, 200)],
            },
          );
          final slides = ValueNotifier([_logoAt(missingUrl)]);
          addTearDown(slides.dispose);
          await pumpKit(
            tester,
            ValueListenableBuilder(
              valueListenable: slides,
              builder: (context, slides, _) => _page(_hero(slides: slides)),
            ),
            preset: preset,
            around: _scope(cache),
          );
          await settle(tester);
          expect(
            find.descendant(of: _titleBox, matching: find.byType(NfArtwork)),
            findsNothing,
            reason: why,
          );
          expect(find.byIcon(NfIcons.imageOff), findsNothing, reason: why);
          final title = _titleText(tester);
          expect(
            [title.data, title.style, title.maxLines],
            [
              'Glass Harbor',
              NfType.forDevice(preset.device).display
                  .copyWith(fontWeight: FontWeight.w700, color: _text1),
              2,
            ],
            reason: why,
          );
          // The words keep their foot: the title is as high as it is.
          expect(
            tester.getRect(_metaRow).top - tester.getRect(_titleBox).bottom,
            moreOrLessEquals(switch (preset) {
              FormFactorPreset.desktop => 14,
              FormFactorPreset.tv => 9,
              _ => 12,
            }),
            reason: why,
          );
          // One load, and no other for as long as the slide shows, new slides
          // that say the same among them. A new address, or new headers, for
          // the same slide is another logo, which is asked for.
          expect(cache.requests, hasLength(1), reason: why);
          slides.value = [_logoAt(missingUrl)];
          await settle(tester);
          expect(cache.requests, hasLength(1), reason: why);
          expect(find.text('Glass Harbor'), findsOneWidget, reason: why);
          slides.value = [_logoAt(_logo)];
          await settle(tester);
          expect(
            [for (final request in cache.requests) request.url],
            [missingUrl, _logo],
            reason: why,
          );
          expect(find.text('Glass Harbor'), findsNothing, reason: why);
          expect(
            find.descendant(of: _titleBox, matching: find.byType(RawImage)),
            findsOneWidget,
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'a logo narrower or flatter than its box starts at the content\'s start edge, at the right in RTL, and stands on the box\'s foot',
      (tester) async {
        // Beyond the brief's list (Ruling 3C-56, Minor 4): a logo starts where
        // the meta row and the actions do. In 300 × 140 dp a 2:1 logo is 280
        // wide, and a 5:1 one 60 high, on a TV too.
        for (final (preset, width, height, drawn) in const [
          (FormFactorPreset.desktop, 400, 200, Rect.fromLTWH(0, 0, 280, 140)),
          (FormFactorPreset.desktop, 500, 100, Rect.fromLTWH(0, 80, 300, 60)),
          (FormFactorPreset.tv, 400, 200, Rect.fromLTWH(0, 0, 280, 140)),
          (FormFactorPreset.tv, 500, 100, Rect.fromLTWH(0, 80, 300, 60)),
        ]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} $width × $height ${direction.name}';
            final rtl = direction == TextDirection.rtl;
            final cache = FakeArtworkCacheManager(
              files: {
                _logo: [await pngFile(tester, width, height)],
              },
            );
            await pumpKit(
              tester,
              _page(
                _hero(
                  slides: const [
                    NfHeroSlide(
                      key: 'a',
                      title: 'Glass Harbor',
                      logoUrl: _logo,
                    ),
                  ],
                ),
              ),
              preset: preset,
              direction: direction,
              around: _scope(cache),
            );
            await settle(tester);
            final raw = find.descendant(
              of: find.descendant(
                of: _titleBox,
                matching: find.byType(NfArtwork),
              ),
              matching: find.byType(RawImage),
            );
            final box = tester.getRect(raw);
            final content = tester.getRect(_content);
            expect(
              rtl ? box.right : box.left,
              rtl ? content.right : content.left,
              reason: why,
            );
            expect(
              tester.renderObject(raw),
              paints..drawImageRect(
                destination: rtl
                    ? drawn.shift(Offset(box.width - drawn.width, 0))
                    : drawn,
              ),
              reason: why,
            );
          }
        }
      },
    );

    testWidgets(
      'the meta row is the slide\'s HeroMetaRow, a line of its label and no more than 2 dp of room; a slide with none has no row, nor its room',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          final why = preset.name;
          await pumpKit(
            tester,
            _page(
              _hero(
                slides: const [
                  NfHeroSlide(
                    key: 'a',
                    title: 'Glass Harbor',
                    provider: _provider,
                    type: _type,
                    genres: 'Drama',
                    year: '2024',
                    rating: _rating,
                  ),
                ],
              ),
            ),
            preset: preset,
          );
          for (final text in [_provider, _type, 'Drama', '2024', _rating]) {
            expect(
              find.descendant(of: _metaRow, matching: find.text(text)),
              findsOneWidget,
              reason: '$why $text',
            );
          }
          final label = NfType.forDevice(preset.device).label;
          expect(
            tester.getRect(_metaRow).height - label.height! * label.fontSize!,
            inInclusiveRange(0, 2.01),
            reason: why,
          );

          // Another slide has one, and this one none.
          await pumpKit(
            tester,
            _page(
              _hero(
                slides: [
                  const NfHeroSlide(key: 'a', title: 'Glass Harbor'),
                  ..._plain.skip(1),
                ],
              ),
            ),
            preset: preset,
          );
          expect(
            [_metaRow.evaluate().length, _kept.evaluate().length],
            [0, 0],
            reason: why,
          );
          // The title stands on the buttons, and a TV's on the dashes.
          final (below, gap) = switch (preset) {
            FormFactorPreset.desktop => (_actionRow, 18.0),
            FormFactorPreset.tv => (_dash(0), 9.0),
            _ => (_actionRow, 16.0),
          };
          expect(
            tester.getRect(below).top - tester.getRect(_titleBox).bottom,
            moreOrLessEquals(gap),
            reason: why,
          );
        }
      },
    );

    testWidgets(
      'the dashes: one a slide, the current wider and in the accent, none for one slide, none read by a screen reader',
      (tester) async {
        // At the art's bottom start, where the words start: 22 or 6 × 4 dp on
        // a phone, 24 or 6 on a tablet, 28 or 8 on a desktop, 6 apart; on a TV
        // 28 or 6 × 3, 4.5 apart. In RTL from the right.
        for (final (preset, current, other, height, gap, rise, start) in const [
          (FormFactorPreset.phonePortrait, 22.0, 6.0, 4.0, 6.0, 24.0, 20.0),
          (FormFactorPreset.phoneLandscape, 22.0, 6.0, 4.0, 6.0, 24.0, 20.0),
          (FormFactorPreset.tabletPortrait, 24.0, 6.0, 4.0, 6.0, 28.0, 32.0),
          (FormFactorPreset.desktop, 28.0, 8.0, 4.0, 6.0, 40.0, 48.0),
          (FormFactorPreset.tv, 28.0, 6.0, 3.0, 4.5, 26.0, 32.0),
        ]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            final rtl = direction == TextDirection.rtl;
            await pumpKit(
              tester,
              _page(_hero(initialSlide: 1)),
              preset: preset,
              direction: direction,
            );
            final art = tester.getRect(_art);
            var step = start;
            for (var i = 0; i < 3; i++) {
              final width = i == 1 ? current : other;
              expect(
                tester.getRect(_dash(i)),
                rectMoreOrLessEquals(
                  Rect.fromLTWH(
                    rtl ? art.right - step - width : art.left + step,
                    art.bottom - rise - height,
                    width,
                    height,
                  ),
                ),
                reason: '$why dash $i',
              );
              expect(
                _dashColor(tester, i),
                i == 1 ? _accent : _otherDash,
                reason: '$why dash $i',
              );
              step += width + gap;
            }
            expect(find.byKey(const ValueKey('nf.hero.dash.3')), findsNothing);
            // Out of semantics.
            expect(
              find.ancestor(
                of: _dashes,
                matching: find.byWidgetPredicate(
                  (w) => w is ExcludeSemantics && w.excluding,
                ),
              ),
              findsWidgets,
              reason: why,
            );
          }
        }
        // A screen reader hears the art's name, and nothing of the dashes.
        final handle = tester.ensureSemantics();
        await pumpKit(tester, _page(_hero()));
        expect(
          tester.getSemantics(_dash(0)),
          tester.getSemantics(_artControl()),
        );
        handle.dispose();
        // One slide: no dashes.
        await pumpKit(tester, _page(_hero(slides: [_plain.first])));
        expect(_dashes, findsNothing);
        expect(_dash(0), findsNothing);
        expect(_art, findsOneWidget);
      },
    );

    testWidgets(
      'the shade covers the art and stands still: one down it, black at its foot but on a TV, and one behind the words at its start but on a compact window',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            await pumpKit(
              tester,
              _page(_hero()),
              preset: preset,
              direction: direction,
            );
            expect(
              tester.getRect(_shade),
              rectMoreOrLessEquals(tester.getRect(_art)),
              reason: why,
            );
            final HeroShade(:layout, :words) = _shadeOf(tester);
            final down = heroShadeOf(layout: layout, words: words);
            expect(
              sideShadeOf(layout: layout, words: words) == null,
              preset.logicalSize.width < 600,
              reason: why,
            );
            // Nothing lies over the art's top, where no system bar is.
            expect(down.first, (at: 0.0, alpha: 0.0), reason: why);
            // To the page's black at its foot, but for a TV's card.
            expect(
              down.last.alpha,
              preset == FormFactorPreset.tv ? 0 : 1,
              reason: why,
            );
            // Static: nothing asks for a frame at rest.
            await tester.pumpAndSettle();
            expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
          }
        }
      },
    );

    testWidgets(
      'an action a screen reader calls by a name of its own shows its label and is heard by the name, as a button and as a glyph',
      (tester) async {
        final semantics = tester.ensureSemantics();
        for (final kind in [
          NfHeroActionKind.secondary,
          NfHeroActionKind.icon,
        ]) {
          await pumpKit(
            tester,
            _page(
              _hero(
                actionsFor: (_) => [
                  NfHeroAction(
                    id: 'bookmark',
                    label: 'Bookmark',
                    name: 'Add to bookmarks',
                    onPressed: _none,
                    kind: kind,
                    icon: NfIcons.bookmark,
                  ),
                ],
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(
            find.text('Bookmark'),
            kind == NfHeroActionKind.icon ? findsNothing : findsOneWidget,
          );
          expect(
            tester.getSemantics(findStop('hero.bookmark')),
            isSemantics(label: 'Add to bookmarks', isButton: true),
            reason: kind.name,
          );
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'the actions: primary a filled button, secondary a tonal one, icon a tonal icon button with its toggle, all large, 12 dp apart',
      (tester) async {
        // Beyond the brief's list: the brief's decision on the actions.
        var pressed = <String>[];
        List<NfHeroAction> actions(int slide) => [
          NfHeroAction(
            id: 'play',
            label: 'Play',
            onPressed: () => pressed.add('play'),
            kind: NfHeroActionKind.primary,
            icon: NfIcons.play,
          ),
          NfHeroAction(
            id: 'info',
            label: 'More info',
            onPressed: () => pressed.add('info'),
            icon: NfIcons.info,
            busy: true,
          ),
          NfHeroAction(
            id: 'bookmark',
            label: 'Bookmark',
            onPressed: () => pressed.add('bookmark'),
            kind: NfHeroActionKind.icon,
            icon: NfIcons.bookmark,
            selected: true,
            selectedIcon: NfIcons.bookmarked,
          ),
        ];
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          final why = preset.name;
          pressed = <String>[];
          await pumpKit(
            tester,
            _page(_hero(actionsFor: actions)),
            preset: preset,
          );
          final buttons = tester
              .widgetList<NfButton>(find.byType(NfButton))
              .toList();
          expect(
            [
              for (final b in buttons)
                (b.label, b.style, b.size, b.icon, b.busy, b.stopId),
            ],
            [
              (
                'Play',
                NfButtonStyle.filled,
                NfButtonSize.l,
                NfIcons.play,
                false,
                'hero.play',
              ),
              (
                'More info',
                NfButtonStyle.tonal,
                NfButtonSize.l,
                NfIcons.info,
                true,
                'hero.info',
              ),
            ],
            reason: why,
          );
          final toggle = tester.widget<NfIconButton>(find.byType(NfIconButton));
          expect(
            [
              toggle.icon,
              toggle.tooltip,
              toggle.style,
              toggle.size,
              toggle.selected,
              toggle.selectedIcon,
              toggle.stopId,
            ],
            [
              NfIcons.bookmark,
              'Bookmark',
              NfIconButtonStyle.tonal,
              NfButtonSize.l,
              true,
              NfIcons.bookmarked,
              'hero.bookmark',
            ],
            reason: why,
          );
          // 12 dp apart, in a row at the content's start, as high as an L.
          final play = tester.getRect(find.byType(NfButton).first);
          final info = tester.getRect(find.byType(NfButton).last);
          final mark = tester.getRect(find.byType(NfIconButton));
          expect(
            [
              info.left - play.right,
              mark.left - info.right,
              play.left,
              tester.getSize(_actionRow).height,
            ],
            [
              12,
              12,
              tester.getRect(_content).left,
              NfSizes.forDevice(preset.device).buttonL,
            ],
            reason: why,
          );
          // Each calls its own; the busy one takes no tap.
          await tester.tap(find.byType(NfButton).first);
          await tester.tap(find.byType(NfButton).last);
          await tester.tap(find.byType(NfIconButton));
          expect(pressed, ['play', 'bookmark'], reason: why);
        }
      },
    );

    test('an icon action draws its icon, and is never busy', () {
      // Beyond the brief's list (Ruling 3C-56, Minor 6): an icon button has no
      // spinner, so a busy icon action asserts rather than ignore it.
      NfHeroAction iconAction({IconData? icon, bool busy = false}) =>
          NfHeroAction(
            id: 'bookmark',
            label: 'Bookmark',
            onPressed: null,
            kind: NfHeroActionKind.icon,
            icon: icon,
            busy: busy,
          );
      NfHeroAction play({bool busy = false}) => NfHeroAction(
        id: 'play',
        label: 'Play',
        onPressed: null,
        kind: NfHeroActionKind.primary,
        icon: NfIcons.play,
        busy: busy,
      );
      expect(iconAction, throwsAssertionError);
      expect(
        () => iconAction(icon: NfIcons.bookmark, busy: true),
        throwsAssertionError,
      );
      expect(iconAction(icon: NfIcons.bookmark).busy, isFalse);
      // A labelled action may be busy: its spinner takes its icon's place.
      expect(play(busy: true).busy, isTrue);
    });

    testWidgets('a keyboard-focused action\'s ring stays clear of the dashes', (
      tester,
    ) async {
      // Beyond the brief's list (Ruling 3C-56): the content's box ends 10 dp
      // or more above the dash line, and Play starts on the gutter where the
      // dashes do. Its ring reaches 5 dp past its box (2 dp of gap, 3 of
      // ring).
      for (final preset in [
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          await pumpKit(
            tester,
            _page(_hero()),
            preset: preset,
            direction: direction,
          );
          // The first arrow lands on the art, and Tab goes on to Play.
          await press(tester, 'D');
          await tester.sendKeyEvent(
            LogicalKeyboardKey.tab,
            platform: 'android',
          );
          await tester.pump();
          expectFocus('hero.play');
          final playButton = find.byType(NfButton).first;
          final play = tester.getRect(playButton);
          final dashes = tester
              .getRect(_dash(0))
              .expandToInclude(tester.getRect(_dash(2)));
          expect(ringVisible(tester, playButton), isTrue, reason: why);
          final reach = NfFocusRing.outerBounds(
            play.size,
            NfRingPlacement.outside,
          ).shift(play.topLeft);
          // Over the dashes' run, and clear of them above.
          expect(
            reach.left < dashes.right && reach.right > dashes.left,
            isTrue,
            reason: '$why: Play spans the dashes',
          );
          expect(reach.overlaps(dashes), isFalse, reason: why);
          expect(reach.bottom, lessThanOrEqualTo(dashes.top), reason: why);
        }
      }
    });
  });

  group('the slots and the structure', () {
    testWidgets(
      'slot 0 shows the first slide, and slot 1, mounted hidden with the second, asks the cache manager for nothing',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          final why = preset.name;
          final cache = NeverAnsweringCacheManager();
          await pumpKit(
            tester,
            _page(_hero(slides: _withArt)),
            preset: preset,
            around: _scope(cache),
          );
          await tester.pump();
          final art = tester.getSize(_art);
          for (final (slot, url, headers, shows) in const [
            (0, _b0, _h0, true),
            (1, _b1, _h1, false),
          ]) {
            final fade = tester.widget<FadeTransition>(_slot(slot));
            final artwork = tester.widget<NfArtwork>(_slotArtwork(slot));
            expect(
              [
                fade.opacity,
                TickerMode.valuesOf(tester.element(_slotArtwork(slot))).enabled,
                artwork.url,
                artwork.kind,
                artwork.headers,
                artwork.width,
                artwork.height,
              ],
              [
                shows ? kAlwaysCompleteAnimation : kAlwaysDismissedAnimation,
                shows,
                url,
                ArtworkKind.backdrop,
                headers,
                art.width,
                art.height,
              ],
              reason: '$why slot $slot',
            );
          }
          // Slot 1 fetches nothing while it is hidden: one request, slot 0's,
          // with its slide's headers.
          expect(
            [for (final r in cache.requests) (r.url, r.headers)],
            [(_b0, _h0)],
            reason: why,
          );
        }

        // From the third slide, slot 1 holds the first: the next one wraps.
        final cache = NeverAnsweringCacheManager();
        await pumpKit(
          tester,
          _page(_hero(slides: _withArt, initialSlide: 2)),
          around: _scope(cache),
        );
        await tester.pump();
        expect(
          [
            tester.widget<NfArtwork>(_slotArtwork(0)).url,
            tester.widget<NfArtwork>(_slotArtwork(1)).url,
            [for (final r in cache.requests) r.url],
          ],
          [
            _b2,
            _b0,
            [_b2],
          ],
        );
        expect(find.text('Night Tide'), findsOneWidget);
      },
    );

    // Plan 3E's lever 2 (Task 3E-13; Ruling 3E-24): TV-low's ¾ backdrops are
    // the backdrops' own. Both slots decode theirs at the scale, and so does
    // the next slide's precache, under the key of the decode at that fraction
    // of the art's drawn width; the logo, its precache and the desktop
    // queue's thumbnails decode whole. A scale given anew lets the precache
    // made at the old one go, and the dwell's change makes it again, at the
    // new one.
    testWidgets(
      'backdropDecodeScale reaches every backdrop and its precache, and no queue thumbnail or logo',
      (tester) async {
        final slides = [
          for (var i = 0; i < 4; i++)
            NfHeroSlide(
              key: 'slide-$i',
              title: 'Slide $i',
              backdropUrl: 'https://img.example/backdrop-$i.png',
              logoUrl: 'https://img.example/logo-$i.png',
            ),
        ];
        final cache = await cacheFor(
          tester,
          [
            for (final slide in slides) ...[slide.backdropUrl!, slide.logoUrl!],
          ],
          w: 160,
          h: 90,
        );
        final scale = ValueNotifier<double>(0.75);
        addTearDown(scale.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<double>(
            valueListenable: scale,
            builder: (context, value, _) => _page(
              _hero(
                slides: slides,
                backdropDecodeScale: value,
                queueLabel: 'Up next in Trending',
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await tester.pump();
        for (final slot in [0, 1]) {
          expect(
            tester.widget<NfArtwork>(_slotArtwork(slot)).decodeScale,
            0.75,
            reason: 'slot $slot',
          );
        }
        final logo = tester.widget<NfArtwork>(
          find.descendant(of: _titleBox, matching: find.byType(NfArtwork)),
        );
        expect([logo.kind, logo.decodeScale], [ArtworkKind.logo, 1.0]);
        final thumbnails = tester.widgetList<NfArtwork>(
          find.descendant(
            of: find.byType(NfHeroQueue),
            matching: find.byType(NfArtwork),
          ),
        );
        expect(
          [for (final thumbnail in thumbnails) thumbnail.decodeScale],
          [1.0, 1.0, 1.0],
          reason: 'the three thumbnails, whole',
        );
        // The keys of the next slide's decodes, worked out by hand: its
        // backdrop cropped to fill the art at a fraction of its drawn width,
        // on the ladder; its logo contained in the title's box, whole.
        final art = tester.getSize(_art);
        final ratio = tester.view.devicePixelRatio;
        final drawn =
            math.max(
              art.width,
              art.height * ArtworkKind.backdrop.nominalAspect!,
            ) *
            ratio;
        Future<Object> keyOf(
          String url, {
          int? width,
          int? height,
          ResizeImagePolicy policy = ResizeImagePolicy.exact,
        }) => ResizeImage(
          NfArtworkImage(url, cacheManager: cache),
          width: width,
          height: height,
          policy: policy,
          allowUpscaling: false,
        ).obtainKey(ImageConfiguration.empty);
        final next = slides[1];
        final scaled = await keyOf(
          next.backdropUrl!,
          width: quantizeDecodeWidth(drawn * 0.75),
        );
        final whole = await keyOf(
          next.backdropUrl!,
          width: quantizeDecodeWidth(drawn),
        );
        final logoTarget = artworkDecodeTarget(
          box: tester.getSize(_titleBox),
          devicePixelRatio: ratio,
          kind: ArtworkKind.logo,
          fit: BoxFit.contain,
        );
        final logoKey = await keyOf(
          next.logoUrl!,
          width: logoTarget.width,
          height: logoTarget.height,
          policy: logoTarget.policy,
        );
        bool kept(Object key) => imageCache.statusForKey(key).keepAlive;
        bool tracked(Object key) => imageCache.statusForKey(key).tracked;
        // Real time, a frame after each round, until [done], for 2 s at most.
        Future<void> realUntil(bool Function() done) async {
          final clock = Stopwatch()..start();
          while (!done() && clock.elapsed < const Duration(seconds: 2)) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump();
          }
        }

        // The rotation starts a frame on: its dwell, and the precache.
        await tester.pump(Duration.zero);
        await realUntil(() => kept(scaled) && kept(logoKey));
        expect(
          [kept(scaled), tracked(whole), kept(logoKey)],
          [true, false, true],
          reason: 'the backdrop at the scale, and the logo whole',
        );

        // A scale given anew: the slots take it, the precache at the old one
        // goes after the frame, and the dwell's end makes it again at the new.
        scale.value = 1;
        await tester.pump();
        expect(
          [
            for (final slot in [0, 1])
              tester.widget<NfArtwork>(_slotArtwork(slot)).decodeScale,
          ],
          [1.0, 1.0],
        );
        await tester.pump();
        expect(tracked(scaled), isFalse, reason: 'let go after the frame');
        await tester.pump(const Duration(seconds: 5));
        await realUntil(() => kept(whole));
        expect(kept(whole), isTrue, reason: 'precached again, whole');
      },
    );

    testWidgets('the hero is one RepaintBoundary, and each slot another', (
      tester,
    ) async {
      await pumpKit(tester, _page(_hero()));
      expect(
        tester.renderObject(find.byType(NfHero)),
        isA<RenderRepaintBoundary>(),
      );
      for (final slot in [0, 1]) {
        // FadeTransition › TickerMode › RepaintBoundary › Stack › NfArtwork.
        final fade = tester.widget<FadeTransition>(_slot(slot));
        final ticker = fade.child! as TickerMode;
        final boundary = ticker.child as RepaintBoundary;
        expect(boundary.child, isA<Stack>(), reason: 'slot $slot');
        // Both slots are children of one Stack, keyed.
        final stack = tester.widget<Stack>(
          find.ancestor(of: _slot(slot), matching: find.byType(Stack)).first,
        );
        expect(
          [for (final child in stack.children) child.key],
          containsAll(const <Key>[
            ValueKey<String>('nf.hero.slot.0'),
            ValueKey<String>('nf.hero.slot.1'),
          ]),
          reason: 'slot $slot',
        );
      }
      // The slot that shows paints over the hidden one.
      final stack = tester.widget<Stack>(
        find.ancestor(of: _slot(0), matching: find.byType(Stack)).first,
      );
      expect(
        [for (final child in stack.children) child.key],
        const <Key>[
          ValueKey<String>('nf.hero.slot.1'),
          ValueKey<String>('nf.hero.slot.0'),
        ],
      );
    });

    testWidgets(
      'TV: OK on the art calls onOpen with the slide, a held one once, and a tap does the same off a TV',
      (tester) async {
        final opened = <int>[];
        await pumpKit(
          tester,
          _page(_hero(initialSlide: 1, onOpen: opened.add)),
          preset: FormFactorPreset.tv,
        );
        // An arrow that finds nothing focused lands on the band's first stop,
        // the art.
        await press(tester, 'D');
        expectFocus('hero.art');
        await press(tester, 'O');
        expect(opened, [1]);
        // Its repeats open nothing more: the app's shortcuts, which `pumpKit`
        // installs.
        await hold(tester, 'O', repeats: 5);
        expect(opened, [1, 1]);

        final info = <int>[];
        List<NfHeroAction> actions(int slide) => [
          NfHeroAction(
            id: 'info',
            label: 'More info',
            onPressed: () => info.add(slide),
            icon: NfIcons.info,
          ),
        ];
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          opened.clear();
          await pumpKit(
            tester,
            _page(
              _hero(initialSlide: 2, onOpen: opened.add, actionsFor: actions),
            ),
            preset: preset,
          );
          await tester.tap(_artControl());
          expect(opened, [2], reason: preset.name);
        }
        // Over the art, the words take no pointer: a tap on the title is the
        // art's. An action's is its own.
        await tester.tapAt(tester.getCenter(find.text('Night Tide')));
        expect(opened, [2, 2]);
        await tester.tap(
          find.ancestor(
            of: find.text('More info'),
            matching: find.byType(NfButton),
          ),
        );
        expect(
          [opened, info],
          [
            [2, 2],
            [2],
          ],
        );
      },
    );

    testWidgets(
      'off a TV a pointer over the art shows no ring, and keyboard focus does',
      (tester) async {
        // Beyond the brief's list (Ruling 3C-56): the ring is for keyboard
        // focus and a TV (Ruling 3C-8), never a mouse's hover.
        await pumpKit(tester, _page(_hero()), preset: FormFactorPreset.desktop);
        await hover(tester, _artControl());
        expect(focusedStopId(), isNull);
        expect(ringVisible(tester, _artRing()), isFalse);
        await press(tester, 'D');
        expectFocus('hero.art');
        expect(ringVisible(tester, _artRing()), isTrue);
      },
    );

    testWidgets(
      'Down from a header that lies over the hero comes to it, on every layout off a TV',
      (tester) async {
        // Plan 3S, decisions 9 and 10: the art starts at the page's top, under
        // the header, and is below it for the arrows all the same.
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
        ]) {
          await pumpKit(
            tester,
            SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      _hero(contentTopInset: 160),
                      const Padding(
                        padding: EdgeInsets.only(top: 100, left: 40),
                        child: FocusGroup(
                          id: 'header',
                          kind: FocusGroupKind.band,
                          child: TestStop(
                            'header.source',
                            autofocus: true,
                            size: Size(200, 48),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const TestStop('row.0', size: Size(150, 200)),
                ],
              ),
            ),
            preset: preset,
          );
          expectFocus('header.source');
          await press(tester, 'D');
          expectFocus('hero.art');
          await pumpKit(tester, const SizedBox());
        }
      },
    );

    testWidgets(
      'a hero given fewer slides in place, its slide past their end, shows the first',
      (tester) async {
        // Beyond the brief's list (Ruling 3C-56, Minor 2): a list updated in
        // place, as a screen's feed replaces it. The slide that shows is gone,
        // so the hero changes to the new first slide with the fade (Task 3C-10,
        // Ruling 3C-11).
        final handle = tester.ensureSemantics();
        final slides = ValueNotifier<List<NfHeroSlide>>(_plain);
        addTearDown(slides.dispose);
        await pumpKit(
          tester,
          _page(
            ValueListenableBuilder<List<NfHeroSlide>>(
              valueListenable: slides,
              builder: (context, list, _) =>
                  _hero(slides: list, initialSlide: 2),
            ),
          ),
        );
        expect(find.text('Night Tide'), findsOneWidget);
        slides.value = const [NfHeroSlide(key: 'solo', title: 'Solo')];
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Solo'), findsOneWidget);
        expect(_dashes, findsNothing);
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Solo, 1 of 1'),
        );
        handle.dispose();
      },
    );

    testWidgets("a screen reader hears '<title>, 1 of 3' on the art", (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpKit(tester, _page(_hero(onOpen: (_) {})));
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(
          label: 'Glass Harbor, 1 of 3',
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      // The words over the art are for the eye: the art's name says them.
      expect(find.bySemanticsLabel('Glass Harbor'), findsNothing);
      expect(find.bySemanticsLabel('Nimbus'), findsNothing);
      // The actions are controls of their own, an icon one named by its label;
      // the bookmark is one that is on or off.
      expect(
        tester.getSemantics(find.byType(NfIconButton)),
        isSemantics(
          label: 'Bookmark',
          isButton: false,
          hasToggledState: true,
          isToggled: false,
        ),
      );
      // A slide's own name takes its title's place.
      await pumpKit(
        tester,
        _page(
          _hero(
            initialSlide: 1,
            slides: const [
              NfHeroSlide(key: 'a', title: 'Glass Harbor'),
              NfHeroSlide(
                key: 'b',
                title: 'Lumen',
                semanticLabel: 'Lumen, a film of 2024',
              ),
              NfHeroSlide(key: 'c', title: 'Night Tide'),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(label: 'Lumen, a film of 2024, 2 of 3'),
      );
      handle.dispose();
    });

    testWidgets(
      'the focus structure: the band group holds the art\'s stop and a row of the actions\' stops',
      (tester) async {
        // Beyond the brief's list: the brief's decision on the structure.
        await pumpKit(tester, _page(_hero()), preset: FormFactorPreset.desktop);
        final groups = tester
            .widgetList<FocusGroup>(find.byType(FocusGroup))
            .toList();
        expect(
          [for (final g in groups) (g.id, g.kind, g.entry, g.bandReveal)],
          [
            (
              'hero',
              FocusGroupKind.band,
              FocusEntry.remembered,
              const RevealPolicy.pageStart(),
            ),
            ('hero.actions', FocusGroupKind.row, FocusEntry.remembered, null),
          ],
        );
        final stops = [
          for (final s in tester.widgetList<FocusStop>(find.byType(FocusStop)))
            s.id,
        ];
        expect(stops, ['hero.art', 'hero.play', 'hero.info', 'hero.bookmark']);
        // The art is the band's own stop; the actions sit in their row.
        expect(
          find.ancestor(
            of: find.byWidgetPredicate(
              (w) => w is FocusStop && w.id == 'hero.art',
            ),
            matching: find.byWidgetPredicate(
              (w) => w is FocusGroup && w.id == 'hero.actions',
            ),
          ),
          findsNothing,
        );
        for (final id in ['hero.play', 'hero.info', 'hero.bookmark']) {
          expect(
            find.ancestor(
              of: find.byWidgetPredicate((w) => w is FocusStop && w.id == id),
              matching: find.byWidgetPredicate(
                (w) => w is FocusGroup && w.id == 'hero.actions',
              ),
            ),
            findsOneWidget,
            reason: id,
          );
        }
        // The art, which reaches the window's edges, wears the inset ring once
        // it has focus.
        expect(ringVisible(tester, _artRing()), isFalse);
        await press(tester, 'D');
        expectFocus('hero.art');
        expect(
          [
            tester.widget<NfFocusRing>(_artRing()).placement,
            ringVisible(tester, _artRing()),
          ],
          [NfRingPlacement.inset, isTrue],
        );
      },
    );

    testWidgets(
      'a TV\'s hero is one stop: the card, its ring round it; it asks for no actions, and has no row and no group for any',
      (tester) async {
        // Plan 3S, decision 6 (H3).
        var asked = 0;
        await pumpKit(
          tester,
          Padding(
            padding: const EdgeInsets.only(top: 76),
            child: _page(
              _hero(
                actionsFor: (slide) {
                  asked++;
                  return _threeActions(slide);
                },
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(
          [
            for (final g in tester.widgetList<FocusGroup>(
              find.byType(FocusGroup),
            ))
              (g.id, g.kind, g.entry, g.bandReveal),
          ],
          [
            (
              'hero',
              FocusGroupKind.band,
              FocusEntry.remembered,
              const RevealPolicy.pageStart(),
            ),
          ],
        );
        expect(
          [
            for (final s in tester.widgetList<FocusStop>(
              find.byType(FocusStop),
            ))
              s.id,
          ],
          ['hero.art'],
        );
        expect(ringVisible(tester, _artRing()), isFalse);
        // Every key it hears, and two pages: none asks for an action.
        await press(tester, 'D');
        expectFocus('hero.art');
        for (final key in ['R', 'R', 'L', 'U', 'D', 'O']) {
          await press(tester, key);
          await tester.pumpAndSettle();
          expectFocus('hero.art');
        }
        expect(asked, 0);
        expect(
          [
            _actionRow.evaluate().length,
            find.byType(NfButton).evaluate().length,
            find.byType(NfIconButton).evaluate().length,
          ],
          [0, 0, 0],
        );
        // The ring lies round the card, on the page, and covers none of it.
        final ring = tester.widget<NfFocusRing>(_artRing());
        expect(
          [ring.placement, ringVisible(tester, _artRing())],
          [NfRingPlacement.artwork, isTrue],
        );
        final card = tester.getRect(_art);
        expect(
          NfFocusRing.outerBounds(
            card.size,
            ring.placement,
          ).shift(card.topLeft),
          card.inflate(5),
        );
      },
    );

    testWidgets(
      'under Reduce Motion the focused art\'s ring shows at once, and nothing scales',
      (tester) async {
        controllersAtFullLength();
        for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
          for (final reduceMotion in [true, false]) {
            final why = '${preset.name} Reduce Motion $reduceMotion';
            await pumpKit(
              tester,
              _page(_hero()),
              preset: preset,
              reduceMotion: reduceMotion,
            );
            await tester.sendKeyEvent(
              LogicalKeyboardKey.arrowDown,
              platform: 'android',
            );
            await tester.pump();
            expectFocus('hero.art');
            expect(ringVisible(tester, _artRing()), isTrue, reason: why);
            // Under Reduce Motion it is all there in the frame of the key;
            // without, it grows in over 150 ms.
            expect(
              _ringProgress(tester),
              reduceMotion ? 1 : lessThan(1),
              reason: why,
            );
            if (!reduceMotion) continue;
            // Nothing of the hero scales or moves.
            for (final scale in tester.widgetList<AnimatedScale>(
              find.descendant(
                of: find.byType(NfHero),
                matching: find.bySubtype<AnimatedScale>(),
              ),
            )) {
              expect(
                [scale.scale, scale.duration],
                [1.0, Duration.zero],
                reason: why,
              );
            }
            expect(await movingBoxes(tester), isEmpty, reason: why);
          }
        }
      },
    );
  });

  group('the specimens of the goldens', () {
    testWidgets('draw on every preset, in both directions, loading', (
      tester,
    ) async {
      for (final preset in _goldenPresets) {
        for (final direction in TextDirection.values) {
          for (final logo in [false, true]) {
            final why = '${preset.name} ${direction.name} logo $logo';
            final shot = await pumpSpecimen(
              tester,
              _HeroSpecimen(logo: logo),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            final size = tester.getSize(shot);
            expect(
              size.width <= preset.logicalSize.width &&
                  size.height <= preset.logicalSize.height,
              isTrue,
              reason: '$why: $size',
            );
            // The backdrop shows its loading surface, #141414 whole, and the
            // logo nothing, each under an `Image` that has no frame yet.
            for (final (artwork, painted) in [
              (_slotArtwork(0), paints..something(surfaceAt(1))),
              if (logo)
                (
                  find.descendant(
                    of: _titleBox,
                    matching: find.byType(NfArtwork),
                  ),
                  paintsNothing,
                ),
            ]) {
              expect(
                find.descendant(of: artwork, matching: find.byType(Image)),
                findsOneWidget,
                reason: why,
              );
              expect(tester.renderObject(artwork), painted, reason: why);
            }
            expect(
              [
                find.byType(NfButton).evaluate().length,
                find.byType(NfIconButton).evaluate().length,
                _dashes.evaluate().length,
                find
                    .descendant(of: _titleBox, matching: find.byType(NfArtwork))
                    .evaluate()
                    .length,
              ],
              // A TV has no actions.
              switch ((logo, preset == FormFactorPreset.tv)) {
                (true, false) => [1, 0, 0, 1],
                (false, false) => [2, 1, 1, 0],
                (true, true) => [0, 0, 0, 1],
                (false, true) => [0, 0, 1, 0],
              },
              reason: why,
            );
          }
        }
      }
    });
  });

  // Three slides, the first showing, with a provider, a type, a rating and
  // three actions; the backdrop loading. `nf_hero_scrim_test.dart`
  // keeps the look over a picture.
  kitGolden(
    'nf_hero',
    () => const _HeroSpecimen(logo: false),
    presets: _goldenPresets,
  );

  // A slide with a logo and one action, as Explore's: the backdrop loading, and
  // the logo's place empty until it comes.
  kitGolden(
    'nf_hero_logo',
    () => const _HeroSpecimen(logo: true),
    presets: _goldenPresets,
  );
}

const List<FormFactorPreset> _goldenPresets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// The goldens' specimen: its own `NfArtworkScope` over a cache manager that
/// never answers, so the backdrop shows its loading surface, and a logo nothing.
/// Without [logo], three slides with backdrops and three actions; with it, a
/// slide with a logo and one action.
class _HeroSpecimen extends StatefulWidget {
  const _HeroSpecimen({required this.logo});

  final bool logo;

  @override
  State<_HeroSpecimen> createState() => _HeroSpecimenState();
}

class _HeroSpecimenState extends State<_HeroSpecimen> {
  final _cache = NeverAnsweringCacheManager();

  @override
  Widget build(BuildContext context) => NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: _cache,
    child: widget.logo
        ? const NfHero(
            id: 'specimen',
            slides: [_logoSlide],
            positionLabel: _position,
            actionsFor: _oneAction,
          )
        : const NfHero(
            id: 'specimen',
            slides: _withArt,
            positionLabel: _position,
            actionsFor: _threeActions,
          ),
  );
}
