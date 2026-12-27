/// What the screen really shows, by its pixels.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The colours at [places] of the window.
Future<List<Color>> coloursAt(WidgetTester tester, List<Offset> places) async {
  final seen = await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = (await image.toByteData())!;
    final view = tester.view;
    final scale = image.width * view.devicePixelRatio / view.physicalSize.width;
    Color at(Offset place) {
      final Offset(:dx, :dy) = place * scale;
      final i = (dy.round() * image.width + dx.round()) * 4;
      int part(int of) => bytes.getUint8(i + of);
      return Color.fromARGB(part(3), part(0), part(1), part(2));
    }

    final colours = [for (final place in places) at(place)];
    image.dispose();
    return colours;
  });
  return seen!;
}
