// The title page's header (plan 4B, Task 4B-5; 4B-R5). Back stands where every page
// of the app has it, and the player too (the owner, 27 December 2026). The title's
// name and Bookmark come beside it as the name goes under it, and go as that is
// back: in a bar on a phone held upright, and else on a ground with no edge.

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/bar_ground.dart';
import 'package:skystream/features/title/presentation/title_actions.dart';
import 'package:skystream/features/title/presentation/title_facts.dart';
import 'package:skystream/features/title/presentation/title_hero.dart';
import 'package:skystream/features/title/presentation/title_page_view.dart';
import 'package:skystream/features/title/presentation/title_synopsis.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _logo = 'https://img.test/logo.png';
const _phone = FormFactorPreset.phonePortrait;
const _tablet = FormFactorPreset.tabletPortrait;

/// A story longer than any window, once all of it is shown.
final _long =
    'The storm takes the last bridge with it, and nobody comes. ' * 80;

/// A series long enough to scroll its head away.
LoadedTitle _series({
  String title = 'Hollow Peak',
  String? logo,
  String text = 'A rescue pilot and a disgraced mountain guide climb.',
}) {
  final series = skyLoaded(
    title: title,
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 24),
  );
  return LoadedTitle(
    series.item.copyWith(logoUrl: logo, description: text),
    series.origin,
  );
}

/// Two seasons, whose chips stand beside the story in a wide window.
LoadedTitle _twoSeasons() => skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: [
    ...episodesAt('https://site.test', 12),
    ...episodesAt('https://site.test/2', 12, season: 2),
  ],
);

final _back = findStop('title-back');
final _bookmark = findStop('title-bookmark');
final _barBookmark = findStop('title-bar-bookmark');

/// The hero's name, or the logo in its place.
final _name = find.byKey(const ValueKey<String>('title-name'));

/// The name beside Back in a wide window, which has no `NfPageHeader`.
final _wideName = find.byKey(const ValueKey<String>('title-bar-name'));

/// The name beside Back. In an Arabic line it is held in its own direction, by two
/// signs.
Finder _barName(String name) => find.descendant(
  of: find.byWidgetPredicate(
    (it) =>
        it is NfPageHeader ||
        it.key == const ValueKey<String>('title-bar-name'),
  ),
  matching: find.textContaining(name),
);

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

Future<void> _scrollTo(WidgetTester tester, double at) async {
  _position(tester).jumpTo(at);
  await tester.pump();
}

/// How far the page scrolls until the name's foot is at [line], the header's foot.
double _goneAt(WidgetTester tester, {double line = 56}) =>
    tester.getRect(_name).bottom + _position(tester).pixels - line;

/// The disc of a button, in its touch target of 48.
Rect _discOf(WidgetTester tester, Finder button) =>
    Rect.fromCircle(center: tester.getCenter(button), radius: 20);

/// Shows all of the story and scrolls to its end, where the name on the picture has
/// gone in every window: beside its episodes a page is no longer than its story.
Future<void> _toItsEnd(WidgetTester tester) async {
  final more = findStop('title-read-more');
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
  await _scrollTo(tester, _position(tester).maxScrollExtent);
}

/// Counts how often the page is asked to go back, and keeps it there.
final class _Backs extends PopEntry<Object?> {
  int count = 0;

  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(false);

  @override
  void onPopInvoked(bool didPop) {}

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) => count++;
}

void main() {
  setUpAll(loadAppTestFonts);

  group('Back stands', () {
    /// Its disc's middle from the start and the top of the window: 28 under the
    /// status bar and on the gutter over the bottom pill, and else as far from the
    /// side as from the top, on the navigation's line.
    for (final (what, window, preset, start, top) in const [
      ('a phone', null, _phone, 40.0, 28.0),
      (
        'a phone held sideways',
        null,
        FormFactorPreset.phoneLandscape,
        52.0,
        52.0,
      ),
      ('a tablet', null, _tablet, 52.0, 52.0),
      (
        'a tablet on its side',
        null,
        FormFactorPreset.tabletLandscape,
        52.0,
        52.0,
      ),
      ('a narrow window', null, FormFactorPreset.desktopNarrow, 68.0, 28.0),
      ('a window', null, FormFactorPreset.desktop, 52.0, 52.0),
      ('a large one', Size(2560, 1440), FormFactorPreset.desktop, 52.0, 52.0),
      (
        'a very wide one',
        Size(3440, 1440),
        FormFactorPreset.desktop,
        52.0,
        52.0,
      ),
    ]) {
      for (final (locale, textScale) in const [
        (null, 1.0),
        (null, 2.0),
        (Locale('ar'), 1.0),
      ]) {
        testWidgets(
          'in one place, at the top of the page and further down: $what, '
          '${locale ?? 'left to right'}, text $textScale',
          (tester) async {
            final page = await openTitle(
              tester,
              _series(text: _long),
              preset: preset,
              window: window,
              locale: locale,
              textScale: textScale,
            );
            await page.land();
            await tester.pumpAndSettle();
            final width = (window ?? preset.logicalSize).width;
            final place = Offset(locale == null ? start : width - start, top);
            expect(tester.getCenter(_back), place);
            expect(_barBookmark, findsNothing);
            await _toItsEnd(tester);
            expect(_barName('Hollow Peak'), findsOneWidget);
            expect(_wideName, top == 28 ? findsNothing : findsOneWidget);
            expect(tester.getCenter(_back), place);
            expect(tester.getCenter(_barBookmark).dy, place.dy);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets(
      'clear of a camera at its side, and no further from it than from '
      'an edge without one',
      (tester) async {
        for (final (left, right, isRtl, start) in const [
          // The camera at Back's side takes more than the 32 there are.
          (47.0, 0.0, false, 47.0),
          (0.0, 47.0, false, 32.0),
          (0.0, 47.0, true, 47.0),
          // Less than those changes nothing.
          (24.0, 24.0, false, 32.0),
        ]) {
          final cut = FakeViewPadding(left: left * 3, right: right * 3);
          tester.view.viewPadding = cut;
          tester.view.padding = cut;
          addTearDown(tester.view.reset);
          final page = await openTitle(
            tester,
            _series(),
            preset: FormFactorPreset.phoneLandscape,
            locale: isRtl ? const Locale('ar') : null,
          );
          await page.land();
          final disc = _discOf(tester, _back);
          expect(
            isRtl ? 844 - disc.right : disc.left,
            start,
            reason: '$left $right',
          );
          expect(disc.center.dy, 52);
        }
      },
    );

    testWidgets(
      'where it does while the window\'s own bar comes over the page',
      (tester) async {
        final page = await openTitle(
          tester,
          _series(),
          preset: FormFactorPreset.desktop,
        );
        await page.land();
        final place = tester.getRect(_back);
        // Windows' and Linux' bar floats, and says so in the padding alone.
        tester.view.padding = const FakeViewPadding(top: 48);
        addTearDown(tester.view.reset);
        await tester.pump();
        expect(tester.getRect(_back), place);
      },
    );

    testWidgets('on one line with the seasons beside it', (tester) async {
      for (final (preset, window, locale, textScale) in const [
        (FormFactorPreset.tabletLandscape, null, null, 1.0),
        (FormFactorPreset.tabletLandscape, null, null, 2.0),
        (FormFactorPreset.tabletLandscape, null, Locale('ar'), 1.0),
        // A mouse needs no more than the chip itself.
        (FormFactorPreset.desktop, Size(1000, 700), null, 1.0),
      ]) {
        final page = await openTitle(
          tester,
          _twoSeasons(),
          preset: preset,
          window: window,
          locale: locale,
          textScale: textScale,
        );
        await page.land();
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(findStop('title-season-1')).dy,
          tester.getCenter(_back).dy,
        );
      }
    });
  });

  for (final (preset, locale, line, side) in [
    (_phone, null, 56.0, 20.0),
    (_phone, const Locale('ar'), 56.0, 20.0),
    (_tablet, null, 80.0, 32.0),
    (_tablet, const Locale('ar'), 80.0, 32.0),
    (FormFactorPreset.desktop, null, 80.0, 48.0),
  ]) {
    testWidgets('it comes at the very pixel the name has gone, and goes there: '
        '${preset.name} ${locale ?? ''}', (tester) async {
      final page = await openTitle(
        tester,
        _series(),
        preset: preset,
        locale: locale,
      );
      await page.land();
      await tester.pumpAndSettle();
      expect(_barBookmark, findsNothing);
      final back = tester.getRect(_back);
      final gone = _goneAt(tester, line: line);
      for (final (at, isThere) in [
        (gone - .5, false),
        (gone + .5, true),
        (gone + 200, true),
        (gone + .5, true),
        (gone - .5, false),
        (0.0, false),
      ]) {
        await _scrollTo(tester, at);
        expect(
          _barName('Hollow Peak'),
          isThere ? findsOneWidget : findsNothing,
          reason: '$at of $gone',
        );
        expect(_barBookmark, isThere ? findsOneWidget : findsNothing);
        expect(tester.getRect(_back), back, reason: 'Back never moves');
      }
      await _scrollTo(tester, gone + 200);
      final bar = tester.getRect(_barBookmark);
      final width = preset.logicalSize.width;
      final disc = bar.center.dx - width / 2;
      expect(disc.abs() + 20, moreOrLessEquals(width / 2 - side));
      expect(disc > 0, locale == null);
      expect(bar.center.dy, back.center.dy);
    });
  }

  testWidgets(
    'in a wide window the name stands beside Back on its line, 16 from '
    'it, cut before Bookmark, on the ground that everything goes out under',
    (tester) async {
      const long =
          'The Very Long Road Home From The Far Side Of Hollow Peak, '
          'As It Was Told To Us By Those Who Went There';
      for (final (name, scale, locale, bar) in const [
        ('Hollow Peak', 1.0, null, 0.0),
        ('Hollow Peak', 2.0, null, 24.0),
        ('Hollow Peak', 1.0, Locale('ar'), 24.0),
        (long, 1.0, null, 24.0),
        (long, 2.0, null, 24.0),
      ]) {
        final why = '$name at $scale, $locale';
        final up = FakeViewPadding(top: bar * _tablet.devicePixelRatio);
        final page = await openTitle(
          tester,
          _series(title: name),
          preset: _tablet,
          textScale: scale,
          locale: locale,
          prepare: (_) {
            tester.view.viewPadding = up;
            tester.view.padding = up;
          },
        );
        addTearDown(tester.view.reset);
        await page.land();
        await tester.pumpAndSettle();
        expect(_wideName, findsNothing, reason: why);
        await _scrollTo(tester, _goneAt(tester, line: bar + 80) + 40);
        final back = _discOf(tester, _back);
        final text = tester.getRect(_barName('Hollow Peak'));
        final bookmark = _discOf(tester, _barBookmark);
        expect(text.center.dy, moreOrLessEquals(bar + 52), reason: why);
        if (locale == null) {
          expect(text.left, back.right + 16, reason: why);
          expect(
            text.right,
            lessThanOrEqualTo(bookmark.left - 16),
            reason: why,
          );
        } else {
          expect(text.right, back.left - 16, reason: why);
          expect(
            text.left,
            greaterThanOrEqualTo(bookmark.right + 16),
            reason: why,
          );
        }
        expect(tester.takeException(), isNull, reason: why);
        final ground = find.ancestor(
          of: _wideName,
          matching: find.byWidgetPredicate(
            (it) => it is CustomPaint && it.painter is BarGround,
          ),
        );
        expect(tester.getRect(ground), Rect.fromLTWH(0, 0, 834, bar + 80));
        // Down to there white still reads on the ground, which runs out from 64 on
        // (`bar_ground_test.dart`).
        expect(text.bottom, lessThan(bar + 74.5), reason: why);
      }
    },
  );

  testWidgets('a logo in the name\'s place makes no difference', (
    tester,
  ) async {
    final page = await openTitle(tester, _series(logo: _logo));
    await page.land();
    await page.pictures.give(tester, _logo);
    final gone =
        tester
            .getRect(find.byKey(const ValueKey<String>('title-logo')))
            .bottom -
        56;
    await _scrollTo(tester, gone - .5);
    expect(_barBookmark, findsNothing);
    await _scrollTo(tester, gone + .5);
    expect(_barName('Hollow Peak'), findsOneWidget);
  });

  for (final (preset, foot) in [(_phone, 100.0), (_tablet, 124.0)]) {
    testWidgets('it has the status bar\'s room, takes the taps on it, and lets '
        'them through while it isn\'t there: ${preset.name}', (tester) async {
      final up = FakeViewPadding(top: 44 * preset.devicePixelRatio);
      tester.view.viewPadding = up;
      tester.view.padding = up;
      addTearDown(tester.view.reset);
      final page = await openTitle(tester, _series(), preset: preset);
      await page.land();
      final line = tester.getCenter(_back).dy;
      expect(line, foot - 28);
      Iterable<Object> hitAt(Offset at) => tester
          .hitTestOnBinding(at)
          .path
          .map((entry) => entry.target)
          .whereType<RenderObject>();
      // Beside Back: the name's own line, which the header covers once it is there.
      final header = tester.renderObject(
        find.ancestor(of: _back, matching: find.byType(CustomPaint)).last,
      );
      expect(hitAt(Offset(200, line)), isNot(contains(header)));
      await _scrollTo(tester, _goneAt(tester, line: foot) + 1);
      expect(_barBookmark, findsOneWidget);
      expect(hitAt(Offset(200, foot - 2)), contains(header));
      expect(hitAt(Offset(200, foot + 2)), isNot(contains(header)));
    });
  }

  testWidgets('it alone is built as it comes and goes, and nothing by a scroll '
      'in between', (tester) async {
    final page = await openTitle(tester, _series());
    await page.land();
    await tester.pumpAndSettle();
    final gone = _goneAt(tester);
    final built = <Type>[];
    debugOnRebuildDirtyWidget = (element, _) =>
        built.add(element.widget.runtimeType);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (var at = 0.0; at < gone; at += 20) {
      await _scrollTo(tester, at);
    }
    expect(built.where((type) => '$type' == '_PageHeader'), isEmpty);
    for (var at = gone + 1; at < gone + 200; at += 20) {
      await _scrollTo(tester, at);
    }
    expect(built.where((type) => '$type' == '_PageHeader'), hasLength(1));
    for (final part in [
      TitlePageView,
      TitleHero,
      TitleFacts,
      TitleActions,
      TitleSynopsis,
    ]) {
      expect(built, isNot(contains(part)));
    }
    debugOnRebuildDirtyWidget = null;
  });

  testWidgets('Back is one button before and after: a press that began before '
      'the bar came ends as a press', (tester) async {
    final page = await openTitle(tester, _series());
    await page.land();
    final backs = _Backs();
    ModalRoute.of(tester.element(_back))!.registerPopEntry(backs);
    final gone = _goneAt(tester);
    final before = tester.element(_back);
    final finger = await tester.startGesture(
      tester.getCenter(_back),
      buttons: kPrimaryButton,
    );
    await _scrollTo(tester, gone + 1);
    expect(_barBookmark, findsOneWidget);
    expect(tester.element(_back), same(before));
    await finger.up();
    await tester.pumpAndSettle();
    expect(backs.count, 1, reason: 'Back was pressed');
  });

  testWidgets('its Bookmark shows the page\'s and does the same, and a focus '
      'on it goes to that one as the bar goes', (tester) async {
    final page = await openTitle(
      tester,
      _series(),
      preset: FormFactorPreset.desktopNarrow,
    );
    await page.land();
    await tester.pumpAndSettle();
    final gone = _goneAt(tester);
    await _scrollTo(tester, gone + 300);
    await tester.tap(_barBookmark);
    await letLand(tester);
    NfIconButton button() => tester.widget<NfIconButton>(
      find.ancestor(of: _barBookmark, matching: find.byType(NfIconButton)),
    );
    expect(button().selected, isTrue);

    await press(tester, 'U');
    for (var i = 0; i < 8 && focusedStopId() != 'title-back'; i++) {
      await press(tester, 'U');
      await tester.pumpAndSettle();
    }
    await _scrollTo(tester, gone + 300);
    expect(focusedStopId(), 'title-back');
    await press(tester, 'R');
    expect(focusedStopId(), 'title-bar-bookmark');
    await _scrollTo(tester, gone - 100);
    await tester.pumpAndSettle();
    expect(_barBookmark, findsNothing);
    expect(focusedStopId(), 'title-bookmark');
    expect(_bookmark, findsOneWidget);
  });

  testWidgets('a layout that moves the name with no scroll is heard too', (
    tester,
  ) async {
    final page = await openTitle(
      tester,
      // One line in both windows, so only the picture's height moves it.
      _series(title: 'Peak'),
      preset: FormFactorPreset.desktopNarrow,
    );
    await page.land();
    await resizeTo(tester, const Size(320, 700));
    await tester.pumpAndSettle();
    await _scrollTo(tester, _goneAt(tester) + 5);
    expect(_barBookmark, findsOneWidget);
    // The picture is higher now, and the name's foot below the bar's.
    await resizeTo(tester, const Size(500, 700));
    await tester.pump();
    expect(_goneAt(tester), greaterThan(_position(tester).pixels));
    expect(_barBookmark, findsNothing);
    // A page that comes back to a kept place has its bar.
    await _scrollTo(tester, _goneAt(tester) + 100);
    await resizeTo(tester, const Size(900, 700));
    await tester.pump();
    expect(_barBookmark, findsNothing, reason: 'its story is at its top');
  });

  testWidgets('a screen reader hears the name as a heading once', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final page = await openTitle(tester, _series());
    await page.land();
    final gone = _goneAt(tester);
    for (final at in [0.0, gone + 1]) {
      await _scrollTo(tester, at);
      final headings = find.semantics.byPredicate(
        (node) => node.getSemanticsData().headingLevel == 1,
      );
      expect(headings.evaluate(), hasLength(1), reason: 'scrolled to $at');
    }
    semantics.dispose();
  });
}
