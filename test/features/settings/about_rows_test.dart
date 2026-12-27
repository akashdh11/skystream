// About's rows (plan 6A, Task 6A-10): what each says and where it leads. The
// card is developer_card_test.dart's, a link on a TV open_link_test.dart's.
import 'dart:async' show Completer;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/widgets.dart' show AlwaysStoppedAnimation;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlert,
        NfArtworkScope,
        NfDialogSurface,
        NfToastHost,
        PassThroughArtworkUrlResolver;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/updates/app_update.dart' show UpdateState;
import 'package:skystream/common/updates/update_check.dart' show UpdateProblem;
import 'package:skystream/common/updates/update_download.dart'
    show NoUpdateFile, UpdateFileComing;
import 'package:skystream/common/updates/update_words.dart';
import 'package:skystream/features/settings/domain/about_links.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/fake_updates.dart';
import '../../support/settings_fakes.dart';
import '../../support/silent_cache_manager.dart';

void main() {
  /// Pumps About's page, in an app whose version is read by [version].
  Future<void> pump(
    WidgetTester tester, {
    Future<String> Function()? version,
  }) async {
    final prefs = await testPreferences();
    await pumpAppScreen(
      tester,
      SettingsPlacePage(
        tree: SettingsTree([
          [
            fakeSection('about', [
              developerRow,
              discordRow,
              telegramRow,
              versionRow,
            ]),
          ],
        ]),
        place: SettingsPlace.tryParse('about')!,
        onGo: (_) => fail('nothing here opens a page'),
      ),
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        keptAppVersionProvider.overrideWith(
          (_) => version == null ? Future.value('3.0.0 +300') : version(),
        ),
      ],
      around: (navigator) => NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: navigator,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('says who makes the app, and opens the card', (tester) async {
    await pump(tester);
    expect(find.text('Developed by ${AboutLinks.developer}'), findsOneWidget);
    await tester.tap(find.text('Developer'));
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOneWidget);
  });

  testWidgets('Discord and Telegram go to the browser', (tester) async {
    final browser = BrowserProbe(tester);
    await pump(tester);
    await tester.tap(find.text('Discord'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Telegram'));
    await tester.pumpAndSettle();
    expect(browser.opened, [AboutLinks.discord, AboutLinks.telegram]);
  });

  testWidgets(
    'has the version once it is read, and says so when it can\'t be',
    (tester) async {
      final read = Completer<String>();
      await pump(tester, version: () => read.future);
      expect(find.text('Loading…'), findsOneWidget);
      read.complete('3.0.0 +300');
      await tester.pumpAndSettle();
      // In a direction of its own, or Arabic shows "300+ 3.0.0".
      expect(
        find.text('${Unicode.LRI}3.0.0 +300${Unicode.PDI}'),
        findsOneWidget,
      );

      await pump(tester, version: () => Future.error(StateError('no info')));
      expect(find.text('Unknown'), findsOneWidget);
    },
  );

  group('Check for updates', () {
    /// Pumps the row alone, at nine in the morning of 22 December 2026.
    Future<FakeUpdates> row(WidgetTester tester, FakeUpdates updates) async {
      final prefs = await testPreferences();
      await withClock(Clock.fixed(DateTime(2026, 12, 22, 9, 30)), () async {
        await pumpAppScreen(
          tester,
          SettingsPlacePage(
            tree: SettingsTree([
              [
                fakeSection('about', [updatesRow]),
              ],
            ]),
            place: SettingsPlace.tryParse('about')!,
            onGo: (_) => fail('nothing here opens a page'),
          ),
          overrides: [
            preferencesProvider.overrideWithValue(prefs),
            keptAppVersionProvider.overrideWith((_) async => '3.0.0 +300'),
            ...updates.overrides(),
          ],
          around: (navigator) => NfToastHost(
            suppressed: const AlwaysStoppedAnimation<bool>(false),
            child: navigator,
          ),
        );
        await tester.pumpAndSettle();
      });
      return updates;
    }

    testWidgets('says when it was checked, and opens what a check finds', (
      tester,
    ) async {
      final updates = await row(
        tester,
        FakeUpdates(state: UpdateState(checkedAt: DateTime(2026, 12, 21, 20))),
      );
      expect(find.text('Up to date · checked Dec 21'), findsOneWidget);

      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(updates.checks, 1);
      expect(find.byType(NfAlert), findsNothing);

      updates.published = releaseOf('v3.1.0');
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(updates.checks, 2);
      expect(find.byType(NfAlert), findsOneWidget);
    });

    testWidgets('of a version that is known already it says why GitHub gave no '
        'notes and files, and its line stays', (tester) async {
      final updates = await row(
        tester,
        FakeUpdates(
          state: UpdateState(
            checkedAt: DateTime(2026, 12, 21, 20),
            newer: 'v3.1.0',
          ),
        )..problem = UpdateProblem.tooMany,
      );
      await tester.tap(find.text('Check for updates'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(updates.checks, 1);
      expect(find.byType(NfAlert), findsNothing);
      expect(
        find.text(AppLocalizationsEn().updateCheckTooMany),
        findsOneWidget,
      );
      expect(find.text('SkyStream 3.1.0 is available'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('leads back to a download, whose progress it shows', (
      tester,
    ) async {
      final updates = await row(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
      expect(find.text('SkyStream 3.1.0 is available'), findsOneWidget);
      updates.file = const UpdateFileComing('v3.1.0', 42);
      await tester.pumpAndSettle();
      expect(find.text('Downloading · 42%'), findsOneWidget);

      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('Hide'), findsOneWidget);
      expect(updates.checks, 0);
      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();

      updates.file = FakeUpdates.ready;
      await tester.pumpAndSettle();
      expect(find.text('Ready to install'), findsOneWidget);
    });

    test('has a line for every end of a check', () {
      final l10n = AppLocalizationsEn();
      final now = DateTime(2026, 12, 22, 9, 30);
      String line(UpdateState state) =>
          l10n.updateLine(state, const NoUpdateFile(), now);
      expect(line(const UpdateState()), 'Not checked yet');
      expect(line(const UpdateState(checking: true)), 'Checking…');
      expect(
        line(UpdateState(checkedAt: DateTime(2026, 12, 22, 9, 14))),
        matches(RegExp(r'^Up to date · checked 9:14\sAM$')),
      );
      expect({
        for (final problem in UpdateProblem.values)
          line(UpdateState(problem: problem)),
      }, hasLength(UpdateProblem.values.length));
    });
  });
}
