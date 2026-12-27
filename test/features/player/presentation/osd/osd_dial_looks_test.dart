// The dial on mpv's screen stands beside the app's own, each drawn from the same
// value.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, InputModalityScope, NfTheme;
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/features/player/presentation/osd/osd_dial.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/screen/player_look.dart';
import 'package:skystream/features/player/presentation/screen/value_dial_view.dart';
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/value_dial.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/osd_scene_painter.dart';
import 'panel/osd_panel_picture.dart';

const _button = Rect.fromLTWH(1200, 740, 48, 48);

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  for (final device in [DeviceClass.desktop, DeviceClass.tv]) {
    for (final locale in const [Locale('en'), Locale('ar'), Locale('hi')]) {
      for (final text in locale.languageCode == 'en' ? [1.0, 1.6] : [1.0]) {
        for (final (name, make)
            in <(String, ValueDial? Function(AppLocalizations))>[
              (
                'speed',
                (l10n) => ValueDial.speed(
                  l10n,
                  rate: 1.25,
                  minRate: 0.25,
                  maxRate: 4,
                ),
              ),
              (
                'volume',
                (l10n) =>
                    ValueDial.volume(l10n, level: 140, min: 100, max: 200),
              ),
              (
                'volume at its end',
                (l10n) => ValueDial.volume(l10n, level: 200, min: 0, max: 200),
              ),
            ]) {
          testWidgets('$name: ${device.name}, ${locale.languageCode}, $text', (
            tester,
          ) async {
            final screen = device == DeviceClass.tv
                ? const Size(960, 540)
                : const Size(1440, 810);
            tester.view
              ..physicalSize = screen
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            late BuildContext context;
            await tester.pumpWidget(
              MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: NfTheme.build(device: device),
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery.withClampedTextScaling(
                  minScaleFactor: text,
                  maxScaleFactor: text,
                  child: InputModalityScope(
                    television: device == DeviceClass.tv,
                    child: child!,
                  ),
                ),
                home: PlayerLook(
                  device: device,
                  child: Builder(
                    builder: (inside) {
                      context = inside;
                      return const SizedBox.expand();
                    },
                  ),
                ),
              ),
            );
            final shown = ValueNotifier(make(AppLocalizations.of(context)!));
            addTearDown(shown.dispose);
            Future<void> set(int value) async {}
            unawaited(
              showValueDial(context, dial: shown, set: set, anchor: _button),
            );
            await tester.pumpAndSettle();

            final l10n = AppLocalizations.of(context)!;
            final dial = OsdDial(l10n: () => l10n, onFilmKey: (_, _, _) {});
            addTearDown(dial.dispose);
            final look = OsdLook(
              PlayerMetrics(
                device: device,
                window: screen,
                textScaler: TextScaler.linear(text),
              ),
              scale: 1,
              measure: OsdTextMeasurer.loaded!,
              direction: Directionality.of(context),
            );
            unawaited(
              dial.open(
                PlayerDial(from: PlayerStop.speed, shown: shown, set: set),
                device: device,
                anchor: (_) => _button,
                byKey: device == DeviceClass.tv,
              ),
            );
            final scene = dial.scene(look)!;
            final sheet = tester.getRect(
              find.byKey(const ValueKey('nf.surface')).first,
            );
            await savePictures(
              tester,
              'dial $name ${device.name} ${locale.languageCode} $text',
              [scene],
              of: sheet.inflate(20),
            );
            final ground = partsOf(scene)
                .map((found) => found.$1)
                .whereType<OsdBox>()
                .firstWhere((part) => part.id == 'dial.ground')
                .rect;
            void near(double drawn, double app, String what) =>
                expect(drawn, closeTo(app, 2), reason: what);
            near(ground.left, sheet.left, 'its left edge');
            near(ground.top, sheet.top, 'its top');
            near(ground.right, sheet.right, 'its right edge');
            near(ground.bottom, sheet.bottom, 'its bottom');
            expectDrawnAs(
              tester,
              find.byType(ValueDialView),
              [scene],
              look.measure,
              by: 2.5 * text,
              // A TV's button grows by a tenth in the app's own window as it takes
              // the focus.
              iconBy: device == DeviceClass.tv ? 1.5 : 1,
            );
          });
        }
      }
    }
  }
}
