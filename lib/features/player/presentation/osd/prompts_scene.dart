import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart' show NfIcons, nfCaps;
import 'package:sky_player_mpv/osd.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/subtitle_style.dart' show SubtitleRoom, SubtitlesOn;
import '../view_models/next_card.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_places.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_stops.dart';
import 'osd_look.dart';
import 'osd_parts.dart';

/// Whether [id] is a part of what the player asks over the picture. What it
/// offers beside the clock is the bars'.
bool isOfPrompts(String? id) => switch (PlayerStop.values.asNameMap()[id]) {
  final stop? => stop.isAnswer && stop != PlayerStop.startOver,
  null => false,
};

/// Whether the part [id] is black on white: the focus in a TV's layout.
bool _isLit(OsdLook look, OsdTouch touch, String id) =>
    look.metrics.device == DeviceClass.tv && touch.focused == id;

/// The ground of a button that has a time: [light] from the start of the line as
/// far as [share] of its width, and [dark] after that. As the app's own
/// `TimedGround`.
List<OsdPart> _timedGround(
  OsdLook look,
  Rect place, {
  required double share,
  required Color light,
  required Color dark,
}) {
  final face = look.rect(place);
  final radius = BorderRadius.circular(face.height / 2);
  final width = place.width * share;
  return [
    if (share < 1) OsdBox(face, fill: dark, radius: radius),
    if (share >= 1)
      OsdBox(face, fill: light, radius: radius)
    else if (share > 0)
      OsdGroup(
        [OsdBox(face, fill: light, radius: radius)],
        clip: look.rect(
          Rect.fromLTWH(
            look.mirrored ? place.right - width : place.left,
            place.top,
            width,
            place.height,
          ),
        ),
      ),
  ];
}

/// The chip that skips the part that plays just now, or does what else its prompt
/// says: where it stands ([PlayerPlaces.chipPlace]), and what is drawn there.
final class SkipLayout {
  /// [bars]: whether the controls are up, or the seek bar alone.
  SkipLayout(this._look, this._prompt, {required bool bars, this._subtitles})
    : _bars = bars;

  final OsdLook _look;
  final ChipPrompt _prompt;
  final bool _bars;
  final SubtitlesOn? _subtitles;

  PlayerMetrics get _metrics => _look.metrics;
  double get _beside => 2.5 * _metrics.chipInset + _metrics.chipGlyph;
  late final double _label = _look
      .fit(
        _prompt.said,
        _metrics.said,
        room: _metrics.window.width - 2 * _metrics.side - _beside,
      )
      .width;

  /// Where it stands, in dp.
  late final Rect place = _metrics.chipPlace(
    Size(
      _beside + _label,
      math.max(_metrics.chip, _look.lineHeight(_metrics.said)),
    ),
    direction: _look.direction,
    bars: _bars,
    // Nobody touches this window.
    discsUp: false,
    subtitles: switch (_subtitles) {
      null => null,
      (:final settings, byEngine: _) => SubtitleRoom.mpv(
        settings,
        _metrics.window,
      ),
    },
  );

  OsdScene scene(OsdTouch touch) {
    final metrics = _metrics;
    final id = PlayerStop.skip.name;
    final isLit = _isLit(_look, touch, id);
    final color = metrics.chipInk(lit: isLit);
    final face = _look.rect(place);
    double x(double from) =>
        _look.mirrored ? place.right - from : place.left + from;
    return OsdScene(
      pressable(
        _look,
        id,
        // With what lies right below it, which would be the seek bar's.
        target: EdgeInsets.only(bottom: metrics.missBelow(place))
            .inflateRect(place),
        face: face,
        radius: face.height / 2,
        fill: metrics.chipFill(lit: isLit, pressed: touch.pressed == id),
        ink: color,
        touch: touch,
        content: [
          _look.icon(
            _prompt.glyph,
            center: Offset(
              x(metrics.chipInset + metrics.chipGlyph / 2),
              place.center.dy,
            ),
            size: metrics.chipGlyph,
            color: color,
          ),
          _look.text(
            _prompt.said,
            metrics.said.copyWith(color: color),
            at: Offset(
              x(1.5 * metrics.chipInset + metrics.chipGlyph),
              place.center.dy - _look.lineHeight(metrics.said) / 2,
            ),
            align: _look.mirrored ? OsdAlign.right : OsdAlign.left,
            width: _label,
          ),
        ],
      ),
    );
  }
}

/// A text on as many lines as it has.
typedef _Line = ({String text, TextStyle style, int lines});

/// What the pointer hits on a card between its answers.
const osdCard = 'card';

/// The card of the next episode in the corner at the end of the seek bar, where
/// the chip that skips stands too: where it is, and how much of it is drawn there
/// ([NextCardForm]). While it is about to start by itself, "Play now" fills from
/// the start of its line, and is full when it does.
///
/// mpv's screen shows no stills, so it is always the card without a picture.
final class UpNextLayout {
  /// [bars]: whether the controls are up, or the seek bar alone. [left] is how
  /// many seconds are left, or null while nothing counts.
  UpNextLayout(
    this._look,
    this._prompt,
    this._l10n, {
    required bool bars,
    required int? left,
  }) : _bars = bars,
       _left = left,
       _form = NextCardForm(
         OsdLetters(_look),
         _look.metrics,
         _prompt,
         _l10n,
         pictures: false,
       );

  final OsdLook _look;
  final UpNextPrompt _prompt;
  final AppLocalizations _l10n;
  final bool _bars;
  final int? _left;
  final NextCardForm _form;

  PlayerMetrics get _metrics => _look.metrics;
  double get _inset => _metrics.nextInset;

  /// How wide the inside is.
  double get _room => _form.width - 2 * _inset;

  /// What it says, one below the other: when it starts, its name, and which one it
  /// is. One can't scroll here, so in a low window it says only what is whole.
  late final List<_Line> _words = () {
    final room = _form.most - 3 * _inset - _answersHeight;
    final count = _line(
      _prompt.countText(_l10n, _left),
      _metrics.nextCount,
      NextCardForm.countLines,
    );
    final name = _look.own(_prompt.title);
    _Line title(int lines) => _line(name, _metrics.nextTitle, lines);
    return [
      [
        count,
        title(_form.says.titleLines),
        if (_prompt.facts case final facts? when _form.says.facts)
          _line(facts, _metrics.small, 1),
      ],
      [count, title(1)],
      [count],
      [title(1)],
    ].firstWhere((words) => _highOf(words) <= room + 0.01, orElse: () => []);
  }();

  _Line _line(String text, TextStyle style, int most) => (
    text: text,
    style: style,
    lines: _look.fit(text, style, room: _room, maxLines: most).lines,
  );

  double _highOf(List<_Line> words) => words.fold(
    -_metrics.nextLine,
    (height, line) =>
        height + _metrics.nextLine + line.lines * _look.lineHeight(line.style),
  );

  double get _answersHeight {
    final rows = _form.says.answersBeside ? 1 : _prompt.answers.length;
    return rows * _metrics.nextAnswer + (rows - 1) * _metrics.nextBetween;
  }

  /// How far its answers, and its words, are from its lower and its upper edge.
  /// The answers are whole in the lowest window too.
  double get _space => _words.isEmpty
      ? ((_form.most - _answersHeight) / 2).clamp(_inset / 2, _inset)
      : _inset;

  /// Where it stands, in dp.
  late final Rect place = NextCardForm.placeOf(
    Size(
      _form.width,
      2 * _space +
          _answersHeight +
          (_words.isEmpty ? 0 : _highOf(_words) + _inset),
    ),
    _metrics,
    bottom: _metrics.askBottom(bars: _bars),
    direction: _look.direction,
  );

  OsdScene scene(OsdTouch touch) {
    // A window that small has no room for it.
    if (place.isEmpty || _room <= 0) return const OsdScene([]);
    final inside = EdgeInsets.symmetric(
      horizontal: _inset,
      vertical: _space,
    ).deflateRect(place);
    return OsdScene([
      _look.box(
        place,
        id: osdCard,
        fill: _metrics.nextCard,
        radius: _metrics.nextRadius,
      ),
      // A click right below it does nothing. It would be the seek bar's.
      if (_metrics.missBelow(place) case final below when below > 0)
        _look.target(
          osdCard,
          Rect.fromLTWH(place.left, place.bottom, place.width, below),
        ),
      ..._drawWords(inside),
      ..._drawAnswers(inside, touch),
    ]);
  }

  List<OsdPart> _drawWords(Rect inside) {
    final x = _look.mirrored ? inside.right : inside.left;
    final parts = <OsdPart>[];
    var top = inside.top;
    for (final (:text, :style, :lines) in _words) {
      parts.add(
        _look.text(
          text,
          style,
          at: Offset(x, top),
          align: _look.mirrored ? OsdAlign.right : OsdAlign.left,
          width: _room,
          maxLines: lines,
        ),
      );
      top += lines * _look.lineHeight(style) + _metrics.nextLine;
    }
    return parts;
  }

  List<OsdPart> _drawAnswers(Rect inside, OsdTouch touch) {
    final height = _metrics.nextAnswer;
    final gap = _metrics.nextBetween;
    final top = inside.bottom - _answersHeight;
    final answers = _prompt.answers;
    if (!_form.says.answersBeside) {
      return [
        for (final (index, answer) in answers.indexed)
          ..._answer(
            answer,
            Rect.fromLTWH(
              inside.left,
              top + index * (height + gap),
              _room,
              height,
            ),
            touch,
          ),
      ];
    }
    // Each gets of the room what it needs of it.
    final needed = _form.answers.fold(0.0, (sum, width) => sum + width);
    final part = (_room - gap * (answers.length - 1)) / needed;
    var from = 0.0;
    final parts = <OsdPart>[];
    for (final (index, answer) in answers.indexed) {
      final width = _form.answers[index] * part;
      parts.addAll(
        _answer(
          answer,
          Rect.fromLTWH(
            _look.mirrored ? inside.right - from - width : inside.left + from,
            top,
            width,
            height,
          ),
          touch,
        ),
      );
      from += width + gap;
    }
    return parts;
  }

  /// In a TV's layout only the one with the focus is white, and the other is dark.
  List<OsdPart> _answer(PlayerStop answer, Rect place, OsdTouch touch) {
    final metrics = _metrics;
    final id = answer.name;
    final plays = answer == PlayerStop.playNext;
    final isLit = _isLit(_look, touch, id);
    final isLight = isLit || (plays && metrics.device != DeviceClass.tv);
    final full = !isLight
        ? plays
              ? metrics.nextGoneQuiet
              : metrics.nextQuiet
        : isLit && touch.pressed == id
        ? metrics.colors.whitePressed
        : metrics.nextGone;
    final ink = isLight ? metrics.focusGlyph : metrics.icon;
    final style = metrics.nextLabel.copyWith(color: ink);
    final before = plays
        ? metrics.nextAnswerGlyph + metrics.nextAnswerGap
        : 0.0;
    final label = _prompt.label(answer, _l10n);
    final width = _look
        .fit(
          label,
          style,
          room: math.max(0, place.width - 2 * metrics.nextAnswerInset - before),
        )
        .width;
    // Both together stand in the middle.
    final from = (place.width - before - width) / 2;
    double x(double from) =>
        _look.mirrored ? place.right - from : place.left + from;
    final face = _look.rect(place);
    // What one presses reaches out over what is drawn of it, and no further than
    // to the middle between two answers.
    final reach = math.max(0.0, (metrics.button - metrics.nextAnswer) / 2);
    return pressable(
      _look,
      id,
      target: EdgeInsets.symmetric(
        vertical: math.min(reach, metrics.nextBetween / 2),
      ).inflateRect(place),
      face: face,
      radius: face.height / 2,
      ink: ink,
      touch: touch,
      content: [
        ..._timedGround(
          _look,
          place,
          share: switch (_left) {
            final left? when plays => 1 - left / UpNextPrompt.seconds,
            _ => 1,
          },
          light: full,
          dark: isLight ? metrics.nextToCome : metrics.nextQuiet,
        ),
        if (plays)
          _look.icon(
            NfIcons.play,
            center: Offset(
              x(from + metrics.nextAnswerGlyph / 2),
              place.center.dy,
            ),
            size: metrics.nextAnswerGlyph,
            color: ink,
          ),
        _look.text(
          label,
          style,
          at: Offset(
            x(from + before),
            place.center.dy - _look.lineHeight(style) / 2,
          ),
          align: _look.mirrored ? OsdAlign.right : OsdAlign.left,
          width: width,
        ),
      ],
    );
  }
}

/// The buttons under what stands there once the film has ended.
List<PillButton> _answersOf(
  EndedPrompt prompt,
  OsdLook look,
  AppLocalizations l10n,
) => [
  for (final answer in prompt.answers)
    PillButton(
      look,
      id: answer.name,
      label: prompt.label(answer, l10n),
      icon: switch (answer) {
        PlayerStop.playNext => Icons.skip_next_outlined,
        PlayerStop.startAgain => Icons.replay_outlined,
        _ => NfIcons.close,
      },
      filled: answer == prompt.answers.first,
      size: PillSize.l,
    ),
];

/// What is over the last picture once the film has ended and nothing follows by
/// itself.
OsdScene endedScene(
  OsdLook look,
  EndedPrompt prompt, {
  required OsdTouch touch,
  required AppLocalizations l10n,
}) {
  final metrics = look.metrics;
  final screen = metrics.window;
  final middle = screen.width / 2;
  final inset = metrics.cardInset;
  final room = screen.width - 2 * metrics.side;
  final above = metrics.smallOverPicture.copyWith(
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
  );
  final said = metrics.endedTitle;
  final buttons = _answersOf(prompt, look, l10n);

  // The answers on as many lines as they need, each in the middle.
  final lines = <List<PillButton>>[];
  double widthOfLine(List<PillButton> line) =>
      line.fold(-inset, (sum, button) => sum + button.width + inset);
  for (final button in buttons) {
    if (lines.isNotEmpty && widthOfLine([...lines.last, button]) <= room) {
      lines.last.add(button);
    } else {
      lines.add([button]);
    }
  }

  // One can't scroll here, so the answers are what always shows, and the words
  // have what those leave: first the series goes, then a line at a time.
  final buttonHeight = buttons.first.height;
  final answersHeight = lines.length * (buttonHeight + inset) - inset;
  final forWords = screen.height - answersHeight - 3.5 * inset;
  final lineHeight = look.lineHeight(said);
  final series = switch (prompt.above) {
    final series? when look.lineHeight(above) + lineHeight <= forWords =>
      series,
    _ => null,
  };
  final aboveHeight = series == null ? 0.0 : look.lineHeight(above);
  final most = ((forWords - aboveHeight) ~/ lineHeight).clamp(0, 3);
  final saidHeight = most == 0
      ? 0.0
      : look.fit(prompt.said, said, room: room, maxLines: most).lines *
            lineHeight;
  final height =
      aboveHeight + inset / 2 + saidHeight + 2 * inset + answersHeight;
  var top = math.min(
    (screen.height - height) / 2,
    screen.height - inset - height,
  );
  final parts = <OsdPart>[
    look.box(Offset.zero & screen, id: osdCard, fill: metrics.page),
  ];
  if (series != null) {
    parts.add(
      look.text(
        look.own(nfCaps(series)),
        above,
        at: Offset(middle, top),
        align: OsdAlign.center,
        width: room,
      ),
    );
    top += aboveHeight;
  }
  top += inset / 2;
  if (most > 0) {
    parts.add(
      look.text(
        prompt.said,
        said,
        at: Offset(middle, top),
        align: OsdAlign.center,
        width: room,
        maxLines: most,
      ),
    );
  }
  top += saidHeight + 2 * inset;
  for (final line in lines) {
    final width = widthOfLine(line);
    var from = (screen.width - width) / 2;
    for (final button in line) {
      // One alone on its line can still be wider than there is room.
      final own = math.min(button.width, room);
      final left = look.mirrored ? screen.width - from - own : from;
      parts.addAll(
        button.draw(Rect.fromLTWH(left, top, own, buttonHeight), touch),
      );
      from += own + inset;
    }
    top += buttonHeight + inset;
  }
  return OsdScene(parts);
}
