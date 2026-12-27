// Where the note stands that is there in the picture's place while that plays in
// a small window beside the app.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/film_elsewhere.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';

/// The devices that have such a window, as they are held.
const _windows = <String, PlayerMetrics>{
  'phone on its side': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(844, 390),
    safeArea: EdgeInsets.fromLTRB(47, 0, 47, 21),
  ),
  'small phone on its side': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(667, 375),
  ),
  'upright phone': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(390, 844),
    safeArea: EdgeInsets.fromLTRB(0, 47, 0, 34),
  ),
  'tablet': PlayerMetrics(
    device: DeviceClass.tablet,
    window: Size(1180, 820),
    safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
  ),
  'upright tablet': PlayerMetrics(
    device: DeviceClass.tablet,
    window: Size(820, 1180),
  ),
  'a third of a tablet': PlayerMetrics(
    device: DeviceClass.tablet,
    window: Size(375, 820),
  ),
  'desktop window': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(1280, 720),
  ),
  'smallest desktop window': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(360, 400),
  ),
};

void main() {
  for (final MapEntry(key: name, value: metrics) in _windows.entries) {
    test('it is in the window, clear of the discs, and has room for its line '
        'and its button: $name', () {
      for (final direction in TextDirection.values) {
        final (:room, :at) = metrics.notePlace(direction);
        final all = Offset.zero & metrics.window;
        expect(all.expandToInclude(room), all, reason: '$room');
        expect(room.width, greaterThanOrEqualTo(140));
        expect(
          room.height,
          greaterThanOrEqualTo(metrics.answer + metrics.cardInset + 20),
        );
        for (final disc in [
          if (metrics.discs.isNotEmpty) ...[metrics.backDisc, metrics.playDisc],
        ]) {
          expect(room.overlaps(disc), isFalse, reason: '$room $disc');
        }
        expect(at.x, isIn([-1, 0, 1]));
      }
    });
  }

  test('it is at the start of the line where it can\'t be in the middle', () {
    final metrics = _windows['phone on its side']!;
    final ltr = metrics.notePlace(TextDirection.ltr);
    final rtl = metrics.notePlace(TextDirection.rtl);
    expect(ltr.at, Alignment.topLeft);
    expect(rtl.at, Alignment.topRight);
    expect(ltr.room.left, metrics.window.width - rtl.room.right);
  });
}
