import 'dart:async' show Completer;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFace, NfFaceLook;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/profiles/last_restore.dart';
import 'package:skystream/common/sync/sync.dart' show SyncState;
import 'package:skystream/features/profiles/profiles.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../sync/support/stand_in_sync.dart';
import 'support.dart';

void main() {
  useDeviceSettings();
  testWidgets('a press opens a profile without a PIN at once', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    expect(find.text("Who's watching?"), findsOneWidget);
    await tester.tap(find.text('Ravi'));
    await tester.pumpAndSettle();
    expect(device.open, raviId);
  });

  testWidgets('one with a PIN is opened by that alone', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    expect(find.text('PIN for Maya'), findsOneWidget);
    expect(device.open, Profile.firstId);

    await typePin(tester, '0000');
    expect(find.text('Wrong PIN. 4 tries left'), findsOneWidget);
    expect(device.open, Profile.firstId);

    await typePin(tester, '4711');
    expect(find.text('PIN for Maya'), findsNothing);
    expect(device.open, mayaId);
  });

  testWidgets('after five wrong ones nobody may type until the wait is over', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await typePin(tester, '0000');
    }
    expect(find.textContaining('Try again in 0:30'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Try again in 0:28'), findsOneWidget);

    // The right one isn't looked at now.
    await typePin(tester, '4711');
    expect(device.open, Profile.firstId);

    device.now = device.now.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.textContaining('Try again in'), findsNothing);
    await typePin(tester, '4711');
    expect(device.open, mayaId);
  });

  testWidgets('a keyboard types a PIN too, and takes a digit back', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester, preset: FormFactorPreset.desktop);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    for (final key in [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.numpad7,
      LogicalKeyboardKey.digit9,
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.numpad1,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(device.open, mayaId);
  });

  testWidgets('Back leaves the question for a PIN, and opens nothing', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    await tester.tap(findStop('pin.back'));
    await tester.pumpAndSettle();
    expect(find.text("Who's watching?"), findsOneWidget);
    expect(device.open, Profile.firstId);
  });

  testWidgets('Back while a PIN is looked at leaves that page alone', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Edit profiles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    final gate = device.gate = Completer();
    await typePin(tester, '4711');
    await tester.tap(findStop('pin.back'));
    // The page is on its way out as the answer comes.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('PIN for Maya'), findsNothing);
    expect(find.byType(WhoIsWatching), findsOneWidget);
    expect(find.text('Edit profile'), findsNothing);
  });

  testWidgets('whoever forgot the PIN can take the profile off this device', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Maya from this device?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('PIN for Maya'), findsOneWidget);

    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text("Who's watching?"), findsOneWidget);
    expect(find.text('Maya'), findsNothing);
    expect(
      [for (final p in await device.store.list()) p.id],
      [Profile.firstId, raviId],
    );
  });

  testWidgets('the first profile is cleared then, and stays, and no undo of a '
      'restore brings back what it had', (tester) async {
    final device = Device(pins: const {Profile.firstId: '4711'});
    addTearDown(LastRestore.forget);
    LastRestore.keep(
      LastRestore(
        packed: Uint8List(1),
        kinds: const {},
        profiles: const {Profile.firstId, raviId},
        leavesSecrets: false,
      ),
    );
    await device.pumpWho(tester);
    await tester.tap(find.text('Akira'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    expect(find.text('Clear Akira on this device?'), findsOneWidget);
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect((await device.store.list()).first.hasPin, isFalse);
    expect(await device.store.list(), hasLength(3));
    expect(LastRestore.last.value!.profiles, {raviId});
  });

  testWidgets('on a device that syncs, the sync ends first, and the question '
      'says so', (tester) async {
    final sync = StandInSync(
      SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]),
    )..isFull = true;
    final device = Device(sync: sync);
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    Future<void> remove() async {
      await tester.tap(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sync ends on this device.'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
    }

    // As long as it goes on, the others would bring the profile back.
    await remove();
    expect(sync.asked, ['end here']);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(await device.store.list(), hasLength(3));

    sync.isFull = false;
    await remove();
    expect(sync.asked, ['end here', 'end here']);
    expect(await device.store.list(), hasLength(2));
  });

  testWidgets('on one that does not, nobody is asked to end it', (
    tester,
  ) async {
    final sync = StandInSync();
    final device = Device(sync: sync);
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sync ends'), findsNothing);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(sync.asked, isEmpty);
    expect(await device.store.list(), hasLength(2));
  });

  testWidgets('one that could not be taken off stays, and the page says so', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    device.failure = StateError('the disk is full');
    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('PIN for Maya'), findsOneWidget);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(await device.store.list(), hasLength(3));

    // A PIN that can't be looked at isn't a wrong one either.
    await typePin(tester, '4711');
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    device.failure = null;
    await typePin(tester, '4711');
    expect(device.open, mayaId);
  });

  testWidgets('"Edit profiles" turns a press into a change, and Back turns it '
      'back', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await tester.tap(find.text('Edit profiles'));
    await tester.pumpAndSettle();
    expect(find.text("Who's watching?"), findsNothing);
    await tester.tap(find.text('Ravi'));
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsOneWidget);
    expect(device.open, Profile.firstId);

    await tester.tap(findStop('profile.back'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text("Who's watching?"), findsOneWidget);
  });

  testWidgets('there is no place for a ninth, and room for more that a sync '
      'brought', (tester) async {
    Profile numbered(int i) => Profile(
      id: i == 0 ? Profile.firstId : '$i'.padLeft(32, '0'),
      position: i,
      name: 'Number $i',
    );
    await Device(
      profiles: [for (var i = 0; i < 7; i++) numbered(i)],
      pins: const {},
    ).pumpWho(tester);
    expect(find.text('Add profile'), findsOneWidget);

    await Device(
      profiles: [for (var i = 0; i < 10; i++) numbered(i)],
      pins: const {},
    ).pumpWho(tester);
    expect(find.text('Add profile'), findsNothing);
    expect(find.byType(NfFace), findsNWidgets(10));
  });

  testWidgets('a remote begins on who was there last, and walks the faces, the '
      'keys and back', (tester) async {
    final device = Device();
    await device.pumpWho(tester, preset: FormFactorPreset.tv, last: raviId);
    expect(focusedStopId(), 'who.$raviId');
    await press(tester, 'L');
    expect(focusedStopId(), 'who.$mayaId');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(focusedStopId(), 'pin.1');
    // 4 7 1 1
    for (final way in ['DO', 'DO', 'UUO', 'O']) {
      await press(tester, way);
    }
    await tester.pumpAndSettle();
    expect(device.open, mayaId);
  });

  testWidgets('the wait leaves a remote where it stands', (tester) async {
    final device = Device();
    await device.pumpWho(tester, preset: FormFactorPreset.tv, last: mayaId);
    await press(tester, 'O');
    await tester.pumpAndSettle();
    for (var i = 0; i < 5 * 4; i++) {
      await press(tester, 'O');
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Try again in'), findsOneWidget);
    expect(focusedStopId(), 'pin.1');
    await press(tester, 'O');
    expect(focusedStopId(), 'pin.1');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(focusedStopId(), 'who.$mayaId');
  });

  testWidgets('a screen reader hears who has a PIN, and how far one is typed', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await Device().pumpWho(tester);
    expect(find.bySemanticsLabel('Maya, asks for a PIN'), findsOneWidget);
    expect(find.bySemanticsLabel('Ravi'), findsOneWidget);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    await tester.tap(findStop('pin.4'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 of 4 digits'), findsOneWidget);
    for (final digit in ['4', '4', '4']) {
      await tester.tap(findStop('pin.$digit'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // It says the wait once, and not each of its seconds.
    bool isSaid(String text) => tester
        .getSemantics(find.textContaining(text))
        .flagsCollection
        .isLiveRegion;
    expect(isSaid('Wrong PIN. 4 tries left'), isTrue);
    for (var i = 0; i < 4; i++) {
      await typePin(tester, '0000');
    }
    expect(isSaid('Try again in 0:30'), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(isSaid('Try again in 0:29'), isFalse);
    handle.dispose();
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('on a TV the PIN keeps clear of the edges, also with a fault '
        'under it, and "Forgot PIN?" is one step away: $locale', (
      tester,
    ) async {
      await Device().pumpWho(
        tester,
        preset: FormFactorPreset.tv,
        locale: locale,
        last: mayaId,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      // All in one frame, as a fast hand has them on a slow TV.
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      }
      await tester.pumpAndSettle();
      final wrong = lookupAppLocalizations(locale).profilePinWrong(4);
      expect(find.text(wrong), findsOneWidget);
      // What a TV may cut off: a twentieth on each side.
      final safe = const Rect.fromLTWH(0, 0, 960, 540).deflate(27);
      for (final finder in [
        find.byType(NfFace),
        findStop('pin.forgot'),
        for (final digit in ['1', '3', '0']) findStop('pin.$digit'),
      ]) {
        expect(safe.expandToInclude(tester.getRect(finder)), safe);
      }
      expect(focusedStopId(), 'pin.1');
      await press(tester, 'L');
      expect(focusedStopId(), 'pin.forgot');
      await press(tester, 'R');
      expect(focusedStopId(), startsWith('pin.'));
      expect(focusedStopId(), isNot('pin.forgot'));
      // From any row, and only from the first column.
      await press(tester, 'LRD');
      final inPad = focusedStopId();
      expect(inPad, isNot('pin.forgot'));
      await press(tester, 'R');
      expect(focusedStopId(), isNot('pin.forgot'));
      await press(tester, 'L');
      expect(focusedStopId(), inPad);
      await press(tester, 'L');
      expect(focusedStopId(), 'pin.forgot');
    });
  }

  testWidgets('a picture that a newer app has is drawn as the first one', (
    tester,
  ) async {
    await Device(
      profiles: const [
        Profile(id: Profile.firstId, position: 0, picture: 'robot'),
      ],
      pins: const {},
    ).pumpWho(tester);
    expect(tester.widget<NfFace>(find.byType(NfFace)).look, NfFaceLook.smile);
    // Without a name it has a word of the app's.
    expect(find.text('Profile 1'), findsOneWidget);
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets(
      'the question and the keys fit, in large text and from right to '
      'left too: ${preset.name}',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final locale in const [Locale('en'), Locale('ar')]) {
          await Device().pumpWho(tester, preset: preset, locale: locale);
          expect(find.byType(WhoIsWatching), findsOneWidget);
          await tester.ensureVisible(find.text('Maya'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Maya'));
          await tester.pumpAndSettle();
          // From left to right in every language.
          expect(
            tester.getCenter(findStop('pin.1')).dx,
            lessThan(tester.getCenter(findStop('pin.3')).dx),
          );
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }
}
