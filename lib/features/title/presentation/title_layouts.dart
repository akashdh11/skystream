import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How a title's page lies in its window.
enum TitleShape {
  /// All of it under each other, in one scroll, its words on the picture's foot.
  column,

  /// The story beside the title's episodes, each with a scroll of its own.
  panes,

  /// All of it under each other in a wide window: the words beside the
  /// picture's subject, and the episodes over the full width.
  wide,
}

/// The measures of the parts of a title's story.
enum TitleSizes {
  /// Beside a phone's poster.
  narrow(nameLines: 4, textLines: 4),

  /// In a window under 480 dp high.
  low(nameLines: 2, textLines: 2),

  /// On a TV.
  tv(nameLines: 2, textLines: 3),

  /// Everywhere else.
  wide(nameLines: 3, textLines: 3);

  const TitleSizes({required this.nameLines, required this.textLines});

  /// How many lines the name has at the most.
  final int nameLines;

  /// How many lines of the text show while it is closed.
  final int textLines;

  /// Whether there is room for the large name, for Play as wide as its label,
  /// and for cards beside nothing. Else each fills its row.
  bool get isWide => this == wide || this == tv;
}

/// The least width and height of a window whose title page is more than one
/// column, and from where on it is wide with episodes too (plan 4B, 4B-R4).
const double _leastWidth = 600;
const double _leastHeight = 480;
const double _panesFrom = 840;
const double _wideFrom = 1200;

/// From how wide a window on something stands beside what the title is about
/// ([TitleLayout.aboutWidth]): the room there would be empty else.
const double _asideFrom = 1600;

/// How far down such a window the facts end at the most. In a high window the
/// picture would push everything else out of it.
const double _lowestFacts = 480;

/// How wide what the title is about is at the most beside something: a line of
/// about 70 letters. In large text it is wider, up to a half.
const double _mostAbout = 700;

/// Where the parts of a title's page lie in its window (plan 4B, Task 4B-7).
///
/// The window decides, never the device, with one question to the title: whether
/// it has episodes. The story lies the same whatever the answer, so that when
/// the title answers otherwise than its card did, only what is beside it
/// changes.
@immutable
class TitleLayout {
  const TitleLayout._({
    required this.shape,
    required this.sizes,
    this.factsFoot = 0,
    this.wordsWidth = double.infinity,
    this.spareWidth = 0,
    this.aboutWidth,
    this.storyWidth = 0,
    this.paneStart = 0,
    this.isBroad = false,
  });

  /// The layout for a window of [window], of which [safe] is kept free at its
  /// sides, on pages with a gutter of [gutter].
  ///
  /// [fold] is where a device folds from top to bottom, from the start edge: the
  /// two panes meet there, and nothing lies across it. [textScale] is how much
  /// larger than plain the person's text is.
  factory TitleLayout.of(
    Size window, {
    required bool hasEpisodes,
    required double gutter,
    EdgeInsetsDirectional safe = EdgeInsetsDirectional.zero,
    ({double start, double end})? fold,
    double textScale = 1,
  }) {
    final Size(:width, :height) = window;
    final isLow = height < _leastHeight;
    if (width < _leastWidth) {
      return const TitleLayout._(
        shape: TitleShape.column,
        sizes: TitleSizes.narrow,
      );
    }
    if (width < _panesFrom && !isLow) {
      return const TitleLayout._(
        shape: TitleShape.column,
        sizes: TitleSizes.wide,
      );
    }
    final content = width - safe.horizontal - 2 * gutter;
    if (width >= _wideFrom && !isLow) {
      final hasAside = width >= _asideFrom;
      final words = math.min<double>(640, content * .6);
      return TitleLayout._(
        shape: TitleShape.wide,
        sizes: TitleSizes.wide,
        isBroad: true,
        factsFoot: [
          height * .40,
          width * .50,
          if (hasAside) _lowestFacts,
        ].reduce(math.min),
        wordsWidth: words,
        spareWidth: math.max(0, content - words),
        aboutWidth: hasAside
            ? math.min(
                _mostAbout * textScale.clamp(1, 1.5),
                (content - gutter) / 2,
              )
            : null,
      );
    }
    final paneStart =
        fold?.end ??
        width -
            safe.end -
            gutter -
            // A panel of its own, or a list with the page's gutter before it.
            (isLow
                ? (width * .42).clamp(280.0, 420.0)
                : (width * .44).clamp(340.0, 540.0) + gutter);
    final storyWidth = fold?.start ?? paneStart;
    // The list brings its own gutter.
    final gap = isLow || fold != null ? gutter : 0;
    final words = math.min<double>(560, storyWidth - safe.start - gutter - gap);
    return TitleLayout._(
      shape: hasEpisodes ? TitleShape.panes : TitleShape.wide,
      sizes: isLow ? TitleSizes.low : TitleSizes.wide,
      // On a monitor that stands on its side they stay on the picture.
      factsFoot: math.min(height * (isLow ? .44 : .45), width * .60),
      wordsWidth: words,
      spareWidth: hasEpisodes || isLow || fold != null
          ? 0
          : math.max(0, content - words),
      storyWidth: storyWidth,
      paneStart: paneStart,
    );
  }

  final TitleShape shape;
  final TitleSizes sizes;

  /// How far down the window the title's facts end, off one column: its name
  /// stands on them, and everything else flows down from there.
  final double factsFoot;

  /// How wide the story's words are at the most.
  final double wordsWidth;

  /// How much further than the words a line of buttons may go: up to the page's end,
  /// where nothing stands beside the story but the picture. A poster that stands
  /// there takes of it.
  final double spareWidth;

  /// How wide what the title is about is, where something stands beside it, a
  /// gutter further on and up to the page's end. Null where it stands with the
  /// story, beside the picture.
  final double? aboutWidth;

  /// In panes, how far from the window's start edge the story's ends, and where
  /// the episodes' begins, which ends with the window.
  final double storyWidth, paneStart;

  /// Whether the window has room for a card beside a row of cards.
  final bool isBroad;

  @override
  bool operator ==(Object other) =>
      other is TitleLayout &&
      other.shape == shape &&
      other.isBroad == isBroad &&
      other.sizes == sizes &&
      other.factsFoot == factsFoot &&
      other.wordsWidth == wordsWidth &&
      other.spareWidth == spareWidth &&
      other.aboutWidth == aboutWidth &&
      other.storyWidth == storyWidth &&
      other.paneStart == paneStart;

  @override
  int get hashCode => Object.hash(
    shape,
    sizes,
    factsFoot,
    wordsWidth,
    spareWidth,
    aboutWidth,
    storyWidth,
    paneStart,
    isBroad,
  );
}
