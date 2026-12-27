/// The rows of what lies over a film: a name, one quiet line under it, and a sign
/// at the end. The options panel's rows, its links and those of the page that
/// opens a film all look like this.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfColors,
        NfIcons,
        NfInteractionState,
        NfOwnWay,
        NfSpinner,
        NfSpinnerSize,
        NfTokens,
        NfType,
        tvPx;

import '../l10n/own_direction.dart';
import '../sources/quiet_line.dart';
import 'label_width.dart' show shownStyleOf;
import 'scaled_line_height.dart';

/// Their sizes and their type. All lengths are dp; those of a TV hold for a screen
/// 960 dp wide.
class QuietRowLook {
  QuietRowLook(this.tokens) : television = tokens.device == DeviceClass.tv;

  final NfTokens tokens;
  final bool television;

  NfColors get colors => tokens.colors;

  /// The room between two rows.
  double get gap => 2;

  EdgeInsetsDirectional get padding =>
      const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8);

  /// How high a row is at the least.
  double get least => television ? tvPx(84) : tokens.sizes.touchTarget;

  /// The sign at the end, and the room before it.
  double get mark => 20;
  double get beforeMark => 12;

  /// What points to a page.
  double get pointer => 18;

  double get underTitle => 2;

  /// The green dot ahead of the line, and the room after it.
  double get dot => 6;
  double get afterDot => 7;

  /// The name.
  late final TextStyle title = tokens.typography.body.copyWith(
    fontSize: television ? tvPx(29) : 15,
    height: television ? 18 / 14.5 : 20 / 15,
    fontWeight: FontWeight.w600,
  );

  /// The line under it, and a value at the end.
  late final TextStyle detail = tokens.typography.label.copyWith(
    fontSize: 13,
    height: television ? 17 / 13 : 18 / 13,
    fontWeight: FontWeight.w500,
  );

  late final RoundedRectangleBorder shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(tokens.radii.card)),
  );

  /// How many lines a text has that has [most] at the normal text size.
  int linesFor(TextScaler scaler, int most) =>
      linesAt(scaler, tokens.typography, most: most);

  /// How many lines a [name] may have that has [most] at the normal size. The parts
  /// of a file's name ([nameInParts]) don't fill a line to its end, the less so the
  /// larger the letters are, so with large text it takes as many more.
  int linesOfName(TextScaler scaler, String name, int most) =>
      nameLinesAt(scaler, tokens.typography, name, most: most);

  /// How many lines [line] has. Its facts are short and don't fill a line to the
  /// end, so with large text it takes one more than its letters alone would need.
  int linesOf(TextScaler scaler, QuietLine line) =>
      linesFor(scaler, line.most) + (tokens.typography.isLarge(scaler) ? 1 : 0);

  /// How a row's words are written: [isOn] for the one that holds now,
  /// [isSetBack] for one that can't be used, [isLit] under a pointer or a
  /// keyboard's focus, and [onWhite] with a TV's.
  QuietInks inks({
    bool isOn = false,
    bool isSetBack = false,
    bool isLit = false,
    bool onWhite = false,
  }) => QuietInks._of(
    colors,
    isOn: isOn,
    isSetBack: isSetBack,
    isLit: isLit,
    onWhite: onWhite,
  );
}

/// The colours of a row.
@immutable
final class QuietInks {
  const QuietInks._({
    required this.ground,
    required this.title,
    required this.strong,
    required this.quiet,
    required this.bad,
    required this.good,
  });

  /// One that can't be used is set back by its inks: a see-through row would be a
  /// layer of its own on every frame of the film under it.
  factory QuietInks._of(
    NfColors colors, {
    required bool isOn,
    required bool isSetBack,
    required bool isLit,
    required bool onWhite,
  }) => onWhite
      ? QuietInks._(
          ground: colors.text1,
          title: isSetBack ? colors.onWhite2 : colors.onWhite1,
          strong: isSetBack ? colors.onWhite2 : colors.onWhite1,
          quiet: colors.onWhite2,
          bad: colors.dangerOnWhite,
          good: _goodOnWhite,
        )
      : QuietInks._(
          ground: isOn ? colors.surface4 : null,
          title: isSetBack ? colors.text2 : colors.text1,
          strong: isSetBack ? colors.text2 : colors.text1,
          // The darkest can be read on the panel's own ground alone.
          quiet: isSetBack && !isOn && !isLit ? colors.text3 : colors.text2,
          bad: colors.dangerText,
          good: colors.success,
        );

  /// The usual green has 1.7:1 on a TV's white, and this one 5.4:1.
  static const Color _goodOnWhite = Color(0xFF177245);

  /// What the row lies on. Null for the panel's own ground.
  final Color? ground;
  final Color title;

  /// What people choose by, in the line.
  final Color strong;
  final Color quiet;
  final Color bad;

  /// The dot.
  final Color good;

  Color of(QuietTone tone) => switch (tone) {
    QuietTone.quiet => quiet,
    QuietTone.strong => strong,
    QuietTone.bad => bad,
  };
}

/// [QuietLine.between], held to the fact before it: a second line begins with a
/// fact and not with the dot.
const String _between = '\u00A0· ';

/// [name] with more places where a line may end: after a dot or an underscore. The
/// name of a file has few others, and a narrow panel would part "WEB" in the middle.
/// "5.1", "1.25" and "H.264" stay in one piece.
String nameInParts(String name) =>
    name.replaceAllMapped(_joint, (joint) => '${joint[0]}\u200B');

/// [QuietRowLook.linesOfName], for who draws a row without its look.
int nameLinesAt(
  TextScaler scaler,
  NfType type,
  String name, {
  required int most,
}) =>
    linesAt(scaler, type, most: most) +
    (type.isLarge(scaler) && name.contains(_joint) ? most : 0);

final RegExp _joint = RegExp(
  r'(?<=[^\s._])(?:_|\.(?!26[45]|(?<=\d\.)\d{1,2}(?!\d)))(?=[^\s._])',
);

/// What stands at a row's end.
enum QuietRowEnd {
  nothing,

  /// The tick of the one that holds now.
  chosen,

  /// What turns while the row does something.
  busy,

  /// That a press opens a page.
  opens,
}

/// A row's face, for the `NfInteractive` round it, which says it to a screen
/// reader.
class QuietRowFace extends StatelessWidget {
  const QuietRowFace({
    super.key,
    required this.look,
    required this.state,
    required this.title,
    this.titleLines = 2,
    this.line,
    this.start,
    this.value,
    this.isOn = false,
    this.isSetBack = false,
    this.end = QuietRowEnd.nothing,
    this.endWidget,
  });

  final QuietRowLook look;
  final NfInteractionState state;
  final String title;

  /// How many lines the name has at the most, at the normal text size.
  final int titleLines;
  final QuietLine? line;

  /// What stands ahead of the words: a sign, or a picture.
  final Widget Function(BuildContext context, QuietInks inks)? start;

  /// What a row that opens a page is set to. It stands at the end, or under the
  /// name where the two have no room beside each other.
  final String? value;

  /// Whether it is the one that holds now.
  final bool isOn;

  /// Whether it can't be used.
  final bool isSetBack;
  final QuietRowEnd end;

  /// What stands there instead of [end]: a switch.
  final Widget? endWidget;

  @override
  Widget build(BuildContext context) {
    final onWhite = state.tvFocus;
    final inks = look.inks(
      isOn: isOn,
      isSetBack: isSetBack,
      isLit: state.quietInk(look.colors) != look.colors.text3,
      onWhite: onWhite,
    );
    final sign = endWidget ?? _sign(inks, onWhite: onWhite);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: onWhite ? state.tvFill(look.colors) : inks.ground,
        shape: look.shape,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: look.least),
        child: Padding(
          padding: look.padding,
          child: Row(
            children: [
              ?start?.call(context, inks),
              Expanded(child: _words(context, inks)),
              if (sign != null) ...[SizedBox(width: look.beforeMark), sign],
            ],
          ),
        ),
      ),
    );
  }

  Widget? _sign(QuietInks inks, {required bool onWhite}) => switch (end) {
    QuietRowEnd.nothing => null,
    QuietRowEnd.chosen => Icon(
      NfIcons.check,
      size: look.mark,
      color: inks.title,
    ),
    QuietRowEnd.busy => NfSpinner(
      size: NfSpinnerSize.s,
      color: inks.title,
      onWhite: onWhite,
    ),
    QuietRowEnd.opens => Icon(
      NfIcons.chevronForward,
      size: look.pointer,
      color: inks.quiet,
    ),
  };

  Widget _words(BuildContext context, QuietInks inks) {
    final scaler = MediaQuery.textScalerOf(context);
    final name = _own(
      context,
      nameInParts(title),
      look.title.copyWith(color: inks.title),
      lines: look.linesOfName(scaler, title, titleLines),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (value case final value?)
          // As wide as the row, or the value would stand right after the name.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: look.beforeMark,
              children: [
                name,
                _own(
                  context,
                  value,
                  look.detail.copyWith(color: inks.quiet),
                  lines: look.linesFor(scaler, 1),
                ),
              ],
            ),
          )
        else
          name,
        if (line case final line? when !line.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: look.underTitle),
            child: QuietLineText(line, look: look, inks: inks),
          ),
      ],
    );
  }

  /// A name can be in another script than the page, so it is read, and stands, in
  /// its own direction.
  static Widget _own(
    BuildContext context,
    String text,
    TextStyle style, {
    required int lines,
  }) {
    final shown = inOwnDirection(context, text);
    final way = NfOwnWay.of(context, shown);
    return Text(
      shown,
      textDirection: way.textDirection,
      textAlign: way.textAlign,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  /// How high the face is, [width] wide, for a list that has to know it before it
  /// has built its rows. [atEnd] is how wide what stands at the end is.
  static double heightOf(
    BuildContext context,
    QuietRowLook look, {
    required double width,
    required String title,
    int titleLines = 2,
    QuietLine? line,
    double atEnd = 0,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final room = math.max(
      0.0,
      width -
          look.padding.horizontal -
          (atEnd == 0 ? 0 : look.beforeMark + atEnd),
    );
    double high(TextSpan text, TextStyle style, int lines, [double less = 0]) {
      final painter = TextPainter(
        text: TextSpan(children: [text], style: shownStyleOf(context, style)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        locale: Localizations.maybeLocaleOf(context),
        maxLines: lines,
        ellipsis: '…',
      )..layout(maxWidth: math.max(0, room - less));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    return math.max(
      look.least,
      look.padding.vertical +
          high(
            TextSpan(text: nameInParts(title)),
            look.title,
            look.linesOfName(scaler, title, titleLines),
          ) +
          (line == null || line.isEmpty
              ? 0
              : look.underTitle +
                    high(
                      QuietLineText._spanOf(context, line),
                      look.detail,
                      look.linesOf(scaler, line),
                      line.isGood ? look.dot + look.afterDot : 0,
                    )),
    );
  }
}

/// A [QuietLine] in the colours of its row: the dot, and the facts after it, cut at
/// the end where there is no room for all.
class QuietLineText extends StatelessWidget {
  const QuietLineText(
    this.line, {
    super.key,
    required this.look,
    required this.inks,
  });

  final QuietLine line;
  final QuietRowLook look;
  final QuietInks inks;

  /// The facts of [line], with a dot between two. Its colours are those of [inks];
  /// without them it is for its size alone.
  static TextSpan _spanOf(
    BuildContext context,
    QuietLine line, [
    QuietInks? inks,
  ]) => TextSpan(
    children: [
      for (final (index, QuietPart(:text, :tone)) in line.parts.indexed) ...[
        if (index > 0) const TextSpan(text: _between),
        TextSpan(
          // Each is read in its own direction, and they follow each other in
          // the page's.
          text: inOwnDirection(context, text),
          style: tone == QuietTone.quiet
              ? null
              : TextStyle(
                  color: inks?.of(tone),
                  fontWeight: tone == QuietTone.strong ? FontWeight.w600 : null,
                ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = look.detail.copyWith(color: inks.quiet);
    final facts = Text.rich(
      _spanOf(context, line, inks),
      maxLines: look.linesOf(scaler, line),
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (!line.isGood) return facts;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Beside the first line, also where there are two, and never higher than
        // that: a row with a dot is as high as one without.
        SizedBox(
          height:
              (scaler.scale(style.fontSize!) * style.height! +
                      precisionErrorTolerance)
                  .floorToDouble(),
          child: Center(
            child: SizedBox.square(
              dimension: look.dot,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: inks.good,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: look.afterDot),
        Flexible(child: facts),
      ],
    );
  }
}
