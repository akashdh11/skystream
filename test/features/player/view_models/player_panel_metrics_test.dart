// Where the options panel stands in each window.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfLinedTabs, NfSizes;
import 'package:skystream/features/player/presentation/view_models/player_panel_metrics.dart';

void main() {
  const notch = EdgeInsets.fromLTRB(59, 0, 59, 21);

  for (final (name, metrics, below, size) in [
    (
      'an upright phone: from below, at most six tenths',
      const PanelMetrics(device: DeviceClass.phone, window: Size(390, 850)),
      true,
      const Size(390, 510),
    ),
    (
      'a phone on its side: 340 at the end side',
      const PanelMetrics(device: DeviceClass.phone, window: Size(844, 390)),
      false,
      const Size(340, 390),
    ),
    (
      'and the notch beside it',
      const PanelMetrics(
        device: DeviceClass.phone,
        window: Size(844, 390),
        safeArea: notch,
      ),
      false,
      const Size(399, 390),
    ),
    (
      'a tablet: 400',
      const PanelMetrics(device: DeviceClass.tablet, window: Size(834, 1194)),
      false,
      const Size(400, 1194),
    ),
    (
      'a tablet’s narrow window: from below',
      const PanelMetrics(device: DeviceClass.tablet, window: Size(500, 1000)),
      true,
      const Size(500, 600),
    ),
    (
      'a desktop: 400, as the app’s other panels there',
      const PanelMetrics(device: DeviceClass.desktop, window: Size(1440, 900)),
      false,
      const Size(400, 900),
    ),
    (
      'a desktop’s narrow window: from below',
      const PanelMetrics(device: DeviceClass.desktop, window: Size(500, 700)),
      true,
      const Size(500, 420),
    ),
    (
      'a TV: 360, as the app’s other panels there',
      const PanelMetrics(device: DeviceClass.tv, window: Size(960, 540)),
      false,
      const Size(360, 540),
    ),
    (
      'a TV never from below, and 48 of the film stay',
      const PanelMetrics(device: DeviceClass.tv, window: Size(400, 300)),
      false,
      const Size(352, 300),
    ),
  ]) {
    test(name, () {
      expect(metrics.fromBelow, below);
      expect(metrics.size.width, moreOrLessEquals(size.width));
      expect(metrics.size.height, moreOrLessEquals(size.height));
    });
  }

  test('It is as wide as the panels that the app has at the side', () {
    for (final device in [DeviceClass.tablet, DeviceClass.desktop]) {
      expect(
        PanelMetrics(device: device, window: const Size(1440, 900)).size.width,
        NfSizes.forDevice(device).sideSheetWidth,
      );
    }
    expect(
      const PanelMetrics(
        device: DeviceClass.tv,
        window: Size(960, 540),
      ).size.width,
      NfSizes.forDevice(DeviceClass.tv).tvPanelWidth,
    );
  });

  test('Square beside the film, and round only over it', () {
    for (final (device, window, corner) in const [
      (DeviceClass.phone, Size(390, 850), 20.0),
      (DeviceClass.phone, Size(844, 390), 0.0),
      (DeviceClass.tablet, Size(834, 1194), 0.0),
      (DeviceClass.desktop, Size(1440, 900), 0.0),
      (DeviceClass.desktop, Size(500, 700), 20.0),
      (DeviceClass.tv, Size(960, 540), 0.0),
    ]) {
      expect(
        PanelMetrics(device: device, window: window).corner,
        Radius.circular(corner),
        reason: '$device $window',
      );
    }
  });

  test(
    'All words begin in one line: those of the tabs, the chips and the rows',
    () {
      for (final (device, side) in const [
        (DeviceClass.phone, 20.0),
        (DeviceClass.tablet, 20.0),
        (DeviceClass.desktop, 20.0),
        // As far from a TV's edge as in the app's other panels.
        (DeviceClass.tv, 24.0),
      ]) {
        final metrics = PanelMetrics(
          device: device,
          window: const Size(1200, 900),
        );
        expect(metrics.side, side, reason: device.name);
        expect(metrics.headStart + NfLinedTabs.reachOn(device), side);
        expect(metrics.chips.left, side);
        expect(metrics.chips.right, side);
        expect(metrics.rows.left, side - 10, reason: 'a row has 10 of its own');
      }
    },
  );

  test('The notch is kept clear on the side the panel is on', () {
    PanelMetrics phone({required bool rtl}) => PanelMetrics(
      device: DeviceClass.phone,
      window: const Size(844, 390),
      safeArea: const EdgeInsets.fromLTRB(59, 0, 0, 21),
      rtl: rtl,
    );
    expect(phone(rtl: false).insets.right, 0);
    expect(phone(rtl: false).size.width, 340);
    expect(phone(rtl: true).insets.left, 59);
    expect(phone(rtl: true).size.width, 399);
  });

  test('The rows scroll through what the home bar covers', () {
    const upright = PanelMetrics(
      device: DeviceClass.phone,
      window: Size(390, 844),
      safeArea: EdgeInsets.only(top: 47, bottom: 34),
    );
    expect(upright.insets, EdgeInsets.zero);
    expect(upright.rows.bottom, upright.rows.top + 34);
  });

  test('A keyboard lifts it from below, and shortens it at the side', () {
    const upright = PanelMetrics(
      device: DeviceClass.phone,
      window: Size(390, 844),
      safeArea: EdgeInsets.only(top: 47, bottom: 34),
      keyboard: 400,
    );
    expect(upright.bottom, 400);
    // Not higher than what is free under the notch.
    expect(upright.size.height, 844 - 400 - 47);
    expect(upright.rows.bottom, upright.rows.top);
    const side = PanelMetrics(
      device: DeviceClass.phone,
      window: Size(844, 390),
      keyboard: 200,
    );
    expect(side.bottom, 0);
    expect(side.insets.bottom, 200);
  });
}
