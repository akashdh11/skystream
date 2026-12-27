import 'dart:async' show Timer, scheduleMicrotask;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, KeyUpEvent;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfChip,
        NfContext,
        NfForm,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfSlider,
        isActivationKey,
        showNfDialog,
        showNfPopover;

import '../../../../l10n/generated/app_localizations.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart' show tvLookScale;
import '../view_models/value_dial.dart';
import 'player_look.dart';

/// Opens the dial for the speed or the volume, and is over when it has gone.
///
/// It is a dialog on a phone and a TV. On a tablet and a desktop it stands over
/// [anchor], the button that opened it, and leaves the film as it is: one sees
/// what one sets. [context] is below the player's `PlayerLook`.
///
/// It works at once, so there is nothing to confirm: [set] hears one value at a
/// time, the newest. [dial] is the value in force and what can be chosen, and the
/// dial follows it, whoever changes the value. When it says null, because the
/// engine can't do it any more, the dial closes.
Future<void> showValueDial(
  BuildContext context, {
  required ValueListenable<ValueDial?> dial,
  required Future<void> Function(int value) set,
  Rect? anchor,
  ValueChanged<BuildContext>? onOpened,
}) {
  final now = dial.value;
  if (now == null) return Future.value();
  final tokens = context.nf;
  final metrics = DialMetrics.of(tokens.device);
  // Over the app, whose layout isn't the player's in "Full screen mode".
  Widget build(BuildContext context) {
    onOpened?.call(context);
    return PlayerLook(
      device: tokens.device,
      child: ValueDialView(key: PlayerKeys.sliderDialog, dial: dial, set: set),
    );
  }

  if (metrics.isPopover) {
    final gap = tokens.spacing.s8;
    return showNfPopover<void>(
      context,
      title: now.title,
      width: metrics.width,
      anchor: anchor == null
          ? null
          : Rect.fromLTRB(
              anchor.left,
              anchor.top - gap,
              anchor.right,
              anchor.bottom + gap,
            ),
      builder: build,
    );
  }
  // "Full screen mode" on a computer has it as large as the TV that it is drawn
  // for, as all of the player there. The dialog stands in the app's window, whose
  // size [context] doesn't know: it is below what is drawn larger.
  final scale = tvLookScale(
    MediaQuery.sizeOf(Navigator.of(context).context),
    device: tokens.device,
    platform: defaultTargetPlatform,
  );
  final inset = tokens.spacing.s16;
  final width = metrics.width - 2 * inset;
  return showNfDialog<void>(
    context,
    width: metrics.width * scale,
    padding: EdgeInsets.all(inset * scale),
    builder: scale == 1
        ? build
        : (context) => SizedBox(
            width: width * scale,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              child: SizedBox(width: width, child: build(context)),
            ),
          ),
  );
}

/// What the dial holds: its title, the value in large figures, a slider between
/// − and +, and the values that are worth one press.
///
/// For a TV the slider is only to look at: a remote takes − and +, which go on
/// for as long as they are held, and the presets.
class ValueDialView extends StatefulWidget {
  const ValueDialView({super.key, required this.dial, required this.set});

  final ValueListenable<ValueDial?> dial;
  final Future<void> Function(int value) set;

  @override
  State<ValueDialView> createState() => _ValueDialViewState();
}

class _ValueDialViewState extends State<ValueDialView> {
  late final DialControl _control = DialControl(
    dial: widget.dial,
    set: widget.set,
  )..addListener(_changed);

  final FocusNode _less = FocusNode(debugLabel: 'dial.less');
  final FocusNode _more = FocusNode(debugLabel: 'dial.more');

  /// Whether − or + set the value last. A screen reader is told it then: the
  /// slider says its own value, and a button only that it was pressed.
  bool _stepped = false;

  @override
  void initState() {
    super.initState();
    // A button at its end is off only while it has the focus.
    _less.addListener(_changed);
    _more.addListener(_changed);
  }

  @override
  void dispose() {
    _control.dispose();
    _less.dispose();
    _more.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (!_control.usable) NfForm.close(context);
    setState(() {});
  }

  bool _step(int direction) {
    _stepped = true;
    return _control.step(direction);
  }

  void _set(int value) {
    _stepped = false;
    _control.set(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final dial = _control.dial!;
    final metrics = DialMetrics.of(tokens.device);
    final tv = tokens.device == DeviceClass.tv;
    final gap = SizedBox(height: tokens.spacing.s12);

    Widget button(String part, IconData icon, String name, int direction) {
      final node = direction > 0 ? _more : _less;
      final ended = direction > 0 ? dial.atEnd : dial.atStart;
      return _Held(
        onStep: () => _step(direction),
        builder: (press) => NfIconButton(
          icon: icon,
          tooltip: name,
          style: NfIconButtonStyle.tonal,
          focusNode: node,
          autofocus: tv && direction == dial.firstStep,
          stopId: 'dial.$part',
          // Held to its end it mustn't lose the focus under the thumb.
          off: ended && node.hasFocus,
          onPressed: ended ? null : press,
        ),
      );
    }

    final slider = NfSlider(
      value: dial.value,
      min: dial.min,
      max: dial.max,
      step: ValueDial.step,
      label: dial.title,
      describe: dial.textOf,
      onChanged: _set,
      stopId: tv ? null : 'dial.slider',
    );

    return FocusGroup(
      id: 'dial',
      kind: FocusGroupKind.panel,
      child: Padding(
        padding: metrics.isPopover
            ? EdgeInsets.all(tokens.spacing.s12)
            : EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Title(dial.title, isPopover: metrics.isPopover),
            Semantics(
              liveRegion: _stepped,
              child: Text(
                dial.textOf(dial.value),
                key: const ValueKey('dial.shown'),
                textAlign: TextAlign.center,
                style: tokens.typography.display.copyWith(
                  color: dial.warns ? tokens.colors.skip : tokens.colors.text1,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            gap,
            Row(
              children: [
                button('less', NfIcons.dash, l10n.decrease, -1),
                SizedBox(width: tokens.spacing.s8),
                Expanded(child: tv ? ExcludeFocus(child: slider) : slider),
                SizedBox(width: tokens.spacing.s8),
                button('more', NfIcons.add, l10n.increase, 1),
              ],
            ),
            gap,
            FocusGroup(
              id: 'dial.presets',
              kind: FocusGroupKind.grid,
              // Else Down from + would come to the one under it, the loudest.
              entry: FocusEntry.first,
              entryStopId: switch (dial.nearest) {
                final preset? => _Presets.stopOf(preset),
                null => null,
              },
              child: _Presets(dial: dial, onSet: _set),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is set, and × where the dial stands in the middle of the picture.
class _Title extends StatelessWidget {
  const _Title(this.text, {required this.isPopover});

  final String text;
  final bool isPopover;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final title = Text(
      text,
      style: tokens.typography.titleM.copyWith(color: tokens.colors.text1),
    );
    // A popover is named by its route already.
    if (isPopover) return ExcludeSemantics(child: title);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            namesRoute: true,
            container: true,
            header: true,
            headingLevel: 1,
            child: title,
          ),
        ),
        SizedBox(width: tokens.spacing.s8),
        NfIconButton(
          icon: NfIcons.close,
          tooltip: AppLocalizations.of(context)!.close,
          stopId: 'dial.close',
          onPressed: () => NfForm.close(context),
        ),
      ],
    );
  }
}

/// The presets, in columns of one width.
class _Presets extends StatelessWidget {
  const _Presets({required this.dial, required this.onSet});

  final ValueDial dial;
  final ValueChanged<int> onSet;

  static String stopOf(int preset) => 'dial.preset.$preset';

  /// What the widest preset needs when it is the chosen one.
  double _widest(BuildContext context) {
    final tokens = context.nf;
    final style = tokens.typography.label.copyWith(fontWeight: FontWeight.w600);
    var widest = 0.0;
    for (final preset in dial.presets) {
      final painter = TextPainter(
        text: TextSpan(text: dial.textOf(preset), style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    final check = tokens.device == DeviceClass.tv
        ? tokens.sizes.check + tokens.sizes.chipGap
        : 0;
    return widest + check + 2 * NfChip.stretchedPadding;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final metrics = DialMetrics.of(tokens.device);
    final chosen = dial.chosen;
    // Half of the gap between two pills is on each side of a place.
    final half = tokens.spacing.s4 / 2 + 1;
    final each = math.max(metrics.press, _widest(context) + 2 * half);
    final touch = metrics.press > metrics.presetHeight;
    return LayoutBuilder(
      builder: (context, box) {
        final rows = dial.rows(width: box.maxWidth, each: each);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, row) in rows.indexed) ...[
              // A finger's rows have their gap inside what is pressed.
              if (index > 0 && !touch) SizedBox(height: tokens.spacing.s8),
              Row(
                children: [
                  for (var at = 0; at < rows.first.length; at++)
                    Expanded(
                      child: at < row.length
                          ? Padding(
                              padding: EdgeInsets.symmetric(horizontal: half),
                              child: NfChip(
                                label: dial.textOf(row[at]),
                                selected: row[at] == chosen,
                                stretched: true,
                                stopId: stopOf(row[at]),
                                onSelected: (_) => onSet(row[at]),
                              ),
                            )
                          : const SizedBox(),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A button that takes a step as it is pressed, and goes on taking them for as
/// long as it is held, by a finger, a mouse or a key.
class _Held extends StatefulWidget {
  const _Held({required this.onStep, required this.builder});

  /// Takes a step, and says whether there was one to take.
  final bool Function() onStep;

  /// Builds the button around what it has to call when it is pressed.
  final Widget Function(VoidCallback press) builder;

  @override
  State<_Held> createState() => _HeldState();
}

class _HeldState extends State<_Held> {
  Timer? _next;
  int _taken = 0;

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  void _begin() {
    _taken = 0;
    _wait();
  }

  void _wait() => _next = Timer(ValueDial.untilNext(_taken), () {
    if (!widget.onStep()) return _end();
    _taken++;
    _wait();
  });

  void _end() {
    _next?.cancel();
    _next = null;
  }

  /// A finger that has held the button lets go of it in a tap, which is no step
  /// more.
  void _press() {
    if (_taken == 0) widget.onStep();
  }

  void _lifted() {
    _end();
    // The tap comes with this same event, and the next press may come from a
    // screen reader, which puts no finger down.
    scheduleMicrotask(() => _taken = 0);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!isActivationKey(event.logicalKey)) return KeyEventResult.ignored;
    switch (event) {
      case KeyDownEvent():
        // The step for the press itself is the button's own.
        _end();
        _begin();
      case KeyUpEvent():
        _end();
        _taken = 0;
      // The steps of a held key are this one's, whatever repeats it has. One
      // that was down before the button had the focus takes none.
      case KeyRepeatEvent():
        return KeyEventResult.handled;
      default:
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _key,
    onFocusChange: (focused) {
      if (!focused) _end();
    },
    child: Listener(
      onPointerDown: (event) {
        if (event.buttons & kPrimaryButton == 0) return;
        _end();
        _begin();
      },
      onPointerMove: (event) {
        final box = context.findRenderObject();
        if (box is RenderBox && !box.size.contains(event.localPosition)) _end();
      },
      onPointerUp: (_) => _lifted(),
      onPointerCancel: (_) => _lifted(),
      child: HeldButtonName(child: widget.builder(_press)),
    ),
  );
}
