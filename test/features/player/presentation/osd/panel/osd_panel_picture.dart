import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart'
    show OsdBox, OsdScene, OsdTextMeasurer, renderScene;

import '../../../support/osd_scene_painter.dart';

/// The part of the screen in which [scenes] draw their boxes, with a little room
/// round it, or all of it where they draw none. Not what covers the whole of
/// [screen].
Rect roomOf(List<OsdScene> scenes, Size screen) {
  final all = Offset.zero & screen;
  final boxes = [
    for (final (part, offset) in scenes.expand(partsOf))
      if (part is OsdBox && part.rect.size != screen) part.rect.shift(offset),
  ];
  if (boxes.isEmpty) return all;
  return boxes
      .reduce((all, box) => all.expandToInclude(box))
      .inflate(24)
      .intersect(all);
}

/// With `OSD_PICTURES` set to a folder: the part [of] the app's screen, and beside
/// it the same of [scenes], as [name] there. To look at by hand. What mpv would be
/// sent for them goes beside it, for a real one to draw.
Future<void> savePictures(
  WidgetTester tester,
  String name,
  List<OsdScene> scenes, {
  required Rect of,
}) async {
  final folder = Platform.environment['OSD_PICTURES'];
  if (folder == null) return;
  final view = tester.binding.renderViews.first;
  final pixels = view.flutterView.devicePixelRatio;
  const zoom = 1.5;
  await tester.runAsync(() async {
    // The root layer is in the screen's own pixels.
    final layer = view.debugLayer! as OffsetLayer;
    final app = await layer.toImage(Offset.zero & view.size * pixels);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(zoom)
      ..drawColor(const Color(0xFF335577), BlendMode.src)
      ..drawImageRect(
        app,
        (of.topLeft * pixels) & of.size * pixels,
        Offset.zero & of.size,
        Paint()..filterQuality = FilterQuality.high,
      )
      ..clipRect(Offset(of.width + 10, 0) & of.size)
      ..translate(of.width + 10 - of.left, -of.top);
    OsdScenePainter(scenes).paint(canvas, view.size);
    final both = await recorder.endRecording().toImage(
      (zoom * (2 * of.width + 10)).toInt(),
      (zoom * of.height).toInt(),
    );
    final png = await both.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/${name.replaceAll(' ', '-')}.png')
        .writeAsBytesSync(png!.buffer.asUint8List());
    final measure = OsdTextMeasurer.loaded!;
    File('$folder/${name.replaceAll(' ', '-')}.json').writeAsStringSync(
      jsonEncode({
        'size': [view.size.width, view.size.height],
        'of': [of.left, of.top, of.width, of.height],
        'zoom': zoom,
        'events': [for (final scene in scenes) renderScene(scene, measure)],
      }),
    );
  });
}
