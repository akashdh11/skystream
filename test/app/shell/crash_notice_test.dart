/// The notice that the app closed unexpectedly the last time (plan 6F, R18): its
/// words on each device, that it waits behind the player, and the report that
/// leaves the app from it. When start-up gives it is
/// test/app/bootstrap/app_startup_test.dart's, and what is in a report is
/// test/common/diagnostics/'s.
library;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_core/sky_core.dart' show DeviceFacts, LogRing;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/crash_notice.dart';
import 'package:skystream/common/diagnostics/log_tail.dart' show LoggedEntry;
import 'package:skystream/common/diagnostics/report_outlets.dart'
    show reportOutletsProvider;
import 'package:skystream/common/diagnostics/report_writer.dart'
    show ReportWriter, reportWriterProvider;
import 'package:skystream/common/files/user_files.dart' show FilesNotAllowed;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_report_outlets.dart';
import '../../support/pump_router_app.dart';

final _l10n = AppLocalizationsEn();

void main() {
  setUpAll(loadAppTestFonts);

  late FakeReportOutlets outlets;
  late ValueNotifier<bool> playerOnTop;

  setUp(() {
    outlets = FakeReportOutlets();
    playerOnTop = ValueNotifier(false);
    addTearDown(playerOnTop.dispose);
  });

  /// The app on its first screen, and then the notice, given as start-up does.
  Future<void> tell(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    ValueNotifier<Locale>? locale,
  }) async {
    await pumpRouterApp(
      tester,
      preset: preset,
      locale: locale,
      overrides: [
        playerOnTopProvider.overrideWithValue(playerOnTop),
        reportOutletsProvider.overrideWithValue(outlets),
        reportWriterProvider.overrideWithValue(
          ReportWriter(
            version: () async => '3.0.0 +50',
            device: const DeviceFacts(
              isTv: false,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 4000,
            ),
            crashes: NoCrashes(),
            ring: LogRing(),
            system: () async => 'a system',
            read: (_) async => const <LoggedEntry>[],
            run: (work) async => work(),
          ),
        ),
      ],
    );
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
        .read(crashNoticeProvider)
        .tell();
    await settle(tester);
  }

  testWidgets('a phone says it with a button, and shares the report', (
    tester,
  ) async {
    outlets.answer = null;
    await tell(tester);
    expect(find.text(_l10n.settingsCrashNotice), findsOneWidget);
    await tester.tap(
      find.widgetWithText(NfButton, _l10n.settingsCrashNoticeShare),
    );
    await settle(tester);
    final sent = outlets.sent.single;
    expect(sent.way, 'share');
    expect(sent.name, startsWith('skystream-report-'));
    expect(sent.text, contains('3.0.0 +50'));
    final window = Offset.zero & FormFactorPreset.phonePortrait.logicalSize;
    expect(window.contains(sent.from!.topLeft), isTrue, reason: 'for an iPad');
    expect(find.text(_l10n.settingsCrashNotice), findsNothing);
    expect(find.text(_l10n.settingsReportFailed), findsNothing);
  });

  testWidgets('a desktop asks where to save the report, and says it is saved', (
    tester,
  ) async {
    await tell(tester, preset: FormFactorPreset.desktop);
    await tester.tap(
      find.widgetWithText(NfButton, _l10n.settingsCrashNoticeSave),
    );
    await settle(tester);
    expect(outlets.sent.single.way, 'save');
    expect(outlets.titles, ['Save report']);
    expect(find.text(_l10n.settingsReportSaved('report.txt')), findsOneWidget);
  });

  testWidgets('a report that could not be handed over is told', (tester) async {
    outlets.answer = const FilesNotAllowed();
    await tell(tester);
    await tester.tap(
      find.widgetWithText(NfButton, _l10n.settingsCrashNoticeShare),
    );
    await settle(tester);
    expect(find.text(_l10n.settingsReportFailed), findsOneWidget);
  });

  for (final language in ['en', 'hi', 'kn']) {
    testWidgets(
      'a TV has the way to the report in place of the button, none of '
      'it cut off: $language',
      (tester) async {
        final locale = ValueNotifier(Locale(language));
        addTearDown(locale.dispose);
        await tell(tester, preset: FormFactorPreset.tv, locale: locale);
        final l10n = lookupAppLocalizations(Locale(language));
        final way = l10n.settingsCrashNoticeWay(
          l10n.settings,
          l10n.settingsApp,
          l10n.developerOptions,
        );
        for (final text in [l10n.settingsCrashNotice, way]) {
          final drawn = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          );
          // The tests' fonts have Latin letters alone: another script is drawn
          // as squares, wider than the device's own letters.
          if (language != 'en') continue;
          expect(drawn.didExceedMaxLines, isFalse, reason: text);
        }
        expect(
          find.widgetWithText(NfButton, l10n.settingsCrashNoticeShare),
          findsNothing,
        );
      },
    );
  }

  testWidgets('behind the player it waits, and comes when the player closes', (
    tester,
  ) async {
    playerOnTop.value = true;
    await tell(tester);
    await tester.pump(const Duration(minutes: 90));
    expect(find.text(_l10n.settingsCrashNotice), findsNothing);
    playerOnTop.value = false;
    await settle(tester);
    expect(find.text(_l10n.settingsCrashNotice), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await settle(tester);
    expect(
      find.text(_l10n.settingsCrashNotice),
      findsNothing,
      reason: 'told once',
    );
  });

  testWidgets('it waits for a screen to stand on', (tester) async {
    BuildContext? navigator;
    CrashNotice(
      context: () => navigator,
      writer: () => throw UnimplementedError(),
      outlets: () => throw UnimplementedError(),
    ).tell();
    await pumpRouterApp(tester);
    expect(find.text(_l10n.settingsCrashNotice), findsNothing);
    navigator = tester.element(find.byType(Navigator).first);
    tester.binding.scheduleFrame();
    await tester.pump();
    await settle(tester);
    expect(find.text(_l10n.settingsCrashNotice), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await settle(tester);
  });
}

/// Lets a toast come in, or go.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}
