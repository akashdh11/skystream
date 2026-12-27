import 'dart:async' show Timer, scheduleMicrotask;
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton, kTouchSlop;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfAdjustable,
        NfIconButton,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfRowDress,
        NfStepperRow,
        NfSwitch;

import '../../../../../common/widgets/held_list.dart' show HeldHandles;
import '../../../../../common/widgets/quiet_row.dart';
import '../../../../../common/widgets/scaled_line_height.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../view_models/player_panel_model.dart';
import '../player_look.dart' show HeldButtonName;

/// Told that [row] is to go a [step].
typedef PanelStepped<V extends Object> = void Function(
  PanelStepper<V> row,
  PanelStep step, {
  required bool held,
});

/// What the options panel is drawn with: its rows as all that lies over a film has
/// them ([QuietRowLook]), and what stands between them.
final class PanelRowLook extends QuietRowLook {
  PanelRowLook(super.tokens, this.l10n);

  final AppLocalizations l10n;

  /// The room over a section that isn't the first.
  double get overSection => 16;
  double get underNote => 8;
  double get roundBlank => 24;

  /// The heading of a section, in line with the names of the rows.
  late final TextStyle caption = detail.copyWith(
    fontWeight: FontWeight.w600,
    color: colors.text2,
  );
  double get underCaption => 6;

  /// The box of a sign ahead of the words, for what does something, and the room
  /// after it.
  double get markBox => mark;
  double get afterMark => 14;

  /// The same for the rows of the kit that stand here.
  late final NfRowDress dress = NfRowDress(
    title: title,
    line: detail,
    padding: padding,
    least: least,
    lineGap: underTitle,
    radius: tokens.radii.card,
  );
}

/// A [PanelOption]: all of it is one thing to press.
class PanelOptionTile extends StatelessWidget {
  const PanelOptionTile(this.row, this.look, this.handles, {super.key});

  final PanelOption<Object> row;
  final PanelRowLook look;
  final HeldHandles handles;

  @override
  Widget build(BuildContext context) => NfInteractive(
    kind: NfInteractionKind.row,
    shape: look.shape,
    stopId: handles.stopId,
    focusNode: handles.node,
    autofocus: handles.autofocus,
    onTap: row.does == null ? null : handles.onPress,
    off: row.does == null,
    selected: row.toggled == null ? row.chosen : null,
    toggled: row.toggled,
    semanticLabel: [
      row.title,
      // That a switch is on or off is told of it already.
      if (row.toggled == null) ?row.line,
      for (final tag in row.tags) tag.text,
      if (row.busy) look.l10n.loading,
    ].join(', '),
    builder: (context, state) => ExcludeSemantics(child: _face(state)),
  );

  Widget _face(NfInteractionState state) {
    final icon = row.icon;
    return QuietRowFace(
      look: look,
      state: state,
      title: row.title,
      line: row.quiet,
      value: row.value,
      start: icon == null
          ? null
          : (context, inks) => Padding(
              padding: EdgeInsetsDirectional.only(end: look.afterMark),
              child: Icon(icon, size: look.mark, color: inks.quiet),
            ),
      isOn: row.chosen ?? false,
      isSetBack: row.does == null,
      end: row.busy
          ? QuietRowEnd.busy
          : row.chosen ?? false
          ? QuietRowEnd.chosen
          : row.opens
          ? QuietRowEnd.opens
          : QuietRowEnd.nothing,
      endWidget: switch (row.toggled) {
        final isOn? => NfSwitch(isOn, onWhite: state.tvFocus),
        null => null,
      },
    );
  }
}

/// What a tab or a page says between its rows: a [text] behind an [icon], in line
/// with them.
class PanelWords extends StatelessWidget {
  const PanelWords(
    this.text,
    this.look, {
    super.key,
    this.icon,
    this.isBad = false,
  });

  final String text;
  final PanelRowLook look;
  final IconData? icon;

  /// Whether it says that something went wrong.
  final bool isBad;

  @override
  Widget build(BuildContext context) => Padding(
    padding: look.padding,
    child: Semantics(
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null)
            Padding(
              padding: EdgeInsetsDirectional.only(end: look.afterMark),
              child: Icon(
                icon,
                size: look.mark,
                color: isBad ? look.colors.dangerText : look.colors.text2,
              ),
            ),
          Expanded(
            child: Text(
              text,
              style: look.detail.copyWith(color: look.colors.text2),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A row of the kit in the list's place. It has a node of its own, and the list
/// asks [node] whether the row has the focus.
class _KitRow extends StatelessWidget {
  const _KitRow({required this.node, required this.child});

  final FocusNode node;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: node,
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    child: child,
  );
}

/// A [PanelStepper]: the kit's row on a TV, and a row with buttons elsewhere.
class PanelStepperTile<V extends Object> extends StatelessWidget {
  const PanelStepperTile(
    this.row,
    this.look,
    this.handles, {
    super.key,
    required this.onStep,
  });

  final PanelStepper<V> row;
  final PanelRowLook look;
  final HeldHandles handles;
  final PanelStepped<V> onStep;

  @override
  Widget build(BuildContext context) => look.television
      ? _KitRow(
          node: handles.node,
          child: NfStepperRow(
            title: row.title,
            line: row.line,
            value: row.value,
            expected: row.widest,
            increased: row.more,
            decreased: row.less,
            atStart: row.less == null,
            atEnd: row.more == null,
            onStep: (direction, {required held}) => onStep(
              row,
              direction > 0 ? PanelStep.more : PanelStep.less,
              held: held,
            ),
            onOpen: row.does == null ? null : handles.onPress,
            dress: look.dress,
            stopId: handles.stopId,
          ),
        )
      : _ButtonStepper<V>(row, look, handles, onStep: onStep);
}

/// The row off a TV: its name, then the way back, less, the value and more.
///
/// For a keyboard and a screen reader it is one thing that goes up and down, and
/// the buttons are for a finger and a mouse. They keep going while they are held.
class _ButtonStepper<V extends Object> extends StatefulWidget {
  const _ButtonStepper(
    this.row,
    this.look,
    this.handles, {
    required this.onStep,
  });

  final PanelStepper<V> row;
  final PanelRowLook look;
  final HeldHandles handles;
  final PanelStepped<V> onStep;

  @override
  State<_ButtonStepper<V>> createState() => _ButtonStepperState<V>();
}

class _ButtonStepperState<V extends Object> extends State<_ButtonStepper<V>> {
  /// As the system waits with a held key, and then goes on.
  static const Duration _wait = Duration(milliseconds: 400);
  static const Duration _again = Duration(milliseconds: 100);

  Timer? _held;
  Offset? _from;

  /// How wide each text is that the value has been or can be, measured once.
  final Map<String, double> _widths = {};

  /// Whether a text can be read in a room so wide, looked up once.
  final Map<(String, double), bool> _whole = {};

  /// Whether the press that ends now has made its steps.
  bool _spent = false;

  @override
  void dispose() {
    _held?.cancel();
    super.dispose();
  }

  // The text size or the language, by which the texts are measured.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measureAnew();
  }

  @override
  void didUpdateWidget(_ButtonStepper<V> old) {
    super.didUpdateWidget(old);
    if (old.look.tokens != widget.look.tokens) _measureAnew();
  }

  void _measureAnew() {
    _widths.clear();
    _whole.clear();
  }

  void _down(PanelStep step, PointerDownEvent event) {
    if (event.buttons != kPrimaryButton) return;
    _held?.cancel();
    _spent = false;
    _from = event.position;
    _held = Timer(_wait, () {
      _spent = true;
      _hold(step);
    });
  }

  /// One step, and the next one if the button is still held by then.
  void _hold(PanelStep step) {
    _held = Timer(_again, () => _hold(step));
    if (!_can(step)) return _end();
    widget.onStep(widget.row, step, held: true);
  }

  void _moved(PointerMoveEvent event) {
    // It scrolls the list, or pulls the panel.
    if (_held == null) return;
    if ((event.position - _from!).distance > kTouchSlop) _end();
  }

  void _end() {
    _held?.cancel();
    _held = null;
  }

  /// The tap that ends a hold comes with this event, if the button is still on.
  /// The next one is a press of its own, also a screen reader's, which has no
  /// finger before it.
  void _up() {
    _end();
    scheduleMicrotask(() => _spent = false);
  }

  bool _can(PanelStep step) => switch (step) {
    PanelStep.less => widget.row.less != null,
    PanelStep.more => widget.row.more != null,
    PanelStep.reset => widget.row.canReset,
  };

  /// A wheel takes the row away from the focus. An arrow brings it back then,
  /// and does no more: here, or in the list where that only keeps the row. Null
  /// where the row shows, and the arrow is the value's.
  KeyEventResult? _bringBack() {
    final row = context.findRenderObject();
    final view = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (row is! RenderBox || view is! RenderBox) return null;
    final place = row.getTransformTo(view);
    // Kept, and put nowhere.
    if (place.determinant() == 0) return KeyEventResult.ignored;
    final at = MatrixUtils.transformRect(place, Offset.zero & row.size);
    if (at.overlaps(Offset.zero & view.size)) return null;
    FocusEngine.of(context)
        .focusStop(FocusMemory.routeKeyOf(context), widget.handles.stopId);
    return KeyEventResult.handled;
  }

  /// The arrow that went down here.
  LogicalKeyboardKey? _arrow;

  KeyEventResult _keyed(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance;
    final ltr = Directionality.of(context) == TextDirection.ltr;
    final step = switch (key) {
      LogicalKeyboardKey.arrowRight => ltr ? PanelStep.more : PanelStep.less,
      LogicalKeyboardKey.arrowLeft => ltr ? PanelStep.less : PanelStep.more,
      _ => null,
    };
    if (step == null ||
        event is KeyUpEvent ||
        keys.isAltPressed ||
        keys.isControlPressed ||
        keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (_bringBack() case final result?) return result;
    final held = event is KeyRepeatEvent;
    if (!held) _arrow = key;
    // One that is held since before the focus came here has done its work.
    if (key == _arrow && _can(step)) {
      widget.onStep(widget.row, step, held: held);
    }
    // Used at an end too: an arrow never leaves the row.
    return KeyEventResult.handled;
  }

  void _tap(PanelStep step) {
    if (_spent) {
      _spent = false;
    } else {
      widget.onStep(widget.row, step, held: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ButtonStepper(:row, :look, :handles) = widget;
    final NfAdjustable adjustable = (
      value: row.value,
      increased: row.more,
      decreased: row.less,
      onIncrease: row.more == null
          ? null
          : () => widget.onStep(row, PanelStep.more, held: false),
      onDecrease: row.less == null
          ? null
          : () => widget.onStep(row, PanelStep.less, held: false),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _keyed,
      child: Stack(
        children: [
          Positioned.fill(
            child: NfInteractive(
              kind: NfInteractionKind.row,
              shape: look.shape,
              stopId: handles.stopId,
              focusNode: handles.node,
              autofocus: handles.autofocus,
              onTap: row.does == null ? null : handles.onPress,
              adjustable: adjustable,
              semanticLabel: [row.title, ?row.line].join(', '),
              builder: (context, state) => const SizedBox.expand(),
            ),
          ),
          // Over it and not in it: a row takes every press on it itself.
          LayoutBuilder(builder: (context, box) => _face(box.maxWidth)),
        ],
      ),
    );
  }

  /// The buttons have the row's end to themselves: their signs stand further in.
  double get _start => widget.look.padding.start;

  Widget _face(double width) {
    final _ButtonStepper(:row, :look) = widget;
    final PanelRowLook(:colors, :l10n) = look;
    final line = row.line;
    final slot = _slotIn(width);
    return Padding(
      padding: EdgeInsetsDirectional.only(start: _start),
      child: Row(
        children: [
          Expanded(
            child: _words(
              Padding(
                padding: EdgeInsets.symmetric(
                  vertical: look.padding.vertical / 2,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: look.underTitle,
                  children: [
                    Text(
                      row.title,
                      maxLines: _lines,
                      overflow: TextOverflow.ellipsis,
                      style: look.title.copyWith(color: colors.text1),
                    ),
                    if (slot == null)
                      _value(
                        AlignmentDirectional.topStart,
                        look.detail.copyWith(
                          color: colors.text1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (line != null)
                      Text(
                        line,
                        maxLines: _lines,
                        overflow: TextOverflow.ellipsis,
                        style: look.detail.copyWith(color: colors.text2),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Its room is there without it, so that − stays under the finger.
          Visibility(
            visible: row.canReset,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: _button(PanelStep.reset, NfIcons.reset, l10n.resetToDefault),
          ),
          _button(PanelStep.less, NfIcons.dash, l10n.stepperDecrease),
          if (slot != null)
            _words(
              SizedBox(
                width: slot,
                child: Center(
                  child: _value(AlignmentDirectional.topCenter, _valueStyle),
                ),
              ),
            ),
          _button(PanelStep.more, NfIcons.add, l10n.stepperIncrease),
        ],
      ),
    );
  }

  /// The row says them itself, and is what a press on them is for.
  static Widget _words(Widget words) =>
      IgnorePointer(child: ExcludeSemantics(child: words));

  TextStyle get _valueStyle => widget.look.title.copyWith(
    color: widget.look.colors.text1,
    fontWeight: FontWeight.w600,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// The room between − and + that most values fit in, so that the buttons of
  /// the rows stand under each other.
  static const double _slot = 72;

  /// How many lines the title has, and the line under it.
  static const int _lines = 2;

  /// The room for the value between − and + in a row [width] wide: at least
  /// [_slot], and never more than it leaves the title. Null for a longer one, the
  /// name of an encoding say, and where the words beside it would be cut, as with
  /// large text: it stands under the title, whatever the value is now, so that a
  /// step never moves the buttons.
  double? _slotIn(double width) {
    var widest = 0.0;
    for (final text in [widget.row.value, ...widget.row.widest]) {
      widest = math.max(widest, _widths[text] ??= _widthOf(text));
    }
    final buttons =
        PanelStep.values.length * widget.look.tokens.sizes.touchTarget;
    final room = width - _start - buttons;
    final most = room / 2;
    if (widest > most) return null;
    final slot = math.min(
      most,
      math.max(
        widest.ceilToDouble(),
        scaledWidth(MediaQuery.textScalerOf(context), _slot, _valueStyle),
      ),
    );
    final _ButtonStepper(:row, :look) = widget;
    final whole =
        _isWhole(row.title, look.title, room - slot) &&
        (row.line == null || _isWhole(row.line!, look.detail, room - slot));
    return whole ? slot : null;
  }

  double _widthOf(String text) =>
      _measured(text, _valueStyle, (painter) => (painter..layout()).width);

  /// Whether [text] fits in [room] with its [_lines] and no word broken.
  bool _isWhole(String text, TextStyle style, double room) =>
      _whole[(text, room)] ??= _measured(text, style, (painter) {
        painter
          ..maxLines = _lines
          ..layout(maxWidth: room);
        return !painter.didExceedMaxLines && painter.minIntrinsicWidth <= room;
      });

  /// What [read] finds of [text] as this row draws it in [style].
  T _measured<T>(
    String text,
    TextStyle style,
    T Function(TextPainter painter) read,
  ) {
    var drawn = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      drawn = drawn.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: drawn),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final found = read(painter);
    painter.dispose();
    return found;
  }

  /// The value, in the room of the largest there can be.
  Widget _value(AlignmentDirectional at, TextStyle style) {
    // A number has its sign first, also in a script that runs the other way.
    Widget shown(String text) => Text(
      text,
      textDirection: TextDirection.ltr,
      textAlign: Directionality.of(context) == TextDirection.rtl
          ? TextAlign.right
          : TextAlign.left,
      style: style,
    );
    return Stack(
      alignment: at,
      children: [
        for (final text in widget.row.widest)
          Visibility.maintain(visible: false, child: shown(text)),
        shown(widget.row.value),
      ],
    );
  }

  Widget _button(PanelStep step, IconData icon, String name) {
    final button = NfIconButton(
      icon: icon,
      tooltip: name,
      onPressed: _can(step) ? () => _tap(step) : null,
    );
    if (step == PanelStep.reset) return ExcludeFocus(child: button);
    return Listener(
      onPointerDown: (down) => _down(step, down),
      onPointerMove: _moved,
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      // The arrows do the same, and Tab goes from row to row.
      child: ExcludeFocus(child: HeldButtonName(child: button)),
    );
  }
}
