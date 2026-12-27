import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfFace,
        NfFaceLook,
        showNfFullScreen;
import 'package:sky_data/sky_data.dart'
    show PinAnswer, PinNeeded, PinRight, PinWait, PinWrong, kPinLength;
import 'package:skystream/common/widgets/window_page.dart' show WindowPage;
import 'package:skystream/features/profiles/presentation/pin_pad.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Looks at a PIN that somebody typed.
typedef PinCheck = Future<PinAnswer> Function(String pin);

const String _forgotId = 'pin.forgot';

/// Asks for the PIN of the profile with the picture [look], under [title], until
/// [check] says that it is right: completes with true then, and with false when
/// somebody goes back.
///
/// [onForgotten] is behind "Forgot PIN?". It answers whether the profile is
/// gone, and with it the question.
Future<bool> askForPin(
  BuildContext context, {
  required NfFaceLook look,
  required String title,
  required PinCheck check,
  required Future<bool> Function(BuildContext context) onForgotten,
}) async =>
    await showNfFullScreen<bool>(
      context,
      builder: (_) => _AskForPin(
        look: look,
        title: title,
        check: check,
        onForgotten: onForgotten,
      ),
    ) ??
    false;

/// Lets somebody choose a new PIN for the profile with the picture [look], and
/// type it twice. Completes with it, or with null when they go back.
Future<String?> chooseNewPin(
  BuildContext context, {
  required NfFaceLook look,
}) => showNfFullScreen<String>(context, builder: (_) => _ChoosePin(look: look));

/// What is typed of a PIN. A digit goes on from what is typed by now, and not from
/// what was drawn last: a fast hand has two of them in one frame.
mixin _TypesPin<T extends StatefulWidget> on State<T> {
  String _typed = '';

  /// Whether nothing can be typed for now.
  bool get _isOff => false;

  /// Takes what is typed once it is a whole PIN.
  void _onWhole(String pin);

  void _digit(String digit) {
    if (_isOff || _typed.length >= kPinLength) return;
    setState(() => _typed += digit);
    if (_typed.length == kPinLength) _onWhole(_typed);
  }

  void _delete() {
    if (_isOff || _typed.isEmpty || _typed.length >= kPinLength) return;
    setState(() => _typed = _typed.substring(0, _typed.length - 1));
  }
}

class _AskForPin extends StatefulWidget {
  const _AskForPin({
    required this.look,
    required this.title,
    required this.check,
    required this.onForgotten,
  });

  final NfFaceLook look;
  final String title;
  final PinCheck check;
  final Future<bool> Function(BuildContext context) onForgotten;

  @override
  State<_AskForPin> createState() => _AskForPinState();
}

class _AskForPinState extends State<_AskForPin> with _TypesPin {
  bool _isLooking = false;
  PinAnswer? _answer;
  bool _hasFailed = false;

  /// Whether what the line says is new, and to be said by a screen reader. The
  /// seconds of a wait are not.
  bool _isNews = true;

  /// When [_answer] came. By the clock, which goes on while the device sleeps.
  /// Set forward, it only lets somebody ask too early: the store has the say.
  DateTime _answeredAt = clock.now();
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Duration get _left {
    final answer = _answer;
    if (answer is! PinWait) return Duration.zero;
    final passed = clock.now().difference(_answeredAt);
    if (passed.isNegative) return answer.left;
    return passed < answer.left ? answer.left - passed : Duration.zero;
  }

  @override
  bool get _isOff => _isLooking || _left > Duration.zero;

  @override
  void _onWhole(String pin) => unawaited(_tried(pin));

  Future<void> _tried(String pin) async {
    setState(() => _isLooking = true);
    PinAnswer? answer;
    try {
      answer = await widget.check(pin);
    } on Object {
      // The database couldn't be read, say. Nothing of it is written down here.
    }
    if (!mounted) return;
    if (answer is PinRight) return WindowPage.close(context, true);
    setState(() {
      _typed = '';
      _isLooking = false;
      _answer = answer;
      _hasFailed = answer == null;
      _isNews = true;
      _answeredAt = clock.now();
    });
    _count();
  }

  /// Draws the wait anew as each of its seconds ends.
  void _count() {
    _tick?.cancel();
    final left = _left;
    if (left == Duration.zero) return;
    final part = left.inMilliseconds % Duration.millisecondsPerSecond;
    _tick = Timer(
      Duration(milliseconds: part == 0 ? Duration.millisecondsPerSecond : part),
      () => setState(() {
        _isNews = false;
        _count();
      }),
    );
  }

  Future<void> _forgot() async {
    try {
      if (!await widget.onForgotten(context) || !mounted) return;
      WindowPage.close(context, false);
    } on Object {
      if (!mounted) return;
      setState(() {
        _answer = null;
        _hasFailed = true;
        _isNews = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final left = _left;
    return _PinBody(
      look: widget.look,
      title: widget.title,
      line: switch (_answer) {
        _ when left > Duration.zero => l10n.profilePinWait(_timeOf(left)),
        null when _hasFailed => l10n.generalError,
        PinWrong(:final triesLeft) => l10n.profilePinWrong(triesLeft),
        PinWait() || PinNeeded() || PinRight() || null => null,
      },
      isFault: true,
      saysLine: _isNews,
      typed: _typed,
      isOff: _isOff,
      onDigit: _digit,
      onDelete: _delete,
      under: NfButton(
        label: l10n.profilePinForgot,
        style: NfButtonStyle.text,
        stopId: _forgotId,
        onPressed: _isLooking ? null : () => unawaited(_forgot()),
        focusableWhenOff: true,
      ),
    );
  }

  /// [time] in minutes and seconds, a part of a second as a whole one.
  static String _timeOf(Duration time) {
    final seconds = (time.inMilliseconds / 1000).ceil();
    return '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';
  }
}

class _ChoosePin extends StatefulWidget {
  const _ChoosePin({required this.look});

  final NfFaceLook look;

  @override
  State<_ChoosePin> createState() => _ChoosePinState();
}

class _ChoosePinState extends State<_ChoosePin> with _TypesPin {
  /// The PIN as it was typed the first time, while it is to be typed again.
  String? _first;
  bool _differed = false;

  @override
  void _onWhole(String pin) {
    if (_first == pin) return WindowPage.close(context, pin);
    setState(() {
      _typed = '';
      _differed = _first != null;
      _first = _first == null ? pin : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _PinBody(
      look: widget.look,
      title: _first == null ? l10n.profilePinChoose : l10n.profilePinAgain,
      line: _differed ? l10n.profilePinDiffers : l10n.profilePinNote,
      isFault: _differed,
      saysTitle: _first != null,
      typed: _typed,
      onDigit: _digit,
      onDelete: _delete,
    );
  }
}

/// What both pages are: a face, what is asked for, the dots, and the keys. In a
/// low window the keys stand beside the rest.
class _PinBody extends StatelessWidget {
  const _PinBody({
    required this.look,
    required this.title,
    required this.line,
    required this.isFault,
    this.saysTitle = false,
    this.saysLine = true,
    required this.typed,
    this.isOff = false,
    required this.onDigit,
    required this.onDelete,
    this.under,
  });

  final NfFaceLook look;
  final String title;

  /// What stands under the dots, or null for nothing.
  final String? line;

  /// Whether [line] says that something went wrong.
  final bool isFault;

  /// Whether a screen reader says the title, or the line, as it changes.
  final bool saysTitle;
  final bool saysLine;

  final String typed;
  final bool isOff;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final Widget? under;

  static const double _largestKey = 76;
  static const double _smallestKey = 52;
  static const double _face = 88;

  /// About how high the face, the title, the dots and the line are.
  static const double _headHeight = 232;

  /// How wide each half is in a low window.
  static const double _half = 320;

  static final Map<LogicalKeyboardKey, String> _digits = {
    for (final (i, key) in const [
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ].indexed)
      key: '$i',
    for (final (i, key) in const [
      LogicalKeyboardKey.numpad0,
      LogicalKeyboardKey.numpad1,
      LogicalKeyboardKey.numpad2,
      LogicalKeyboardKey.numpad3,
      LogicalKeyboardKey.numpad4,
      LogicalKeyboardKey.numpad5,
      LogicalKeyboardKey.numpad6,
      LogicalKeyboardKey.numpad7,
      LogicalKeyboardKey.numpad8,
      LogicalKeyboardKey.numpad9,
    ].indexed)
      key: '$i',
  };

  /// A keyboard's digits, and those that some remotes have.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      onDelete();
      return KeyEventResult.handled;
    }
    final character = event.character;
    final digit =
        _digits[event.logicalKey] ??
        // A French keyboard has its digits over the shift key.
        (character != null && RegExp(r'^[0-9]$').hasMatch(character)
            ? character
            : null);
    if (digit == null) return KeyEventResult.ignored;
    onDigit(digit);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: WindowPage(
        group: 'pin',
        child: LayoutBuilder(
          builder: (context, box) {
            final insets = WindowPage.insetsOf(context);
            final height = box.maxHeight - insets.vertical;
            final gaps = PinPad.heightOf(context, 0);
            // A TV is low for both, and its edges may be cut off.
            final isLow =
                (tokens.device == DeviceClass.tv ||
                    height < _headHeight + gaps + 4 * _smallestKey) &&
                box.maxWidth - insets.horizontal >= 2 * _half;
            final side =
                ((height - gaps - (isLow ? 0 : _headHeight + spacing.s48)) / 4)
                    .clamp(_smallestKey, _largestKey);
            final pad = PinPad(
              side: side,
              isOff: isOff,
              onDigit: onDigit,
              onDelete: onDelete,
              // What stands beside the keys is no part of their grid.
              onEdge: isLow
                  ? (direction) =>
                        direction == TraversalDirection.left &&
                        FocusEngine.of(
                          context,
                        ).focusStop(FocusMemory.routeKeyOf(context), _forgotId)
                  : null,
            );
            final head = _head(context);
            return SingleChildScrollView(
              padding: insets,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, height)),
                child: Center(
                  child: isLow
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          // As the keys do, whose left side leads to the head.
                          textDirection: TextDirection.ltr,
                          children: [
                            SizedBox(width: _half, child: head),
                            SizedBox(
                              width: _half,
                              child: Center(child: pad),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: spacing.s32,
                          children: [head, pad],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _head(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final type = tokens.typography;
    final under = this.under;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfFace(look, size: _face),
        SizedBox(height: spacing.s16),
        Semantics(
          container: true,
          header: true,
          headingLevel: 1,
          liveRegion: saysTitle,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: type.titleM.copyWith(color: tokens.colors.text1),
          ),
        ),
        SizedBox(height: spacing.s24),
        PinDots(typed.length),
        SizedBox(height: spacing.s12),
        // Its line is always there, so that nothing moves as it fills.
        Semantics(
          liveRegion: saysLine,
          child: Text(
            line ?? '',
            textAlign: TextAlign.center,
            style: type.label.copyWith(
              color: isFault ? tokens.colors.dangerText : tokens.colors.text2,
            ),
          ),
        ),
        if (under != null) ...[
          // Elsewhere the button's own box keeps it apart.
          if (tokens.device == DeviceClass.tv) SizedBox(height: spacing.s16),
          under,
        ],
      ],
    );
  }
}
