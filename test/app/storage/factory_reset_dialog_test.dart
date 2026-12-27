/// The question before a Factory Reset, and what shows while it works and when
/// something is in its way (plan 6F, Task 6F-9a). It stands on nothing but a
/// Navigator, as on the page of a failed start.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfButtonStyle, NfCheckRow, NfSpinner;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/app/bootstrap/bare_app.dart';
import 'package:skystream/app/storage/factory_reset.dart';
import 'package:skystream/app/storage/factory_reset_dialog.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

/// A reset whose answers the test gives.
final class _Reset implements FactoryReset {
  /// The obstacles [prepare] meets, one for each time it is asked.
  List<ResetObstacle?> prepared = [null];

  /// What [prepare] and [finish] wait for.
  Future<void>? gate;

  /// What [finish] comes back with, one for each time it is asked.
  List<ResetObstacle> ended = [ResetObstacle.system];

  final passed = <Set<ResetObstacle>>[];
  final passedAtTheEnd = <Set<ResetObstacle>>[];
  final finished = <Locale>[];
  int pages = 0;

  @override
  Future<ResetObstacle?> prepare(Set<ResetObstacle> passed) async {
    this.passed.add(passed);
    await gate;
    return prepared.length > 1 ? prepared.removeAt(0) : prepared.single;
  }

  @override
  Future<ResetObstacle> finish(
    Locale locale, {
    Set<ResetObstacle> passed = const {},
  }) async {
    finished.add(locale);
    passedAtTheEnd.add(passed);
    await gate;
    return ended.length > 1 ? ended.removeAt(0) : ended.single;
  }

  @override
  Future<void> openAppSettings() async => pages++;
}

void main() {
  late _Reset reset;

  setUp(() => reset = _Reset());

  /// An app of one page with one button on it, which opens the question.
  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale locale = const Locale('en'),
  }) async {
    tester.view
      ..physicalSize = preset.physicalSize
      ..devicePixelRatio = preset.physicalSize.width / preset.logicalSize.width;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BareApp(
        facts: DeviceFacts(
          isTv: preset.isTv,
          isDesktopOs: preset.isDesktopOs,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 4096,
        ),
        locale: locale,
        page: Builder(
          builder: (context) => Center(
            child: NfButton(
              label: 'open',
              autofocus: true,
              stopId: 'open',
              style: NfButtonStyle.tonal,
              onPressed: () => unawaited(askFactoryReset(context, reset)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(NfButton, label);

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(button(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// Opens the question, ticks it and says yes.
  Future<void> sayYes(WidgetTester tester) async {
    await tap(tester, 'open');
    await tester.tap(find.byType(NfCheckRow));
    await tester.pumpAndSettle();
    await tap(tester, _l10n.factoryReset);
  }

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
  ]) {
    testWidgets(
      '${preset.name}: it says what goes, what stays and that the app '
      'closes, and does nothing without the tick',
      (tester) async {
        await pump(tester, preset: preset);
        await tap(tester, 'open');
        expect(find.text(_l10n.factoryResetDialogTitle), findsOneWidget);
        expect(
          find.textContaining(_l10n.factoryResetDialogContent),
          findsOneWidget,
        );
        expect(
          find.textContaining('Finished downloads stay on this device'),
          findsOneWidget,
        );
        await tap(tester, _l10n.factoryReset);
        expect(reset.passed, isEmpty);
        expect(find.text(_l10n.factoryResetDialogTitle), findsOneWidget);

        await tap(tester, 'Cancel');
        expect(find.text(_l10n.factoryResetDialogTitle), findsNothing);
        expect(reset.passed, isEmpty);
      },
    );
  }

  testWidgets(
    'after the tick and a yes it works, in the language that is read, '
    'and there is no way back once the data goes',
    (tester) async {
      final gate = Completer<void>();
      reset.gate = gate.future;
      await pump(tester, locale: const Locale('hi'));
      await tap(tester, 'open');
      await tester.tap(find.byType(NfCheckRow));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NfButton).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(reset.passed, [isEmpty]);
      expect(reset.finished, isEmpty);

      final data = Completer<void>();
      reset.gate = data.future;
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(reset.finished, [const Locale('hi')]);
      expect(
        tester.widget<NfButton>(find.byType(NfButton).last).onPressed,
        isNull,
        reason: 'Cancel is off',
      );
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NfSpinner), findsOneWidget);
      data.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('left while it prepares, nothing more goes', (tester) async {
    final gate = Completer<void>();
    reset.gate = gate.future;
    await pump(tester);
    await sayYes(tester);
    expect(find.text('Clearing…'), findsOneWidget);
    await tester.tap(button('Cancel'));
    // It answers while the alert still closes.
    await tester.pump(const Duration(milliseconds: 20));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Clearing…'), findsNothing);
    expect(reset.finished, isEmpty);
  });

  /// What whoever cancels a reset that has begun has to know.
  const downloadsOff = 'Downloads work again once you restart SkyStream.';

  const signIns =
      "Your sign-ins couldn't be deleted: the system's password store is locked "
      "or isn't answering.";

  testWidgets('a store that is shut can be tried again, or left out', (
    tester,
  ) async {
    const obstacle = ResetObstacle.signIns;
    reset.prepared = [obstacle, obstacle, null];
    await pump(tester);
    await sayYes(tester);
    expect(find.text(signIns), findsOneWidget);
    expect(reset.finished, isEmpty);
    await tap(tester, 'Retry');
    expect(reset.passed, [isEmpty, isEmpty]);
    expect(find.text(signIns), findsOneWidget);
    await tap(tester, 'Delete the rest');
    expect(reset.passed.last, {obstacle});
    expect(reset.passedAtTheEnd, [
      {obstacle},
    ]);
  });

  testWidgets('or everything is left as it is', (tester) async {
    reset.prepared = [ResetObstacle.signIns];
    await pump(tester);
    await sayYes(tester);
    await tap(tester, 'Cancel');
    await tester.pumpAndSettle();
    expect(find.text(signIns), findsNothing);
    expect(reset.finished, isEmpty);
  });

  testWidgets('downloads that stay can be tried again, or left out', (
    tester,
  ) async {
    const says = "Unfinished downloads couldn't be deleted. $downloadsOff";
    const obstacle = ResetObstacle.downloads;
    reset.ended = [obstacle, obstacle, ResetObstacle.system];
    await pump(tester);
    await sayYes(tester);
    expect(find.text(says), findsOneWidget);
    await tap(tester, 'Retry');
    expect(reset.passedAtTheEnd, [isEmpty, isEmpty]);
    expect(find.text(says), findsOneWidget);
    await tap(tester, 'Delete the rest');
    expect(reset.passedAtTheEnd.last, {obstacle});
    expect(find.text(says), findsNothing);
  });

  testWidgets('nothing can be written: before it began nothing was changed, '
      'and after that the downloads may be gone', (tester) async {
    const nothing =
        "Couldn't reset. Nothing was changed. It may need some free space.";
    const stopped =
        'The reset stopped. Unfinished downloads may be gone, and everything '
        'else is as it was. Free some space and try again. $downloadsOff';
    reset
      ..prepared = [ResetObstacle.storage, null, ResetObstacle.storage]
      ..ended = [ResetObstacle.storage];
    await pump(tester);
    await sayYes(tester);
    expect(find.text(nothing), findsOneWidget);
    expect(button('Delete the rest'), findsNothing);
    expect(reset.finished, isEmpty);
    await tap(tester, 'Retry');
    expect(reset.finished, hasLength(1));
    expect(find.text(stopped), findsOneWidget);
    expect(button('Delete the rest'), findsNothing);
    await tap(tester, 'Retry');
    expect(reset.finished, hasLength(1));
    expect(find.text(stopped), findsOneWidget);
  });

  testWidgets("Android's no leads to the system's own page", (tester) async {
    await pump(tester);
    await sayYes(tester);
    expect(
      find.text(
        "Android didn't let SkyStream delete its data. Its own settings page "
        'can: Storage, then Clear data. $downloadsOff',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Open app settings');
    expect(reset.pages, 1);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(button('Open app settings'), findsNothing);
  });

  testWidgets('on a TV the remote does it all, from the tick on, and the focus '
      'comes back', (tester) async {
    reset.prepared = [ResetObstacle.signIns, null];
    await pump(tester, preset: FormFactorPreset.tv);
    expectFocus('open');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(focusedStopId(), endsWith('form.sure'));
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(tester.widget<NfCheckRow>(find.byType(NfCheckRow)).value, isTrue);
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(focusedStopId(), contains('form.'));
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expect(focusedStopId(), endsWith('form.reset'));
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(
      focusedStopId(),
      endsWith('alert.cancel'),
      reason: 'it stays where it was while the reset was at work',
    );
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expectFocus('open');
    expect(reset.finished, isEmpty);
  });

  testWidgets('at 200 % text nothing is cut on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    reset.prepared = [ResetObstacle.signIns];
    await pump(tester);
    await tap(tester, 'open');
    await tester.ensureVisible(find.byType(NfCheckRow));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NfCheckRow));
    await tester.pumpAndSettle();
    await tester.ensureVisible(button(_l10n.factoryReset));
    await tester.pumpAndSettle();
    await tap(tester, _l10n.factoryReset);
    expect(button('Delete the rest'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
