import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart';

void main() {
  test('the frame is the short edge, because playback is landscape', () {
    expect(subtitleFrameHeight(const Size(400, 900)), 400);
    expect(subtitleFrameHeight(const Size(1920, 1080)), 1080);
  });
}
