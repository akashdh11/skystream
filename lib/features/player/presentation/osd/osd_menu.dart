import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show NfIcons, NfSizes, NfType;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show OsdKey, OsdKeyPhase;

import '../../../../l10n/generated/app_localizations.dart';
import '../screen/player_bar_button.dart' show barGlyph;
import '../view_models/player_bar.dart';
import '../view_models/player_panel_model.dart' show filmKeysInPanel;
import '../view_models/player_shortcuts.dart' show KeyMods, KeyPhase, PlayerKey;
import '../view_models/player_stops.dart';
import 'osd_host.dart';
import 'osd_keys.dart';
import 'osd_look.dart';
import 'osd_parts.dart';
import 'overlay_words.dart';

/// The buttons the bar has no room for, as a list over it: what "More" opens. It
/// looks and works as the kit's own menu does in the app's window.
final class OsdMenu extends ChangeNotifier implements OsdView {
  OsdMenu({required this._onFilmKey});

  /// The keys that play the film stay the film's ([filmKeysInPanel]).
  final void Function(PlayerKey key, KeyPhase phase, KeyMods mods) _onFilmKey;

  List<BarButton> _rows = const [];
  Rect? Function(OsdLook look)? _anchor;
  Completer<PlayerStop?>? _picked;

  /// The row the keys are at, and whether that shows: only once a key was used.
  int _at = 0;
  bool _isAtShown = false;
  String? _hovered;
  String? _pressed;

  /// The first row that shows, and how many do: a low window has no room for all.
  int _first = 0;
  int _shown = 1;

  bool get isOpen => _picked != null;

  /// For a screen reader. Null while it is closed.
  OverlayWords? spoken(AppLocalizations l10n) => !isOpen
      ? null
      : (
          name: null,
          runs: false,
          isNamed: false,
          news: null,
          at: _isAtShown ? '$_row$_at' : null,
          says: _isAtShown ? _rows[_at].spoken(l10n) : null,
        );

  /// Opens it beside what [anchor] says, and closes it when that isn't there any
  /// more. Ends with what the viewer has picked, or null. [byKey]: a key has
  /// opened it, so the first row shows that it has the focus.
  Future<PlayerStop?> open(
    List<BarButton> rows, {
    required Rect? Function(OsdLook look) anchor,
    bool byKey = false,
  }) {
    close();
    _rows = rows;
    _anchor = anchor;
    _at = _first = 0;
    _isAtShown = byKey;
    _hovered = _pressed = null;
    final picked = _picked = Completer();
    notifyListeners();
    return picked.future;
  }

  void close([PlayerStop? picked]) {
    final open = _picked;
    if (open == null) return;
    _picked = null;
    open.complete(picked);
    notifyListeners();
  }

  // What the viewer does.

  static const _row = 'menu.';

  int? _indexOf(String? id) => id != null && id.startsWith(_row)
      ? int.parse(id.substring(_row.length))
      : null;

  void on(OsdEvent event) {
    switch (event) {
      case OsdKeyEvent(:final key):
        _onKey(key);
      case OsdEnter(:final id):
        _hovered = id;
        notifyListeners();
      case OsdLeave():
        _hovered = null;
        notifyListeners();
      case OsdPress(button: OsdButton.left, :final id):
        _pressed = id;
        _isAtShown = false;
        notifyListeners();
      case OsdPress(button: OsdButton.back):
        close();
      case OsdWheel(name: 'WHEEL_UP'):
        _scrollTo(_first - 1);
      case OsdWheel(name: 'WHEEL_DOWN'):
        _scrollTo(_first + 1);
      case OsdRelease() || OsdPressCancel():
        _pressed = null;
        notifyListeners();
      case OsdClick(:final id) || OsdDoubleClick(:final id):
        final index = _indexOf(id);
        if (index != null) {
          close(_rows[index].id);
        } else if (id == barrier) {
          close();
        }
      case _:
        break;
    }
  }

  void _onKey(OsdKey key) {
    final known = PlayerKey.mpv(key.name);
    if (known == null) return;
    if (filmKeysInPanel.contains(known.key)) {
      return _onFilmKey(known.key, phaseOf(key), known.mods);
    }
    if (key.phase == OsdKeyPhase.up) return;
    final first = key.phase == OsdKeyPhase.down;
    switch (known.key) {
      case PlayerKey.up:
        _move(-1);
      case PlayerKey.down:
        _move(1);
      case PlayerKey.tab:
        _move(known.mods.shift ? -1 : 1);
      case PlayerKey.ok || PlayerKey.space when first:
        close(_rows[_at].id);
      case PlayerKey.escape when first:
        close();
      case _:
        break;
    }
  }

  void _move(int by) {
    // The first one only shows where it is.
    if (_isAtShown) _at = (_at + by).clamp(0, _rows.length - 1);
    _isAtShown = true;
    _scrollTo(_first.clamp(math.max(0, _at - _shown + 1), _at));
  }

  void _scrollTo(int first) {
    _first = first.clamp(0, math.max(0, _rows.length - _shown));
    notifyListeners();
  }

  // What shows.

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  /// A click beside it closes it, and does nothing else.
  @override
  String? get barrier => 'menu';

  static const _corner = 16.0;
  static const _rowCorner = 10.0;
  static const _inset = _corner - _rowCorner;
  static const _between = 2.0;
  static const _rowInset = 12.0;
  static const _margin = 12.0;

  @override
  OsdScene? scene(OsdLook look) {
    if (!isOpen) return null;
    final anchor = _anchor!(look);
    if (anchor == null) {
      scheduleMicrotask(close);
      return null;
    }
    final metrics = look.metrics;
    final colors = metrics.colors;
    final sizes = NfSizes.forDevice(metrics.device);
    final body = NfType.forDevice(metrics.device).body;
    TextStyle styleOf(BarButton row) => body.copyWith(
      color: colors.text1,
      fontWeight: row.on ? FontWeight.w600 : FontWeight.w500,
    );
    final glyph = sizes.menuGlyph;
    double beside(BarButton row) =>
        2 * _rowInset +
        glyph +
        _rowInset +
        (row.on ? _rowInset + sizes.buttonIconL : 0);
    final widest = _rows
        .map((row) => look.widthOf(row.label, styleOf(row)) + beside(row))
        .fold(0.0, math.max);
    final screen = metrics.window;
    final width = math.min(
      widest + 2 * _inset <= sizes.menuWidth
          ? sizes.menuWidth
          : sizes.menuWidthWide,
      screen.width - 2 * _margin,
    );
    final rowHeight = math.max(sizes.menuRow, look.lineHeight(body) + 16);
    final room = (Offset.zero & screen).deflate(_margin);
    final step = rowHeight + _between;
    _shown = ((room.height - 2 * _inset + _between) / step).floor().clamp(
      1,
      _rows.length,
    );
    _first = math.min(_first, _rows.length - _shown);
    final height = 2 * _inset + _shown * step - _between;
    final place = popoverPlace(
      anchor,
      Size(width, height),
      room: room,
      mirrored: look.mirrored,
    );
    final touch = OsdTouch(
      hovered: _hovered,
      pressed: _pressed,
      focused: _isAtShown ? '$_row$_at' : null,
    );
    return OsdScene([
      look.box(
        place,
        id: 'menuGround',
        fill: colors.sheet,
        radius: _corner,
        outline: colors.hairline,
      ),
      for (final (index, row) in _rows.indexed.skip(_first).take(_shown))
        ..._drawn(
          look,
          row,
          Rect.fromLTWH(
            place.left + _inset,
            place.top + _inset + (index - _first) * step,
            width - 2 * _inset,
            rowHeight,
          ),
          id: '$_row$index',
          style: styleOf(row),
          glyph: glyph,
          check: sizes.buttonIconL,
          room: width - 2 * _inset - beside(row),
          touch: touch,
        ),
    ]);
  }

  static List<OsdPart> _drawn(
    OsdLook look,
    BarButton row,
    Rect place, {
    required String id,
    required TextStyle style,
    required double glyph,
    required double check,
    required double room,
    required OsdTouch touch,
  }) {
    final colors = look.metrics.colors;
    double x(double from) =>
        look.mirrored ? place.right - from : place.left + from;
    return pressable(
      look,
      id,
      face: look.rect(place),
      radius: _rowCorner * look.scale,
      fill: row.on ? colors.accentTint : null,
      ink: colors.text1,
      touch: touch,
      content: [
        look.icon(
          barGlyph(row.icon),
          center: Offset(x(_rowInset + glyph / 2), place.center.dy),
          size: glyph,
          color: colors.text2,
        ),
        look.text(
          row.label,
          style,
          at: Offset(
            x(2 * _rowInset + glyph),
            place.center.dy - look.lineHeight(style) / 2,
          ),
          align: look.mirrored ? OsdAlign.right : OsdAlign.left,
          width: math.max(0, room),
        ),
        if (row.on)
          look.icon(
            NfIcons.check,
            center: Offset(
              x(place.width - _rowInset - check / 2),
              place.center.dy,
            ),
            size: check,
            color: colors.accent,
          ),
      ],
    );
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}
