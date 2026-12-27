// The sync's rows in Settings, "Add a device" with its picture and its code, and
// the form that takes a code, over a sync that asks nobody.
import 'dart:async' show Completer, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfCodeBox, NfQrCode, NfRow, NfTextField, NfToastHost;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_data/sync.dart';
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage;
import 'package:skystream/features/sync/application/server_asker.dart';
import 'package:skystream/features/sync/presentation/server_form.dart'
    show kOwnServerGuide;
import 'package:skystream/features/sync/sync.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/memory_preferences.dart';
import '../profiles/support.dart' show typePin;
import 'support/stand_in_sync.dart';

final _l10n = AppLocalizationsEn();

const _code = 'K7QM4TXA92RD';

/// A server of somebody's own.
final ServerAddress _own = ServerAddress.of('https://own.example')!;

void main() {
  late StandInSync sync;
  late MemoryPreferences preferences;
  setUp(() => preferences = MemoryPreferences());

  /// The page with the sync's groups alone.
  Future<void> open(
    WidgetTester tester, {
    SyncState first = const SyncState(),
    bool isOffered = true,
    bool isHeld = false,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    ServerAddress? own,
    List<Override> more = const [],
  }) async {
    sync = StandInSync(first);
    if (own != null) preferences = MemoryPreferences({'sync_server': own.text});
    await pumpAppScreen(
      tester,
      SettingsPlacePage(
        tree: SettingsTree([
          [
            SettingsSection(
              id: 'backup',
              title: (l10n) => l10n.backupAndSync,
              line: (_, _) => '',
              icon: syncGroups.first.rows.first.icon,
              page: SettingsPageSpec(
                id: 'backup',
                title: (l10n) => l10n.backupAndSync,
                groups: syncGroups,
              ),
            ),
          ],
        ]),
        place: SettingsPlace.tryParse('backup')!,
        onGo: (_) {},
      ),
      preset: preset,
      locale: locale,
      around: (navigator) => NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: navigator,
      ),
      overrides: [
        ...standInSync(sync, isOffered: isOffered, isHeld: isHeld),
        preferencesProvider.overrideWithValue(preferences),
        ...more,
      ],
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(SettingsPlacePage)));

  /// Taps the last of [finder], what is on top, once it is on the screen: with the
  /// wide letters of the tests a question is longer than a phone.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await tester.tap(finder.last);
  }

  Future<void> press(
    WidgetTester tester,
    String label, {
    bool settles = true,
  }) async {
    await tap(tester, find.widgetWithText(NfButton, label));
    if (settles) await tester.pumpAndSettle();
  }

  /// Until what a press brings stands there. Something in it may turn for as long
  /// as it waits, so it never settles.
  Future<void> look(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pressRow(WidgetTester tester, String title) async {
    await tap(tester, find.widgetWithText(NfRow, title));
    await look(tester);
  }

  String? error(WidgetTester tester) =>
      tester.widget<NfTextField>(find.byType(NfTextField)).error;

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(NfTextField),
        matching: find.byType(EditableText),
      ),
      text,
    );
    await tester.pump();
  }

  group('The rows', () {
    testWidgets('a build without a server has only the row to enter '
        'one', (tester) async {
      await open(tester, isOffered: false);
      expect(find.byType(NfRow), findsOneWidget);
      expect(find.text(_l10n.serverLineNone), findsOneWidget);
    });

    testWidgets('off, there are the switch and the way to type a '
        'code', (tester) async {
      await open(tester);
      expect(find.byType(NfRow), findsNWidgets(3));
      expect(find.text(_l10n.syncLine), findsOneWidget);
      expect(find.text(_l10n.serverLineOurs), findsOneWidget);
      expect(find.text(_l10n.syncEnter), findsOneWidget);
      await pressRow(tester, _l10n.sync);
      expect(sync.asked, ['on']);
      expect(find.text(_l10n.syncAdd), findsOneWidget);
      expect(find.text('Made-up phone'), findsOneWidget);
      expect(find.text(_l10n.syncEnter), findsOneWidget, reason: 'still alone');
    });

    testWidgets('a device that keeps no key says so, and stays off', (
      tester,
    ) async {
      await open(tester);
      sync.isFull = true;
      await pressRow(tester, _l10n.sync);
      expect(find.text(_l10n.syncNotKept), findsOneWidget);
      expect(find.text(_l10n.syncAdd), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('after failed starts nothing begins, and it says why', (
      tester,
    ) async {
      await open(tester, first: const SyncState(isOn: true), isHeld: true);
      for (final row in [_l10n.syncAdd, _l10n.syncEnter]) {
        await pressRow(tester, row);
        expect(find.text(_l10n.syncHeld), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 10));
      }
      final page = tester.element(find.byType(SettingsPlacePage));
      await joinByLink(page, _code);
      await tester.pump();
      expect(find.text(_l10n.syncHeld), findsOneWidget);
      expect(find.byType(NfTextField), findsNothing);
      expect(sync.asked, isEmpty);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('with others they stand there, with when they were there '
        'last', (tester) async {
      final now = clock.now();
      await open(
        tester,
        first: SyncState(
          isOn: true,
          syncedAt: now,
          others: [
            madeUpDevice(
              'Made-up TV',
              seenAt: now.subtract(const Duration(minutes: 2, seconds: 5)),
            ),
            madeUpDevice('', id: 'b2', kind: SyncDeviceKind.tablet),
          ],
        ),
      );
      expect(find.text('Made-up TV'), findsOneWidget);
      expect(find.text(_l10n.extAgoMinutes(2)), findsOneWidget);
      expect(find.text(_l10n.syncTablet), findsOneWidget);
      expect(find.text(_l10n.syncThisDevice), findsOneWidget);
      expect(
        find.text(_l10n.syncSynced(_l10n.extAgoNow), findRichText: true),
        findsOneWidget,
      );
      expect(find.text(_l10n.syncEnter), findsNothing);
      await tester.pump(const Duration(minutes: 3));
      for (final notice in [SyncNotice.later, null, SyncNotice.later]) {
        sync.show(
          SyncState(isOn: true, others: sync.first.others, notice: notice),
        );
        await tester.pumpAndSettle();
      }
      expect(sync.looks, 1, reason: 'the page asks as it opens, and no more');
    });

    testWidgets('each notice stands under the switch, in the place of its '
        'line', (tester) async {
      await open(tester);
      for (final (notice, text) in [
        (SyncNotice.later, _l10n.syncLater),
        (SyncNotice.waiting, _l10n.syncWaiting),
        (SyncNotice.gone, _l10n.syncGone),
        (SyncNotice.tooOld, _l10n.syncTooOld),
        (SyncNotice.stuck, _l10n.syncStuck),
      ]) {
        sync.show(SyncState(isOn: true, notice: notice));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text(_l10n.syncLine), findsNothing);
      }
    });

    testWidgets('the add-ons to add by hand are named until the person has '
        'done it', (tester) async {
      await open(
        tester,
        first: const SyncState(
          isOn: true,
          addonsWithoutAddress: {'Made-up add-on', 'Another'},
        ),
      );
      await pressRow(tester, _l10n.syncAddons);
      expect(
        find.text(
          _l10n.syncAddonsBody(_l10n.extensions, 'Made-up add-on, Another'),
        ),
        findsOneWidget,
      );
      await press(tester, _l10n.close);
      expect(sync.asked, isEmpty);
      await pressRow(tester, _l10n.syncAddons);
      await press(tester, _l10n.exploreDone);
      expect(sync.asked, ['added Made-up add-on Another']);
      expect(find.text(_l10n.syncAddons), findsNothing);
    });
  });

  group('Turning it off', () {
    final shared = SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]);

    testWidgets('alone it asks nothing', (tester) async {
      await open(tester, first: const SyncState(isOn: true));
      await pressRow(tester, _l10n.sync);
      expect(sync.asked, ['leave']);
    });

    testWidgets('with others it asks where, and Cancel leaves it on', (
      tester,
    ) async {
      await open(tester, first: shared);
      await pressRow(tester, _l10n.sync);
      expect(find.text(_l10n.syncOffLine), findsOneWidget);
      await press(tester, _l10n.cancel);
      expect(sync.asked, isEmpty);
      await pressRow(tester, _l10n.sync);
      await press(tester, _l10n.syncOffHere);
      expect(sync.asked, ['leave']);
    });

    testWidgets('on all devices it says when nothing came of it', (
      tester,
    ) async {
      await open(tester, first: shared);
      sync.isReached = false;
      await pressRow(tester, _l10n.sync);
      await press(tester, _l10n.syncOffAll);
      expect(sync.asked, ['everywhere']);
      expect(find.text(_l10n.syncUnreachable), findsOneWidget);
      expect(find.text('Made-up TV'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  });

  group('Add a device', () {
    Future<void> openIt(
      WidgetTester tester, {
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
      Locale? locale,
    }) async {
      await open(
        tester,
        first: const SyncState(isOn: true),
        preset: preset,
        locale: locale,
      );
      await tap(tester, find.byType(NfRow).last);
      await look(tester);
    }

    Future<void> answer(WidgetTester tester, {SyncTrouble? trouble}) async {
      sync.invitation.complete((
        code: trouble == null ? _code : null,
        until: trouble == null
            ? clock.now().add(const Duration(minutes: 10))
            : null,
        trouble: trouble,
      ));
      await look(tester);
    }

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('${preset.name}: the picture and the code stand there '
          'together, in Kannada too', (tester) async {
        for (final locale in [null, const Locale('kn')]) {
          await openIt(tester, preset: preset, locale: locale);
          expect(find.byType(NfQrCode), findsNothing);
          await answer(tester);
          expect(
            tester.widget<NfQrCode>(find.byType(NfQrCode)).data,
            SyncLink.of(_code),
          );
          expect(
            tester.widget<NfCodeBox>(find.byType(NfCodeBox)).code,
            'K7QM 4TXA 92RD',
          );
          expect(tester.takeException(), isNull);
          expect(focusedStopId(), 'form.code');
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('closed before the code is there, it wants none any more', (
      tester,
    ) async {
      await openIt(tester);
      expect(sync.hasLeft, isFalse);
      await press(tester, _l10n.close);
      expect(sync.hasLeft, isTrue);
    });

    testWidgets('it closes and names the device that came', (tester) async {
      await openIt(tester);
      await answer(tester);
      sync.show(SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]));
      await tester.pumpAndSettle();
      expect(find.byType(NfCodeBox), findsNothing);
      expect(find.text(_l10n.syncCame('Made-up TV')), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('after its ten minutes the code goes, and the focus is on the '
        'way to a new one', (tester) async {
      await openIt(tester, preset: FormFactorPreset.tv);
      await answer(tester);
      await tester.pump(const Duration(minutes: 9, seconds: 50));
      expect(find.byType(NfCodeBox), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(find.byType(NfCodeBox), findsNothing);
      expect(find.text(_l10n.syncRanOut), findsOneWidget);
      expectFocus('form.go');
      await tap(tester, find.widgetWithText(NfButton, _l10n.accountCodeNew));
      await look(tester);
      expect(sync.asked, ['invite', 'invite']);
    });

    testWidgets('what goes wrong is said, with another try where that may '
        'help', (tester) async {
      await openIt(tester);
      for (final (trouble, text) in [
        (SyncTrouble.unreachable, _l10n.syncUnreachable),
        (SyncTrouble.tooMany, _l10n.syncTooMany),
        (SyncTrouble.tooManyToday, _l10n.syncTooManyToday),
        (SyncTrouble.full, _l10n.syncFull),
        (SyncTrouble.stuck, _l10n.syncNotKept),
      ]) {
        await answer(tester, trouble: trouble);
        expect(find.text(text), findsOneWidget);
        await tap(tester, find.widgetWithText(NfButton, _l10n.retry));
        await tester.pump();
      }
      await answer(tester, trouble: SyncTrouble.gone);
      expect(find.text(_l10n.syncGone), findsOneWidget);
      expect(find.widgetWithText(NfButton, _l10n.retry), findsNothing);
    });
  });

  group('Enter a code', () {
    Future<void> openIt(
      WidgetTester tester, {
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
    }) async {
      await open(tester, preset: preset);
      await pressRow(tester, _l10n.syncEnter);
      expect(find.byType(NfTextField), findsOneWidget);
    }

    Future<void> next(WidgetTester tester) async {
      await tap(tester, find.widgetWithText(NfButton, _l10n.next));
      await look(tester);
    }

    testWidgets('what is no code is told before anybody is asked', (
      tester,
    ) async {
      await openIt(tester);
      await type(tester, 'K7QM 4TXA');
      await next(tester);
      expect(error(tester), _l10n.syncCodeShort);
      expect(find.text(_l10n.syncAskTitle), findsNothing);
      await type(tester, 'K7QM 4TXA 9');
      expect(error(tester), isNull);
    });

    testWidgets('it says what will be shared and what stays, and begins on '
        'Cancel', (tester) async {
      await openIt(tester, preset: FormFactorPreset.desktop);
      await type(tester, 'k7qm 4txa-92rd');
      await next(tester);
      expect(focusedStopId(), 'confirm.cancel');
      for (final text in [
        _l10n.syncAskShared,
        _l10n.syncAskHistories,
        _l10n.syncAskStays,
        _l10n.syncAskOwn,
      ]) {
        expect(find.textContaining(text), findsOneWidget);
      }
      await press(tester, _l10n.cancel);
      expect(sync.asked, isEmpty);
      expect(find.byType(NfTextField), findsOneWidget);
    });

    for (final (platform, says) in [
      (TargetPlatform.macOS, findsOneWidget),
      (TargetPlatform.linux, findsNothing),
    ]) {
      testWidgets(
        'the question of a link says where the key goes on a Mac, for it never '
        'passes the page',
        (tester) async {
          await open(tester);
          final page = tester.element(find.byType(SettingsPlacePage));
          unawaited(joinByLink(page, _code));
          await tester.pumpAndSettle();
          expect(find.textContaining(_l10n.syncAskShared), findsOneWidget);
          expect(find.textContaining(_l10n.syncKeyUnprotected), says);
          await press(tester, _l10n.cancel);
          expect(sync.asked, isEmpty);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets('it names the profile that becomes one with another', (
      tester,
    ) async {
      await openIt(tester);
      final profiles = containerOf(tester).read(profileStoreProvider);
      await profiles.rename((await profiles.list()).first.id, 'Made-up name');
      await type(tester, _code);
      await next(tester);
      expect(
        find.textContaining(_l10n.syncAskProfile('Made-up name')),
        findsOneWidget,
      );
    });

    testWidgets('after a yes it joins, and says so', (tester) async {
      await openIt(tester);
      await type(tester, _code);
      await next(tester);
      await tap(tester, find.widgetWithText(NfButton, _l10n.syncConnect));
      await look(tester);
      expect(sync.asked, ['join $_code']);
      expect(find.text(_l10n.syncConnecting), findsOneWidget);
      sync.joined.complete(null);
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsNothing);
      expect(find.text(_l10n.syncJoined), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('a code that doesn’t work stays there, with why', (
      tester,
    ) async {
      await openIt(tester);
      await type(tester, _code);
      await next(tester);
      await tap(tester, find.widgetWithText(NfButton, _l10n.syncConnect));
      await look(tester);
      sync.joined.complete(SyncTrouble.wrongCode);
      await tester.pumpAndSettle();
      expect(error(tester), _l10n.syncCodeWrong);
      expect(find.text(_l10n.syncConnecting), findsNothing);
      expect(find.text(_l10n.syncJoined), findsNothing);
      expect(sync.hasLeft, isFalse);
    });

    testWidgets('on a TV too it says that it works, and Back ends the '
        'wait', (tester) async {
      await openIt(tester, preset: FormFactorPreset.tv);
      // A TV types in a view of its own, which hands the text over like this.
      tester.widget<NfTextField>(find.byType(NfTextField)).controller.text =
          _code;
      await next(tester);
      expect(find.text(_l10n.syncConnecting), findsNothing);
      await tap(tester, find.widgetWithText(NfButton, _l10n.syncConnect));
      await look(tester);
      expect(find.text(_l10n.syncConnecting), findsOneWidget);
      expect(sync.hasLeft, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsNothing);
      expect(sync.hasLeft, isTrue);
      sync.joined.complete(SyncTrouble.unreachable);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('The server', () {
    /// What was asked, and what it answers.
    late List<String> asked;
    late ServerCheck check;

    /// Until when an answer takes, or null.
    Completer<void>? holds;
    setUp(() {
      asked = [];
      check = ServerCheck.ready;
      holds = null;
    });

    Future<void> openForm(
      WidgetTester tester, {
      SyncState first = const SyncState(),
      ServerAddress? own,
      bool isOffered = true,
      bool isHeld = false,
    }) async {
      await open(
        tester,
        first: first,
        own: own,
        isOffered: isOffered,
        isHeld: isHeld,
        more: [
          serverAskerProvider.overrideWithValue((address) async {
            asked.add(address.name);
            await holds?.future;
            return check;
          }),
        ],
      );
      await pressRow(tester, _l10n.server);
      expect(find.text(_l10n.serverHelp), findsOneWidget);
    }

    String? kept() => preferences.peek(PrefKeys.syncServer);

    ServerAddress? inUse(WidgetTester tester) =>
        containerOf(tester).read(serverInUseProvider);

    testWidgets('an address is taken once it has said that it is one', (
      tester,
    ) async {
      await openForm(tester);
      await type(tester, 'own.example/');
      await press(tester, _l10n.serverUse);
      expect(asked, ['own.example']);
      expect(kept(), _own.text);
      expect(find.byType(NfTextField), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NfRow),
          matching: find.text(_l10n.serverLineOwn('own.example')),
        ),
        findsOneWidget,
      );
      expect(sync.asked, isEmpty, reason: 'it was off, and stays off');
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('what isn’t one is told, and nothing is kept', (tester) async {
      await openForm(tester);
      for (final (answer, text) in [
        (ServerCheck.unreachable, _l10n.serverNotReached),
        (ServerCheck.other, _l10n.serverOther),
        (ServerCheck.unready, _l10n.serverUnready),
      ]) {
        check = answer;
        // What was said of the last one goes with the first letter.
        await type(tester, '');
        expect(error(tester), isNull);
        await type(tester, 'https://own.example');
        await press(tester, _l10n.serverUse);
        expect(error(tester), text);
      }
      asked.clear();
      for (final (typed, text) in [
        ('', _l10n.extFaultNoAddress),
        ('no address', _l10n.extFaultNoAddress),
        ('http://own.example', _l10n.serverWantsHttps),
      ]) {
        await type(tester, typed);
        await press(tester, _l10n.serverUse);
        expect(error(tester), text, reason: typed);
      }
      expect(asked, isEmpty, reason: 'nobody is asked for those');
      expect(kept(), isNull);
    });

    testWidgets('a device that syncs alone goes over without a question', (
      tester,
    ) async {
      await openForm(tester, first: const SyncState(isOn: true));
      await type(tester, _own.text);
      await press(tester, _l10n.serverUse);
      expect(sync.asked, ['leave', 'on']);
      expect(inUse(tester), _own);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('one with others is asked first, and begins on Cancel', (
      tester,
    ) async {
      await openForm(
        tester,
        first: SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]),
      );
      await type(tester, _own.text);
      await press(tester, _l10n.serverUse);
      expect(find.text(_l10n.serverMoveTitle), findsOneWidget);
      await press(tester, _l10n.cancel);
      expect(sync.asked, isEmpty);
      expect(kept(), isNull);
      expect(find.byType(NfTextField), findsOneWidget);
      await press(tester, _l10n.serverUse);
      // The question's own button, over the form's.
      await press(tester, _l10n.serverUse);
      expect(sync.asked, ['leave', 'on']);
      expect(inUse(tester), _own);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('a device that gives up no key stays where it is', (
      tester,
    ) async {
      await openForm(tester, first: const SyncState(isOn: true));
      sync.refusesToLeave = true;
      await type(tester, _own.text);
      await press(tester, _l10n.serverUse);
      expect(find.text(_l10n.syncNotKept), findsOneWidget);
      expect(kept(), isNull);
      expect(inUse(tester), madeUpServer);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('after failed starts a sync stays where it is', (tester) async {
      await openForm(tester, first: const SyncState(isOn: true), isHeld: true);
      await type(tester, _own.text);
      await press(tester, _l10n.serverUse);
      expect(sync.asked, isEmpty);
      expect(kept(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('back to SkyStream’s asks no server', (tester) async {
      await openForm(tester, own: _own);
      expect(
        tester.widget<NfTextField>(find.byType(NfTextField)).controller.text,
        _own.text,
      );
      await press(tester, _l10n.serverUseOurs);
      expect(asked, isEmpty);
      expect(kept(), isNull);
      expect(inUse(tester), madeUpServer);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('and waits for no check of another', (tester) async {
      await openForm(tester, own: _own);
      holds = Completer();
      await type(tester, 'https://another.example');
      await press(tester, _l10n.serverUse, settles: false);
      await look(tester);
      expect(asked, ['another.example']);
      await press(tester, _l10n.serverUseOurs);
      expect(inUse(tester), madeUpServer);
      holds!.complete();
      await tester.pumpAndSettle(const Duration(seconds: 10));
      expect(kept(), isNull, reason: 'its answer counts for nothing now');
      expect(inUse(tester), madeUpServer);
    });

    testWidgets('an address that is changed while the older one is checked is '
        'the one that counts', (tester) async {
      await openForm(tester);
      final first = holds = Completer();
      await type(tester, 'https://another.example');
      await press(tester, _l10n.serverUse, settles: false);
      await look(tester);
      await type(tester, _own.text);
      holds = null;
      first.complete();
      await tester.pumpAndSettle();
      expect(kept(), isNull);
      await press(tester, _l10n.serverUse);
      expect(asked, ['another.example', 'own.example']);
      expect(inUse(tester), _own);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('from an entry that can’t be read there is a way back', (
      tester,
    ) async {
      preferences = MemoryPreferences({'sync_server': 'http://own.example'});
      await openForm(tester);
      expect(inUse(tester), isNull);
      await press(tester, _l10n.serverUseOurs);
      expect(kept(), isNull);
      expect(inUse(tester), madeUpServer);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('where there is none of SkyStream’s, an empty field means '
        'none again', (tester) async {
      await openForm(tester, own: _own, isOffered: false);
      expect(find.text(_l10n.serverUseOurs), findsNothing);
      await type(tester, '');
      await press(tester, _l10n.serverUse);
      expect(kept(), isNull);
      expect(find.byType(NfRow), findsOneWidget);
      expect(find.text(_l10n.serverLineNone), findsOneWidget);
    });

    testWidgets('with one of its own, a build without SkyStream’s has a '
        'sync', (tester) async {
      await open(tester, own: _own, isOffered: false);
      expect(find.byType(NfRow), findsNWidgets(3));
    });

    testWidgets('it leads to the guide', (tester) async {
      final browser = BrowserProbe(tester);
      await open(tester);
      await pressRow(tester, _l10n.server);
      await press(tester, _l10n.serverGuide);
      expect(browser.opened, [kOwnServerGuide]);
    });

    testWidgets('its address is in no dump of the widgets', (tester) async {
      await openForm(tester, own: _own);
      expect(
        tester.binding.rootElement!.toStringDeep(),
        isNot(contains('https://own.example')),
      );
    });

    testWidgets('a device is added with the server in the picture, and what to '
        'enter for who types', (tester) async {
      await open(tester, first: const SyncState(isOn: true), own: _own);
      await pressRow(tester, _l10n.syncAdd);
      sync.invitation.complete((
        code: _code,
        until: clock.now().add(const Duration(minutes: 10)),
        trouble: null,
      ));
      await look(tester);
      expect(
        tester.widget<NfQrCode>(find.byType(NfQrCode)).data,
        SyncLink.of(_code, server: _own),
      );
      expect(
        find.text(_l10n.syncAddServer(_l10n.server, 'own.example')),
        findsOneWidget,
      );
      await press(tester, _l10n.close);
    });

    testWidgets('a typed code that nobody knows may be on another', (
      tester,
    ) async {
      await open(tester);
      await pressRow(tester, _l10n.syncEnter);
      await type(tester, _code);
      // The form's button turns under the question, so nothing settles.
      await press(tester, _l10n.next, settles: false);
      await look(tester);
      await press(tester, _l10n.syncConnect, settles: false);
      await look(tester);
      expect(find.text(_l10n.syncOtherServer(_l10n.server)), findsNothing);
      sync.joined.complete(SyncTrouble.wrongCode);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.syncOtherServer(_l10n.server)), findsOneWidget);
      await type(tester, 'K7QM');
      expect(find.text(_l10n.syncOtherServer(_l10n.server)), findsNothing);
    });
  });

  group('With a PIN on a profile', () {
    Future<void> openLocked(
      WidgetTester tester, {
      SyncState first = const SyncState(),
    }) async {
      await open(tester, first: first);
      final profiles = containerOf(tester).read(profileStoreProvider);
      final maya = await profiles.make(name: 'Maya');
      await profiles.setPin(maya.id, '4711');
    }

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await look(tester);
    }

    testWidgets('a device is let in only after it was typed', (tester) async {
      await openLocked(tester, first: const SyncState(isOn: true));
      await pressRow(tester, _l10n.syncAdd);
      expect(find.text(_l10n.profilePinOf('Maya')), findsOneWidget);
      await back(tester);
      expect(find.byType(NfCodeBox), findsNothing);
      expect(sync.asked, isEmpty);

      await pressRow(tester, _l10n.syncAdd);
      await typePin(tester, '4712');
      expect(find.text(_l10n.profilePinOf('Maya')), findsOneWidget);
      expect(sync.asked, isEmpty);
      await typePin(tester, '4711', settles: false);
      await look(tester);
      expect(find.text(_l10n.profilePinOf('Maya')), findsNothing);
      expect(sync.asked, ['invite']);
      expect(sync.unlocked, hasLength(1));

      // Another try doesn't ask again.
      sync.invitation.complete((
        code: null,
        until: null,
        trouble: SyncTrouble.unreachable,
      ));
      await look(tester);
      await press(tester, _l10n.retry, settles: false);
      await look(tester);
      expect(sync.asked, ['invite', 'invite']);
    });

    testWidgets('it joins only after it was typed, and keeps the code when '
        'somebody goes back', (tester) async {
      await openLocked(tester);
      await pressRow(tester, _l10n.syncEnter);
      await type(tester, _code);
      for (final goesBack in [true, false]) {
        await tap(tester, find.widgetWithText(NfButton, _l10n.next));
        await look(tester);
        await tap(tester, find.widgetWithText(NfButton, _l10n.syncConnect));
        await look(tester);
        expect(find.text(_l10n.profilePinOf('Maya')), findsOneWidget);
        expect(sync.asked, isEmpty);
        if (goesBack) await back(tester);
      }
      await typePin(tester, '4711', settles: false);
      await look(tester);
      expect(sync.asked, ['join $_code']);
      expect(sync.unlocked, hasLength(1));
      expect(find.text(_l10n.syncConnecting), findsOneWidget);
      sync.joined.complete(null);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  });
}
