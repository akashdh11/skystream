/// When the app tells of a newer version by itself (plan 6F, rulings R15 and
/// R16): at rest, once for each release, and by a toast once its dialog is
/// closed. The first five are v2's own promises (update_prompt_host_test.dart at
/// f5523ae0). What the dialog says is test/common/updates/update_dialog_test.dart's.
library;

import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfAlert, NfButton, confirmNf;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore,
        PrefKeys;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider;
import 'package:skystream/app/background/idle_scheduler.dart';
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/update_prompt.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/updates/app_update.dart' show UpdateState;
import 'package:skystream/common/updates/update_check.dart' show UpdateProblem;
import 'package:skystream/common/updates/update_dialog.dart';
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_updates.dart';
import '../../support/pump_router_app.dart';

final _l10n = AppLocalizationsEn();
final _dialog = find.byType(NfAlert);

/// What is stored, by system: the repositories (an add-on is one) and the
/// extensions. A system of [broken] can't be read.
final class _Stored {
  final repositories = <ExtensionSystem>{};
  final plugins = <ExtensionSystem>{};
  final broken = <ExtensionSystem>{};

  /// Whether no read ever ends.
  bool hangs = false;

  /// What every read waits for, if anything.
  Completer<void>? answer;
  int reads = 0;

  Future<void> read(ExtensionSystem system) async {
    reads++;
    if (hangs) await Completer<void>().future;
    await answer?.future;
    if (broken.contains(system)) throw StateError('broken');
  }
}

final class _Repositories extends Fake implements ExtensionRepositoryStore {
  _Repositories(this.stored);

  final _Stored stored;

  @override
  Future<List<ExtensionRepository>> list(ExtensionSystem system) async {
    await stored.read(system);
    return [
      if (stored.repositories.contains(system))
        ExtensionRepository(
          system: system,
          url: 'https://repo.example.test/made-up.json',
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2026),
        ),
    ];
  }
}

final class _Plugins extends Fake implements ExtensionPluginStore {
  _Plugins(this.stored);

  final _Stored stored;

  @override
  Future<List<ExtensionPluginRecord>> installed(ExtensionSystem system) async {
    await stored.read(system);
    return [
      if (stored.plugins.contains(system))
        ExtensionPluginRecord(id: ExtensionId(system, 'made-up')),
    ];
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  late ValueNotifier<bool> playerOnTop;
  late AppIdleScheduler scheduler;
  late ProviderContainer app;
  late _Stored stored;

  setUp(() {
    playerOnTop = ValueNotifier(false);
    stored = _Stored();
  });
  tearDown(() => playerOnTop.dispose());

  /// The app on its first screen, where the prompt has begun to listen: not the
  /// install's first launch, unless [isFirst]; and with files of version 2 on
  /// the device with [hasV2Data].
  Future<void> start(
    WidgetTester tester,
    FakeUpdates updates, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    String? declined,
    bool isFirst = false,
    bool hasV2Data = false,
  }) async {
    final foreground = ValueNotifier(true);
    scheduler = AppIdleScheduler(
      foreground: foreground,
      playerOnTop: playerOnTop,
    );
    addTearDown(foreground.dispose);
    addTearDown(scheduler.dispose);
    await pumpRouterApp(
      tester,
      preset: preset,
      overrides: [
        ...updates.overrides(),
        playerOnTopProvider.overrideWithValue(playerOnTop),
        appIdleSchedulerProvider.overrideWithValue(scheduler),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +120'),
        extensionRepositoryStoreProvider.overrideWithValue(
          _Repositories(stored),
        ),
        extensionPluginStoreProvider.overrideWithValue(_Plugins(stored)),
      ],
    );
    app = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
    );
    if (declined != null) {
      await app
          .read(preferencesProvider)
          .set(PrefKeys.declinedUpdateTag, declined);
    }
    if (!isFirst) {
      await app.read(preferencesProvider).set(PrefKeys.hasLaunched, true);
    }
    app.read(updatePromptProvider).start(hasV2Data: hasV2Data);
    await tester.pump();
  }

  /// Nobody presses anything for [time].
  Future<void> rest(
    WidgetTester tester, [
    Duration time = const Duration(milliseconds: 2100),
  ]) async {
    await tester.pump(time);
    await tester.pumpAndSettle();
    // The half second in which it takes no press.
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NfButton, label));
    await tester.pumpAndSettle();
  }

  testWidgets('a release is told once nobody has pressed anything for two '
      'seconds', (tester) async {
    await start(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    await tester.pump(const Duration(milliseconds: 1500));
    scheduler.reportActivity();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(_dialog, findsNothing);
    await rest(tester);
    expect(_dialog, findsOneWidget);
  });

  testWidgets('over the player it waits until that has closed', (tester) async {
    playerOnTop.value = true;
    await start(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    await rest(tester, const Duration(minutes: 2));
    expect(_dialog, findsNothing);
    playerOnTop.value = false;
    await rest(tester);
    expect(_dialog, findsOneWidget);
  });

  testWidgets('Later holds for that release only', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await start(tester, updates);
    await rest(tester);
    await tap(tester, _l10n.later);

    updates.find(releaseOf('v3.1.0'));
    await rest(tester);
    expect(_dialog, findsNothing);

    updates.find(releaseOf('v3.2.0'));
    await rest(tester);
    expect(find.text(_l10n.updateAvailableTag('v3.2.0')), findsOneWidget);
  });

  testWidgets('one that was declined in an earlier run is not told', (
    tester,
  ) async {
    await start(
      tester,
      FakeUpdates.newer(releaseOf('v3.1.0')),
      declined: 'v3.1.0',
    );
    await rest(tester);
    expect(_dialog, findsNothing);
  });

  testWidgets('a download that failed is told of again at the next start, not '
      'in this one', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await start(tester, updates);
    await rest(tester);
    await tap(tester, _l10n.updateNow);
    updates.file = const UpdateFileFailed('v3.1.0', UpdateFileProblem.stopped);
    await tester.pumpAndSettle();
    await tap(tester, _l10n.later);

    updates.find(releaseOf('v3.1.0'));
    await rest(tester);
    expect(_dialog, findsNothing);
    expect(
      app.read(preferencesProvider).peek(PrefKeys.declinedUpdateTag),
      isNull,
    );
  });

  testWidgets('while another dialog is open it waits', (tester) async {
    await start(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    final page = tester.element(find.byType(Navigator).first);
    confirmNf(
      page,
      title: 'Another',
      confirmLabel: 'Yes',
      cancelLabel: 'No',
    ).ignore();
    await rest(tester);
    expect(find.text('Another'), findsOneWidget);
    expect(_dialog, findsNothing);

    await tap(tester, 'No');
    await rest(tester, const Duration(seconds: 31));
    expect(_dialog, findsOneWidget);
  });

  testWidgets('its first half second takes no press: that was meant for the '
      'page below', (tester) async {
    await start(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    for (var i = 0; i < 40 && _dialog.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_dialog, findsOneWidget);
    expect(
      app.read(preferencesProvider).peek(PrefKeys.declinedUpdateTag),
      isNull,
    );

    await tester.pump(const Duration(milliseconds: 600));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_dialog, findsNothing);
  });

  testWidgets('of a version an earlier run found it asks for the notes first, '
      'and once', (tester) async {
    final updates = FakeUpdates(state: const UpdateState(newer: 'v3.1.0'))
      ..published = releaseOf('v3.1.0');
    await start(tester, updates);
    await rest(tester);
    await rest(tester);
    expect(updates.checks, 1);
    expect(find.textContaining('Faster search'), findsOneWidget);
  });

  testWidgets('without an answer it leaves it at one question', (tester) async {
    final updates = FakeUpdates(state: const UpdateState(newer: 'v3.1.0'))
      ..problem = UpdateProblem.noNetwork;
    await start(tester, updates);
    await rest(tester);
    await rest(tester);
    expect(updates.checks, 1);
    expect(_dialog, findsNothing);
  });

  testWidgets('a press in the first half second was meant for the page below, '
      'on every button', (tester) async {
    final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
    await start(tester, updates, preset: FormFactorPreset.tv);
    // Two seconds of rest, and the frames that open it.
    await tester.pump(const Duration(milliseconds: 2050));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_dialog, findsOneWidget);
    await press(tester, 'O');
    expect(updates.fetched, isEmpty);
    await tester.pump(const Duration(milliseconds: 600));
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(updates.fetched, hasLength(1));
  });

  testWidgets('a file that an earlier run fetched is told of without asking', (
    tester,
  ) async {
    final updates = FakeUpdates(state: const UpdateState(newer: 'v3.1.0'));
    await start(tester, updates);
    updates.file = FakeUpdates.ready;
    await rest(tester);
    expect(find.text(_l10n.updateReady('3.1.0')), findsOneWidget);
    expect(updates.checks, 0);
  });

  group("an install's very first launch", () {
    testWidgets('tells nothing over the first-run page', (tester) async {
      await start(
        tester,
        FakeUpdates.newer(releaseOf('v3.1.0')),
        isFirst: true,
      );
      expect(app.read(preferencesProvider).peek(PrefKeys.hasLaunched), isTrue);
      await rest(tester, const Duration(minutes: 5));
      expect(_dialog, findsNothing);
    });

    testWidgets('tells it at a rest after the first thing stored, of any '
        'system', (tester) async {
      for (final system in ExtensionSystem.values) {
        for (final kind in [stored.repositories, stored.plugins]) {
          await start(
            tester,
            FakeUpdates.newer(releaseOf('v3.1.0')),
            isFirst: true,
          );
          await rest(tester);
          expect(_dialog, findsNothing, reason: '$system');
          kind.add(system);
          await rest(tester, const Duration(seconds: 31));
          expect(_dialog, findsOneWidget, reason: '$system');
          await tap(tester, _l10n.later);
          kind.clear();
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets(
      'of an app that came from version 2 is like any other, whatever came '
      'along',
      (tester) async {
        await start(
          tester,
          FakeUpdates.newer(releaseOf('v3.1.0')),
          isFirst: true,
          hasV2Data: true,
        );
        expect(
          app.read(preferencesProvider).peek(PrefKeys.hasLaunched),
          isTrue,
        );
        await rest(tester);
        expect(_dialog, findsOneWidget);
        expect(stored.reads, 0);
      },
    );

    testWidgets('hides nothing when the stores can\'t be read', (tester) async {
      stored.broken.addAll(ExtensionSystem.values);
      await start(
        tester,
        FakeUpdates.newer(releaseOf('v3.1.0')),
        isFirst: true,
      );
      await rest(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets("nor when they don't answer", (tester) async {
      stored.hangs = true;
      await start(
        tester,
        FakeUpdates.newer(releaseOf('v3.1.0')),
        isFirst: true,
      );
      await rest(tester);
      expect(_dialog, findsNothing);
      await rest(tester, const Duration(seconds: 6));
      expect(_dialog, findsOneWidget);
    });

    group(
      'comes at the next rest when the stores were slow and, meanwhile,',
      () {
        /// The stores are being asked, and will say that something is stored.
        Future<void> asked(WidgetTester tester) async {
          stored.answer = Completer();
          stored.repositories.add(ExtensionSystem.stremio);
          await start(
            tester,
            FakeUpdates.newer(releaseOf('v3.1.0')),
            isFirst: true,
          );
          await tester.pump(const Duration(milliseconds: 2100));
          expect(stored.reads, 1);
        }

        testWidgets('somebody pressed something', (tester) async {
          await asked(tester);
          scheduler.reportActivity();
          stored.answer!.complete();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1500));
          expect(_dialog, findsNothing);
          final reads = stored.reads;
          await rest(tester);
          expect(_dialog, findsOneWidget);
          expect(stored.reads, reads, reason: 'they have answered');
        });

        testWidgets('the player opened', (tester) async {
          await asked(tester);
          playerOnTop.value = true;
          stored.answer!.complete();
          await rest(tester, const Duration(minutes: 2));
          expect(_dialog, findsNothing);
          playerOnTop.value = false;
          await rest(tester);
          expect(_dialog, findsOneWidget);
        });
      },
    );

    testWidgets('answers a download that was begun in About', (tester) async {
      final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
      await start(tester, updates, isFirst: true);
      updates.file = const UpdateFileComing('v3.1.0', null);
      await tester.pump(const Duration(seconds: 1));
      updates.file = FakeUpdates.ready;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(_l10n.updateReady('3.1.0')), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  });

  testWidgets('the second launch tells it with nothing stored, and asks the '
      'stores nothing', (tester) async {
    await start(tester, FakeUpdates.newer(releaseOf('v3.1.0')));
    await rest(tester);
    expect(_dialog, findsOneWidget);
    expect(stored.reads, 0);
  });

  group('behind a closed dialog', () {
    Future<FakeUpdates> hidden(
      WidgetTester tester, {
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
    }) async {
      final updates = FakeUpdates.newer(releaseOf('v3.1.0'));
      await start(tester, updates, preset: preset);
      await rest(tester);
      app.read(updateDialogProvider);
      if (preset == FormFactorPreset.tv) {
        await press(tester, 'O');
        await tester.pumpAndSettle();
        await press(tester, 'B');
        await tester.pumpAndSettle();
      } else {
        await tap(tester, _l10n.updateNow);
        await tap(tester, _l10n.updateHide);
      }
      expect(_dialog, findsNothing);
      return updates;
    }

    testWidgets('a file that is there is told by a toast, whose button '
        'installs it', (tester) async {
      final updates = await hidden(tester);
      updates.file = FakeUpdates.ready;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(_l10n.updateReady('3.1.0')), findsOneWidget);
      expect(updates.installed, 0);

      await tester.tap(find.widgetWithText(NfButton, _l10n.install));
      await tester.pumpAndSettle();
      expect(updates.installed, 1);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('a TV has no button there, and is told the way', (
      tester,
    ) async {
      final updates = await hidden(tester, preset: FormFactorPreset.tv);
      updates.file = FakeUpdates.ready;
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text(_l10n.updateReadyWay(_l10n.settings, _l10n.about)),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('one that failed says why', (tester) async {
      final updates = await hidden(tester);
      updates.file = const UpdateFileFailed(
        'v3.1.0',
        UpdateFileProblem.damaged,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(_l10n.updateDamaged), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('a film holds the word back until it has closed', (
      tester,
    ) async {
      final updates = await hidden(tester);
      playerOnTop.value = true;
      await tester.pump();
      updates.file = FakeUpdates.ready;
      await tester.pump(const Duration(seconds: 30));
      expect(find.text(_l10n.updateReady('3.1.0')), findsNothing);
      playerOnTop.value = false;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(_l10n.updateReady('3.1.0')), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  });
}
