import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextDirection;
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineOsd;

import '../../../../common/playback/film_party.dart' show FilmParty;
import '../../application/player_ui_controller.dart';
import '../screen/party/party_room.dart' show PartyRoom;
import 'osd_host.dart';
import 'osd_look.dart';
import 'overlay_words.dart';
import 'party/osd_party_panel.dart';

/// The room beside the film on mpv's screen, as `PartyRoom` makes it in the app's
/// own window: where that is wide, people who watch together have a part of it for
/// their panel, and the film has the rest, with all that lies over it.
///
/// It lives as long as the player. They stay from one film to the next, and
/// between them.
final class OsdPartyRoom extends ChangeNotifier implements OsdView {
  OsdPartyRoom(
    this._panel, {
    required this._party,
    required this._osd,
    required this._ui,
    required this._device,
    required this._isForFilm,
    required this._direction,
    required this._isByKey,
  }) {
    for (final news in _news) {
      news.addListener(look);
    }
    _panel.addListener(notifyListeners);
    look();
  }

  /// Its own, which it disposes of.
  final OsdPartyPanel _panel;
  final FilmParty _party;
  final EngineOsd _osd;
  final PlayerUiController _ui;
  final DeviceClass Function() _device;
  final bool Function() _isForFilm;
  final TextDirection Function() _direction;

  /// Whether what opens it just now is a key.
  final bool Function() _isByKey;

  late final List<Listenable> _news = [
    _party,
    _ui.partyBeside,
    _osd.size,
    _osd.scale,
  ];

  /// How the ids of the panel's parts begin.
  static const _ids = 'party.';

  /// Whether the window has room for them.
  bool get hasRoom => _hasRoom;
  bool _hasRoom = false;

  bool get isUp => _isUp;
  bool _isUp = false;

  /// How much of the window they take, in dp.
  double get taken => _isUp ? PartyRoom.width : 0;

  /// Whether the keys are theirs, and not the film's.
  bool get hasKeys => _hasKeys;
  bool _hasKeys = false;

  /// Whether the mouse is there, where it has to be seen.
  bool get hasMouse => _hasMouse;
  bool _hasMouse = false;

  OverlayWords? get spoken => _hasKeys ? _panel.spoken : null;

  /// Looks again whether they stand there. It hears of the window, of the party
  /// and of the button by itself, and not of another film or another language.
  void look() {
    final screen = _osd.size.value;
    final scale = _osd.scale.value;
    // Without a window there is no size, and this waits for the next one.
    if (_isDisposed || screen.isEmpty || !(scale > 0)) return;
    _hasRoom = PartyRoom.fits(_device(), screen.width / scale);
    final isAsked = _ui.partyBeside.value;
    // Back means the film's again. This hears of it, and looks once more.
    if (isAsked && !_hasRoom) return _ui.onPartyBeside(up: false);
    final isUp = isAsked && _isForFilm();
    final isNew = isUp != _isUp;
    if (isNew) {
      _isUp = isUp;
      _hasKeys = isUp && _isByKey();
      _hasMouse = _toldMouse = false;
      isUp ? _open() : _panel.close();
    }
    _placePicture(screen.width, scale);
    if (isNew) notifyListeners();
  }

  /// It closes itself too: by its button, by Escape, or as the viewer leaves the
  /// party.
  void _open() {
    _panel.hasKeys = _hasKeys;
    final closed = _panel.open(
      device: _device(),
      byKey: _hasKeys,
      beside: PartyRoom.width,
    );
    unawaited(
      closed.then((_) {
        if (_isUp && !_panel.isOpen) _ui.onPartyBeside(up: false);
      }),
    );
  }

  /// The picture ends at the pixel where they begin.
  void _placePicture(double width, double scale) {
    final isLeft = _direction() == TextDirection.rtl;
    final beside = (taken * scale).roundToDouble();
    final film = (width - taken * scale).roundToDouble();
    final part = (isLeft ? beside : width - film) / width;
    final insets = (left: isLeft ? part : 0.0, right: isLeft ? 0.0 : part);
    if (insets == _insets) return;
    _insets = insets;
    unawaited(
      _osd.setPictureInsets(
        leftFraction: insets.left,
        rightFraction: insets.right,
      ),
    );
  }

  ({double left, double right}) _insets = (left: 0, right: 0);

  // What the viewer does.

  /// Whether [event] was meant for them. A press gives the keys to the side that
  /// it is on.
  bool takes(OsdEvent event) {
    if (!_isUp) return false;
    final id = switch (event) {
      OsdScreenChange() || OsdKeyEvent() => null,
      OsdEnter(:final id) ||
      OsdLeave(:final id) ||
      OsdTextChange(:final id) ||
      OsdTextSubmit(:final id) ||
      OsdTextCancel(:final id) => id,
      OsdPointerEvent(:final id) => id,
    };
    // That button is a step back in the player, wherever the mouse is.
    final isBack = event is OsdButtonEvent && event.button == OsdButton.back;
    final isTheirs = event is OsdKeyEvent
        ? _hasKeys
        : !isBack && (id?.startsWith(_ids) ?? false);
    if (event is OsdPress && !isBack) _giveKeys(isTheirs);
    if (event is OsdEnter || event is OsdLeave) {
      _mouseIsThere(isTheirs && event is OsdEnter);
    }
    if (isTheirs) _panel.on(event);
    return isTheirs;
  }

  void _giveKeys(bool theirs) {
    if (theirs == _hasKeys) return;
    _hasKeys = theirs;
    // Which tells this one.
    _panel.hasKeys = theirs;
  }

  /// Not told at once: the mouse may only be on its way to the next part.
  void _mouseIsThere(bool isThere) {
    _hasMouse = isThere;
    scheduleMicrotask(() {
      if (_hasMouse != _toldMouse && !_isDisposed) {
        _toldMouse = _hasMouse;
        notifyListeners();
      }
    });
  }

  bool _toldMouse = false;

  // What shows.

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) => _isUp ? _panel.scene(look) : null;

  /// What turns there, on a layer over it.
  late final OsdView waits = _panel.waitsOn(OsdLayer.partyRoom);

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    _isUp = false;
    for (final news in _news) {
      news.removeListener(look);
    }
    _panel
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }
}

/// [event] as the film's part of the screen has it, which begins [from] pixels
/// from the left of the window.
OsdEvent inFilmsRoom(OsdEvent event, double from) {
  if (from == 0 || event is! OsdPointerEvent) return event;
  final OsdPointerEvent(:id, :fraction) = event;
  final at = event.at.translate(-from, 0);
  return switch (event) {
    OsdMove() => OsdMove(id, at, fraction),
    OsdWheel(:final name) => OsdWheel(id, at, fraction, name),
    OsdPress(:final button) => OsdPress(id, at, fraction, button),
    OsdDrag(:final button) => OsdDrag(id, at, fraction, button),
    OsdRelease(:final button) => OsdRelease(id, at, fraction, button),
    OsdPressCancel(:final button) => OsdPressCancel(id, at, fraction, button),
    OsdClick() => OsdClick(id, at, fraction),
    OsdDoubleClick() => OsdDoubleClick(id, at, fraction),
  };
}
