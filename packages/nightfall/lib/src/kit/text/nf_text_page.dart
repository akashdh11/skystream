import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show clampDouble, immutable;
import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerDownEvent;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        KeyUpEvent,
        LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../focus/focus_stop.dart' show FocusStop;
import '../../focus/reader_focus.dart' show readerFocusOf;
import '../../semantics/list_count.dart' show kNoListCount;
import '../../input/input_modality.dart' show InputModality;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../theme/nf_fonts.dart' show NfFonts;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../feedback/nf_scroll_thumb.dart' show NfScrollThumb;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;

/// What a part of a long text is, which gives it its colour. The colour never
/// says it alone: the text has the word too.
enum NfTextTone {
  /// Text like the rest.
  plain,

  /// The name of what follows, such as a day of a log. A screen reader hears it
  /// as a heading.
  heading,

  /// A warning.
  warning,

  /// An error.
  error,
}

/// One part of the text on an [NfTextPage]: a paragraph of a licence, an entry
/// of a log.
@immutable
class NfTextPart {
  /// A part that says [text].
  const NfTextPart(
    this.text, {
    this.tone = NfTextTone.plain,
    this.indent = 0,
    this.divided = false,
  }) : assert(indent >= 0, 'a part is never set out');

  /// What it says, in one line or in many.
  final String text;

  /// What it is.
  final NfTextTone tone;

  /// How many steps it is set in from the left.
  final int indent;

  /// Whether a line parts it from what comes before, where another text begins.
  final bool divided;
}

/// The most characters that are laid out as one paragraph. A longer part is
/// drawn as several, one under the other, so that no single one costs a frame.
const int _most = 2000;

/// How many lines an arrow key moves the text.
const int _step = 3;

/// A long text to read, in a box that it scrolls in: the log, a licence
/// (plan 6F, R3).
///
/// It is a lazy list of its [parts], of which it builds those in sight, so a log
/// of thousands of entries opens at once. A part wraps, at any text size, and is
/// never cut off.
///
/// The text goes from left to right in every language: licences and logs are
/// written so. [mono] sets it in the device's own font with letters of one
/// width, for a log.
///
/// ## Keys
///
/// The box is one focus stop, with a white edge while it shows focus. ↑ and ↓
/// move the text three lines, and held they go on. Page Up, Page Down, Space,
/// Home and End do on a keyboard what they do everywhere. At its end the text
/// stays. At its top ↑ stays too on a TV, where nothing stands over it, and
/// elsewhere leaves for what does. The box takes no other key: Back and ← leave
/// it, and OK does nothing.
///
/// ## A screen reader
///
/// It hears the box by its [label] and then the text part by part.
///
/// The box fills the room it is given. While the text loads, or if it can't, its
/// owner shows something else in its place.
class NfTextPage extends StatefulWidget {
  /// A box with [parts] in it.
  const NfTextPage({
    super.key,
    required this.parts,
    required this.label,
    this.mono = false,
    this.focusNode,
    this.autofocus = false,
    this.stopId,
    this.order,
  });

  /// The text, part by part. Another list is another text, so a page that is
  /// built again passes the same one.
  final List<NfTextPart> parts;

  /// What the text is, for a screen reader ("Logs"). It is a parameter because
  /// the kit holds no strings.
  final String label;

  /// Whether all letters are as wide.
  final bool mono;

  /// The focus node of the box. Null gives it one of its own.
  final FocusNode? focusNode;

  /// Whether the box takes focus when it first builds.
  final bool autofocus;

  /// The id of the box's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its rows lazily.
  final int? order;

  @override
  State<NfTextPage> createState() => _NfTextPageState();
}

/// A paragraph as it is laid out: a part, or a piece of a long one.
typedef _Piece = ({NfTextPart part, String text, bool first});

class _NfTextPageState extends State<NfTextPage> {
  final ScrollController _scroll = ScrollController();

  late List<_Piece> _pieces = _cut(widget.parts);

  FocusNode? _own;

  /// Where a glide that is under way ends, so that the next press goes on from
  /// there and none is lost.
  double? _goal;

  FocusNode get _node =>
      widget.focusNode ?? (_own ??= FocusNode(debugLabel: 'NfTextPage'));

  @override
  void didUpdateWidget(NfTextPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.parts, widget.parts)) _pieces = _cut(widget.parts);
  }

  @override
  void dispose() {
    _own?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  static List<_Piece> _cut(List<NfTextPart> parts) => [
    for (final part in parts)
      if (part.text.length <= _most)
        (part: part, text: part.text, first: true)
      else
        for (final (index, text) in _piecesOf(part.text).indexed)
          (part: part, text: text, first: index == 0),
  ];

  /// The style of the text: 12 on a line of 18 on a phone and a tablet, 13 on
  /// 20 on a desktop and 11 on 16 on a TV, a step over the board's 10, because
  /// this is text to read.
  TextStyle _style(NfTokens tokens) {
    final (size, line) = switch (tokens.device) {
      DeviceClass.phone || DeviceClass.tablet => (12.0, 18.0),
      DeviceClass.desktop => (13.0, 20.0),
      DeviceClass.tv => (tvPx(22), tvPx(32)),
    };
    final style = tokens.typography.body.copyWith(
      color: tokens.colors.text2,
      fontSize: size,
      height: line / size,
    );
    return widget.mono
        ? style.copyWith(
            fontFamily: NfFonts.monospace.first,
            fontFamilyFallback: NfFonts.monospace.sublist(1),
          )
        : style;
  }

  KeyEventResult _keyed(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent ||
        !node.hasPrimaryFocus ||
        !_scroll.hasClients ||
        shortcutModifierHeld()) {
      return KeyEventResult.ignored;
    }
    final at = _scroll.position;
    final tokens = context.nf;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      _style(tokens),
    );
    final page = at.viewportDimension - line;
    final key = event.logicalKey;
    final by = switch (key) {
      LogicalKeyboardKey.arrowUp => -_step * line,
      LogicalKeyboardKey.arrowDown => _step * line,
      LogicalKeyboardKey.pageUp => -page,
      LogicalKeyboardKey.pageDown => page,
      LogicalKeyboardKey.space =>
        HardwareKeyboard.instance.isShiftPressed ? -page : page,
      LogicalKeyboardKey.home => double.negativeInfinity,
      LogicalKeyboardKey.end => double.infinity,
      _ => null,
    };
    if (by == null) return KeyEventResult.ignored;
    final from = _goal ?? at.pixels;
    final to = clampDouble(from + by, at.minScrollExtent, at.maxScrollExtent);
    if (to == from) {
      return key == LogicalKeyboardKey.arrowUp &&
              event is KeyDownEvent &&
              tokens.device != DeviceClass.tv
          ? KeyEventResult.ignored
          : KeyEventResult.handled;
    }
    if (by == double.infinity) {
      _jumpToEnd(_mostJumps);
    } else if (by.isInfinite) {
      _jump(to);
    } else if (event is KeyRepeatEvent || NfMotion.reduced(context)) {
      _jump(to);
    } else {
      _glide(to, tokens);
    }
    return KeyEventResult.handled;
  }

  /// Goes to the very end. The list guesses its length by the parts it has seen,
  /// so where longer ones come later the end moves on as it gets there: it goes
  /// after it, a frame each time, [left] times at the most.
  void _jumpToEnd(int left) {
    if (!mounted || !_scroll.hasClients) return;
    final at = _scroll.position;
    if (at.pixels == at.maxScrollExtent) return;
    _jump(at.maxScrollExtent);
    if (left > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd(left - 1));
    }
  }

  /// As many frames as [_jumpToEnd] may take. The guess gets better with each.
  static const int _mostJumps = 20;

  void _jump(double to) {
    _goal = null;
    _scroll.jumpTo(to);
  }

  void _glide(double to, NfTokens tokens) {
    _goal = to;
    unawaited(
      _scroll
          .animateTo(
            to,
            duration: tokens.motion.standard,
            curve: tokens.motion.standardCurve,
          )
          .whenComplete(() {
            if (_goal == to) _goal = null;
          }),
    );
  }

  /// A click in the text gives it the keys, as in a browser. It shows no focus:
  /// a pointer's press never does.
  void _pressed(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse) _node.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final style = _style(tokens);
    final tv = tokens.device == DeviceClass.tv;
    final radius = BorderRadius.all(Radius.circular(tokens.radii.card));
    // At its sides a line keeps clear of the thumb and of the white edge.
    final side = tv ? tvPx(28) : 14.0;
    final pad = tv ? tvPx(24) : 12.0;
    final apart = tokens.spacing.s8;
    Widget result = DecoratedBox(
      key: const ValueKey<String>('nf.surface'),
      decoration: BoxDecoration(
        color: tokens.colors.surface2,
        border: Border.all(
          color: tokens.colors.hairline,
          width: tokens.sizes.hairline,
        ),
        borderRadius: radius,
      ),
      child: NfScrollThumb(
        controller: _scroll,
        room: side,
        child: ListView.builder(
          controller: _scroll,
          primary: false,
          padding: EdgeInsets.symmetric(horizontal: side, vertical: pad),
          itemCount: _pieces.length,
          semanticChildCount: kNoListCount,
          addAutomaticKeepAlives: false,
          itemBuilder: (context, index) => _paragraph(
            tokens,
            style,
            _pieces[index],
            apart: index == 0 ? 0 : apart,
          ),
        ),
      ),
    );
    result = Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onKeyEvent: _keyed,
      child: Listener(
        onPointerDown: _pressed,
        child: ListenableBuilder(
          listenable: _node,
          builder: (context, box) => NfFocusRing(
            visible: _node.hasFocus && InputModality.of(context).focusVisible,
            placement: NfRingPlacement.inset,
            shape: RoundedRectangleBorder(borderRadius: radius),
            child: box!,
          ),
          child: result,
        ),
      ),
    );
    if (widget.stopId case final id?) {
      result = FocusStop(
        id: id,
        focusNode: _node,
        order: widget.order,
        child: result,
      );
    }
    return Semantics(
      container: true,
      label: widget.label,
      onDidGainAccessibilityFocus: readerFocusOf(context, _node),
      child: result,
    );
  }

  Widget _paragraph(
    NfTokens tokens,
    TextStyle style,
    _Piece piece, {
    required double apart,
  }) {
    final (:part, :text, :first) = piece;
    final colors = tokens.colors;
    Widget result = Text(
      // The break that a piece was cut at would be an empty line at its end.
      text.endsWith('\n') ? text.substring(0, text.length - 1) : text,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.start,
      style: switch (part.tone) {
        NfTextTone.plain => style,
        NfTextTone.heading => tokens.typography.label.copyWith(
          color: colors.text1,
        ),
        NfTextTone.warning => style.copyWith(color: colors.skip),
        NfTextTone.error => style.copyWith(color: colors.dangerText),
      },
    );
    if (part.tone == NfTextTone.heading) {
      result = Semantics(
        container: true,
        // Twice over, as a caption of rows (NfRowCaption).
        header: true,
        headingLevel: 2,
        child: result,
      );
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: part.indent * tokens.spacing.s16,
          top: first ? apart : 0,
        ),
        child: first && part.divided && apart > 0
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: apart),
                    child: ColoredBox(
                      color: colors.hairline,
                      child: SizedBox(height: tokens.sizes.hairline),
                    ),
                  ),
                  result,
                ],
              )
            : result,
      ),
    );
  }
}

/// [text] in pieces of 2,000 characters at the most, which together are [text]
/// again: cut after a line, else after a word, and only in a word longer than
/// half of that between two of its letters.
List<String> _piecesOf(String text) {
  final pieces = <String>[];
  var from = 0;
  while (text.length - from > _most) {
    final to = _cutIn(text, from);
    pieces.add(text.substring(from, to));
    from = to;
  }
  return pieces..add(text.substring(from));
}

/// Where the piece of [text] that begins at [from] ends.
int _cutIn(String text, int from) {
  final most = from + _most;
  final least = from + _most ~/ 2;
  for (final unit in const [0x0A, 0x20]) {
    for (var at = most; at > least; at--) {
      if (text.codeUnitAt(at - 1) == unit) return at;
    }
  }
  // Never within what is one letter to a person: an accent, an emoji of several.
  final letter = CharacterRange.at(text, most).stringBeforeLength;
  return letter > least ? letter : most;
}
