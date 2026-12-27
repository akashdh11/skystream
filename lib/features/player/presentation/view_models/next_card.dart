import 'dart:math' as math;
import 'dart:ui' show Rect, Size, TextDirection;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart' show TextStyle;

import '../../../../l10n/generated/app_localizations.dart';
import 'player_metrics.dart';
import 'player_prompts.dart';
import 'player_stops.dart' show PlayerStop;

/// How large words come out where they are drawn: Flutter and mpv measure their
/// own letters.
abstract interface class WordsMeasure {
  /// [text] in [style], on as many [lines] as it needs in [width], or as it may
  /// have.
  Size text(String text, TextStyle style, {required double width, int lines});
}

/// What the card of the next episode says.
typedef NextSays = ({
  bool picture,

  /// That it is the next one, and when it starts.
  bool count,

  /// The line with its number and its length, or with what it passes over.
  bool facts,
  int titleLines,

  /// The answers beside each other, and not one under the other.
  bool answersBeside,
});

/// How the card of the next episode is drawn in this window.
///
/// It has one place on every device: the corner at the end of the seek bar, as
/// low as [PlayerMetrics.askBottom], where the chip that skips stands too. It is
/// never in the middle of the picture, and none of the discs gives way to it. So
/// its form is found for the time when the controls are up, and stays the same
/// when they go: nothing on it moves under a finger but all of it.
///
/// The text has the viewer's size, and the answers are whole. Where the card has
/// too little room it says less, in this order: the picture gets smaller, and
/// goes; the facts go; the title has one line; the answers go one under the
/// other; the title stands alone. What has no room even then scrolls.
@immutable
final class NextCardForm {
  const NextCardForm._({
    required this.width,
    required this.most,
    required this.picture,
    required this.says,
    required this.countHeight,
    required this.answers,
    required this.height,
  });

  /// The form in [metrics]' window for [prompt], whose words [measure] measures.
  /// [pictures]: whether the window can show the episode's.
  factory NextCardForm(
    WordsMeasure measure,
    PlayerMetrics metrics,
    UpNextPrompt prompt,
    AppLocalizations l10n, {
    bool pictures = true,
  }) {
    final sizes = _Sizes(measure, metrics, prompt, l10n);
    final hasPicture = pictures && prompt.still != null;
    final rooms = _rooms(metrics);
    for (final says in _less(hasPicture)) {
      for (final room in rooms) {
        if (sizes.fit(room, says) case final form?) return form;
      }
    }
    // Where the answers are most nearly whole.
    return [
      for (final room in rooms)
        for (final beside in [true, false]) sizes.least(room, beside: beside),
    ].reduce((a, b) => b.cut < a.cut ? b : a).form;
  }

  /// How large the card may get: in the corner, and clear of the discs. Beside
  /// them, or below them.
  static List<Size> _rooms(PlayerMetrics metrics) {
    final PlayerMetrics(:window, :side, :discs, :discGap) = metrics;
    final bottom = window.height - metrics.askBottom(bars: true);
    final top = metrics.titleBand.bottom + discGap;
    Size room(double width, double top) =>
        Size(math.max(0, width), math.max(0, bottom - top));
    final whole = room(window.width - 2 * side, top);
    if (discs.isEmpty) return [whole];
    final beside = room(
      (window.width - side - metrics.forwardDisc.right - discGap)
          .floorToDouble(),
      top,
    );
    final below = room(whole.width, metrics.playDisc.bottom + discGap);
    return [if (beside.width >= _narrowest) beside, below];
  }

  /// A card narrower than this would say nothing.
  static const _narrowest = 100.0;

  static Iterable<NextSays> _less(bool picture) sync* {
    NextSays says({
      bool picture = false,
      bool count = true,
      bool facts = false,
      int titleLines = 1,
      required bool beside,
    }) => (
      picture: picture,
      count: count,
      facts: facts,
      titleLines: titleLines,
      answersBeside: beside,
    );

    if (picture) {
      yield says(picture: true, facts: true, titleLines: 2, beside: true);
      yield says(picture: true, titleLines: 2, beside: true);
    }
    for (final beside in [true, false]) {
      yield says(facts: true, titleLines: 2, beside: beside);
      yield says(titleLines: 2, beside: beside);
    }
    for (final count in [true, false]) {
      yield says(count: count, beside: true);
      yield says(count: count, beside: false);
    }
  }

  final double width;

  /// How high it may be. What it says scrolls where it needs more.
  final double most;

  /// The size of the picture. None has none.
  final Size picture;
  final NextSays says;

  /// How high the room of what counts the seconds is, at its widest: a second
  /// that goes by moves nothing, and has nothing round it drawn anew.
  final double countHeight;

  /// How wide each of the answers has to be to be whole.
  final List<double> answers;

  /// How many lines what stands over the title may have: its number is never cut.
  static const countLines = 3;

  /// How high it is, as far as one can tell before it is drawn.
  final double height;

  /// Where a card of this [size] stands, [bottom] from the lower edge
  /// ([PlayerMetrics.askBottom]).
  static Rect placeOf(
    Size size,
    PlayerMetrics metrics, {
    required double bottom,
    required TextDirection direction,
  }) => Rect.fromLTWH(
    direction == TextDirection.ltr
        ? metrics.window.width - metrics.side - size.width
        : metrics.side,
    metrics.window.height - bottom - size.height,
    size.width,
    size.height,
  );
}

typedef _Least = ({NextCardForm form, double cut});

/// How large the parts of the card are in this window, in the viewer's language
/// and size of type.
final class _Sizes {
  _Sizes(this.measure, this.metrics, this.prompt, this.l10n);

  final WordsMeasure measure;
  final PlayerMetrics metrics;
  final UpNextPrompt prompt;
  final AppLocalizations l10n;

  double get _inset => metrics.nextInset;

  /// A small card says no facts, but for what it passes over: nobody would know
  /// why it isn't the next one.
  late final String? _facts = metrics.saysNextFacts || prompt.passes != null
      ? prompt.facts
      : null;

  /// What stands over the title, at its widest.
  late final String _count = prompt.countText(
    l10n,
    prompt.counts ? UpNextPrompt.seconds : null,
  );

  late final List<double> _answers = [
    for (final PlayerStop answer in prompt.answers)
      nextAnswerWidth(measure, metrics, prompt, answer, l10n),
  ];

  /// The card as [says] in a [room], or null where that is too small for it.
  NextCardForm? fit(Size room, NextSays says) {
    if (says.facts && _facts == null) return fit(room, _without(says));
    final needed = _answersWidth(beside: says.answersBeside) + 2 * _inset;
    if (needed > room.width) return null;
    final width = math.min(
      room.width,
      math.max(metrics.nextWidth, needed.ceilToDouble()),
    );
    final inner = width - 2 * _inset;
    var picture = Size.zero;
    if (says.picture) {
      final full = metrics.nextPicture;
      // As large as the words beside it leave it, but no smaller than two thirds.
      final wide = math.min(full.width, inner - _inset - _countWidth);
      if (wide < full.width * 2 / 3) return null;
      picture = Size(wide, wide * full.height / full.width);
    }
    final beside = inner - (says.picture ? picture.width + _inset : 0);
    final words = _words(says, beside);
    final height =
        3 * _inset +
        math.max(picture.height, words) +
        _answersHeight(beside: says.answersBeside);
    if (height > room.height) return null;
    return NextCardForm._(
      width: width,
      most: room.height,
      picture: picture,
      says: says,
      countHeight: _countHeight(beside),
      answers: _answers,
      height: height,
    );
  }

  static NextSays _without(NextSays says) => (
    picture: says.picture,
    count: says.count,
    facts: false,
    titleLines: says.titleLines,
    answersBeside: says.answersBeside,
  );

  /// The card with the least it says, where even that has no room, and how much
  /// of that is cut off.
  _Least least(Size room, {required bool beside}) {
    final wide = _answersWidth(beside: beside) + 2 * _inset - room.width;
    // With what a finger needs of the uppermost, and nothing over it.
    final needed =
        _answersHeight(beside: beside) + 2 * _inset + metrics.nextReach;
    final high = needed - room.height;
    final width = room.width - 2 * _inset;
    NextSays says({required bool count}) => (
      picture: false,
      count: count,
      facts: false,
      titleLines: 1,
      answersBeside: beside,
    );
    double untold({required bool count}) =>
        high + _inset - metrics.nextReach + _words(says(count: count), width);
    final counts = untold(count: true) <= 0;
    return (
      form: NextCardForm._(
        width: room.width,
        // Half a button is none.
        most: math.max(room.height, needed),
        picture: Size.zero,
        says: says(count: counts),
        countHeight: counts ? _countHeight(width) : 0,
        answers: _answers,
        height: math.max(room.height, needed),
      ),
      // A label may end in an ellipsis, but half a button is none, and nobody
      // reads half a line.
      cut:
          math.max(0.0, wide) +
          2 * math.max(0.0, untold(count: false)) +
          100 * math.max(0.0, high),
    );
  }

  double _answersWidth({required bool beside}) => beside
      ? _answers.reduce((a, b) => a + b) +
            metrics.nextBetween * (_answers.length - 1)
      : _answers.reduce(math.max);

  double _answersHeight({required bool beside}) {
    final rows = beside ? 1 : _answers.length;
    return rows * metrics.nextAnswer + (rows - 1) * metrics.nextPiled;
  }

  /// How wide what stands over the title is.
  late final double _countWidth = measure
      .text(_count, metrics.nextCount, width: double.infinity)
      .width;

  double _countHeight(double width) => measure
      .text(
        _count,
        metrics.nextCount,
        width: width,
        lines: NextCardForm.countLines,
      )
      .height;

  double _words(NextSays says, double width) {
    double high(String text, TextStyle style, {int lines = 1}) =>
        measure.text(text, style, width: width, lines: lines).height;
    return (says.count ? _countHeight(width) + metrics.nextLine : 0) +
        high(prompt.title, metrics.nextTitle, lines: says.titleLines) +
        switch (_facts) {
          final facts? when says.facts =>
            metrics.nextLine + high(facts, metrics.small),
          _ => 0,
        };
  }
}

/// How wide the button for [answer] of [prompt] is, whole, with a dp to spare for
/// rounding.
double nextAnswerWidth(
  WordsMeasure measure,
  PlayerMetrics metrics,
  UpNextPrompt prompt,
  PlayerStop answer,
  AppLocalizations l10n,
) {
  final words = measure.text(
    prompt.label(answer, l10n),
    metrics.nextLabel,
    width: double.infinity,
  );
  return 2 * metrics.nextAnswerInset +
      (answer == PlayerStop.playNext
          ? metrics.nextAnswerGlyph + metrics.nextAnswerGap
          : 0) +
      words.width +
      1;
}
