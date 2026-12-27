// What the player says in passing stands on mpv's screen where the app's own
// toasts do, and looks like them.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfTheme, NfToast, NfToastController, NfToastKind;
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/toast_scene.dart';
import 'package:skystream/features/player/presentation/screen/player_toasts.dart';
import 'package:skystream/features/player/presentation/view_models/next_card.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/osd_scene_painter.dart';
import 'panel/osd_panel_picture.dart';

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  const short = 'पिछला source वापस';
  const long =
      'The film went on in the source before, because the new one could not be '
      'opened. Other sources are in the panel, below the subtitles.';

  for (final device in [DeviceClass.desktop, DeviceClass.tv]) {
    for (final (direction, name, said, bars, letters, panel, width, next) in [
      (TextDirection.ltr, 'short', short, false, 1.0, false, 960.0, false),
      (TextDirection.ltr, 'long', long, true, 1.0, false, 960.0, false),
      (TextDirection.rtl, 'long', long, false, 1.0, false, 960.0, false),
      (TextDirection.ltr, 'large', long, true, 1.6, false, 960.0, false),
      // Beside the options panel, or over it.
      (TextDirection.ltr, 'beside', long, false, 1.0, true, 960.0, false),
      (TextDirection.rtl, 'beside', long, false, 1.0, true, 960.0, false),
      // Over the card of the next episode, where there is no room beside it.
      (TextDirection.ltr, 'next', long, true, 1.0, false, 960.0, true),
      (TextDirection.rtl, 'next', long, false, 1.0, false, 960.0, true),
      if (device == DeviceClass.desktop)
        (TextDirection.ltr, 'over', short, false, 1.0, true, 560.0, false),
    ]) {
      testWidgets('$name, ${direction.name}: ${device.name}', (tester) async {
        final screen = Size(width, 540);
        tester.view
          ..physicalSize = screen
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final scaler = TextScaler.linear(letters);
        final toast = NfToast(
          said,
          kind: panel ? NfToastKind.error : NfToastKind.info,
        );
        final toasts = NfToastController()..show(toast);
        addTearDown(toasts.dispose);
        final mode = ValueNotifier(bars ? ChromeMode.full : ChromeMode.hidden);
        final metrics = PlayerMetrics(
          device: device,
          window: screen,
          textScaler: scaler,
        );
        final card = !next
            ? null
            : NextCardForm.placeOf(
                const Size(372, 160),
                metrics,
                bottom: metrics.askBottom(bars: bars),
                direction: direction,
              );
        await tester.pumpWidget(
          MaterialApp(
            theme: NfTheme.build(device: device),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: scaler),
              child: Directionality(textDirection: direction, child: child!),
            ),
            home: PlayerToasts(
              device: device,
              toasts: toasts,
              starting: false,
              mode: mode,
              unlockUp: const AlwaysStoppedAnimation(false),
              panelUp: AlwaysStoppedAnimation(panel),
              cornerAt: AlwaysStoppedAnimation(card),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        final look = OsdLook(
          metrics,
          scale: 1,
          measure: OsdTextMeasurer.loaded!,
          direction: direction,
        );
        final scene = toastScene(
          look,
          toast,
          mode: mode.value,
          panelUp: panel,
          corner: card,
        );
        final shown = tester.getRect(
          find
              .ancestor(
                of: find.text(said),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is DecoratedBox &&
                      (widget.decoration as BoxDecoration).border != null,
                ),
              )
              .first,
        );
        await savePictures(
          tester,
          'toast $name ${device.name} ${direction.name}',
          [scene],
          of: shown.inflate(20),
        );
        final drawn = (scene.children.first as OsdBox).rect;
        void near(double drawn, double app, String what) =>
            expect(drawn, closeTo(app, 2.5 * letters), reason: what);
        near(drawn.left, shown.left, 'its left edge');
        near(drawn.right, shown.right, 'its right edge');
        near(drawn.top, shown.top, 'its top');
        near(drawn.bottom, shown.bottom, 'its bottom');
        if (card != null) expect(drawn.overlaps(card), isFalse);
        expectDrawnAs(
          tester,
          find.byType(PlayerToasts),
          [scene],
          look.measure,
          by: 2.5 * letters,
        );
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
