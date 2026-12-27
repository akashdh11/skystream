// The dialog about a newer version (plan 6F, rulings R15 and R16): what it says
// at each step, what its buttons do, and what closing it means. When it comes by
// itself is test/app/shell/update_prompt_test.dart's.
import 'dart:io' show File;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfAlert, NfButton, NfProgressBar;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/updates/app_update.dart' show UpdateState;
import 'package:skystream/common/updates/update_check.dart' show UpdateProblem;
import 'package:skystream/common/updates/update_dialog.dart';
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/common/updates/release.dart' show ReleaseFile;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/browser_probe.dart';
import '../../support/fake_updates.dart';
import '../../support/pump_router_app.dart';

final _l10n = AppLocalizationsEn();

void main() {
  setUpAll(loadAppTestFonts);

  late ProviderContainer app;

  /// The app with the dialog of [updates] over its first screen.
  Future<void> open(
    WidgetTester tester,
    FakeUpdates updates, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    bool byBrowser = false,
    Locale? locale,
  }) async {
    await pumpRouterApp(
      tester,
      preset: preset,
      locale: locale == null ? null : ValueNotifier(locale),
      overrides: [
        ...updates.overrides(byBrowser: byBrowser),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +120'),
      ],
    );
    final page = tester.element(find.byType(Navigator).first);
    app = ProviderScope.containerOf(page);
    await app.read(keptAppVersionProvider.future);
    app.read(updateDialogProvider).show(page).ignore();
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(NfButton, label);

  Future<void> press1(WidgetTester tester, String label) async {
    await tester.tap(button(label));
    await tester.pumpAndSettle();
  }

  String? declined() =>
      app.read(preferencesProvider).peek(PrefKeys.declinedUpdateTag);

  testWidgets('it says what there is, what runs, and what is new in plain '
      'words', (tester) async {
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    expect(find.text(_l10n.updateAvailableTag('v3.1.0')), findsOneWidget);
    expect(find.text(_l10n.updateYouHave('3.0.0')), findsOneWidget);
    expect(find.text(_l10n.updateWhatsNew), findsOneWidget);
    expect(find.textContaining('Faster search'), findsOneWidget);
    expect(find.textContaining('##'), findsNothing);
    expect(find.textContaining('a.example'), findsNothing);
  });

  testWidgets('a release without notes has no caption for them', (
    tester,
  ) async {
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0', notes: '')));
    expect(find.text(_l10n.updateWhatsNew), findsNothing);
  });

  testWidgets('Later remembers this release', (tester) async {
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    await press1(tester, _l10n.later);
    expect(find.byType(NfAlert), findsNothing);
    expect(declined(), 'v3.1.0');
  });

  testWidgets('Back is the same as Later', (tester) async {
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NfAlert), findsNothing);
    expect(declined(), 'v3.1.0');
  });

  testWidgets('a tap beside it is no answer', (tester) async {
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(NfAlert), findsOneWidget);
  });

  testWidgets('the file is fetched, shown on its way, and goes to the '
      'installer when it is there', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    expect(updates.fetched, ['skystream-android-universal.apk']);

    updates.file = const UpdateFileComing('v3.1.0', 42);
    await tester.pumpAndSettle();
    expect(find.text('42%'), findsOneWidget);
    expect(
      tester.widget<NfProgressBar>(find.byType(NfProgressBar)).value,
      0.42,
    );
    expect(button(_l10n.later), findsNothing);
    expect(updates.installed, 0);

    updates.file = FakeUpdates.ready;
    await tester.pumpAndSettle();
    expect(updates.installed, 1);
    expect(find.text(_l10n.updateReady('3.1.0')), findsOneWidget);
    expect(button(_l10n.install), findsOneWidget);
  });

  testWidgets('hidden while it comes, it is no answer to the release', (
    tester,
  ) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    await press1(tester, _l10n.updateHide);
    expect(find.byType(NfAlert), findsNothing);
    expect(declined(), isNull);
    expect(
      app.read(updateDownloadProvider),
      const UpdateFileComing('v3.1.0', 0),
    );
  });

  testWidgets('a download that failed says why, can be tried again, and is no '
      'answer to the release', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    for (final (why, says) in [
      (UpdateFileProblem.noNetwork, _l10n.updateNoNetwork),
      (UpdateFileProblem.stopped, _l10n.updateStopped),
      (UpdateFileProblem.damaged, _l10n.updateDamaged),
      (UpdateFileProblem.noRoom, _l10n.updateNoRoom('85 MB')),
    ]) {
      updates.file = UpdateFileFailed('v3.1.0', why, size: 85000000);
      await tester.pumpAndSettle();
      expect(find.text(says), findsOneWidget);
    }
    await press1(tester, _l10n.retry);
    expect(updates.fetched, hasLength(2));

    updates.file = const UpdateFileFailed('v3.1.0', UpdateFileProblem.stopped);
    await tester.pumpAndSettle();
    await press1(tester, _l10n.later);
    expect(declined(), isNull);
  });

  testWidgets('one that came damaged may have been put right: GitHub is asked '
      'again before it is fetched again', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    updates.file = const UpdateFileFailed('v3.1.0', UpdateFileProblem.damaged);
    await tester.pumpAndSettle();

    updates.problem = UpdateProblem.noNetwork;
    await press1(tester, _l10n.retry);
    expect(find.text(_l10n.updateCheckNoNetwork), findsOneWidget);
    expect(updates.fetched, hasLength(1));

    updates
      ..problem = null
      ..published = releaseOf(
        'v3.1.0',
        files: [
          ReleaseFile(
            name: 'skystream-android-universal-2.apk',
            address: Uri.parse('https://github.example/again.apk'),
            size: null,
          ),
        ],
      );
    await press1(tester, _l10n.retry);
    expect(updates.checks, 2);
    expect(updates.fetched.last, 'skystream-android-universal-2.apk');
  });

  group('a version of which an earlier run left the file, that is gone', () {
    /// The dialog after Install, on a device that has cleared the file away.
    Future<FakeUpdates> openGone(WidgetTester tester) async {
      final updates = FakeUpdates(state: const UpdateState(newer: 'v3.1.0'))
        ..installs = InstallAnswer.gone;
      await open(tester, updates);
      expect(find.byType(NfAlert), findsNothing);
      updates.file = FakeUpdates.ready;
      app
          .read(updateDialogProvider)
          .show(tester.element(find.byType(Navigator).first))
          .ignore();
      await tester.pumpAndSettle();
      await press1(tester, _l10n.install);
      expect(find.text(_l10n.updateGone), findsOneWidget);
      return updates;
    }

    testWidgets('says so, and is no answer to the release', (tester) async {
      await openGone(tester);
      await press1(tester, _l10n.later);
      expect(declined(), isNull);
    });

    testWidgets('says why GitHub gave no other, and then takes the newest', (
      tester,
    ) async {
      final updates = await openGone(tester);
      updates.problem = UpdateProblem.tooMany;
      await press1(tester, _l10n.updateNow);
      expect(find.text(_l10n.updateCheckTooMany), findsOneWidget);
      expect(updates.fetched, isEmpty);

      updates
        ..problem = null
        ..published = releaseOf('v3.2.0');
      await press1(tester, _l10n.retry);
      expect(find.text(_l10n.updateAvailableTag('v3.2.0')), findsOneWidget);
      expect(
        app.read(updateDownloadProvider),
        const UpdateFileComing('v3.2.0', 0),
      );

      // Later is then an answer to that one, and not to the first.
      updates
        ..installs = InstallAnswer.begun
        ..file = UpdateFileReady('v3.2.0', File('/none/update.apk'));
      await tester.pumpAndSettle();
      await press1(tester, _l10n.later);
      expect(declined(), 'v3.2.0');
    });

    testWidgets('closed at that, it is no answer either', (tester) async {
      final updates = await openGone(tester);
      updates.problem = UpdateProblem.noNetwork;
      await press1(tester, _l10n.updateNow);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NfAlert), findsNothing);
      expect(declined(), isNull);
    });

    testWidgets('goes with a word when the release was taken back', (
      tester,
    ) async {
      await openGone(tester);
      await tester.tap(button(_l10n.updateNow));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NfAlert), findsNothing);
      expect(find.textContaining('Up to date'), findsOneWidget);
      expect(declined(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  });

  testWidgets('hidden, it opens no installer any more, also not while it is '
      'still going', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    await tester.tap(button(_l10n.updateHide));
    await tester.pump(const Duration(milliseconds: 30));
    updates.file = FakeUpdates.ready;
    await tester.pumpAndSettle();
    expect(updates.installed, 0);
  });

  testWidgets('behind another app it opens no installer either, and has its '
      'button for who comes back', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    const away = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    away.forEach(tester.binding.handleAppLifecycleStateChanged);
    updates.file = FakeUpdates.ready;
    await tester.pump();
    for (final state in [...away.reversed.skip(1), AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(updates.installed, 0);
    await press1(tester, _l10n.install);
    expect(updates.installed, 1);
  });

  testWidgets('a screen reader hears once that it is on its way', (
    tester,
  ) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates);
    await press1(tester, _l10n.updateNow);
    expect(
      tester.getSemantics(find.bySemanticsLabel(_l10n.downloadingUpdate)),
      isSemantics(isLiveRegion: true, label: _l10n.downloadingUpdate),
    );
  });

  testWidgets('its notes keep the direction of their own language', (
    tester,
  ) async {
    await open(
      tester,
      FakeUpdates.newer(releaseOf('v3.1.0')),
      locale: const Locale('ar'),
    );
    final notes = find.textContaining('Faster search');
    expect(Directionality.of(tester.element(notes)), TextDirection.rtl);
    expect(tester.widget<Text>(notes).textDirection, TextDirection.ltr);
  });

  testWidgets('a person who does not let it install others is told how', (
    tester,
  ) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'))
      ..installs = InstallAnswer.notAllowed;
    await open(tester, updates);
    updates.file = FakeUpdates.ready;
    await tester.pumpAndSettle();
    await press1(tester, _l10n.install);
    expect(find.text(_l10n.updateNotAllowed), findsOneWidget);

    updates.installs = InstallAnswer.refused;
    await press1(tester, _l10n.install);
    expect(find.text(_l10n.updateNotOpened), findsOneWidget);
    expect(updates.installed, 2);
  });

  for (final answer in [InstallAnswer.notAllowed, InstallAnswer.refused]) {
    testWidgets('${answer.name}, it is no answer to the release', (
      tester,
    ) async {
      final updates = FakeUpdates.newer(releaseOf('v3.1.0'))..installs = answer;
      await open(tester, updates);
      updates.file = FakeUpdates.ready;
      await tester.pumpAndSettle();
      await press1(tester, _l10n.install);
      await press1(tester, _l10n.later);
      expect(find.byType(NfAlert), findsNothing);
      expect(declined(), isNull);
    });
  }

  testWidgets('a release whose files are not up yet is told of again', (
    tester,
  ) async {
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0', files: const [])));
    await press1(tester, _l10n.updateNow);
    await press1(tester, _l10n.later);
    expect(declined(), isNull);
  });

  testWidgets('a release with nothing for this device leads to its page', (
    tester,
  ) async {
    final browser = BrowserProbe(tester);
    await open(tester, FakeUpdates.newer(releaseOf('v3.1.0', files: const [])));
    await press1(tester, _l10n.updateNow);
    expect(find.text(_l10n.updateNoFile), findsOneWidget);
    await press1(tester, _l10n.updateOpenPage);
    expect(browser.opened, [
      Uri.parse('https://github.example/releases/v3.1.0'),
    ]);
    expect(find.byType(NfAlert), findsNothing);
  });

  testWidgets('where the browser gets the file, it does, and the dialog goes', (
    tester,
  ) async {
    final browser = BrowserProbe(tester);
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(
      tester,
      updates,
      preset: FormFactorPreset.desktop,
      byBrowser: true,
    );
    await press1(tester, _l10n.updateNow);
    expect(browser.opened, hasLength(1));
    expect(updates.fetched, isEmpty);
    expect(find.byType(NfAlert), findsNothing);
    expect(declined(), 'v3.1.0');
  });

  testWidgets('a TV: the focus is on Update Now, stays in the dialog as it '
      'changes, and Back hides it', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await open(tester, updates, preset: FormFactorPreset.tv);
    expectFocus('alert.update');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('alert.hide');
    expect(find.text(_l10n.updateHideLine), findsOneWidget);

    updates.file = FakeUpdates.ready;
    await tester.pumpAndSettle();
    expectFocus('alert.install');

    updates.file = const UpdateFileComing('v3.1.0', 7);
    await tester.pumpAndSettle();
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfAlert), findsNothing);
    expect(declined(), isNull);
  });
}
