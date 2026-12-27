import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kPrecisePointerPanSlop;
import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show NfChip, NfIcons, NfTokens;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show OsdKey, OsdKeyPhase;

import '../../../../l10n/generated/app_localizations.dart';
import '../view_models/player_dial.dart';
import '../view_models/player_metrics.dart' show DeviceClass;
import '../view_models/player_panel_model.dart' show filmKeysInPanel;
import '../view_models/player_shortcuts.dart' show KeyMods, KeyPhase, PlayerKey;
import '../view_models/value_dial.dart';
import 'osd_host.dart';
import 'osd_keys.dart';
import 'osd_look.dart';
import 'osd_parts.dart';
import 'overlay_words.dart';
import 'panel/panel_pen.dart';
import 'tip_scene.dart' show tipScene;

/// The dial for the speed or the volume on mpv's screen: what `showValueDial`
/// opens in the app's own window, over the button on a desktop and in the middle
/// on a TV.
///
/// - The mouse presses − and +, holds them, drags the thumb or presses a preset.
/// - ← and → step the value while the slider has the focus, and go from one to
///   the next elsewhere. ↑ and ↓ go between the buttons and the presets. OK held
///   on − or + goes on. On a TV the slider is only to look at.
/// - Esc and a click beside it close it.
/// - The keys that play the film stay the film's ([filmKeysInPanel]).
final class OsdDial extends ChangeNotifier implements OsdView {
  OsdDial({required this._l10n, required this._onFilmKey});

  final AppLocalizations Function() _l10n;
  final void Function(PlayerKey key, KeyPhase phase, KeyMods mods) _onFilmKey;

  Completer<void>? _closed;
  bool get isOpen => _closed != null;

  late DialControl _control;
  late bool _isTv;
  Rect? Function(OsdLook look)? _anchor;

  /// Opens [dial], and ends as it closes. [anchor] says where its button is, if
  /// there is one. [byKey]: what has the focus shows it.
  Future<void> open(
    PlayerDial dial, {
    required DeviceClass device,
    required Rect? Function(OsdLook look) anchor,
    bool byKey = false,
  }) {
    close();
    final now = dial.shown.value;
    if (now == null) return Future.value();
    _control = DialControl(dial: dial.shown, set: dial.set)
      ..addListener(_onValue);
    _isTv = device == DeviceClass.tv;
    _anchor = anchor;
    _beside = _isTv
        ? (now.firstStep > 0 ? _more : _less)
        : (now.atStart ? _slider : _less);
    _at = _beside;
    _isAtShown = byKey;
    _hovered = _pressed = _named = null;
    final closed = _closed = Completer();
    notifyListeners();
    return closed.future;
  }

  void close() {
    final closed = _closed;
    if (closed == null) return;
    _closed = null;
    _endHold();
    _nameSoon?.cancel();
    _grab = null;
    _frame = null;
    final control = _control..removeListener(_onValue);
    // It may be what has just told that there is nothing left to choose.
    scheduleMicrotask(control.dispose);
    closed.complete();
    if (!_isDisposed) notifyListeners();
  }

  ValueDial get _dial => _control.dial!;

  void _onValue() {
    if (!_control.usable) return close();
    // The preset it was at went with the range.
    if (_presetAt(_at) case final preset?
        when !_dial.presets.contains(preset)) {
      _at = _toSteps();
    }
    notifyListeners();
  }

  // The focus.

  static const _less = 'dial.less';
  static const _slider = 'dial.slider';
  static const _more = 'dial.more';
  static const _close = 'dial.close';
  static const _ground = 'dial.ground';
  static const _preset = 'dial.preset.';

  static int? _presetAt(String? id) => id != null && id.startsWith(_preset)
      ? int.parse(id.substring(_preset.length))
      : null;

  /// The part that has it.
  String _at = _more;

  /// The one of −, the slider and + that ↑ comes back to from the presets.
  String _beside = _more;

  /// Whether it shows: from a key that steers it until the mouse is used to press
  /// something.
  bool _isAtShown = false;

  @visibleForTesting
  String? get focus => _isAtShown && isOpen ? _at : null;

  /// For a screen reader: the name with the value, which is what the slider says
  /// too. Null while it is closed.
  OverlayWords? get spoken {
    if (!isOpen) return null;
    final l10n = _l10n();
    final dial = _dial;
    final name = l10n.playerNameAndState(dial.title, dial.textOf(dial.value));
    final at = focus;
    return (
      name: name,
      runs: true,
      isNamed: false,
      news: null,
      at: at,
      says: switch (_presetAt(at)) {
        final preset? => [
          dial.textOf(preset),
          if (preset == dial.chosen) l10n.selected,
        ].join(', '),
        null => at == _slider ? name : _nameOf(at),
      },
    );
  }

  /// − and + are none at their end.
  List<String> get _steps => [
    if (!_dial.atStart) _less,
    if (!_isTv) _slider,
    if (!_dial.atEnd) _more,
  ];

  String _toSteps() {
    final steps = _steps;
    return steps.contains(_beside) ? _beside : steps.first;
  }

  void _up() {
    if (_presetAt(_at) case final preset?) {
      _at = switch (_beyond(preset, -1)) {
        final over? => '$_preset$over',
        null => _toSteps(),
      };
    } else if (_isTv) {
      _toClose();
    }
  }

  void _down() {
    if (_at == _close) {
      _at = _toSteps();
    } else if (_presetAt(_at) case final preset?) {
      if (_beyond(preset, 1) case final under?) _at = '$_preset$under';
    } else if (_dial.nearest case final preset?) {
      _beside = _at;
      _at = '$_preset$preset';
    }
  }

  void _toClose() {
    if (_at != _close) _beside = _at;
    _at = _close;
  }

  /// The preset over or under [preset], or null beyond the last row.
  int? _beyond(int preset, int by) {
    final rows = _frame?.rows ?? [_dial.presets];
    final row = rows.indexWhere((row) => row.contains(preset));
    final to = row + by;
    if (row < 0 || to < 0 || to >= rows.length) return null;
    return rows[to][math.min(rows[row].indexOf(preset), rows[to].length - 1)];
  }

  /// Along the script, or against it.
  void _aside(int by) {
    if (_presetAt(_at) case final preset?) {
      final row = (_frame?.rows ?? [_dial.presets]).firstWhere(
        (row) => row.contains(preset),
      );
      final to = row.indexOf(preset) + by;
      if (to >= 0 && to < row.length) _at = '$_preset${row[to]}';
    } else if (_at != _close) {
      const all = [_less, _slider, _more];
      final steps = _steps;
      for (
        var to = all.indexOf(_at) + by;
        to >= 0 && to < all.length;
        to += by
      ) {
        if (steps.contains(all[to])) {
          _at = _beside = all[to];
          return;
        }
      }
    }
  }

  void _next(int by) {
    final stops = [
      if (_isTv) _close,
      for (final stop in const [_less, _slider, _more])
        if (stop == _at || _steps.contains(stop)) stop,
      for (final preset in _dial.presets) '$_preset$preset',
    ];
    _at = stops[(stops.indexOf(_at) + by) % stops.length];
    if (_steps.contains(_at)) _beside = _at;
  }

  // What the viewer does.

  void on(OsdEvent event) {
    if (!isOpen) return;
    switch (event) {
      case OsdKeyEvent(:final key):
        _onKey(key);
      case OsdEnter(:final id):
        _hovered = id;
        _name(id);
        notifyListeners();
      case OsdLeave():
        _hovered = null;
        _name(null);
        notifyListeners();
      case OsdPress(button: OsdButton.back):
        close();
      case OsdButtonEvent(button: OsdButton.left):
        _onLeft(event);
      case OsdClick(:final id, :final at):
        _onClick(id, at);
      // On what may be clicked again and again.
      case OsdDoubleClick(:final id, :final at):
        if (id != barrier) _onClick(id, at);
      case _:
        break;
    }
  }

  // The keys.

  /// The arrow that went down on the slider.
  PlayerKey? _arrow;

  void _onKey(OsdKey key) {
    final known = PlayerKey.mpv(key.name);
    if (known == null) return;
    final PlayerKey pressed = known.key;
    if (filmKeysInPanel.contains(pressed)) {
      return _onFilmKey(pressed, phaseOf(key), known.mods);
    }
    if (key.phase == OsdKeyPhase.up) {
      if (_pressed != null && _grab == null) {
        _pressed = null;
        _endHold();
        notifyListeners();
      }
      return;
    }
    final mods = known.mods;
    if (mods.control || mods.alt || mods.meta) return;
    final isFirst = key.phase == OsdKeyPhase.down;
    final wasShown = _isAtShown;
    switch (pressed) {
      case PlayerKey.escape:
        if (isFirst) close();
        return;
      case PlayerKey.ok || PlayerKey.space:
        if (!isFirst) return;
        if (wasShown) {
          _pressed = _at;
          _press(_at, byKey: true);
        }
      case PlayerKey.left || PlayerKey.right:
        if (isFirst) _arrow = null;
        final isOn = (pressed == PlayerKey.right) != _isMirrored;
        if (!wasShown) {
          break;
        } else if (_at != _slider) {
          _aside(isOn ? 1 : -1);
        } else if (isFirst || _arrow == pressed) {
          // One that is held since before the focus came here has done its work.
          _arrow = pressed;
          _control.step(isOn ? 1 : -1);
        }
      case PlayerKey.up when wasShown:
        _up();
      case PlayerKey.down when wasShown:
        _down();
      case PlayerKey.tab when wasShown:
        _next(mods.shift ? -1 : 1);
      // After the mouse the first of them only shows where the focus is.
      case PlayerKey.up || PlayerKey.down || PlayerKey.tab:
        break;
      case _:
        return;
    }
    if (!isOpen) return;
    _isAtShown = true;
    notifyListeners();
  }

  void _press(String id, {bool byKey = false}) {
    if (_presetAt(id) case final preset?) {
      _control.set(preset);
    } else if (id == _close) {
      close();
    } else if (_directionOf(id) case final direction?) {
      _control.step(direction);
      if (byKey) _hold(direction);
    }
  }

  static int? _directionOf(String? id) => switch (id) {
    _less => -1,
    _more => 1,
    _ => null,
  };

  // What − and + do while they are held.

  Timer? _again;
  int _taken = 0;

  void _hold(int direction) {
    _endHold();
    _taken = 0;
    void wait() => _again = Timer(ValueDial.untilNext(_taken), () {
      if (!_control.step(direction)) return;
      _taken++;
      if (isOpen) wait();
    });
    wait();
  }

  void _endHold() => _again?.cancel();

  // The mouse.

  String? _hovered;
  String? _pressed;

  /// What the left button went down on, while it is down.
  _Grab? _grab;

  void _onLeft(OsdButtonEvent event) {
    switch (event) {
      case OsdPress(:final id, :final at):
        _grab = _Grab(id, at, onThumb: id == _slider ? _besideThumb(at) : null);
        _pressed = id;
        _isAtShown = false;
        _name(null);
        // The keys go on from there.
        if (id != null && id != _ground && id != barrier) {
          _at = id;
          if (_steps.contains(id)) _beside = id;
        }
        if (_directionOf(id) case final direction?) _hold(direction);
      case OsdDrag(:final at):
        _onDrag(at);
      case OsdRelease() || OsdPressCancel():
        _endHold();
        _wasDragged = _grab?.isDragged ?? false;
        _grab = null;
        _pressed = null;
    }
    notifyListeners();
  }

  /// Whether the press that has just ended was more than a click.
  bool _wasDragged = false;

  void _onDrag(Offset at) {
    final grab = _grab;
    final frame = _frame;
    if (grab == null || frame == null) return;
    if (_directionOf(grab.id) != null) {
      // Off the button it ends.
      final place = grab.id == _less ? frame.less : frame.more;
      if (!place.contains(at / frame.scale)) _endHold();
      return;
    }
    if (grab.id != _slider) return;
    final far = kPrecisePointerPanSlop * frame.scale;
    if (!grab.isDragged && (at.dx - grab.from.dx).abs() <= far) return;
    grab.isDragged = true;
    _control.set(frame.valueAt(at.dx / frame.scale - (grab.onThumb ?? 0)));
  }

  /// How far from the thumb's middle [at] is, in dp, or null beside it.
  double? _besideThumb(Offset at) {
    final frame = _frame;
    if (frame == null) return null;
    final beside = at.dx / frame.scale - frame.thumb;
    return beside.abs() <= frame.reach ? beside : null;
  }

  void _onClick(String? id, Offset at) {
    if (id == barrier) return close();
    if (id == _slider) {
      final frame = _frame;
      final isDragged = _grab?.isDragged ?? _wasDragged;
      if (frame == null || isDragged || _besideThumb(at) != null) return;
      _control.set(frame.valueAt(at.dx / frame.scale));
    } else if (_directionOf(id) != null && _taken > 0) {
      // It was held, and has made its steps.
    } else if (id != null) {
      _press(id);
    }
  }

  // The name of a glyph, beside it.

  String? _named;
  Timer? _nameSoon;
  static const _namesAfter = Duration(milliseconds: 500);

  void _name(String? id) {
    _nameSoon?.cancel();
    _named = null;
    if (id == null || _nameOf(id) == null) return;
    _nameSoon = Timer(_namesAfter, () {
      _named = id;
      notifyListeners();
    });
  }

  String? _nameOf(String? id) => switch (id) {
    _less => _l10n().decrease,
    _more => _l10n().increase,
    _close => _l10n().close,
    _ => null,
  };

  // What shows.

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  /// A click beside it closes it, and does nothing else.
  @override
  String? get barrier => 'dial';

  bool _isMirrored = false;

  /// Where its parts are, as they were drawn last.
  _Frame? _frame;

  @override
  OsdScene? scene(OsdLook look) {
    if (!isOpen) return null;
    _isMirrored = look.mirrored;
    final dial = _dial;
    final anchor = _anchor?.call(look);
    final whole = _Frame(look, dial, anchor);
    // Where it is higher than the window all of it is drawn smaller.
    final frame = _frame = whole.part < 1
        ? _Frame(look, dial, anchor, part: whole.part)
        : whole;
    final focused = focus;
    final touch = OsdTouch(
      hovered: _hovered,
      pressed: _pressed,
      focused: focused,
    );
    final pen = PanelPen(
      frame.look,
      _l10n(),
      touch: touch,
      width: frame.inner.width,
    );
    // The focus tells a button's name at once.
    final named = _isTv ? null : _named ?? focused;
    return OsdScene([
      if (!frame.metrics.isPopover)
        look.box(
          Offset.zero & look.metrics.window,
          fill: frame.tokens.colors.base.withValues(
            alpha: frame.tokens.states.scrimTvAlert,
          ),
        ),
      ...frame.sheet(_ground),
      ...frame.heading(),
      if (!frame.metrics.isPopover)
        ...pen.iconButton(_close, NfIcons.close, frame.close),
      ...pen.iconButton(
        _less,
        NfIcons.dash,
        frame.less,
        isTonal: true,
        isOff: dial.atStart,
      ),
      ...frame.slider(
        _slider,
        isGrown: _hovered == _slider || (_grab?.isDragged ?? false),
        isFocused: focused == _slider,
      ),
      ...pen.iconButton(
        _more,
        NfIcons.add,
        frame.more,
        isTonal: true,
        isOff: dial.atEnd,
      ),
      for (final (preset, place) in frame.presets)
        ...pen.chip(
          '$_preset$preset',
          dial.textOf(preset),
          place,
          isOn: preset == dial.chosen,
          isStretched: true,
        ),
      if (_nameOf(named) case final name?)
        if (pen.icons[named] case final place?)
          ...tipScene(frame.look, name, place).children,
    ]);
  }

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    close();
    super.dispose();
  }
}

/// A press of the left button.
final class _Grab {
  _Grab(this.id, this.from, {this.onThumb});

  final String? id;

  /// In pixels.
  final Offset from;

  /// How far from the middle of the thumb it took it, in dp, or null beside it.
  final double? onThumb;
  bool isDragged = false;
}

/// Where the parts of a dial stand, in dp from the corner of the window, and what
/// is drawn there that nothing else draws.
final class _Frame {
  /// [part]: how much smaller than the rest of the screen it is drawn.
  factory _Frame(
    OsdLook look,
    ValueDial dial,
    Rect? anchor, {
    double part = 1,
  }) {
    final window = look.metrics.window / part;
    return _Frame._(
      part == 1 ? look : look.smaller(part),
      dial,
      window: Offset.zero & window,
      anchor: anchor == null
          ? null
          : Rect.fromLTRB(
              anchor.left / part,
              anchor.top / part,
              anchor.right / part,
              anchor.bottom / part,
            ),
    );
  }

  _Frame._(this.look, this.dial, {required Rect window, Rect? anchor})
    : metrics = DialMetrics.of(look.metrics.device),
      tokens = NfTokens.forDevice(look.metrics.device)
          .copyWith(colors: look.metrics.colors) {
    final NfTokens(:spacing, :sizes, :radii) = tokens;
    // A popover has a rim that is concentric with a menu's rows.
    final inset = metrics.isPopover
        ? radii.popover - radii.popoverRow + spacing.s12
        : spacing.s16;
    final room = window.deflate(metrics.isPopover ? spacing.s12 : spacing.s24);
    final width = math.max(0.0, math.min(metrics.width, room.width));
    final inside = math.max(0.0, width - 2 * inset);

    final disc = metrics.isPopover
        ? math.max(sizes.buttonM, sizes.touchTarget)
        : sizes.buttonM;
    final titleHigh = math.max(
      look.lineHeight(tokens.typography.titleM),
      metrics.isPopover ? 0.0 : disc,
    );
    final valueHigh = look.lineHeight(tokens.typography.display);
    final stepsHigh = math.max(sizes.slider, disc);
    final chipHigh = math.max(
      sizes.chip,
      look.lineHeight(tokens.typography.label),
    );
    final between = spacing.s4 / 2 + 1;
    rows = dial.rows(
      width: inside,
      each: math.max(metrics.press, _widestPreset + 2 * between),
    );
    final height =
        2 * inset +
        titleHigh +
        valueHigh +
        spacing.s12 +
        stepsHigh +
        spacing.s12 +
        rows.length * (chipHigh + spacing.s8) -
        spacing.s8;
    part = height > room.height && room.height > 0 ? room.height / height : 1;

    final size = Size(width, height);
    if (anchor != null && metrics.isPopover) {
      final gap = spacing.s8;
      place = popoverPlace(
        Rect.fromLTRB(
          anchor.left,
          anchor.top - gap,
          anchor.right,
          anchor.bottom + gap,
        ),
        size,
        room: room,
        mirrored: look.mirrored,
      );
    } else {
      place = Rect.fromCenter(
        center: room.center,
        width: size.width,
        height: size.height,
      );
    }
    inner = place.deflate(inset);

    title = Offset(
      _x(0),
      inner.top + (titleHigh - look.lineHeight(tokens.typography.titleM)) / 2,
    );
    close = _box(
      inside - disc,
      inner.top + (titleHigh - disc) / 2,
      Size.square(disc),
    );
    value = Offset(inner.center.dx, inner.top + titleHigh);
    final steps = value.dy + valueHigh + spacing.s12;
    final discTop = steps + (stepsHigh - disc) / 2;
    less = _box(0, discTop, Size.square(disc));
    more = _box(inside - disc, discTop, Size.square(disc));
    final beside = disc + spacing.s8;
    track = _box(
      beside,
      steps + (stepsHigh - sizes.slider) / 2,
      Size(math.max(0, inside - 2 * beside), sizes.slider),
    );
    final chips = steps + stepsHigh + spacing.s12;
    final column = inside / rows.first.length;
    presets = [
      for (final (down, row) in rows.indexed)
        for (final (across, preset) in row.indexed)
          (
            preset,
            _box(
              across * column + between,
              chips + down * (chipHigh + spacing.s8),
              Size(math.max(0, column - 2 * between), chipHigh),
            ),
          ),
    ];
  }

  final OsdLook look;
  final ValueDial dial;
  final DialMetrics metrics;
  final NfTokens tokens;

  /// How much of its size it can have in this window, at the most 1.
  late final double part;

  /// The sheet, and what its edges leave.
  late final Rect place;
  late final Rect inner;

  /// Where the title starts, and the top of the value's middle.
  late final Offset title;
  late final Offset value;
  late final Rect close;
  late final Rect less;
  late final Rect more;
  late final Rect track;
  late final List<List<int>> rows;
  late final List<(int, Rect)> presets;

  /// How many pixels a dp of it has.
  double get scale => look.scale;

  /// [from] so far from the start side.
  double _x(double from) =>
      look.mirrored ? inner.right - from : inner.left + from;

  Rect _box(double from, double top, Size size) => Rect.fromLTWH(
    look.mirrored ? inner.right - from - size.width : inner.left + from,
    top,
    size.width,
    size.height,
  );

  /// What the widest preset needs when it is the chosen one.
  double get _widestPreset {
    final style = tokens.typography.label.copyWith(fontWeight: FontWeight.w600);
    final widest = dial.presets
        .map((preset) => look.widthOf(dial.textOf(preset), style))
        .fold(0.0, math.max);
    final sizes = tokens.sizes;
    final check = look.metrics.device == DeviceClass.tv
        ? sizes.check + sizes.chipGap
        : 0.0;
    return widest + check + 2 * NfChip.stretchedPadding;
  }

  // The slider: the middle of its thumb goes from half a thumb after one end to
  // half a thumb before the other.

  double get _least => track.left + tokens.sizes.sliderThumb / 2;
  double get _length => math.max(0, track.width - tokens.sizes.sliderThumb);

  double _across(double along) =>
      _least + (look.mirrored ? 1 - along : along) * _length;

  double get _along =>
      ((dial.value - dial.min) / (dial.max - dial.min)).clamp(0.0, 1.0);

  /// Where the thumb is, and how far from there it is still taken.
  double get thumb => _across(_along);
  double get reach => tokens.sizes.sliderThumbActive / 2;

  /// The value of the step nearest to [x].
  int valueAt(double x) {
    final part = _length > 0 ? ((x - _least) / _length).clamp(0.0, 1.0) : 0.0;
    final steps = (dial.max - dial.min) ~/ ValueDial.step;
    return dial.min +
        ((look.mirrored ? 1 - part : part) * steps).round() * ValueDial.step;
  }

  /// With more steps than these their dots would run into a line.
  static const _mostDots = 12;

  /// The kit's `NfSlider`.
  List<OsdPart> slider(
    String id, {
    required bool isGrown,
    required bool isFocused,
  }) {
    final NfTokens(:colors, :sizes, :states) = tokens;
    final middle = track.center.dy;
    final thumb = Offset(this.thumb, middle);
    final high = sizes.sliderTrack;
    OsdBox line(double left, double right, Color color) => look.box(
      Rect.fromLTRB(left, middle - high / 2, right, middle + high / 2),
      fill: color,
      radius: high / 2,
    );
    final steps = (dial.max - dial.min) ~/ ValueDial.step;
    final across = isGrown ? sizes.sliderThumbActive : sizes.sliderThumb;
    final rest = look.square(thumb, sizes.sliderThumb);
    return [
      look.target(id, track),
      line(track.left, track.right, colors.barTrack),
      look.mirrored
          ? line(thumb.dx, track.right, colors.accent)
          : line(track.left, thumb.dx, colors.accent),
      if (steps <= _mostDots)
        for (var step = 0; step <= steps; step++)
          look.disc(
            Offset(_across(step / steps), middle),
            sizes.sliderDot,
            step / steps <= _along
                ? colors.base.withValues(alpha: 0.45)
                : colors.text1.withValues(alpha: 0.40),
          ),
      if (isGrown)
        look.disc(
          thumb,
          across + 2 * sizes.sliderHalo,
          colors.text1.withValues(alpha: states.hover),
        ),
      look.disc(thumb, across, colors.text1),
      if (isFocused) ...ringOf(look, rest, radius: rest.width / 2),
    ];
  }

  List<OsdPart> sheet(String id) {
    final NfTokens(:colors, :radii) = tokens;
    return [
      look.box(
        place,
        id: id,
        fill: colors.sheet,
        radius: metrics.isPopover ? radii.popover : radii.dialog,
        outline: colors.hairline,
      ),
    ];
  }

  /// What is set, and the value in large figures.
  List<OsdPart> heading() {
    final NfTokens(:colors, :typography, :spacing) = tokens;
    return [
      look.text(
        dial.title,
        typography.titleM.copyWith(color: colors.text1),
        at: title,
        align: look.mirrored ? OsdAlign.right : OsdAlign.left,
        width: math.max(
          0,
          inner.width - (metrics.isPopover ? 0 : close.width + spacing.s8),
        ),
      ),
      look.text(
        dial.textOf(dial.value),
        typography.display.copyWith(
          color: dial.warns ? colors.skip : colors.text1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        at: value,
        align: OsdAlign.center,
      ),
    ];
  }
}
