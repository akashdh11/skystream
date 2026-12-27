import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/painting.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show OsdKey, OsdKeyPhase;

import '../../../../../common/playback/running_film.dart' show RunningFilm;
import '../../../../../common/playback/window_party.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../view_models/player_metrics.dart' show DeviceClass;
import '../../view_models/player_panel_model.dart' show filmKeysInPanel;
import '../../view_models/player_shortcuts.dart'
    show KeyMods, KeyPhase, PlayerKey;
import '../osd_host.dart';
import '../osd_keys.dart';
import '../osd_look.dart';
import '../osd_motion.dart';
import '../osd_parts.dart';
import '../overlay_words.dart';
import '../panel/panel_sheet.dart';
import '../panel/panel_waits.dart';
import 'party_picture.dart';
import 'party_scroll.dart';
import 'party_stop.dart';

/// The watch party's panel on mpv's screen: what the app's own window shows beside
/// the film as a widget, with the same pages. It knows nothing of the party but
/// [WindowParty]'s plain values.
///
/// - ↑ and ↓ go from row to row, ← and → along one, Tab goes round. OK and Space
///   press. Esc and Back close it, from any page.
/// - Letters go into the page's line, wherever the keys are, and never to the film.
///   Only the keys that play it stay the film's ([filmKeysInPanel]).
/// - The wheel scrolls, and so does a drag, which is what a finger on a touch
///   screen is here. A click beside it closes it.
///
/// While it is closed it listens to nothing.
final class OsdPartyPanel extends ChangeNotifier implements OsdMoves {
  OsdPartyPanel(
    this._party, {
    required this._l10n,
    required this._film,
    required this._onFilmKey,
    required this._onCopied,
  });

  final WindowParty _party;
  final AppLocalizations Function() _l10n;

  /// The film that runs, which a party begins with.
  final RunningFilm? Function() _film;
  final void Function(PlayerKey key, KeyPhase phase, KeyMods mods) _onFilmKey;

  /// The code is in the clipboard, which somebody has to say.
  final VoidCallback _onCopied;

  Completer<void>? _closed;
  bool get isOpen => _closed != null;

  late DeviceClass _device;
  double? _beside;

  /// Whether the keys come here. Beside the film they are the film's until the
  /// viewer presses something here, and its line isn't in use.
  bool get hasKeys => _hasKeys;
  bool _hasKeys = true;
  set hasKeys(bool has) {
    if (has == _hasKeys) return;
    _hasKeys = has;
    notifyListeners();
  }

  late PartyBoard _board;

  /// Whether the viewer has gone on to the code and who is there.
  bool _showsPeople = false;

  PartyPage get _page => PartyPage.of(_board.stand, showsPeople: _showsPeople);

  /// Opens it, and ends as it closes. [byKey]: what has the focus shows it. With
  /// [beside] it stands beside the film and not over it, so many dp wide.
  Future<void> open({
    required DeviceClass device,
    bool byKey = false,
    double? beside,
  }) {
    close();
    _device = device;
    _beside = beside;
    _board = _party.board(_l10n());
    _showsPeople = false;
    final draft = _party.draft;
    _message = OsdTextEditing(draft, draft.length);
    _hovered = _pressed = _named = null;
    _isAtShown = byKey;
    _enter();
    _party.addListener(_onParty);
    final closed = _closed = Completer();
    notifyListeners();
    return closed.future;
  }

  void close() {
    final closed = _closed;
    if (closed == null) return;
    _closed = null;
    _let();
    _nameSoon?.cancel();
    _party.removeListener(_onParty);
    closed.complete();
    if (!_isDisposed) notifyListeners();
  }

  void _onParty() {
    final board = _party.board(_l10n());
    if (board == _board) return;
    final was = _page;
    _board = board;
    if (board.stand == PartyStand.none) _message = _nothing;
    if (_page != was) {
      _enter();
    } else if (!_stops.contains(_spot)) {
      _spot = PartyStop.entryOf(_page, board);
    }
    notifyListeners();
  }

  /// Begins on the page that shows now.
  void _enter() {
    // The viewer sees which name the others will, and can type another.
    final name = _board.ownName;
    if (_page == PartyPage.start) _ownName = OsdTextEditing(name, name.length);
    _scroll = PartyScroll();
    _chats = ChatScroll();
    _spot = PartyStop.entryOf(_page, _board);
    _name(null);
  }

  var _scroll = PartyScroll();
  var _chats = ChatScroll();

  // What is typed.

  static const _nothing = OsdTextEditing('', 0);
  var _ownName = _nothing;
  var _message = _nothing;

  /// The line of the page that shows, or null without one.
  PartyStop? get _field =>
      [PartyStop.message, PartyStop.ownName].where(_stops.contains).firstOrNull;

  void _type(PartyStop field, OsdTextEditing typed) =>
      field == PartyStop.message ? _write(typed) : _ownName = typed;

  void _write(OsdTextEditing typed) {
    _message = typed;
    _party.draft = typed.text;
  }

  // The focus.

  late PartyStop _spot;

  /// Whether it shows: from a key that steers it until the mouse is used to press
  /// something.
  bool _isAtShown = false;

  Iterable<PartyStop> get _stops =>
      PartyStop.rowsOf(_page, _board).expand((row) => row);

  /// The part that shows that it has it.
  @visibleForTesting
  String? get focus => _isAtShown && _hasKeys ? _spot.id : null;

  /// For a screen reader. Null while it is closed.
  OverlayWords? get spoken {
    if (!isOpen) return null;
    final l10n = _l10n();
    final board = _party.board(l10n);
    final word = board.word;
    final at = focus;
    return (
      name: _page == PartyPage.people && board.stand != PartyStand.coming
          ? l10n.partyHere
          : l10n.watchParty,
      runs: false,
      isNamed: false,
      news: switch (_page) {
        PartyPage.start => [?word, l10n.partyAbout].join('\n'),
        PartyPage.chat when word == null && board.chats.isEmpty =>
          l10n.partyNoMessages,
        _ => word,
      },
      at: at,
      says: at == null ? null : _saysOf(_spot, l10n, board),
    );
  }

  String _saysOf(PartyStop stop, AppLocalizations l10n, PartyBoard board) {
    String line(String name, OsdTextEditing typed) =>
        typed.text.isEmpty ? name : l10n.playerNameAndState(name, typed.text);
    return switch (stop) {
      PartyStop.back => l10n.partyChat,
      PartyStop.close => l10n.close,
      PartyStop.ownName => line(l10n.partyName, _ownName),
      PartyStop.start => l10n.partyStart,
      // Letter by letter: with a space between them every screen reader spells it.
      PartyStop.code => switch (board.code) {
        final code? => '${l10n.accountCodeCopy}: ${code.split('').join(' ')}',
        null => l10n.partyConnecting,
      },
      PartyStop.everyone => l10n.playerNameAndState(
        l10n.partyEveryone,
        board.everyone ?? false ? l10n.on : l10n.off,
      ),
      PartyStop.leave => l10n.partyLeave,
      PartyStop.faces =>
        '${l10n.partyPeople(board.people.length)}, ${l10n.partyInvite}',
      PartyStop.message => line(l10n.partyMessage, _message),
      PartyStop.send => l10n.partySend,
    };
  }

  void _to(PartyStop stop) {
    _spot = stop;
    _scroll.show(stop);
  }

  /// One row up or down, to where that begins.
  void _toRow(int by) {
    final rows = PartyStop.rowsOf(_page, _board);
    final to = rows.indexWhere((row) => row.contains(_spot)) + by;
    if (to >= 0 && to < rows.length) _to(rows[to].first);
  }

  /// Along the script, or against it.
  void _aside(int by) {
    final row = PartyStop.rowsOf(
      _page,
      _board,
    ).firstWhere((row) => row.contains(_spot));
    final to = row.indexOf(_spot) + by;
    if (to >= 0 && to < row.length) _to(row[to]);
  }

  void _next(int by) {
    final stops = _stops.toList();
    _to(stops[(stops.indexOf(_spot) + by) % stops.length]);
  }

  // What the viewer does.

  void on(OsdEvent event) {
    if (!isOpen) return;
    switch (event) {
      case OsdKeyEvent(:final key):
        _onKey(key);
      case OsdTextChange(:final id, :final text, :final caret):
        if (PartyStop.of(id) case final field?) {
          _type(field, OsdTextEditing(text, caret));
          notifyListeners();
        }
      case OsdTextSubmit(:final id):
        id == PartyStop.message.id ? _send() : _start();
        if (isOpen) notifyListeners();
      case OsdTextCancel() || OsdPress(button: OsdButton.back):
        close();
      case OsdEnter(:final id):
        _hovered = id;
        _name(id);
        notifyListeners();
      case OsdLeave():
        _hovered = null;
        _name(null);
        notifyListeners();
      case OsdWheel(:final id, :final at, :final name):
        final way = switch (name) {
          'WHEEL_UP' => -1,
          'WHEEL_DOWN' => 1,
          _ => 0,
        };
        if (id != barrier && _isInList(at)) _by(way * _notch);
      case OsdButtonEvent(button: OsdButton.left):
        _onLeft(event);
      case OsdClick(:final id):
        _onClick(id);
      // It may be pressed again and again.
      case OsdDoubleClick(:final id) when id == PartyStop.everyone.id:
        _onClick(id);
      case _:
        break;
    }
  }

  void _onKey(OsdKey key) {
    final known = PlayerKey.mpv(key.name);
    if (known != null && filmKeysInPanel.contains(known.key)) {
      return _onFilmKey(known.key, phaseOf(key), known.mods);
    }
    if (key.phase == OsdKeyPhase.up) {
      if (_pressed != null && _from == null) {
        _pressed = null;
        notifyListeners();
      }
      return;
    }
    if (_isShortcut.hasMatch(key.name)) return;
    final isFirst = key.phase == OsdKeyPhase.down;
    switch (known?.key) {
      case PlayerKey.up:
        _toRow(-1);
      case PlayerKey.down:
        _toRow(1);
      case PlayerKey.left:
        _aside(_isMirrored ? 1 : -1);
      case PlayerKey.right:
        _aside(_isMirrored ? -1 : 1);
      case PlayerKey.tab:
        _next(known!.mods.shift ? -1 : 1);
      case PlayerKey.ok || PlayerKey.space:
        if (!isFirst) return;
        _pressed = _spot.id;
        _press(_spot);
      case PlayerKey.escape:
        return close();
      case _:
        // Whoever writes needn't go to the line first. What a key types counts,
        // and not its name: that is the same in every script.
        final (field, text) = (_field, key.text);
        if (field == null || text == null || text.isEmpty) return;
        _type(field, _typedIn(field).insert(text));
        _to(field);
    }
    if (!isOpen) return;
    _isAtShown = true;
    notifyListeners();
  }

  OsdTextEditing _typedIn(PartyStop field) =>
      field == PartyStop.message ? _message : _ownName;

  static final _isShortcut = RegExp(
    r'(^|\+)(ctrl|alt|meta)\+',
    caseSensitive: false,
  );

  bool _isMirrored = false;

  void _press(PartyStop stop) {
    switch (stop) {
      case PartyStop.back:
        _showsPeople = false;
        _enter();
      case PartyStop.close:
        close();
      case PartyStop.start:
        _start();
      case PartyStop.code:
        if (_board.code != null) unawaited(_copy());
      case PartyStop.everyone:
        _party.letEveryone(pause: !(_board.everyone ?? false));
      case PartyStop.leave:
        close();
        _party.leave();
      case PartyStop.faces:
        _showsPeople = true;
        _enter();
      case PartyStop.send:
        _send();
      case PartyStop.ownName || PartyStop.message:
        break;
    }
  }

  void _start() {
    final film = _film();
    if (film == null) return;
    _party.begin(film, name: _ownName.text);
    // Right after it has begun, the code is what the others wait for.
    _showsPeople = true;
  }

  Future<void> _copy() async {
    if (await _party.copyCode() && !_isDisposed) _onCopied();
  }

  /// What is too long for one message stays in the line, and so does what didn't
  /// go out.
  void _send() {
    final rest = _party.write(_message.text);
    if (rest == _message.text) return;
    _write(OsdTextEditing(rest, rest.length));
    _spot = PartyStop.message;
    _chats.toNewest();
  }

  // The mouse.

  String? _hovered;
  String? _pressed;

  /// Where the left button went down, and where it was seen last, in pixels.
  Offset? _from;
  Offset _last = Offset.zero;

  /// Whether the press that is under way, or has just ended, was a drag.
  bool _isDrag = false;

  /// As far as a step of a wheel goes in the app's own window.
  static const _notch = 100.0;

  void _let() => _from = _pressed = null;

  void _onLeft(OsdButtonEvent event) {
    switch (event) {
      case OsdPress(:final id, :final at):
        _from = _last = at;
        _isDrag = false;
        _pressed = id;
        _isAtShown = false;
        _name(null);
        // The keys go on from there. The button that sends leaves them in the
        // line: one writes on.
        if (PartyStop.of(id) case final stop? when stop != PartyStop.send) {
          _spot = stop;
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
    if (from == null || !_isInList(from)) return;
    if (!_isDrag) {
      if ((at - from).distance <= kTouchSlop * _scale) return;
      _isDrag = true;
      _pressed = null;
    }
    _by((_last.dy - at.dy) / _scale);
    _last = at;
  }

  bool _isInList(Offset pixel) =>
      _picture?.list.contains(pixel / _scale) ?? false;

  /// Scrolls the page that shows by [dp], down with more than nothing.
  void _by(double dp) {
    _page == PartyPage.chat ? _chats.by(dp) : _scroll.by(dp);
    notifyListeners();
  }

  void _onClick(String? id) {
    if (_isDrag) return;
    if (id == barrier) return close();
    final stop = PartyStop.of(id);
    if (stop == null || !_stops.contains(stop)) return;
    _press(stop);
    if (isOpen) notifyListeners();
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

  String? _nameOf(String id) => switch (PartyStop.of(id)) {
    PartyStop.back => _l10n().partyChat,
    PartyStop.close => _l10n().close,
    PartyStop.faces => _l10n().partyInvite,
    PartyStop.send => _l10n().partySend,
    _ => null,
  };

  // What shows.

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  /// A click beside it closes it, and does nothing else.
  @override
  String? get barrier => 'party';

  /// It comes in from the side that it stands at.
  @override
  OsdMotion get motion => OsdMotion.slide;

  /// How far that is, in pixels.
  Offset _away = Offset.zero;

  @override
  OsdScene moved(OsdScene scene, double there) =>
      OsdScene([OsdGroup(scene.children, offset: _away * (1 - there))]);

  /// As it was drawn last, and with how many pixels to a dp.
  PartyPicture? _picture;
  double _scale = 1;

  @override
  OsdScene? scene(OsdLook look) {
    _picture = null;
    if (!isOpen) return null;
    _isMirrored = look.mirrored;
    _scale = look.scale;
    final sheet = switch (_beside) {
      final width? => PanelSheet.beside(look, device: _device, width: width),
      null => PanelSheet(look, device: _device),
    };
    _away = sheet.away;
    if (sheet.inner.width <= 0 || sheet.inner.height <= 0) return null;
    final l10n = _l10n();
    final picture = _picture = drawParty(
      look,
      sheet,
      l10n,
      page: _page,
      // Anew, as the language may be another by now.
      board: _party.board(l10n),
      hand: (
        touch: OsdTouch(
          hovered: _hovered,
          pressed: _pressed,
          focused: focus,
          named: _named,
        ),
        spot: _hasKeys ? _spot : null,
        ownName: _ownName,
        message: _message,
        scroll: _scroll,
        chats: _chats,
      ),
      nameOf: _nameOf,
    );
    return picture.scene;
  }

  /// What turns while the room is looked for, on a layer over it.
  late final OsdView waits = waitsOn(OsdLayer.partyPanel);

  /// The same where the panel is drawn on [layer].
  OsdView waitsOn(OsdLayer layer) => PanelWaits(
    this,
    on: layer,
    spinners: () => _picture?.spinners ?? const [],
    clip: () => _picture?.clip ?? Rect.zero,
  );

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    close();
    super.dispose();
  }
}
