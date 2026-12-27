// The line between two videos on mpv's screen stands beside the app's own.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, InputModalityScope, NfSpinner, NfTheme;
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/features/player/presentation/osd/osd_between.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/screen/between_line.dart';
import 'package:skystream/features/player/presentation/screen/player_look.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/osd_scene_painter.dart';
import 'panel/osd_panel_picture.dart';

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  const short = 'Nimbus · 2160p';
  const long =
      'Nimbus · 2160p · HDR10 · Dolby Atmos · English, Hindi, Tamil and Telugu '
      'with subtitles in eleven languages · from the third of nine servers';

  for (final device in [DeviceClass.desktop, DeviceClass.tv]) {
    for (final locale in const [Locale('en'), Locale('ar'), Locale('hi')]) {
      for (final (name, source, text) in [
        ('short', short, 1.0),
        ('long', long, 1.0),
        if (locale.languageCode == 'en') ('long and large', long, 1.6),
      ]) {
        testWidgets('$name: ${device.name}, ${locale.languageCode}', (
          tester,
        ) async {
          const screen = Size(960, 540);
          tester.view
            ..physicalSize = screen
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final metrics = PlayerMetrics(
            device: device,
            window: screen,
            textScaler: TextScaler.linear(text),
          );
          late StartupModel model;
          late TextDirection direction;
          await tester.pumpWidget(
            MaterialApp(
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
                  builder: (context) {
                    direction = Directionality.of(context);
                    model = StartupModel.of(
                      StartupFacts(
                        sourceName: source,
                        rows: const [
                          StartupRow(
                            label: 'Nimbus',
                            reachability: SourceReachability.notChecked,
                          ),
                        ],
                        overPicture: true,
                      ),
                      AppLocalizations.of(context)!,
                      device: device,
                    );
                    return BetweenLine(metrics: metrics, model: model);
                  },
                ),
              ),
            ),
          );
          expect(model.full, isFalse);

          final look = OsdLook(
            metrics,
            scale: 1,
            measure: OsdTextMeasurer.loaded!,
            direction: direction,
          );
          final layout = BetweenLayout(look, model.line);
          final scenes = [layout.scene(), layout.spinner(0.1)];
          final pill = tester.getRect(
            find
                .descendant(
                  of: find.byType(BetweenLine),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          await savePictures(
            tester,
            'between $name ${device.name} ${locale.languageCode}',
            scenes,
            of: pill.inflate(20),
          );
          void near(double drawn, double app, String what) =>
              expect(drawn, closeTo(app, 2.5 * text), reason: what);
          near(layout.pill.left, pill.left, 'its left edge');
          near(layout.pill.right, pill.right, 'its right edge');
          near(layout.pill.top, pill.top, 'its top');
          near(layout.pill.bottom, pill.bottom, 'its bottom');
          expectDrawnAs(
            tester,
            find.byType(BetweenLine),
            scenes,
            look.measure,
            by: 2.5 * text,
          );
          final wheel = tester.getRect(find.byType(NfSpinner));
          final arc = layout.spinner(0).children.single as OsdArc;
          near(arc.center.dx, wheel.center.dx, 'the spinner');
          near(arc.center.dy, wheel.center.dy, 'the spinner');
          near(arc.radius * 2, wheel.width, 'the size of the spinner');
          expect(arc.color, metrics.icon);
        });
      }
    }
  }
}
