// What a page says while the Wi-Fi wants a sign-in (B14).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfAction, NfEmptyState, NfIcons, NfToastHost;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/net/sign_in_probe.dart';
import 'package:skystream/common/net/wifi_sign_in.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/fake_sign_in_probe.dart';

final _l10n = AppLocalizationsEn();

void main() {
  late FakeSignInProbe probe;
  late int retries;

  /// The stop that had the focus as the page last tried again.
  String? focusAtRetry;

  setUp(() {
    probe = FakeSignInProbe()..holds = true;
    retries = 0;
    focusAtRetry = null;
  });

  /// A page that failed, with its Retry and, with [also], what helps offline.
  /// While [loads] is true it shows nothing.
  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    bool also = false,
    ValueNotifier<bool>? loads,
  }) async {
    final retry = NfAction(
      label: 'Retry',
      stopId: 'page-retry',
      onPressed: () {
        retries++;
        focusAtRetry = focusedStopId();
      },
    );
    final failed = WifiSignInOr(
      retry: retry,
      also: also
          ? NfAction(label: 'Saved', stopId: 'page-saved', onPressed: () {})
          : null,
      child: NfEmptyState(
        icon: NfIcons.alert,
        title: "Couldn't load",
        primary: retry,
      ),
    );
    await pumpAppScreen(
      tester,
      Center(
        child: loads == null
            ? failed
            : ValueListenableBuilder(
                valueListenable: loads,
                builder: (_, isLoading, _) =>
                    isLoading ? const SizedBox.shrink() : failed,
              ),
      ),
      preset: preset,
      overrides: [signInProbeProvider.overrideWithValue(probe)],
      around: (navigator) =>
          NfToastHost(suppressed: ValueNotifier(false), child: navigator),
    );
    await tester.pump();
  }

  /// The system's answer lands.
  Future<void> land(WidgetTester tester, {required bool wanted}) async {
    probe.land(wanted: wanted);
    await tester.pump();
    await tester.pump();
  }

  /// The person comes back to the app.
  Future<void> comeBack(WidgetTester tester) async {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  }

  testWidgets('says its own while the system is asked, once, and after a '
      '"no"', (tester) async {
    await pump(tester);
    expect(probe.asks, 1);
    expect(find.text("Couldn't load"), findsOneWidget);
    await land(tester, wanted: false);
    expect(find.text("Couldn't load"), findsOneWidget);
    expect(find.text(_l10n.wifiSignInTitle), findsNothing);
    expect(probe.asks, 1);
    expect(retries, 0);
  });

  testWidgets('says that the Wi-Fi wants a sign-in, opens it, and tries again '
      'by itself once the person is back and signed in', (tester) async {
    await pump(tester, also: true);
    await land(tester, wanted: true);
    expect(find.text("Couldn't load"), findsNothing);
    expect(find.text(_l10n.wifiSignInTitle), findsOneWidget);
    expect(find.text(_l10n.wifiSignInBody), findsOneWidget);
    expect(findStop('page-saved'), findsOneWidget);

    await tester.tap(find.text(_l10n.wifiSignInOpen));
    await tester.pump();
    expect(probe.opened, 1);
    expect(retries, 0);

    // Back without a sign-in.
    await comeBack(tester);
    await land(tester, wanted: true);
    expect(find.text(_l10n.wifiSignInTitle), findsOneWidget);
    expect(retries, 0);

    await comeBack(tester);
    await land(tester, wanted: false);
    expect(retries, 1);
    expect(find.text(_l10n.wifiSignInTitle), findsNothing);
    expect(find.text("Couldn't load"), findsOneWidget);
  });

  testWidgets("the page's Retry stays beside it", (tester) async {
    await pump(tester);
    await land(tester, wanted: true);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retries, 1);
    expect(probe.opened, 0);
  });

  testWidgets('where nothing opens, a toast names the settings', (
    tester,
  ) async {
    probe.opens = false;
    await pump(tester);
    await land(tester, wanted: true);
    await tester.tap(find.text(_l10n.wifiSignInOpen));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(_l10n.wifiSignInNotOpened), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets(
    'on a TV the remote stays on Retry as the message comes; from the '
    'way to the sign-in it is on Retry as the page tries again by itself',
    (tester) async {
      await pump(tester, preset: FormFactorPreset.tv);
      await tester.pumpAndSettle();
      expectFocus('page-retry');
      await land(tester, wanted: true);
      await tester.pumpAndSettle();
      expectFocus('page-retry');
      await press(tester, 'O');
      expect(retries, 1);
      expect(probe.opened, 0);

      await press(tester, 'L');
      expectFocus('page-retry.sign-in');
      await press(tester, 'O');
      expect(probe.opened, 1);
      expect(retries, 1);

      await comeBack(tester);
      await land(tester, wanted: false);
      await tester.pumpAndSettle();
      expect(retries, 2);
      expect(focusAtRetry, 'page-retry');
      expectFocus('page-retry');
    },
  );

  testWidgets('a finger that is on Retry as the message comes opens nothing', (
    tester,
  ) async {
    await pump(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Retry')),
    );
    await land(tester, wanted: true);
    await finger.up();
    await tester.pump();
    expect(probe.opened, 0);
    expect(retries, 0);
  });

  testWidgets('a page that fails again after the sign-in tries no more by '
      'itself', (tester) async {
    final loads = ValueNotifier(false);
    addTearDown(loads.dispose);
    await pump(tester, loads: loads);
    await land(tester, wanted: true);
    await comeBack(tester);
    await land(tester, wanted: false);
    expect(retries, 1);
    for (var i = 0; i < 3; i++) {
      loads.value = true;
      await tester.pump();
      loads.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    expect(retries, 1);
    expect(find.text("Couldn't load"), findsOneWidget);
    // The "no" is still young.
    expect(probe.asks, 2);
  });

  testWidgets('what the system said about another failure neither shows here '
      'nor has the page try again', (tester) async {
    final loads = ValueNotifier(true);
    addTearDown(loads.dispose);
    await pump(tester, loads: loads);
    final app = ProviderScope.containerOf(
      tester.element(find.byType(NfToastHost)),
      listen: false,
    );
    final asked = app.read(wifiSignInProvider.notifier).ask();
    probe.land(wanted: true);
    await asked;
    expect(app.read(wifiSignInProvider), isTrue);

    loads.value = false;
    await tester.pump();
    expect(find.text("Couldn't load"), findsOneWidget);
    await land(tester, wanted: false);
    expect(find.text("Couldn't load"), findsOneWidget);
    expect(retries, 0);
  });

  testWidgets('an answer that comes once the page has gone is for nobody', (
    tester,
  ) async {
    final loads = ValueNotifier(false);
    addTearDown(loads.dispose);
    await pump(tester, loads: loads);
    loads.value = true;
    await tester.pump();
    await land(tester, wanted: true);
    expect(find.text(_l10n.wifiSignInTitle), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final locale in AppLocalizations.supportedLocales.where(
    (it) => const {'en', 'hi', 'kn'}.contains(it.languageCode),
  )) {
    testWidgets(
      'fits a phone in $locale, with three buttons and in large text',
      (tester) async {
        final l10n = lookupAppLocalizations(locale);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final scale in const [1.0, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await pumpAppScreen(
            tester,
            SingleChildScrollView(
              child: WifiSignInOr(
                key: ValueKey(scale),
                retry: NfAction(
                  label: l10n.retry,
                  stopId: 'r',
                  onPressed: () {},
                ),
                also: NfAction(
                  label: l10n.goToDownloads,
                  stopId: 'd',
                  onPressed: () {},
                ),
                child: const SizedBox.shrink(),
              ),
            ),
            locale: locale,
            overrides: [signInProbeProvider.overrideWithValue(probe)],
          );
          await tester.pump();
          await land(tester, wanted: true);
          expect(tester.takeException(), isNull, reason: '$scale');
          for (final stop in ['r.sign-in', 'r', 'd']) {
            final button = tester.getRect(findStop(stop));
            expect(
              button.left,
              greaterThanOrEqualTo(0),
              reason: '$scale $stop',
            );
            expect(
              button.right,
              lessThanOrEqualTo(390),
              reason: '$scale $stop',
            );
          }
        }
      },
    );
  }
}
