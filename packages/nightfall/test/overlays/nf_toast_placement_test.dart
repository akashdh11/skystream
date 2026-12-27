import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:nightfall/src/overlays/nf_toast.dart';

/// Where a toast sits (FB-TOAST-PLACEMENT), as a pure function of the window,
/// what owns its edges, the keyboard and the focused control. The host that asks
/// it is tested in `nf_toast_clearances_test.dart`.
void main() {
  // The box of a 200 × 52 toast in a 390 × 844 phone, unless told otherwise.
  Rect place({
    DeviceClass device = DeviceClass.phone,
    Size area = const Size(390, 844),
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
    NfToastClearances clearances = NfToastClearances.none,
    Size toast = const Size(200, 52),
    TextDirection direction = TextDirection.ltr,
    Rect? focused,
  }) => NfToastPlacement.resolve(
    device: device,
    area: area,
    padding: padding,
    viewInsets: viewInsets,
    clearances: clearances,
    toast: toast,
    direction: direction,
    focusedRect: focused,
  );

  group('a phone', () {
    test('centred, 12 above the clearance or the keyboard, else 16 above the safe inset', () {
      expect(place().bottom, 844 - 16);
      expect(place().center.dx, 195);
      expect(place().height, 52);
      expect(
        place(padding: const EdgeInsets.only(bottom: 34)).bottom,
        844 - 34 - 16,
      );
      expect(
        place(clearances: const NfToastClearances(bottom: 96)).bottom,
        844 - 96 - 12,
      );
      expect(
        place(viewInsets: const EdgeInsets.only(bottom: 300)).bottom,
        844 - 300 - 12,
      );
      // The higher of the two lifts it, and the inset no longer counts.
      expect(
        place(
          clearances: const NfToastClearances(bottom: 96),
          viewInsets: const EdgeInsets.only(bottom: 300),
        ).bottom,
        844 - 300 - 12,
      );
      expect(
        place(
          clearances: const NfToastClearances(bottom: 400),
          viewInsets: const EdgeInsets.only(bottom: 300),
          padding: const EdgeInsets.only(bottom: 34),
        ).bottom,
        844 - 400 - 12,
      );
    });
    test('never inside the safe inset: 16 above it at least, whatever the clearance', () {
      const inset = EdgeInsets.only(bottom: 34);
      // 10 + 12 is under the 34 + 16 the inset keeps.
      expect(
        place(
          padding: inset,
          clearances: const NfToastClearances(bottom: 10),
        ).bottom,
        844 - 34 - 16,
      );
      expect(
        place(
          padding: inset,
          viewInsets: const EdgeInsets.only(bottom: 20),
        ).bottom,
        844 - 34 - 16,
      );
      // From 38 + 12 up, the clearance is the higher.
      expect(
        place(
          padding: inset,
          clearances: const NfToastClearances(bottom: 38),
        ).bottom,
        844 - 38 - 12,
      );
      expect(
        place(
          padding: inset,
          clearances: const NfToastClearances(bottom: 39),
        ).bottom,
        844 - 39 - 12,
      );
    });
    test('goes to the top, 8 under the status bar, while a clearance takes more than 60 % of the height', () {
      // 60 % of 844 is 506.4.
      const bar = EdgeInsets.only(top: 47, bottom: 34);
      expect(
        place(clearances: const NfToastClearances(bottom: 507)).top,
        0 + 8,
      );
      expect(
        place(padding: bar, clearances: const NfToastClearances(bottom: 507)),
        const Rect.fromLTWH(95, 47 + 8, 200, 52),
      );
      expect(
        place(
          padding: bar,
          clearances: const NfToastClearances(bottom: 600),
        ).top,
        47 + 8,
      );
      // Not more than 60 %: it stays above the clearance.
      expect(
        place(
          padding: bar,
          clearances: const NfToastClearances(bottom: 506),
        ).bottom,
        844 - 506 - 12,
      );
      // The keyboard is not a clearance: a tall one still has the toast above it.
      expect(
        place(
          padding: bar,
          viewInsets: const EdgeInsets.only(bottom: 520),
        ).bottom,
        844 - 520 - 12,
      );
    });
    test('stays inside the window, whatever is above: where the bottom placement would start above 8 dp under the status bar, it takes the top placement (1C-19 review)', () {
      final far = place(viewInsets: const EdgeInsets.only(bottom: 840));
      expect([far.top, far.height, far.bottom], [8, 52, 60]);
    });
    test('12 above a sheet that lies above the keyboard, which it adds as it is', () {
      // The sheet's reach leaves the keyboard out: 190 above the keyboard.
      const sheet = NfToastClearances(aboveKeyboard: 190);
      expect(place(clearances: sheet).bottom, 844 - 190 - 12);
      for (final keyboard in [20.0, 300.0, 340.0]) {
        expect(
          place(
            clearances: sheet,
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ).bottom,
          844 - keyboard - 190 - 12,
          reason: 'a keyboard of $keyboard',
        );
      }
      // A clearance that is drawn at the window's edge is an alternative to the
      // keyboard, and a sheet is not: the higher of the two wins.
      expect(
        place(
          clearances: const NfToastClearances(bottom: 84, aboveKeyboard: 190),
          viewInsets: const EdgeInsets.only(bottom: 300),
        ).bottom,
        844 - 300 - 190 - 12,
      );
      expect(
        place(
          clearances: const NfToastClearances(bottom: 500, aboveKeyboard: 190),
          viewInsets: const EdgeInsets.only(bottom: 300),
        ).bottom,
        844 - 500 - 12,
      );
    });
    test('goes to the top for a sheet of more than 60 % of the height, and the keyboard under it is not in that', () {
      // The sheet is 507 above the keyboard: 60 % of 844 is 506.4.
      expect(
        place(clearances: const NfToastClearances(aboveKeyboard: 507)).top,
        0 + 8,
      );
      // A sheet of 300 on a keyboard of 400 is 700 from the bottom edge, and
      // the toast stays above it.
      expect(
        place(
          clearances: const NfToastClearances(aboveKeyboard: 300),
          viewInsets: const EdgeInsets.only(bottom: 400),
        ).bottom,
        844 - 700 - 12,
      );
    });
  });

  group('a tablet and a desktop', () {
    // A 1000 × 800 window, and a toast of 300 × 56.
    const area = Size(1000, 800);
    Rect at({
      required DeviceClass device,
      NfToastClearances clearances = NfToastClearances.none,
      EdgeInsets keyboard = EdgeInsets.zero,
      TextDirection direction = TextDirection.ltr,
    }) => place(
      device: device,
      area: area,
      toast: const Size(300, 56),
      clearances: clearances,
      viewInsets: keyboard,
      padding: const EdgeInsets.only(bottom: 20),
      direction: direction,
    );
    const both = [DeviceClass.tablet, DeviceClass.desktop];

    test('centred, 32 up, higher where something reaches higher', () {
      for (final device in both) {
        expect(at(device: device).bottom, 800 - 32, reason: device.name);
        expect(at(device: device).center.dx, 500, reason: device.name);
        expect(
          at(
            device: device,
            clearances: const NfToastClearances(bottom: 10),
          ).bottom,
          800 - 32,
          reason: '${device.name}: a small clearance is below the usual 32',
        );
        expect(
          at(
            device: device,
            clearances: const NfToastClearances(bottom: 84),
          ).bottom,
          800 - 84 - 12,
          reason: device.name,
        );
        expect(
          at(
            device: device,
            keyboard: const EdgeInsets.only(bottom: 280),
          ).bottom,
          800 - 280 - 12,
          reason: device.name,
        );
      }
    });
    test('centred in the room left of an end clearance, which is the right in left-to-right text', () {
      for (final device in both) {
        const side = NfToastClearances(end: 400);
        final ltr = at(device: device, clearances: side);
        expect(ltr.center.dx, (1000 - 400) / 2, reason: device.name);
        expect(ltr.bottom, 800 - 32, reason: device.name);
        // Right to left, the panel is at the left, and the room is to its right.
        final rtl = at(
          device: device,
          clearances: side,
          direction: TextDirection.rtl,
        );
        expect(rtl.center.dx, 400 + (1000 - 400) / 2, reason: device.name);
      }
    });
    test(
      'a sheet above the keyboard lifts it by the keyboard and the sheet',
      () {
        for (final device in both) {
          expect(
            at(
              device: device,
              clearances: const NfToastClearances(aboveKeyboard: 190),
              keyboard: const EdgeInsets.only(bottom: 280),
            ).bottom,
            800 - 280 - 190 - 12,
            reason: device.name,
          );
        }
      },
    );
    test('stays inside the window, whatever is at its end', () {
      for (final device in both) {
        for (final direction in TextDirection.values) {
          final wide = at(
            device: device,
            clearances: const NfToastClearances(end: 2000),
            direction: direction,
          );
          expect(wide.left, greaterThanOrEqualTo(0));
          expect(wide.right, lessThanOrEqualTo(1000));
        }
      }
    });
  });

  // 1C-19 review (backlog c18): the bottom placement never starts higher than
  // 8 dp under the status bar. Where it would, as above a tall sheet with the
  // keyboard up, or in a short window, the toast takes the top placement.
  group(
    'the top placement, where the bottom one would reach the status bar',
    () {
      test('a phone: a tall sheet above the keyboard (P13)', () {
        const bar = EdgeInsets.only(top: 47, bottom: 34);
        // A sheet of 330 dp above a keyboard of 336: its share is under 60 % of
        // the height, but with the keyboard there is no room above it.
        final box = place(
          padding: bar,
          viewInsets: const EdgeInsets.only(bottom: 336),
          clearances: const NfToastClearances(aboveKeyboard: 446),
        );
        expect(box, const Rect.fromLTWH(95, 47 + 8, 200, 52));
        // The top of the bottom placement at exactly 8 dp under the bar keeps
        // the bottom placement: 844 - 336 - 12 - 52 - 55 = 389 dp of sheet.
        final edge = place(
          padding: bar,
          viewInsets: const EdgeInsets.only(bottom: 336),
          clearances: const NfToastClearances(aboveKeyboard: 389),
        );
        expect(edge.top, 47 + 8);
        expect(edge.bottom, 844 - 336 - 389 - 12);
      });
      for (final device in [DeviceClass.tablet, DeviceClass.desktop]) {
        test('a ${device.name} in a short window, with the keyboard up', () {
          const bar = EdgeInsets.only(top: 24);
          final box = place(
            device: device,
            area: const Size(1194, 640),
            padding: bar,
            toast: const Size(400, 56),
            viewInsets: const EdgeInsets.only(bottom: 380),
            clearances: const NfToastClearances(aboveKeyboard: 220),
          );
          // Centred, 8 dp under the status bar, and not on it.
          expect(box, const Rect.fromLTWH(397, 24 + 8, 400, 56));
        });
      }
    },
  );

  group('a TV', () {
    const area = Size(960, 540);
    const toast = Size(240, 56);
    Rect at({
      NfToastClearances clearances = NfToastClearances.none,
      EdgeInsets keyboard = EdgeInsets.zero,
      TextDirection direction = TextDirection.ltr,
      Rect? focused,
    }) => place(
      device: DeviceClass.tv,
      area: area,
      toast: toast,
      clearances: clearances,
      viewInsets: keyboard,
      direction: direction,
      focused: focused,
    );

    test('bottom-end, 48 in and 28 up, mirrored in right-to-left text', () {
      final ltr = at();
      expect([ltr.right, ltr.bottom, ltr.size], [960 - 48, 540 - 28, toast]);
      final rtl = at(direction: TextDirection.rtl);
      expect([rtl.left, rtl.bottom, rtl.size], [48, 540 - 28, toast]);
    });
    test(
      'keeps 24 beyond an end clearance, and 48 in when that is further',
      () {
        Rect beside(double end, TextDirection direction) => at(
          clearances: NfToastClearances(end: end),
          direction: direction,
        );
        expect(beside(360, TextDirection.ltr).right, 960 - 360 - 24);
        expect(beside(360, TextDirection.rtl).left, 360 + 24);
        // 10 + 24 is less than the 48 it keeps from any edge.
        expect(beside(10, TextDirection.ltr).right, 960 - 48);
        expect(beside(10, TextDirection.rtl).left, 48);
        expect(beside(24, TextDirection.ltr).right, 960 - 48);
        expect(beside(25, TextDirection.ltr).right, 960 - 25 - 24);
      },
    );
    test('goes 12 above a bottom clearance and the keyboard, and keeps its 28 up when that is higher', () {
      expect(
        at(clearances: const NfToastClearances(bottom: 100)).bottom,
        540 - 100 - 12,
      );
      expect(
        at(clearances: const NfToastClearances(bottom: 2)).bottom,
        540 - 28,
      );
      expect(
        at(keyboard: const EdgeInsets.only(bottom: 200)).bottom,
        540 - 200 - 12,
      );
      // 16 + 12 is the 28 it keeps already, and 17 + 12 is a dp more.
      expect(
        at(clearances: const NfToastClearances(bottom: 16)).bottom,
        540 - 28,
      );
      expect(
        at(clearances: const NfToastClearances(bottom: 17)).bottom,
        540 - 29,
      );
    });
    test('moves to the top-end, 28 down or 8 under a top clearance, while the focused control overlaps the bottom slot', () {
      // The bottom slot is 672..912 by 456..512.
      const under = Rect.fromLTWH(800, 480, 100, 30);
      expect(at(focused: under).top, 28);
      expect(at(focused: under).right, 960 - 48);
      expect(at(focused: under).size, toast);
      expect(at(focused: under, direction: TextDirection.rtl).left, 48);
      expect(
        at(focused: under, clearances: const NfToastClearances(top: 80)).top,
        80 + 8,
      );
      // 20 + 8 is the 28 it keeps already, and 21 + 8 is a dp more.
      expect(
        at(focused: under, clearances: const NfToastClearances(top: 20)).top,
        28,
      );
      expect(
        at(focused: under, clearances: const NfToastClearances(top: 21)).top,
        29,
      );
      // Not under it: it stays at the bottom.
      expect(at().bottom, 540 - 28);
      expect(
        at(focused: const Rect.fromLTWH(40, 40, 100, 30)).bottom,
        540 - 28,
      );
      expect(
        at(focused: const Rect.fromLTWH(800, 300, 100, 30)).bottom,
        540 - 28,
      );
      // A control that only touches the slot's edge does not cover it, and
      // one that goes a dp into it does.
      expect(
        at(focused: const Rect.fromLTRB(800, 400, 900, 456)).bottom,
        540 - 28,
      );
      expect(at(focused: const Rect.fromLTRB(800, 400, 900, 457)).top, 28);
      expect(
        at(focused: const Rect.fromLTRB(912, 470, 960, 500)).bottom,
        540 - 28,
      );
      expect(at(focused: const Rect.fromLTRB(911, 470, 960, 500)).top, 28);
    });
  });

  group('every device', () {
    test('only a TV looks at what has focus', () {
      const under = Rect.fromLTWH(100, 780, 200, 30);
      for (final device in [
        DeviceClass.phone,
        DeviceClass.tablet,
        DeviceClass.desktop,
      ]) {
        expect(
          place(device: device, focused: under),
          place(device: device),
          reason: device.name,
        );
      }
    });
    test('a phone and a desktop are centred in right-to-left text too', () {
      for (final device in [DeviceClass.phone, DeviceClass.desktop]) {
        expect(
          place(device: device, direction: TextDirection.rtl),
          place(device: device),
          reason: device.name,
        );
      }
    });
    test('the card is always inside the window, whatever the clearances', () {
      const window = Size(500, 700);
      const huge = NfToastClearances(bottom: 5000, top: 5000, end: 5000);
      for (final device in DeviceClass.values) {
        for (final direction in TextDirection.values) {
          final card = place(
            device: device,
            area: window,
            toast: const Size(240, 60),
            clearances: huge,
            viewInsets: const EdgeInsets.only(bottom: 9000),
            direction: direction,
            focused: const Rect.fromLTWH(0, 0, 500, 700),
          );
          expect(
            [
              card.left >= 0,
              card.top >= 0,
              card.right <= window.width,
              card.bottom <= window.height,
              card.size,
            ],
            [true, true, true, true, const Size(240, 60)],
            reason: '${device.name} ${direction.name}: $card',
          );
        }
      }
    });
  });

  group('clearances', () {
    test('are values: equal when their edges are, and none owns nothing', () {
      expect(
        const NfToastClearances(bottom: 1, top: 2, end: 3, aboveKeyboard: 4),
        const NfToastClearances(bottom: 1, top: 2, end: 3, aboveKeyboard: 4),
      );
      expect(
        const NfToastClearances(aboveKeyboard: 4),
        isNot(const NfToastClearances(bottom: 4)),
      );
      expect(
        const NfToastClearances(aboveKeyboard: 4).hashCode,
        const NfToastClearances(aboveKeyboard: 4).hashCode,
      );
      expect(
        const NfToastClearances(bottom: 1).hashCode,
        const NfToastClearances(bottom: 1).hashCode,
      );
      expect(
        const NfToastClearances(bottom: 1),
        isNot(const NfToastClearances(end: 1)),
      );
      expect(
        [
          NfToastClearances.none.bottom,
          NfToastClearances.none.top,
          NfToastClearances.none.end,
          NfToastClearances.none.aboveKeyboard,
        ],
        [0, 0, 0, 0],
      );
    });
  });
}
