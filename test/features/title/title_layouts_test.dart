import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart';

// Plan 4B, Task 4B-7: which layout a window has, at every edge, and where its
// parts lie.

TitleLayout _of(
  double width,
  double height, {
  bool hasEpisodes = true,
  double gutter = 32,
  EdgeInsetsDirectional safe = EdgeInsetsDirectional.zero,
  ({double start, double end})? fold,
  double textScale = 1,
}) => TitleLayout.of(
  Size(width, height),
  hasEpisodes: hasEpisodes,
  gutter: gutter,
  safe: safe,
  fold: fold,
  textScale: textScale,
);

void main() {
  const column = TitleShape.column;
  const panes = TitleShape.panes;
  const wide = TitleShape.wide;
  for (final (width, height, withEpisodes, without, sizes) in [
    (320.0, 568.0, column, column, TitleSizes.narrow),
    (599.0, 400.0, column, column, TitleSizes.narrow),
    (599.0, 960.0, column, column, TitleSizes.narrow),
    (600.0, 479.0, panes, wide, TitleSizes.low),
    (600.0, 480.0, column, column, TitleSizes.wide),
    (839.0, 479.0, panes, wide, TitleSizes.low),
    (839.0, 480.0, column, column, TitleSizes.wide),
    (840.0, 479.0, panes, wide, TitleSizes.low),
    (840.0, 480.0, panes, wide, TitleSizes.wide),
    (1199.0, 800.0, panes, wide, TitleSizes.wide),
    (1200.0, 479.0, panes, wide, TitleSizes.low),
    (1200.0, 480.0, wide, wide, TitleSizes.wide),
    (2560.0, 1300.0, wide, wide, TitleSizes.wide),
  ]) {
    test('$width by $height', () {
      final series = _of(width, height);
      final film = _of(width, height, hasEpisodes: false);
      expect((series.shape, series.sizes), (withEpisodes, sizes));
      expect((film.shape, film.sizes), (without, sizes));
    });
  }

  test('the story lies the same with episodes and without', () {
    for (final (width, height) in [
      (600.0, 390.0),
      (844.0, 390.0),
      (840.0, 700.0),
      (1194.0, 834.0),
      (1199.0, 800.0),
      (1440.0, 900.0),
    ]) {
      final series = _of(width, height);
      final film = _of(width, height, hasEpisodes: false);
      expect(series.factsFoot, film.factsFoot);
      expect(series.wordsWidth, film.wordsWidth);
    }
  });

  test('a line of buttons goes on past the words only where nothing stands beside '
      'them', () {
    for (final hasEpisodes in [true, false]) {
      double spare(
        double width,
        double height, {
        ({double start, double end})? fold,
      }) => _of(width, height, hasEpisodes: hasEpisodes, fold: fold).spareWidth;
      expect(spare(1440, 900), closeTo(1440 - 2 * 32 - 640, .01));
      for (final (width, height) in [(390.0, 844.0), (844.0, 390.0)]) {
        expect(spare(width, height), 0, reason: '$width by $height');
      }
      // A monitor on its side, and a tablet: the list of episodes, or nothing.
      for (final (width, height) in [
        (840.0, 700.0),
        (1080.0, 1920.0),
        (1194.0, 834.0),
      ]) {
        final words = _of(width, height, hasEpisodes: hasEpisodes).wordsWidth;
        expect(
          spare(width, height),
          hasEpisodes ? 0 : closeTo(width - 2 * 32 - words, .01),
          reason: '$width by $height',
        );
      }
      expect(spare(900, 800, fold: (start: 440, end: 460)), 0);
    }
  });

  test('beside the episodes the story has the room they leave', () {
    // A tablet on its side: the list is 44 % wide, with its gutters.
    final tablet = _of(1194, 834);
    expect(tablet.paneStart, closeTo(1194 - 32 - 1194 * .44 - 32, .01));
    expect(tablet.storyWidth, tablet.paneStart);
    expect(tablet.wordsWidth, 560);
    expect(tablet.factsFoot, closeTo(834 * .45, .01));

    final narrow = _of(840, 700);
    expect(narrow.wordsWidth, narrow.paneStart - 32);

    // A phone on its side, a cut-out at either end.
    for (final (start, end) in [(47.0, 0.0), (0.0, 47.0)]) {
      final phone = _of(
        844,
        390,
        gutter: 20,
        safe: EdgeInsetsDirectional.only(start: start, end: end),
      );
      expect(phone.paneStart, closeTo(844 - end - 20 - 844 * .42, .01));
      expect(phone.wordsWidth, closeTo(phone.paneStart - start - 40, .01));
      expect(phone.factsFoot, closeTo(390 * .44, .01));
    }
  });

  test('the panes meet at a fold, and nothing lies across it', () {
    final folded = _of(900, 800, fold: (start: 440, end: 460));
    expect((folded.storyWidth, folded.paneStart), (440, 460));
    expect(folded.wordsWidth, 440 - 2 * 32);
  });

  test('a very wide window has something beside the text', () {
    expect(_of(1440, 900, gutter: 48).wordsWidth, 640);
    expect(_of(1599, 900, gutter: 48).aboutWidth, isNull);
    for (final (width, textScale, about) in [
      (1600.0, 1.0, 700.0),
      (5120.0, 1.0, 700.0),
      (1920.0, .8, 700.0),
      // Larger text is wider, up to a half of the page.
      (1920.0, 1.2, 840.0),
      (2560.0, 2.0, 1050.0),
      (1600.0, 2.0, (1600 - 3 * 48) / 2),
    ]) {
      expect(
        _of(width, 900, gutter: 48, textScale: textScale).aboutWidth,
        closeTo(about, .01),
        reason: '$width at x$textScale',
      );
    }
    // Beside a cut-out it is a half of what is left.
    final cut = _of(
      1600,
      900,
      gutter: 48,
      textScale: 2,
      safe: const EdgeInsetsDirectional.only(start: 60),
    );
    expect(cut.aboutWidth, closeTo((1600 - 60 - 3 * 48) / 2, .01));
  });

  test("a window's shape decides how far down the facts end", () {
    for (final (width, height, foot) in [
      // By the height,
      (1280.0, 720.0, 288.0),
      (1440.0, 900.0, 360.0),
      (3840.0, 1080.0, 432.0),
      // never further than this in a very high one,
      (3840.0, 2160.0, 480.0),
      (5120.0, 1440.0, 480.0),
      // and by the width of a monitor on its side.
      (1200.0, 1920.0, 600.0),
      (1080.0, 1920.0, 648.0),
      (840.0, 1000.0, 450.0),
    ]) {
      expect(
        _of(width, height, gutter: 48).factsFoot,
        closeTo(foot, .01),
        reason: '$width by $height',
      );
    }
  });
}
