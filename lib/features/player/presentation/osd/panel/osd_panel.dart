import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show NfIcons, NfSizes, NfType;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show OsdKey, OsdKeyPhase;

import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilter;
import '../../../../../common/widgets/scaled_line_height.dart' show linesAt;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../screen/panel/panel_host.dart' show PanelParts;
import '../../view_models/player_panel_metrics.dart';
import '../../view_models/player_panel_model.dart';
import '../../view_models/player_shortcuts.dart'
    show KeyMods, KeyPhase, PlayerKey;
import '../osd_host.dart';
import '../osd_keys.dart';
import '../osd_look.dart';
import '../osd_motion.dart';
import '../osd_parts.dart';
import '../overlay_words.dart';
import '../tip_scene.dart' show tipScene;
import 'held_rows.dart';
import 'panel_face.dart';
import 'panel_pane.dart';
import 'panel_pen.dart';
import 'panel_sheet.dart';
import 'panel_waits.dart';
import 'panes.dart';
import 'side_scroll.dart';
import 'subtitles_pane.dart';

/// Makes what a tab of the panel lists.
typedef PanelPaneMaker = PanelPane Function(PanelDesk desk);

/// The tabs of the panel.
const Map<PlayerPanelTab, PanelPaneMaker> osdPanelPanes = {
  PlayerPanelTab.sources: SourcesPane.new,
  PlayerPanelTab.quality: QualityPane.new,
  PlayerPanelTab.audio: AudioPane.new,
  PlayerPanelTab.subtitles: SubtitlesPane.new,
  PlayerPanelTab.episodes: EpisodesPane.new,
  PlayerPanelTab.files: FilesPane.new,
};

/// What can have the focus in the panel.
enum _Spot { tab, back, close, field, go, chip, row }

/// The options panel on mpv's screen: what `PlayerPanel` is in the app's own
/// window, with the same tabs, the same rows and the same keys.
///
/// - ↑ and ↓ go through the rows, over the first one to the chips and on to the
///   tabs. ← and → go along the tabs to the ×, along the chips, or step a value.
///   Tab goes round. OK and Space press. Esc goes a page back, then closes.
/// - What is typed goes into the line over the chips while that has the focus, and
///   Enter there searches.
/// - The wheel scrolls the list, or the strip it is over. So does a drag, which is
///   what a finger on a touch screen is here.
/// - A click beside it closes it.
/// - The keys that play the film stay the film's ([filmKeysInPanel]).
final class OsdPanel extends ChangeNotifier implements OsdMoves, PanelDesk {
  OsdPanel({
    required this._l10n,
    required this._back,
    required this._onFilmKey,
    PanelMemory? memory,
    this._panes = osdPanelPanes,
  }) : _memory = memory ?? PanelMemory.app;

  final AppLocalizations Function() _l10n;

  /// What the system calls that button.
  final String Function() _back;
  final void Function(PlayerKey key, KeyPhase phase, KeyMods mods) _onFilmKey;
  final PanelMemory _memory;
  final Map<PlayerPanelTab, PanelPaneMaker> _panes;

  Completer<void>? _closed;
  bool get isOpen => _closed != null;

  @override
  late PanelParts parts;

  @override
  late PanelApp app;

  @override
  late DeviceClass device;
  bool get _isTv => device == DeviceClass.tv;

  @override
  AppLocalizations get l10n => _l10n();

  late PanelTabChoice _choice;
  late PlayerPanelTab _shown;

  /// The open tab, and the pages over it, each opened from the one before.
  late _Stand _tab;
  final _pages = <_Stand>[];
  _Stand? get _page => _pages.lastOrNull;
  _Stand get _top => _page ?? _tab;

  final _strip = SideScroll();

  /// Opens the panel on [tab], or on the one the person chose last, and ends as it
  /// closes. [byKey]: the row that has the focus shows it.
  Future<void> open(
    PanelParts parts, {
    required PanelApp app,
    required DeviceClass device,
    PlayerPanelTab? tab,
    bool byKey = false,
  }) {
    close();
    this.parts = parts;
    this.app = app;
    this.device = device;
    final there = parts.data.value.tabs;
    _choice = PanelTabChoice(there, asked: tab, memory: _memory);
    _shown = _choice.shownOf(there);
    _tab = _standOf(_shown);
    _strip.show(_shown.name);
    _isAtShown = byKey;
    _hovered = _pressed = _named = null;
    parts.data.addListener(_onData);
    final closed = _closed = Completer();
    notifyListeners();
    return closed.future;
  }

  @override
  void close() {
    final closed = _closed;
    if (closed == null) return;
    _closed = null;
    _let();
    _rest?.cancel();
    _nameSoon?.cancel();
    parts.data.removeListener(_onData);
    _dropPages();
    _tab.pane.dispose();
    closed.complete();
    if (!_isDisposed) notifyListeners();
  }

  _Stand _standOf(PlayerPanelTab tab) =>
      _Stand(_panes[tab]!(this)..addListener(_onPane));

  @override
  void openPage(PanelPane page) {
    _pages.add(
      _Stand(page..addListener(_onPane))
        ..spot = switch (page.opensAt) {
          PanelStop.field => _Spot.field,
          PanelStop.go => _Spot.go,
          PanelStop.chips => _Spot.chip,
          PanelStop.list => _Spot.row,
        },
    );
    notifyListeners();
  }

  /// Back to the row or the chip that opened [page], or what took its place.
  @override
  void closePage(PanelPane page) {
    final at = _pages.indexWhere((stand) => stand.pane == page);
    if (at < 0) return;
    _dropPages(at);
    notifyListeners();
  }

  /// Leaves the first [left] of them.
  void _dropPages([int left = 0]) {
    while (_pages.length > left) {
      _pages.removeLast().pane.dispose();
    }
  }

  // The tabs.

  List<PanelTab> get _tabs => PanelTab.of(parts.data.value, l10n);

  void _choose(PlayerPanelTab tab) {
    _choice.choose(tab);
    _show(tab);
  }

  void _show(PlayerPanelTab tab) {
    if (tab == _shown) return;
    _shown = tab;
    _tab.pane.dispose();
    _tab = _standOf(tab)..spot = _tab.spot;
    _strip.show(tab.name);
    notifyListeners();
  }

  /// If another tab is to show now, the focus stays where it is: in the list,
  /// whose place the other list takes, or on the strip, and there on the open tab.
  void _onData() {
    final shown = _choice.shownOf(parts.data.value.tabs);
    if (shown == _shown) {
      // One of the others may have come or gone, perhaps from under the focus.
      if (!_tabs.any((tab) => tab.id == _tabAt)) {
        _rest?.cancel();
        _tabAt = shown;
      }
      return notifyListeners();
    }
    // The row that opened a page went with its tab, and so did the tab the focus
    // was on its way from.
    _rest?.cancel();
    _dropPages();
    _tabAt = shown;
    _show(shown);
  }

  void _onPane() {
    if (isOpen) notifyListeners();
  }

  // The focus.

  _Spot get _spot => _top.spot;
  set _spot(_Spot spot) => _top.spot = spot;

  /// Whether it shows: from a key that steers it until the mouse is used to press
  /// something.
  bool _isAtShown = false;

  /// The tab it is at, or was at last.
  PlayerPanelTab? _tabAt;

  /// Opens the tab that a TV's focus rests on.
  Timer? _rest;
  static const _restsFor = Duration(milliseconds: 150);

  bool get _hasRows => _top.rows.keys.isNotEmpty;

  SourceFilter? get _chip {
    final filters = _top.pane.filters;
    return filters.where((filter) => filter.name == _top.chip).firstOrNull ??
        filters.where((filter) => filter.selected).firstOrNull ??
        filters.firstOrNull;
  }

  /// The part that shows that it has it.
  @visibleForTesting
  String? get focus => _isAtShown ? _at : null;

  /// For a screen reader. Null while it is closed.
  OverlayWords? get spoken {
    if (!isOpen) return null;
    _top.settle();
    final at = focus;
    return (
      name: _page?.pane.title ?? PanelTab.labelOf(_shown, l10n),
      runs: false,
      isNamed: at == _tabId(_shown),
      news: _top.pane.news,
      at: at,
      says: at == null ? null : _says,
    );
  }

  /// What the part that has the focus says.
  String? get _says {
    // On a TV the tab that has the focus is the open one.
    String named(String name, {bool isChosen = false}) =>
        isChosen ? [name, l10n.selected].join(', ') : name;
    switch (_spot) {
      case _Spot.tab:
        final tab = _tabAt ?? _shown;
        return named(
          PanelTab.labelOf(tab, l10n),
          isChosen: !_isTv && tab == _shown,
        );
      case _Spot.back:
        return _back();
      case _Spot.close:
        return l10n.close;
      case _Spot.field:
        final field = _top.pane.field;
        if (field == null || field.text.isEmpty) return field?.hint;
        return l10n.playerNameAndState(field.hint, field.text);
      case _Spot.go:
        return _top.pane.field?.go;
      case _Spot.chip:
        final chip = _chip;
        return chip == null ? null : named(chip.label, isChosen: chip.selected);
      case _Spot.row:
        return _top.face?.spoken(l10n);
    }
  }

  /// The part that has it.
  String? get _at => switch (_spot) {
    _Spot.tab => _tabId(_tabAt ?? _shown),
    _Spot.back => _backId,
    _Spot.close => _closeId,
    _Spot.field => panelFieldId,
    _Spot.go => panelGoId,
    _Spot.chip => switch (_chip) {
      final chip? => _chipId(chip.name),
      null => null,
    },
    _Spot.row => switch (_top.at) {
      final row? => panelRowId(row),
      null => null,
    },
  };

  static const _ground = 'panel.ground';
  static const _backId = 'panel.back';
  static const _closeId = 'panel.close';
  static const _tabPrefix = 'panel.tab.';
  static const _chipPrefix = 'panel.chip.';
  static String _tabId(PlayerPanelTab tab) => '$_tabPrefix${tab.name}';
  static String _chipId(String name) => '$_chipPrefix$name';

  void _toHead() {
    if (_page != null) {
      _spot = _Spot.back;
    } else {
      _toTab(_shown);
    }
  }

  void _toTab(PlayerPanelTab tab) {
    _spot = _Spot.tab;
    _tabAt = tab;
    _strip.show(tab.name);
    _rest?.cancel();
    if (_isTv && tab != _shown) _rest = Timer(_restsFor, () => _choose(tab));
  }

  /// The one that the focus was on for less than a rest is chosen all the same.
  void _leaveTab() {
    if (_rest?.isActive ?? false) {
      _rest!.cancel();
      _choose(_tabAt!);
      _top.settle();
    }
  }

  void _toChip([String? name]) {
    _spot = _Spot.chip;
    _top.chip = name ?? _top.chip;
    if (_chip case final chip?) _top.chips.show(chip.name);
  }

  void _toRow(String? row) {
    if (row == null) return;
    _spot = _Spot.row;
    _top
      ..at = row
      ..rows.show(row);
  }

  /// A row [by] places on, or null beyond the ends.
  String? _rowAfter(int by) {
    final _Stand(:rows, :at) = _top;
    final to = (rows.placeOf(at) ?? 0) + by;
    return to < 0 || to >= rows.keys.length ? null : rows.keys[to];
  }

  void _up() {
    switch (_spot) {
      case _Spot.row:
        if (_rowAfter(-1) case final row?) {
          _toRow(row);
        } else if (_chip != null) {
          _toChip();
        } else {
          _overChips();
        }
      case _Spot.chip:
        _overChips();
      case _Spot.field || _Spot.go:
        _toHead();
      case _Spot.tab || _Spot.back || _Spot.close:
        break;
    }
  }

  void _overChips() =>
      _top.pane.field == null ? _toHead() : _spot = _Spot.field;

  void _down() {
    switch (_spot) {
      case _Spot.row:
        _toRow(_rowAfter(1));
      case _Spot.chip:
        if (_hasRows) _toRow(_top.at);
      case _Spot.field || _Spot.go:
        _chip != null ? _toChip() : _toList();
      case _Spot.tab || _Spot.back || _Spot.close:
        if (_spot == _Spot.tab) _leaveTab();
        switch (_top.pane.opensAt) {
          case PanelStop.field:
            _spot = _Spot.field;
          case PanelStop.go:
            _spot = _Spot.go;
          case PanelStop.chips when _chip != null:
            _toChip();
          case PanelStop.chips || PanelStop.list:
            _toList();
        }
    }
  }

  /// Into the list, or to the chips when it is empty.
  void _toList() {
    if (_hasRows) {
      _toRow(_top.at);
    } else if (_chip != null) {
      _toChip();
    }
  }

  /// Along the script, or against it.
  void _aside(int by) {
    final tabs = _tabs;
    switch (_spot) {
      case _Spot.tab:
        final from = tabs.indexWhere((tab) => tab.id == (_tabAt ?? _shown));
        final to = from + by;
        if (to >= tabs.length) {
          _rest?.cancel();
          _spot = _Spot.close;
        } else if (to >= 0) {
          _toTab(tabs[to].id);
        }
      case _Spot.close:
        if (by > 0) return;
        _page == null ? _toTab(tabs.last.id) : _spot = _Spot.back;
      case _Spot.back:
        if (by > 0) _spot = _Spot.close;
      case _Spot.field:
        if (by > 0) _spot = _Spot.go;
      case _Spot.go:
        if (by < 0) _spot = _Spot.field;
      case _Spot.chip:
        final chips = _top.pane.filters;
        final to = chips.indexWhere((chip) => chip.name == _chip?.name) + by;
        if (to >= 0 && to < chips.length) _toChip(chips[to].name);
      // The 150th episode is far from the first, over which the seasons are.
      case _Spot.row:
        if (by < 0 && _chip != null) _toChip();
    }
  }

  /// The head, the ×, the line to type into with its button, the chips and then
  /// each row, and round again.
  void _next(int by) {
    void Function() to(_Spot spot) =>
        () => _spot = spot;
    final stops = [
      (_page == null ? _Spot.tab : _Spot.back, _toHead),
      (_Spot.close, to(_Spot.close)),
      if (_top.pane.field != null) ...[
        (_Spot.field, to(_Spot.field)),
        (_Spot.go, to(_Spot.go)),
      ],
      if (_chip != null) (_Spot.chip, _toChip),
      for (final row in _top.rows.keys) (_Spot.row, () => _toRow(row)),
    ];
    var from = stops.indexWhere((stop) => stop.$1 == _spot);
    if (_spot == _Spot.row) from += _top.rows.placeOf(_top.at) ?? 0;
    _rest?.cancel();
    stops[(math.max(from, 0) + by) % stops.length].$2();
  }

  // What the viewer does.

  void on(OsdEvent event) {
    if (!isOpen) return;
    _top.settle();
    switch (event) {
      case OsdKeyEvent(:final key):
        _onKey(key);
      case OsdTextChange(:final text, :final caret):
        _top.pane.type(text, caret);
      case OsdTextSubmit():
        _spot = _Spot.go;
        _isAtShown = true;
        _top.pane.submit();
        notifyListeners();
      case OsdTextCancel():
        _goBack();
      case OsdEnter(:final id):
        _hovered = id;
        _name(id);
        notifyListeners();
      case OsdLeave():
        _hovered = null;
        _name(null);
        notifyListeners();
      case OsdWheel():
        _onWheel(event);
      case OsdPress(button: OsdButton.back):
        _goBack();
      case OsdButtonEvent(button: OsdButton.left):
        _onLeft(event);
      case OsdClick(:final id):
        _onClick(id);
      // On what may be clicked again and again: a − or a +.
      case OsdDoubleClick(:final id):
        if (_stepAt(id) != null) _onClick(id);
      case _:
        break;
    }
  }

  void _goBack() => switch (_page) {
    null => close(),
    final page => closePage(page.pane),
  };

  // The keys.

  /// The arrow that went down on a stepper, and the row that it was.
  (PlayerKey, String?)? _arrow;

  void _onKey(OsdKey key) {
    final known = PlayerKey.mpv(key.name);
    if (known == null) return;
    final PlayerKey pressed = known.key;
    if (filmKeysInPanel.contains(pressed)) {
      return _onFilmKey(pressed, phaseOf(key), known.mods);
    }
    if (key.phase == OsdKeyPhase.up) {
      if (_pressed != null && _from == null) {
        _pressed = null;
        notifyListeners();
      }
      return;
    }
    final mods = known.mods;
    if (mods.control || mods.alt || mods.meta) return;
    final isFirst = key.phase == OsdKeyPhase.down;
    switch (pressed) {
      case PlayerKey.up:
        _up();
      case PlayerKey.down:
        _down();
      case PlayerKey.left || PlayerKey.right:
        final isOn = (pressed == PlayerKey.right) != _isMirrored;
        final row = _spot == _Spot.row ? _top.at : null;
        if (isFirst) _arrow = (pressed, row);
        if (row != null && _top.stepperAt(row) != null) {
          if (!_top.rows.shows(row)) {
            // The wheel has taken it away, and the arrow only brings it back.
            _toRow(row);
            _arrow = null;
            // One that is held since before the focus came here has done its
            // work.
          } else if (_arrow == (pressed, row)) {
            _step(row, isOn ? PanelStep.more : PanelStep.less, held: !isFirst);
          }
        } else {
          _aside(isOn ? 1 : -1);
        }
      case PlayerKey.tab:
        _next(mods.shift ? -1 : 1);
      case PlayerKey.ok || PlayerKey.space:
        if (!isFirst) return;
        if (_at case final at?) {
          _pressed = at;
          _press(at, byKey: true);
        }
      case PlayerKey.escape:
        if (isFirst) _goBack();
        return;
      case _:
        return;
    }
    if (!isOpen) return;
    _isAtShown = true;
    notifyListeners();
  }

  bool _isMirrored = false;

  void _press(String id, {bool byKey = false}) {
    if (id == _closeId) {
      close();
    } else if (id == _backId) {
      _goBack();
    } else if (id == panelGoId) {
      _top.pane.submit();
    } else if (id == panelClearId) {
      _spot = _Spot.field;
      _top.pane.type('', 0);
    } else if (_after(id, _tabPrefix) case final name?) {
      final tab = PlayerPanelTab.values.byName(name);
      _rest?.cancel();
      _choose(tab);
      _tabAt = tab;
      if (byKey && _isTv) {
        _top.settle();
        if (_hasRows) _toRow(_top.at);
      }
    } else if (_after(id, _chipPrefix) case final name?) {
      final chip = _top.pane.filters
          .where((chip) => chip.name == name)
          .firstOrNull;
      if (chip != null) _top.pane.toggle(chip);
    } else if (_after(id, panelRowId('')) case final row?) {
      _top.pane.press(row);
    }
  }

  static String? _after(String? id, String prefix) =>
      id != null && id.startsWith(prefix) ? id.substring(prefix.length) : null;

  // The steps of a value.

  /// The step and the row that the part [id] is for.
  static (PanelStep, String)? _stepAt(String? id) {
    for (final step in PanelStep.values) {
      if (_after(id, panelStepId(step, '')) case final row?) return (step, row);
    }
    return null;
  }

  void _step(String row, PanelStep step, {required bool held}) {
    if (_canStep(row, step)) _top.pane.step(row, step, held: held);
  }

  bool _canStep(String row, PanelStep step) => switch (_top.stepperAt(row)) {
    null => false,
    final stepper => switch (step) {
      PanelStep.less => stepper.less != null,
      PanelStep.more => stepper.more != null,
      PanelStep.reset => stepper.canReset,
    },
  };

  /// Runs while the mouse holds a − or a +: as the system waits with a held key,
  /// and then goes on.
  Timer? _hold;
  static const _holdsAfter = Duration(milliseconds: 400);
  static const _stepsEvery = Duration(milliseconds: 100);

  /// Whether the press that is under way, or has just ended, was more than a
  /// click: a hold that has made its steps, or a drag.
  bool _isMore = false;

  void _startHold(PanelStep step, String row) {
    void again() {
      _isMore = true;
      if (!_canStep(row, step)) return _hold?.cancel();
      _step(row, step, held: true);
    }

    _hold = Timer(_holdsAfter, () {
      again();
      _hold = Timer.periodic(_stepsEvery, (_) => again());
    });
  }

  // The mouse.

  String? _hovered;
  String? _pressed;

  /// Where the left button went down, and where it was seen last, in pixels.
  Offset? _from;
  Offset _last = Offset.zero;

  /// What a drag moves: the list or a strip.
  _Dragged? _dragged;

  void _let() {
    _hold?.cancel();
    _from = null;
    _dragged = null;
    _pressed = null;
  }

  void _onLeft(OsdButtonEvent event) {
    switch (event) {
      case OsdPress(:final id, :final at):
        _from = _last = at;
        _isMore = false;
        _pressed = id;
        _isAtShown = false;
        _name(null);
        // The keys go on from there.
        if (_after(id, panelRowId('')) case final row?) {
          _spot = _Spot.row;
          _top.at = row;
        } else if (_after(id, _chipPrefix) case final chip?) {
          _spot = _Spot.chip;
          _top.chip = chip;
        } else if (_after(id, _tabPrefix) != null) {
          _spot = _Spot.tab;
          _tabAt = _shown;
        } else if (id == panelFieldId) {
          _spot = _Spot.field;
        } else if (id == panelGoId) {
          _spot = _Spot.go;
        }
        if (_stepAt(id) case (final step, final row)
            when step != PanelStep.reset) {
          _startHold(step, row);
        }
      case OsdDrag(:final at):
        _onDrag(at);
      case OsdRelease() || OsdPressCancel():
        _let();
    }
    notifyListeners();
  }

  void _onDrag(Offset at) {
    final from = _from;
    final frame = _frame;
    if (from == null || frame == null) return;
    if (_dragged == null) {
      if ((at - from).distance <= kTouchSlop * frame.scale) return;
      _hold?.cancel();
      // What was held long enough to make its steps moves nothing else.
      if (_isMore) return;
      _isMore = true;
      _pressed = null;
      _last = from;
      _dragged = frame.at(from);
    }
    final by = (_last - at) / frame.scale;
    _last = at;
    _scroll(_dragged!, down: by.dy, aside: by.dx);
  }

  void _scroll(_Dragged what, {double down = 0, double aside = 0}) {
    final along = _isMirrored ? -aside : aside;
    switch (what) {
      case _Dragged.list:
        _top.rows.scrollBy(down);
      case _Dragged.tabs:
        _strip.by(along);
      case _Dragged.chips:
        _top.chips.by(along);
      case _Dragged.nothing:
        return;
    }
    notifyListeners();
  }

  void _onClick(String? id) {
    if (id == null || _isMore) return;
    if (id == barrier) return close();
    if (_stepAt(id) case (final step, final row)) {
      _step(row, step, held: false);
    } else {
      _press(id);
    }
    if (isOpen) notifyListeners();
  }

  /// As far as a step of a wheel goes in the app's own window.
  static const _notch = 100.0;

  void _onWheel(OsdWheel event) {
    final what = event.id == barrier ? null : _frame?.at(event.at);
    if (what == null) return;
    final isShifted = event.name.startsWith('Shift+');
    final (way, isSideways) = switch (event.name.split('+').last) {
      'WHEEL_UP' => (-1, isShifted),
      'WHEEL_DOWN' => (1, isShifted),
      'WHEEL_LEFT' => (-1, true),
      'WHEEL_RIGHT' => (1, true),
      _ => (0, false),
    };
    if (what == _Dragged.list) {
      if (!isSideways) _scroll(what, down: way * _notch);
    } else {
      // Up and down go along a strip, whichever way it is written.
      _scroll(
        what,
        aside: way * _notch * (_isMirrored && !isSideways ? -1 : 1),
      );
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

  String? _nameOf(String id) => switch (_stepAt(id)?.$1) {
    PanelStep.less => l10n.stepperDecrease,
    PanelStep.more => l10n.stepperIncrease,
    PanelStep.reset => l10n.resetToDefault,
    null when id == _closeId => l10n.close,
    null when id == _backId => _back(),
    null when id == panelGoId => _top.pane.field?.go,
    null when id == panelClearId => app.words().clearButtonTooltip,
    null => null,
  };

  // What shows.

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  /// A click beside it closes it, and does nothing else.
  @override
  String? get barrier => 'panel';

  /// It comes in from the side that it stands at.
  @override
  OsdMotion get motion => OsdMotion.slide;

  /// How far that is, in pixels.
  Offset _away = Offset.zero;

  @override
  OsdScene moved(OsdScene scene, double there) =>
      OsdScene([OsdGroup(scene.children, offset: _away * (1 - there))]);

  /// Where its parts are, as they were drawn last.
  _Frame? _frame;

  @override
  OsdScene? scene(OsdLook look) {
    _spinners = const [];
    if (!isOpen) {
      _frame = null;
      return null;
    }
    _isMirrored = look.mirrored;
    final sheet = PanelSheet(look, device: device);
    _away = sheet.away;
    if (sheet.inner.width <= 0 || sheet.inner.height <= 0) return null;
    _top.settle();
    return _Drawing(this, look, sheet).scene();
  }

  /// The spinners of the last picture, and where they may show.
  List<PanelSpinner> _spinners = const [];
  Rect _spinIn = Rect.zero;

  /// What turns in the panel, on a layer over it.
  late final OsdView waits = PanelWaits(
    this,
    on: OsdLayer.panel,
    spinners: () => _spinners,
    clip: () => _spinIn,
  );

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    close();
    super.dispose();
  }
}

/// A tab or a page as a person has left it: how far it is scrolled, and where the
/// focus is, or comes back to.
final class _Stand {
  _Stand(this.pane);

  final PanelPane pane;
  HeldRows rows = HeldRows();
  final chips = SideScroll();
  _Spot spot = _Spot.row;

  /// The chip and the row it is at, or was at last.
  String? chip;
  String? at;
  Object? _list;
  bool _isNew = true;
  var _faces = const <String, RowFace>{};

  /// Takes up what the pane lists now.
  void settle() {
    final now = pane.rows;
    if (_isNew || pane.list != _list) {
      _list = pane.list;
      rows = HeldRows();
      at = null;
      if (pane.isSingle) {
        for (final chip in pane.filters) {
          if (chip.selected) chips.show(chip.name);
        }
      }
      _isNew = false;
    }
    final keys = [for (final row in now.rows) row.id];
    // Whoever is still on "Retry" waits for the rows that take its place: the
    // list opens anew on the one that is on.
    if (at == PanelRow.retry && !keys.contains(PanelRow.retry)) {
      rows = HeldRows();
      at = null;
    }
    final was = rows.keys;
    rows.update(keys, opensOn: now.entry);
    at = rows.heirOf(at, was);
    at ??= rows.placeOf(now.entry) == null ? keys.firstOrNull : now.entry;
    // A list that is looked for anew leaves the focus with what it is chosen by.
    if (spot == _Spot.row && keys.isEmpty && pane.filters.isNotEmpty) {
      spot = _Spot.chip;
      chip = null;
    }
    _faces = {for (final row in now.rows) row.id: row.face};
  }

  /// The row that has the focus, or had it last.
  RowFace? get face => _faces[at];

  PanelStepper<Object>? stepperAt(String row) => switch (_faces[row]) {
    StepperFace(:final row) => row,
    _ => null,
  };
}

/// What moves when it is dragged, or the wheel turns over it.
enum _Dragged { list, tabs, chips, nothing }

final class _Frame {
  const _Frame({
    required this.scale,
    required this.list,
    required this.tabs,
    required this.chips,
  });

  final double scale;

  /// In dp.
  final Rect list;
  final Rect? tabs;
  final Rect? chips;

  _Dragged at(Offset pixel) {
    final at = pixel / scale;
    return list.contains(at)
        ? _Dragged.list
        : (tabs?.contains(at) ?? false)
        ? _Dragged.tabs
        : (chips?.contains(at) ?? false)
        ? _Dragged.chips
        : _Dragged.nothing;
  }
}

/// One picture of the panel.
final class _Drawing {
  _Drawing(this.panel, this.look, this.sheet)
    : touch = OsdTouch(
        hovered: panel._hovered,
        pressed: panel._pressed,
        focused: panel.focus,
      ),
      sizes = NfSizes.forDevice(look.metrics.device),
      type = NfType.forDevice(look.metrics.device);

  final OsdPanel panel;
  final OsdLook look;
  final PanelSheet sheet;
  PanelMetrics get metrics => sheet.metrics;
  Rect get inner => sheet.inner;
  final OsdTouch touch;
  final NfSizes sizes;
  final NfType type;

  PanelPen _pen(double width) =>
      PanelPen(look, panel.l10n, touch: touch, width: width);

  /// A place [from] so far from the start side of [inner].
  Rect _place(double from, double top, double width, double height) =>
      Rect.fromLTWH(
        look.mirrored ? inner.right - from - width : inner.left + from,
        top,
        width,
        height,
      );

  OsdScene scene() {
    final top = panel._top;
    final rows = metrics.rows;
    final pen = _pen(inner.width - rows.horizontal);

    final disc = pen.discRoom;
    final isPage = panel._page != null;
    final headTop = inner.top + metrics.headAbove;
    final headStart = isPage ? metrics.buttonSide : metrics.headStart;
    final headWide =
        inner.width - headStart - metrics.headGap - disc - metrics.buttonSide;
    final head = _place(
      headStart,
      headTop,
      headWide,
      math.max(disc, isPage ? _pageName(pen, headWide).high : pen.tabHeight),
    );
    final headParts = isPage ? _pageHead(pen, head) : _tabs(pen, head);

    var y = head.bottom + metrics.headUnder;
    var fieldParts = const <OsdPart>[];
    final field = top.pane.field;
    if (field != null) {
      y += rows.top;
      final high = math.max(disc, pen.fieldHeight);
      fieldParts = _field(pen, field, y + high / 2);
      y += high;
    }
    Rect? chips;
    var chipParts = const <OsdPart>[];
    final filters = top.pane.filters;
    final round = metrics.chips;
    if (filters.isNotEmpty) {
      chips = _place(
        round.left,
        y + round.top,
        inner.width - round.horizontal,
        pen.chipHeight,
      );
      chipParts = _chips(pen, top, filters, chips);
      y = chips.bottom + round.bottom;
    }
    final list = Rect.fromLTRB(inner.left, y, inner.right, sheet.place.bottom);
    final listParts = list.height <= 0
        ? const <OsdPart>[]
        : _list(pen, top, list);

    panel
      .._frame = _Frame(
        scale: look.scale,
        list: list,
        tabs: isPage ? null : head,
        chips: chips,
      )
      .._spinners = pen.spinners
      .._spinIn = look.rect(list);
    return OsdScene([
      ...sheet.draw(OsdPanel._ground),
      OsdGroup(listParts, clip: look.rect(list)),
      ...fieldParts,
      if (chips != null)
        // Up to the panel's edge, and with room for the ring round one.
        OsdGroup(
          chipParts,
          clip: look.rect(
            Rect.fromLTRB(
              sheet.place.left,
              chips.top - round.top,
              sheet.place.right,
              chips.bottom + round.bottom,
            ),
          ),
        ),
      OsdGroup(headParts, clip: isPage ? null : look.rect(head)),
      // Also in "Full screen mode": that looks like a TV, but it has a mouse.
      ...pen.iconButton(
        OsdPanel._closeId,
        NfIcons.close,
        _place(
          inner.width - metrics.buttonSide - disc,
          head.center.dy - disc / 2,
          disc,
          disc,
        ),
      ),
      if (panel._named case final named?)
        if (pen.icons[named] case final place?)
          ...tipScene(look, panel._nameOf(named)!, place).children,
    ]);
  }

  /// The line to type into and its button, round the height [middle].
  List<OsdPart> _field(PanelPen pen, PanelField field, double middle) {
    const gap = 8.0;
    final from = metrics.side;
    final disc = pen.discRoom;
    final wide = inner.width - 2 * from - gap - disc;
    final high = pen.fieldHeight;
    return [
      ...pen.field(
        field,
        _place(from, middle - high / 2, wide, high),
        isFocused: panel._spot == _Spot.field,
      ),
      ...pen.iconButton(
        panelGoId,
        NfIcons.search,
        _place(from + wide + gap, middle - disc / 2, disc, disc),
      ),
    ];
  }

  List<OsdPart> _tabs(PanelPen pen, Rect place) {
    final tabs = panel._tabs;
    final set = pen.tabsIn([
      for (final tab in tabs) tab.label,
    ], room: place.width);
    final reach = set.reach;
    final widths = {
      for (final tab in tabs) tab.id.name: pen.tabWidth(tab.label, set),
    };
    final ahead = pen.aheadOfTabs(reach);
    final strip = panel._strip;
    final starts = strip.lay(widths, room: place.width - ahead, holds: true);
    final chosen = widths[panel._shown.name] ?? 0;
    return [
      for (final tab in tabs)
        ...pen.tab(
          OsdPanel._tabId(tab.id),
          tab.label,
          _place(
            metrics.headStart + ahead + starts[tab.id.name]!,
            place.center.dy - pen.tabHeight / 2,
            widths[tab.id.name]!,
            pen.tabHeight,
          ),
          set: set,
          isOn: tab.id == panel._shown,
        ),
      for (final (hidden, atStart) in [
        (strip.before, true),
        (strip.after, false),
      ])
        ...pen.tabsFade(
          place,
          hidden: hidden,
          atStart: atStart,
          chosen: chosen,
          reach: reach,
        ),
    ];
  }

  /// A page's name after its Back, in a head [wide] wide.
  ({OsdText text, double from, double high}) _pageName(
    PanelPen pen,
    double wide,
  ) {
    const gap = 4.0;
    final from = pen.discRoom + gap;
    final style = type.titleM.copyWith(color: look.metrics.colors.text1);
    final text = look.text(
      panel._page!.pane.title ?? '',
      style,
      at: Offset.zero,
      align: look.mirrored ? OsdAlign.right : OsdAlign.left,
      width: math.max(0, wide - from),
      maxLines: linesAt(look.metrics.textScaler, type, most: 1),
    );
    final lines = linesOf(text, look.measure).length;
    return (text: text, from: from, high: lines * look.lineHeight(style));
  }

  /// With its Back also in "Full screen mode": that looks like a TV, but a desktop
  /// has a mouse.
  List<OsdPart> _pageHead(PanelPen pen, Rect place) {
    final disc = pen.discRoom;
    final (:text, :from, :high) = _pageName(pen, place.width);
    return [
      ...pen.iconButton(
        OsdPanel._backId,
        NfIcons.back,
        _place(metrics.buttonSide, place.center.dy - disc / 2, disc, disc),
      ),
      OsdGroup(
        [text],
        offset: look.at(
          Offset(
            look.mirrored ? place.right - from : place.left + from,
            place.center.dy - high / 2,
          ),
        ),
      ),
    ];
  }

  List<OsdPart> _chips(
    PanelPen pen,
    _Stand top,
    List<SourceFilter> filters,
    Rect place,
  ) {
    final widths = {
      for (final chip in filters)
        chip.name: pen.chipWidth(chip.label, isOn: chip.selected),
    };
    final starts = top.chips.lay(widths, gap: pen.chipGap, room: place.width);
    return [
      for (final chip in filters)
        ...pen.chip(
          OsdPanel._chipId(chip.name),
          chip.label,
          _place(
            metrics.chips.left + starts[chip.name]!,
            place.top,
            widths[chip.name]!,
            place.height,
          ),
          isOn: chip.selected,
          isFilled: true,
        ),
    ];
  }

  List<OsdPart> _list(PanelPen pen, _Stand top, Rect place) {
    final rows = metrics.rows;
    final PaneRows(rows: all, :alone) = top.pane.rows;
    final left = place.left + rows.left;
    if (all.isEmpty) {
      final said = pen.alone(alone);
      final free = alone.any((said) => said is PanelComing)
          ? 0.0
          : place.height - rows.vertical - said.height;
      return said
          .draw(Offset(left, place.top + rows.top + (free > 0 ? free / 2 : 0)))
          .toList();
    }
    final blocks = <int, PanelBlock>{};
    PanelBlock block(int index) => blocks[index] ??= pen.row(all[index]);
    final shown = top.rows.lay(
      view: place.height,
      above: rows.top,
      below: rows.bottom,
      edge: pen.edge,
      heightOf: (index) => block(index).height,
      focused: panel._isAtShown && panel._spot == _Spot.row ? top.at : null,
    );
    return [
      for (final row in shown)
        ...block(row.index).draw(Offset(left, place.top + row.top)),
    ];
  }
}
