import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Offset, Size;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineOsd;

import 'osd_look.dart';
import 'osd_motion.dart';

/// What lies on mpv's picture, the lowest first. Each is drawn by itself, so one
/// that changes often stands apart from what hardly ever does.
enum OsdLayer {
  /// The subtitles that the app draws. mpv's own are under all of these.
  lines,
  figures,
  scrims,
  title,
  buttons,
  times,
  spinner,
  feedback,
  prompts,

  /// What people who watch together say, and whom the film waits for.
  party,
  torrent,
  notice,
  tip,

  /// The party's panel beside the film, and what turns in it.
  partyRoom(hasScreen: true),
  partyRoomWaits(hasScreen: true),

  /// The options panel lies over that one too.
  panel(hasScreen: true),

  /// What turns in the panel.
  panelWaits(hasScreen: true),

  /// The party's panel over the film, and what turns in that. Only one of the two is
  /// ever open.
  partyPanel(hasScreen: true),
  partyWaits(hasScreen: true),
  dial,
  menu,
  toast,

  /// The window's own buttons, over everything.
  corner(hasScreen: true);

  const OsdLayer({this.hasScreen = false});

  /// Whether it has all of the screen, and not the film's part of it alone.
  final bool hasScreen;
}

/// One layer of mpv's screen: what is on it, and what that depends on.
abstract interface class OsdView {
  /// Tells of every change that [scene] would show.
  Listenable get news;

  /// What shows now, or null for nothing. [look] is that of its part of the
  /// screen ([OsdLayer.hasScreen]).
  OsdScene? scene(OsdLook look);

  /// How often [scene] shows something else though nothing has changed: a
  /// spinner turns. Null for one that stands still.
  Duration? get beat;

  /// What the viewer hits beside it while it shows, where nothing below it is to
  /// get anything: a menu. Null where the rest of the screen goes on.
  String? get barrier;
}

/// Draws the player's controls in mpv's own window.
///
/// The app's window is hidden meanwhile, and on Linux an app without a window
/// draws no frame. So nothing here waits for one: a layer is drawn when its
/// [OsdView.news] tells of a change, by a timer of its own while it moves, and
/// whole when the screen has another size.
///
/// A layer that shows nothing costs nothing: it has no timer, and mpv nothing to
/// draw.
final class OsdHost {
  OsdHost(
    this._osd, {
    required this._views,
    required this._look,
    this._moves = _never,
    this._onEvent = _ignore,
    this._beside = _nobody,
  }) {
    _views.forEach((layer, view) {
      void changed() => _drawSoon(layer);
      _listeners[layer] = changed;
      view.news.addListener(changed);
      if (view is OsdMoves) {
        _ways[layer] = OsdWay(view, onStep: () => _step(layer));
      }
    });
    final measure = OsdTextMeasurer.loaded;
    measure == null ? unawaited(_load()) : _start(measure);
  }

  final EngineOsd _osd;
  final Map<OsdLayer, OsdView> _views;

  /// The look for a screen of this size in pixels, with so many to a dp.
  final OsdLook Function(Size screen, double scale, OsdTextMeasurer measure)
  _look;

  /// Whether a layer may take its time to come and to go ([OsdMoves]).
  final bool Function(OsdMotion motion) _moves;
  static bool _never(OsdMotion motion) => false;

  /// How much of the screen others have beside the film, in dp. [reshape] is told
  /// when it changes.
  final double Function() _beside;
  static double _nobody() => 0;

  /// What the viewer does. A new size of the screen is told as well, after
  /// everything was drawn for it. So is the first look at it, where the fonts
  /// came only after this was made.
  final void Function(OsdEvent event) _onEvent;
  static void _ignore(OsdEvent event) {}

  final _listeners = <OsdLayer, VoidCallback>{};
  final _beats = <OsdLayer, Timer>{};
  final _ways = <OsdLayer, OsdWay>{};
  final _due = <OsdLayer>{};

  /// Null until the fonts are there to measure with, and at the end.
  OsdSurface? _surface;
  OsdTextMeasurer? _measure;
  bool _isDisposed = false;

  Future<void> _load() async {
    final OsdTextMeasurer measure;
    try {
      measure = await OsdTextMeasurer.load();
    } on Object catch (error, stack) {
      // Without them no text has a place. The keys go on working.
      return FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'the player on mpv\'s screen',
        ),
      );
    }
    if (_isDisposed) return;
    _start(measure);
    _tell(OsdScreenChange(_osd.size.value, _osd.scale.value));
  }

  void _start(OsdTextMeasurer measure) {
    _measure = measure;
    _surface = OsdSurface(_osd, measure, onEvent: _tell);
    drawAll();
  }

  /// Draws every layer anew: what they are drawn with has changed, and not what
  /// they show.
  void drawAll() => _views.keys.forEach(_drawSoon);

  /// Draws every layer in the room that it has now. What was on its way was made
  /// for another one.
  void reshape() {
    for (final way in _ways.values) {
      way.end();
    }
    drawAll();
  }

  /// So that what changes in one go is drawn once.
  void _drawSoon(OsdLayer layer) {
    if (_surface == null || !_due.add(layer) || _due.length > 1) return;
    scheduleMicrotask(() {
      final due = _due.toList();
      _due.clear();
      due.forEach(_draw);
    });
  }

  /// The next picture of [layer] on its way, and of what rides on it.
  void _step(OsdLayer layer) {
    _drawSoon(layer);
    for (final MapEntry(key: other, value: view) in _views.entries) {
      if (view is OsdRides && view.on == layer) _drawSoon(other);
    }
  }

  void _draw(OsdLayer layer) {
    final surface = _surface;
    if (surface == null) return;
    final view = _views[layer]!;
    // Before the window is up it has no size.
    final look = _lookOf(layer);
    final scene = look == null ? null : view.scene(look);
    surface.show(
      layer.index,
      _placed(switch (view) {
        OsdMoves(:final motion) => _ways[layer]!.on(
          scene,
          moves: look != null && motion != null && _moves(motion),
        ),
        OsdRides(:final on) when scene != null =>
          _ways[on]?.carry(scene) ?? scene,
        _ => scene,
      }, look),
      barrier: view.barrier,
      isLeaving: scene == null,
    );
    final beat = scene == null ? null : view.beat;
    if (beat == null) {
      _beats.remove(layer)?.cancel();
    } else {
      _beats[layer] ??= Timer.periodic(beat, (_) => _drawSoon(layer));
    }
  }

  /// How all of the screen is drawn now, or null while there is nothing on it.
  OsdLook? get screenLook {
    final screen = _osd.size.value;
    final scale = _osd.scale.value;
    return _surface == null || screen.isEmpty || !(scale > 0)
        ? null
        : _look(screen, scale, _measure!);
  }

  /// The same for the film's part of it, which is all of it as long as nobody is
  /// beside the film.
  OsdLook? get look => screenLook?.leaving(_beside());

  OsdLook? _lookOf(OsdLayer layer) => layer.hasScreen ? screenLook : look;

  /// [scene], drawn with [look], where that has its part of the screen.
  static OsdScene? _placed(OsdScene? scene, OsdLook? look) {
    final from = look?.from ?? 0;
    return scene == null || from == 0
        ? scene
        : OsdScene([OsdGroup(scene.children, offset: Offset(from, 0))]);
  }

  /// What shows now, the lowest first. For a test.
  Map<OsdLayer, OsdScene> get scenes => {
    for (final MapEntry(key: layer, value: view) in _views.entries)
      if (_lookOf(layer) case final look?)
        layer: ?_placed(view.scene(look), look),
  };

  void _tell(OsdEvent event) {
    if (event is OsdScreenChange) reshape();
    _onEvent(event);
  }

  /// Clears the screen. Nothing is drawn or told any more.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _views.forEach(
      (layer, view) => view.news.removeListener(_listeners[layer]!),
    );
    for (final beat in _beats.values) {
      beat.cancel();
    }
    _beats.clear();
    for (final way in _ways.values) {
      way.end();
    }
    _surface?.dispose();
    _surface = null;
  }
}
