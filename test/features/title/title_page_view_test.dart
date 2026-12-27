// The title page with one column: hero, facts, actions (plan 4B, Task 4B-4).
// Its hardest rule has the first tests: nothing that is right moves (4B-R3).
// Which facts there are is title_facts_test.dart's, what Bookmark writes
// title_bookmark_test.dart's, and where the hero's parts lie the kit's
// nf_title_hero_test.dart's.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MethodCall, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/title_actions.dart';
import 'package:skystream/features/title/presentation/title_facts.dart';
import 'package:skystream/features/title/presentation/title_hero.dart';
import 'package:skystream/features/title/presentation/title_page_view.dart';
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _cards = 'https://img.test/card.png';
const _own = 'https://img.test/own.png';
const _cardsArt = 'https://img.test/card-art.png';
const _ownArt = 'https://img.test/own-art.png';
const _logo = 'https://img.test/logo.png';

const _tablet = FormFactorPreset.tabletPortrait;
const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;

/// A series with all that a source can send.
LoadedTitle _full({String title = 'Hollow Peak', String? logo}) {
  final series = skyLoaded(
    title: title,
    type: MultimediaContentType.series,
    episodes: [
      ...episodesAt('https://site.test', 12),
      ...episodesAt('https://site.test', 12, season: 2),
    ],
  );
  return LoadedTitle(
    series.item.copyWith(
      posterUrl: _own,
      bannerUrl: _ownArt,
      logoUrl: logo,
      year: 2026,
      contentRating: 'TV-14',
      status: ShowStatus.ongoing,
      duration: 48,
      score: 7.8,
      description: 'A rescue pilot and a disgraced mountain guide climb.',
    ),
    series.origin,
  );
}

LoadedTitle _film({String posterUrl = '', String? bannerUrl}) {
  final film = skyLoaded();
  return LoadedTitle(
    film.item.copyWith(posterUrl: posterUrl, bannerUrl: bannerUrl),
    film.origin,
  );
}

final _back = findStop('title-back');
final _play = findStop('title-play');
final _bookmark = findStop('title-bookmark');
final _name = find.byKey(const ValueKey<String>('title-name'));
final _view = find.byType(TitlePageView);

NfButton _playButton(WidgetTester tester) => tester.widget<NfButton>(
  find.ancestor(of: _play, matching: find.byType(NfButton)),
);

double _scrolled(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

void main() {
  group('nothing that is right moves', () {
    for (final (preset, window) in [
      (_phone, null),
      (_phone, const Size(360, 800)),
      (_tablet, null),
      (_tablet, const Size(600, 960)),
    ]) {
      for (final name in ['Hollow Peak', 'Hollow Peak and the Long Way Down']) {
        final size = window ?? preset.logicalSize;
        testWidgets('${size.width.round()} wide, "$name": the title lands, its '
            'logo loads, what was watched is written', (tester) async {
          final loaded = _full(title: name, logo: _logo);
          final page = await openTitle(
            tester,
            loaded,
            preset: preset,
            window: window,
            history: FakeHistory()..row.hold(),
            seed: seedOf(
              loaded,
              posterUrl: _cards,
              backdropUrl: _cardsArt,
              type: MultimediaContentType.series,
              year: 2026,
              score: 7.8,
            ),
          );
          final first = standing(tester);
          expect(
            first.keys,
            containsAll([
              'text $name',
              'text 2026',
              if (preset == _phone) 'picture $_cards',
              'picture $_cardsArt',
              'button title-back',
              'button title-play',
              'button title-bookmark',
            ]),
            reason: 'the first frame',
          );
          // The seasons under it say that it is a series, and the word stands
          // nowhere.
          expect(
            find.textContaining(RegExp(r'^series$', caseSensitive: false)),
            findsNothing,
          );
          // The card's score would stand before what comes ahead of it, and so
          // would the source, the last of all.
          expect(find.text('7.8'), findsNothing);

          await page.land();
          expectStill(tester, first, 'the details are here, not the history');
          page.history.row.letGo();
          await letLand(tester);
          expect(find.text('7.8'), findsOneWidget);
          expect(_playButton(tester).label, 'Play S1 E1');
          expectStill(tester, first, 'the title has landed');
          expect(page.pictures.asked, isNot(contains(_own)));
          expect(page.pictures.asked, isNot(contains(_ownArt)));

          final landed = standing(tester);
          await page.pictures.give(tester, _cardsArt);
          await page.pictures.give(tester, _logo);
          expectStill(tester, landed, 'the logo is here');

          page.history.row.say(
            rowOf(loaded.item.url, loaded.item.episodes!.last),
          );
          await letLand(tester);
          expect(_playButton(tester).label, 'Resume S2 E12');
          // How far the person is comes into Play, which gets wider for it on a wide
          // page: the player lay over the page then. Nothing over or under its line
          // moves.
          final play = landed['button title-play']!;
          final line = [
            for (final MapEntry(:key, :value) in landed.entries)
              if (value.top >= play.top && value.bottom <= play.bottom) key,
          ];
          expectStill(tester, {
            for (final MapEntry(:key, :value) in landed.entries)
              if (preset == _phone || !line.contains(key)) key: value,
          }, 'an episode was watched');
          final now = standing(tester);
          expect(now['button title-play']!.topLeft, play.topLeft);
          for (final key in line) {
            if (now[key] case final box?) {
              expect(box.top, landed[key]!.top, reason: key);
            }
          }
        });
      }
    }

    testWidgets(
      'with text x2 on a phone three lines of facts push nothing down '
      'as they come',
      (tester) async {
        final LoadedTitle(:item, :origin) = _full();
        final loaded = LoadedTitle(
          item.copyWith(status: ShowStatus.unknown, contentRating: ''),
          origin,
        );
        final page = await openTitle(
          tester,
          loaded,
          preset: _phone,
          textScale: 2,
          history: FakeHistory()..row.hold(),
          seed: seedOf(loaded, posterUrl: _cards),
        );
        final play = tester.getRect(findStop('title-play'));
        await page.land();
        page.history.row.letGo();
        await letLand(tester);
        final facts = find.descendant(
          of: find.byType(NfFactsRow),
          matching: find.byType(Text),
        );
        final lines = {
          for (final fact in facts.evaluate())
            tester.getCenter(find.byWidget(fact.widget)).dy.round(),
        };
        expect(lines, hasLength(3));
        expect(tester.getRect(findStop('title-play')), play);
      },
    );

    testWidgets('a page no card opened: its name, Play and Back stand from the '
        'first frame', (tester) async {
      for (final preset in [_phone, _tablet]) {
        final page = await openTitle(tester, _full(), preset: preset);
        final first = standing(tester);
        expect(first.keys, contains('text Hollow Peak'));
        expect(first.keys, contains('button title-play'));
        expect(_bookmark, findsNothing);
        await page.land();
        expectStill(tester, first, 'the title has landed');
        expect(_bookmark, findsOneWidget);
      }
    });
  });

  group('the pictures', () {
    testWidgets("the title's own come where the card had none", (tester) async {
      final loaded = _full();
      final page = await openTitle(tester, loaded, seed: seedOf(loaded));
      expect(page.pictures.asked, isEmpty);
      await page.land();
      expect(page.pictures.asked, unorderedEquals([_own, _ownArt]));
    });

    testWidgets("the title's own come once the card's have failed", (
      tester,
    ) async {
      final loaded = _full();
      final page = await openTitle(
        tester,
        loaded,
        seed: seedOf(loaded, posterUrl: _cards, backdropUrl: _cardsArt),
      );
      await page.pictures.refuse(tester, _cards);
      await page.land();
      expect(page.pictures.asked, contains(_own));
      expect(page.pictures.asked, isNot(contains(_ownArt)));
      await page.pictures.refuse(tester, _cardsArt);
      expect(page.pictures.asked, contains(_ownArt));
    });

    testWidgets('with no backdrop the poster stands in for it, on a wider page '
        'alone, and once none can come', (tester) async {
      for (final (preset, pictures) in [(_phone, 1), (_tablet, 1)]) {
        final loaded = _film(posterUrl: _own);
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: seedOf(loaded, posterUrl: _cards),
        );
        Iterable<NfArtwork> drawn() => tester
            .widgetList<NfArtwork>(find.byType(NfArtwork))
            .where((art) => art.url != null);
        expect(drawn(), hasLength(preset == _phone ? 1 : 0));
        await page.land();
        expect(drawn(), hasLength(pictures));
        expect(drawn().single.url, _cards);
        expect(
          tester.getSize(find.byType(NfArtwork).first).width,
          preset == _phone ? 100 : preset.logicalSize.width,
        );
      }
    });

    for (final preset in [_phone, FormFactorPreset.desktop, _tv]) {
      testWidgets("a wide card's picture is the backdrop until the title's own "
          'is known, and never cut to a poster the title has: ${preset.name}', (
        tester,
      ) async {
        final loaded = _full();
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: seedOf(loaded, posterUrl: _cards, landscape: true),
        );
        List<(String, ArtworkKind)> drawn() => [
          for (final art in tester.widgetList<NfArtwork>(
            find.byType(NfArtwork),
          ))
            if (art.url case final url?) (url, art.kind),
        ];
        final hasPoster = preset == _phone;
        expect(drawn(), [(_cards, ArtworkKind.backdrop)]);
        await page.land();
        expect(
          drawn(),
          unorderedEquals([
            (_ownArt, ArtworkKind.backdrop),
            if (hasPoster) (_own, ArtworkKind.poster),
          ]),
        );
        // It stands in for either that fails.
        await page.pictures.refuse(tester, _ownArt);
        if (hasPoster) await page.pictures.refuse(tester, _own);
        expect(
          drawn(),
          unorderedEquals([
            (_cards, ArtworkKind.backdrop),
            if (hasPoster) (_cards, ArtworkKind.poster),
          ]),
        );
      });

      testWidgets("a wide card's picture stands in for those the title lacks: "
          '${preset.name}', (tester) async {
        final loaded = _film();
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: seedOf(loaded, posterUrl: _cards, landscape: true),
        );
        await page.land();
        expect(page.pictures.asked, [_cards]);
        expect(
          tester
              .widgetList<NfArtwork>(find.byType(NfArtwork))
              .where((art) => art.url == _cards),
          hasLength(preset == _phone ? 2 : 1),
        );
      });
    }

    testWidgets('a logo takes the name\'s place once it has its picture, and '
        'one that fails never does', (tester) async {
      for (final fails in [false, true]) {
        final loaded = _full(logo: _logo);
        final page = await openTitle(tester, loaded, seed: seedOf(loaded));
        await page.land();
        bool isShown(Finder part) => tester
            .widget<Visibility>(
              find.ancestor(of: part, matching: find.byType(Visibility)).first,
            )
            .visible;
        final logo = find.byKey(const ValueKey<String>('title-logo'));
        expect((isShown(_name), isShown(logo)), (true, false));
        final semantics = tester.ensureSemantics();
        if (fails) {
          await page.pictures.refuse(tester, _logo);
          expect(logo, findsNothing);
          expect(isShown(_name), isTrue);
        } else {
          await page.pictures.give(tester, _logo);
          expect((isShown(_name), isShown(logo)), (false, true));
          // In the very place of the name, which has 50 at the least.
          expect(
            tester.getRect(logo).bottomLeft,
            tester.getRect(_name).bottomLeft,
          );
          expect(tester.getSize(logo).height, 50);
        }
        // As the page's name, and as its heading.
        expect(
          [
            for (final node in find.semantics.byLabel('Hollow Peak').evaluate())
              node.getSemanticsData().headingLevel,
          ],
          unorderedEquals([0, 1]),
          reason: 'fails: $fails',
        );
        semantics.dispose();
      }
    });
  });

  group('the window', () {
    testWidgets('it is this page in every window, and never on a TV', (
      tester,
    ) async {
      await openTitle(tester, _full());
      for (final size in const [
        Size(320, 568),
        Size(844, 390),
        Size(1024, 768),
        Size(1440, 900),
      ]) {
        await resizeTo(tester, size);
        expect(_view, findsOneWidget, reason: '$size');
      }
      await openTitle(tester, _full(), preset: FormFactorPreset.tv);
      expect(_view, findsNothing);
    });

    group('dragged from 599 to 600, to 840 and back it keeps', () {
      Future<OpenPage> open(WidgetTester tester, {FakeHistory? history}) {
        final loaded = _full();
        return openTitle(
          tester,
          loaded,
          preset: FormFactorPreset.desktop,
          window: const Size(599, 700),
          seed: seedOf(loaded),
          history: history,
        );
      }

      Future<void> tabToPlay(WidgetTester tester) async {
        for (var i = 0; i < 8 && focusedStopId() != 'title-play'; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(focusedStopId(), 'title-play');
      }

      testWidgets('a press that waits', (tester) async {
        final page = await open(tester, history: FakeHistory()..row.hold());
        await tabToPlay(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(_playButton(tester).label, 'Opening…');
        for (final size in const [
          Size(600, 700),
          Size(840, 700),
          Size(1200, 700),
          Size(840, 470),
        ]) {
          await resizeTo(tester, size);
          expect(focusedStopId(), 'title-play', reason: '$size');
          expect(_playButton(tester).label, 'Opening…', reason: '$size');
        }
        page.history.row.letGo();
        await page.land();
        expect(page.navigator.launches, hasLength(1));
      });

      testWidgets('its focus', (tester) async {
        final page = await open(tester);
        await page.land();
        await tabToPlay(tester);
        for (final width in [600.0, 840.0, 599.0]) {
          await resizeTo(tester, Size(width, 700));
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'title-play', reason: '$width');
        }
      });
    });

    for (final (size, textScale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 2.0),
      (const Size(390, 844), 2.0),
      (const Size(600, 960), 2.0),
      (const Size(834, 1194), 2.0),
      (const Size(600, 390), 1.0),
      (const Size(600, 390), 2.0),
      (const Size(844, 390), 2.0),
      (const Size(840, 700), 1.0),
      (const Size(840, 700), 2.0),
      (const Size(1194, 834), 2.0),
      (const Size(1200, 800), 2.0),
    ]) {
      testWidgets(
        '${size.width.round()} by ${size.height.round()} with text x$textScale: all of it '
        'is there, clear of Back, and nothing is cut',
        (tester) async {
          final loaded = _full(title: 'Hollow Peak and the Long Way Down');
          final page = await openTitle(
            tester,
            loaded,
            window: size,
            textScale: textScale,
            history: FakeHistory(
              row: rowOf(loaded.item.url, loaded.item.episodes!.first),
            ),
            seed: seedOf(
              loaded,
              type: MultimediaContentType.series,
              year: 2026,
            ),
          );
          await page.land();
          expect(tester.takeException(), isNull);
          final back = tester.getRect(_back);
          expect(tester.getRect(_name).top, greaterThanOrEqualTo(back.bottom));
          for (final stop in [_play, _bookmark]) {
            final box = tester.getRect(stop);
            expect(box.left, greaterThanOrEqualTo(0));
            expect(box.right, lessThanOrEqualTo(size.width));
          }
          // Large text leaves Play, as wide as its longest label, no room beside
          // Bookmark and the menu on a phone and in the narrower panes. With how far
          // the person is in it Bookmark is a disc, and has the room elsewhere. The
          // narrowest phone, and the narrowest panes of a phone and of a tablet, have
          // none at any size.
          expect(
            tester.getRect(_bookmark).top >= tester.getRect(_play).bottom,
            size.width == 320 ||
                size == const Size(600, 390) ||
                size.width == 840 ||
                textScale == 2 &&
                    const [Size(390, 844), Size(844, 390)].contains(size),
          );
          // Every fact and label is whole, but for one that is wider than the
          // whole line by itself: this provider's name.
          final provider = skyPlugin.id;
          final source = find.ancestor(
            of: find.text(provider),
            matching: find.byType(NfFact),
          );
          final fillsLine =
              tester.getSize(source).width >=
              tester.getSize(find.byType(TitleFacts)).width;
          for (final part in [
            find.byType(TitleFacts),
            find.byType(TitleActions),
          ]) {
            for (final text in tester.renderObjectList<RenderParagraph>(
              find.descendant(of: part, matching: find.byType(RichText)),
            )) {
              if (fillsLine && text.text.toPlainText() == provider) continue;
              expect(
                text.didExceedMaxLines,
                isFalse,
                reason: text.text.toPlainText(),
              );
            }
          }
        },
      );
    }

    testWidgets('the art lies behind the status bar, and Back and the words '
        'below it', (tester) async {
      tester.view.viewPadding = const FakeViewPadding(top: 47 * 3);
      tester.view.padding = const FakeViewPadding(top: 47 * 3);
      addTearDown(tester.view.reset);
      final loaded = _full();
      await openTitle(
        tester,
        loaded,
        seed: seedOf(loaded, backdropUrl: _cardsArt),
      );
      expect(tester.getRect(find.byType(NfArtwork).first).top, 0);
      expect(tester.getRect(_back).top, greaterThanOrEqualTo(47));
    });

    testWidgets('from right to left it is the mirror image', (tester) async {
      final loaded = _full();
      final page = await openTitle(
        tester,
        loaded,
        // Its words are as wide here as on a device: the test's fonts have no
        // Arabic, and what stands for it needs a line more.
        locale: const Locale('he'),
        seed: seedOf(loaded, posterUrl: _cards),
      );
      await page.land();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(_back).right, greaterThan(300));
      expect(
        tester.getRect(find.byType(NfArtwork).last).right,
        moreOrLessEquals(370),
      );
      expect(
        tester.getRect(_bookmark).right,
        lessThan(tester.getRect(_play).left),
      );
    });
  });

  group('Back and the header', () {
    testWidgets('Back stays as the page scrolls, and goes back', (
      tester,
    ) async {
      final page = await openTitle(tester, _full());
      await page.land();
      final at = tester.getRect(_back);
      // On the gutter: a disc of 40 in its target of 48.
      expect(at.left, 16);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(_scrolled(tester), greaterThan(300));
      expect(tester.getRect(_back), at);
    });

    testWidgets('what gets the focus is never under the header', (
      tester,
    ) async {
      final page = await openTitle(
        tester,
        _full(),
        preset: FormFactorPreset.desktopNarrow,
      );
      await page.land();
      await press(tester, 'D' * 12);
      await tester.pumpAndSettle();
      expect(_scrolled(tester), greaterThan(300));
      final header = tester.getRect(_back).bottom;
      for (var i = 0; i < 20 && focusedStopId() != 'title-play'; i++) {
        await press(tester, 'U');
        await tester.pumpAndSettle();
        final focused = FocusManager.instance.primaryFocus!;
        if (focusedStopId() == 'title-back') break;
        expect(
          focused.rect.top,
          greaterThanOrEqualTo(header - 1),
          reason: focusedStopId(),
        );
      }
      expect(focusedStopId(), 'title-play');
      await press(tester, 'U');
      expect(focusedStopId(), 'title-back');
    });

    testWidgets("the header's Bookmark ends on the gutter: its disc on a phone "
        'and a tablet, its box on a TV', (tester) async {
      for (final preset in [_phone, _tablet, FormFactorPreset.tv]) {
        for (final hasSeed in [false, true]) {
          final loaded = _full();
          final page = await openTitle(
            tester,
            loaded,
            preset: preset,
            seed: hasSeed ? seedOf(loaded) : null,
          );
          final key = titlePageOf(tester.element(find.byType(TitleScreen)));
          final over = await showOver(
            tester,
            NfPageHeader(
              title: 'Hollow Peak',
              end: [
                NfPageHeaderPart.iconButton(
                  TitleHeaderBookmark(page: key, stopId: 'header-bookmark'),
                ),
              ],
            ),
          );
          final button = find.byType(NfIconButton).last;
          final widget = tester.widget<NfIconButton>(button);
          expect(widget.onPressed == null, !hasSeed);
          final spacing = tester.element(button).nf.spacing;
          final sizes = tester.element(button).nf.sizes;
          final box = tester.getRect(button);
          expect(box.width, preset.isTv ? sizes.buttonM : sizes.touchTarget);
          final end = preset.logicalSize.width - spacing.gutter;
          expect(
            box.center.dx + sizes.buttonM / 2,
            moreOrLessEquals(end),
            reason: preset.name,
          );
          expect(page.service.loads, hasLength(1));
          over.remove();
          await tester.pump();
          over.dispose();
        }
      }
    });
  });

  testWidgets('a screen reader can copy the name too, but not on a TV', (
    tester,
  ) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    const copy = CustomSemanticsAction(label: 'Copy');
    final name = find.semantics.byPredicate(
      (node) =>
          node.label == 'Hollow Peak' &&
          node.getSemanticsData().flagsCollection.isHeader,
    );
    List<int> actions() =>
        name.evaluate().single.getSemanticsData().customSemanticsActionIds ??
        const [];
    final semantics = tester.ensureSemantics();
    await openTitle(tester, _full());
    expect(actions(), [CustomSemanticsAction.getIdentifier(copy)]);
    tester.semantics.customAction(name, copy);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(copied, [
      {'text': 'Hollow Peak'},
    ]);
    expect(find.text('Copied to clipboard'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await openTitle(tester, _full(), preset: FormFactorPreset.tv);
    expect(actions(), isEmpty);
    semantics.dispose();
  });

  testWidgets('a long press of a finger copies the name, and says so', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await openTitle(tester, _full());
    final at = tester.getCenter(_name);
    final mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    await mouse.up();
    expect(calls.where((call) => call.method == 'Clipboard.setData'), isEmpty);

    await tester.longPress(_name);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final copied = calls.singleWhere(
      (call) => call.method == 'Clipboard.setData',
    );
    expect(copied.arguments, {'text': 'Hollow Peak'});
    expect(
      calls
          .where((call) => call.method == 'HapticFeedback.vibrate')
          .single
          .arguments,
      'HapticFeedbackType.lightImpact',
    );
    expect(find.text('Copied to clipboard'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('on a page from right to left the copied name is the bare one, '
      'and what says so keeps it in its own direction', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await openTitle(tester, _full(), locale: const Locale('ar'));
    await tester.longPress(_name);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(copied, [
      {'text': 'Hollow Peak'},
    ]);
    // The page's own name, and the message's.
    expect(find.text('\u2068Hollow Peak\u2069'), findsNWidgets(2));
    expect(find.text('Hollow Peak'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  group('Play', () {
    testWidgets('pressed in the first frame it plays the episode that the plan '
        'then names, once', (tester) async {
      final loaded = _full();
      final watched = loaded.item.episodes![3];
      final page = await openTitle(
        tester,
        loaded,
        seed: seedOf(loaded),
        history: FakeHistory(row: rowOf(loaded.item.url, watched)),
      );
      expect(_playButton(tester).label, 'Play');
      await tester.tap(_play);
      await tester.tap(_play);
      await tester.pump();
      final semantics = tester.ensureSemantics();
      expect(find.semantics.byLabel('Opening…'), findsOne);
      semantics.dispose();
      expect(page.navigator.launches, isEmpty);
      await page.land();
      expect(page.navigator.launches, hasLength(1));
      expect(page.navigator.launches.single.episode, watched);
      expect(_playButton(tester).label, 'Resume S1 E4');
    });

    testWidgets('a press that waits is dropped when the load fails, and Retry '
        'plays nothing', (tester) async {
      final loaded = _full();
      final page = await openTitle(tester, loaded, seed: seedOf(loaded));
      await tester.tap(_play);
      await tester.pump();
      page.service.loads.single.fail(
        const ExtensionTimedOut(skyPlugin, Duration(seconds: 90)),
      );
      await letLand(tester);
      expect(_play, findsNothing);
      await tester.tap(findStop('title-retry'));
      await tester.pump();
      expect(_playButton(tester).label, 'Play');
      page.service.loads.last.answer(loaded);
      await letLand(tester);
      expect(page.navigator.launches, isEmpty);
    });

    testWidgets('with nothing to play it goes, and Bookmark stays where it is; '
        'the page says why', (tester) async {
      for (final preset in [_phone, _tablet]) {
        final loaded = tmdbLoaded(kind: TmdbKind.tv);
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: seedOf(loaded),
          history: begunAt(loaded.item.url),
          prepare: findsLinks,
        );
        makeRoomForSources(tester);
        await tester.pump();
        await tester.tap(_play);
        await tester.pump();
        final before = tester.getRect(_bookmark);
        await page.land();
        expect(_play, findsNothing);
        expect(find.text('No episodes found'), findsOneWidget);
        if (preset == _phone) {
          expect(tester.getRect(_bookmark), before);
        }
        expect(page.navigator.launches, isEmpty);
      }
    });
  });

  testWidgets('a new place in the episode that plays builds no fact, no hero '
      'and no Bookmark again', (tester) async {
    final loaded = _full();
    final first = loaded.item.episodes!.first;
    final page = await openTitle(
      tester,
      loaded,
      history: FakeHistory(row: rowOf(loaded.item.url, first)),
      seed: seedOf(loaded),
    );
    await page.land();
    await tester.pumpAndSettle();
    final built = <Type>[];
    debugOnRebuildDirtyWidget = (element, _) =>
        built.add(element.widget.runtimeType);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    page.history.row.say(rowOf(loaded.item.url, first, at: .5, time: 2000));
    await letLand(tester);
    debugOnRebuildDirtyWidget = null;
    for (final part in [TitleFacts, TitleHero, TitlePageView, TitleActions]) {
      expect(built, isNot(contains(part)));
    }
    expect(built, isNot(contains(NfIconButton)));
  });

  for (final preset in [
    _phone,
    _tablet,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
  ]) {
    for (final locale in [null, const Locale('ar')]) {
      final side = locale == null ? 'ltr' : 'rtl';
      testWidgets('title page golden: ${preset.name} $side', (tester) async {
        final loaded = _full();
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          locale: locale,
          seed: seedOf(loaded, posterUrl: _cards, backdropUrl: _cardsArt),
          history: FakeHistory(
            row: rowOf(loaded.item.url, loaded.item.episodes![2]),
          ),
        );
        await page.land();
        await page.pictures.give(
          tester,
          _cardsArt,
          color: const Color(0xFFB0524A),
        );
        if (preset == _phone) {
          await page.pictures.give(
            tester,
            _cards,
            size: const Size(200, 300),
            color: const Color(0xFF4A2350),
          );
        }
        await expectLater(
          find.byType(TitleScreen),
          matchesGoldenFile('goldens/title_page_${preset.name}_$side.png'),
        );
      }, skip: skipGoldens);
    }
  }

  setUpAll(loadAppTestFonts);
}

/// Shows [child] over the title's page, until its entry is removed.
Future<OverlayEntry> showOver(WidgetTester tester, Widget child) async {
  final context = tester.element(find.byType(TitleScreen));
  final entry = OverlayEntry(
    builder: (_) => Align(alignment: Alignment.topCenter, child: child),
  );
  Overlay.of(context).insert(entry);
  await tester.pump();
  return entry;
}
