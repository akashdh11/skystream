/// The film's own window on Windows and Linux, as a person uses it: what stands in
/// it, and the keys and the mouse as mpv hears them. Its controls are no widgets.
// The player's own provider is given by its page.
// ignore_for_file: riverpod_lint/provider_dependencies
library;

import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_mpv/osd.dart'
    show OsdBox, OsdGroup, OsdPart, OsdScene, OsdText, OsdTextField;
import 'package:sky_player_mpv/testing.dart' show MpvWithLog;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineOsd;
import 'package:skystream/features/player/presentation/osd/osd_host.dart'
    show OsdLayer;
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/screen/party/party_room.dart'
    show PartyRoom;
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreen, PlayerScreenTestHooks;
import 'package:window_manager/window_manager.dart' show windowManager;

import '../../test/features/player/support/osd_scene_painter.dart' show partsOf;
import 'device_steps.dart' show pumpUntil;

/// The middle of the part [id] in [scenes], or null if that doesn't show: a strip or
/// a list may cut it off.
Offset? middleOf(Iterable<OsdScene> scenes, String id) {
  Offset? of(List<OsdPart> parts, Offset by, Rect sight) {
    for (final part in parts) {
      final at = switch (part) {
        OsdGroup(:final children, :final offset, :final clip) => of(
          children,
          by + offset,
          clip == null ? sight : sight.intersect(clip.shift(by)),
        ),
        OsdBox(:final rect) ||
        OsdTextField(:final rect) when part.id == id => rect.center + by,
        _ => null,
      };
      if (at != null && sight.contains(at)) return at;
    }
    return null;
  }

  for (final scene in scenes) {
    final at = of(scene.children, Offset.zero, Rect.largest);
    if (at != null) return at;
  }
  return null;
}

/// The window of the film that plays now. Call [keep] before the app starts.
final class FilmWindow {
  FilmWindow(this._tester);

  /// Keeps the mpv of each film from now on: it is what the keys go to.
  static void keep() => MpvWithLog.keep(onStart: (mpv) => _mpv = mpv);
  static late MpvWithLog _mpv;

  /// Makes the app's window wide enough for the people beside the film, which takes
  /// its size over. On a screen smaller than the window's first size the system fills
  /// the screen with it, and `window_manager` may take that back as the window comes
  /// up: it is too narrow then, and their panel lies over the film. Full screen, for
  /// beside the system's own bars such a screen is too narrow as well.
  static Future<void> haveRoomBeside(WidgetTester tester) async {
    bool hasRoom() {
      final view = tester.view;
      final width = view.physicalSize.width / view.devicePixelRatio;
      return PartyRoom.fits(DeviceClass.desktop, width);
    }

    if (hasRoom()) return;
    await windowManager.setFullScreen(true);
    await pumpUntil(
      tester,
      hasRoom,
      reason: 'a window with room for the party',
    );
  }

  final WidgetTester _tester;

  Map<OsdLayer, OsdScene> get _scenes {
    final view = find.byType(OsdPlayerView, skipOffstage: false);
    if (view.evaluate().isEmpty) return const {};
    return _tester.state<OsdPlayerViewState>(view).scenes;
  }

  EngineOsd get _osd => (_tester.state(
    find.byType(PlayerScreen, skipOffstage: false),
  ) as PlayerScreenTestHooks).debugPlayback.engine.osd!;

  bool has(OsdLayer layer) => _scenes[layer] != null;

  Iterable<OsdPart> _partsOn(OsdLayer layer) => switch (_scenes[layer]) {
    final scene? => partsOf(scene).map((it) => it.$1),
    null => const [],
  };

  /// Whether a text on the layer [on] has [words] in it, in one of its runs.
  bool shows(String words, {required OsdLayer on}) =>
      _partsOn(on)
          .whereType<OsdText>()
          .expand((it) => [it.text, for (final run in it.more) run.text])
          .any((it) => it.contains(words));

  /// What stands in the line [id] on [layer], or null without that line.
  String? lineOf(String id, {required OsdLayer on}) =>
      _partsOn(on)
          .whereType<OsdTextField>()
          .where((it) => it.id == id)
          .firstOrNull
          ?.text;

  /// Clicks the part [id], once it shows and stands still. A mouse that moves over
  /// the film brings its bars.
  Future<void> click(String id) async {
    Offset? last;
    await pumpUntil(
      _tester,
      () {
        final at = middleOf(_scenes.values, id);
        final standsStill = at != null && at == last;
        last = at;
        return standsStill;
      },
      reason: "$id in the film's window",
      between: () async {
        if (last == null) await _overTheFilm();
      },
    );
    await _mpv.command(['mouse', last!.dx.round(), last!.dy.round()]);
    await _tester.pump(const Duration(milliseconds: 150));
    await _mpv.command(['keypress', 'MBTN_LEFT']);
    // Longer than the time in which a second click makes two of them.
    await _tester.pump(const Duration(milliseconds: 500));
  }

  int _moves = 0;

  Future<void> _overTheFilm() async {
    final size = _osd.size.value;
    // Not twice at the same place, which would be no move.
    final aside = (_moves++).isEven ? 0 : 4;
    await _mpv.command([
      'mouse',
      (size.width * .4).round() + aside,
      (size.height * .4).round(),
    ]);
  }

  /// Presses mpv's keys [names], one after the other: `END BS BS ENTER`.
  Future<void> press(String names) async {
    for (final name in names.split(' ')) {
      await _mpv.command(['keypress', name]);
      await _tester.pump(const Duration(milliseconds: 80));
    }
  }

  /// Types [text], letters and spaces.
  Future<void> type(String text) => press(
    [for (final it in text.split('')) it == ' ' ? 'SPACE' : it].join(' '),
  );

  /// How much of the window's width mpv leaves free on the right of the picture, and
  /// how much people who watch together have there while their panel is open.
  Future<({double free, double asked})> besideFilm() async {
    final free = await _mpv.getProperty('video-margin-ratio-right');
    return (
      free: double.parse('$free'),
      asked: PartyRoom.width * _osd.scale.value / _osd.size.value.width,
    );
  }
}
