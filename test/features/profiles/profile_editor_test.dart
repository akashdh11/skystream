import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFaceLook, NfRow, NfTextField;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/features/profiles/profiles.dart' show WhoIsWatching;
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support.dart';

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Opens the page that changes the profile called [name].
Future<void> _edit(WidgetTester tester, String name) async {
  await _press(tester, find.text('Edit profiles'));
  await _press(tester, find.text(name));
}

void main() {
  useDeviceSettings();
  Future<Profile> at(Device device, int place) async =>
      (await device.store.list())[place];

  testWidgets('a new one begins with a picture that nobody has, and needs a '
      'name', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await _press(tester, find.text('Add profile'));
    await _press(tester, findStop('profile.save'));
    expect(find.text('Type a name'), findsOneWidget);
    expect(await device.store.list(), hasLength(3));

    await tester.enterText(find.byType(NfTextField), 'x' * 31);
    await tester.pump();
    expect(find.text('Type a name'), findsNothing);
    await _press(tester, findStop('profile.save'));
    expect(find.text('At most 30 characters'), findsOneWidget);

    await tester.enterText(find.byType(NfTextField), '  Nila ');
    await _press(tester, findStop('profile.save'));
    expect(find.text("Who's watching?"), findsOneWidget);
    expect(find.text('Nila'), findsOneWidget);
    final made = await at(device, 3);
    expect((made.name, made.picture, made.hasPin), ('Nila', 'surprise', false));
  });

  testWidgets('a PIN is chosen twice, and kept once "Save" is pressed', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Ravi');
    await _press(tester, findStop('profile.pin'));
    expect(find.text('Choose a PIN'), findsOneWidget);
    await typePin(tester, '1234');
    expect(
      tester
          .getSemantics(find.text('Type it once more'))
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await typePin(tester, '1243');
    expect(find.textContaining('not the same'), findsOneWidget);
    expect(find.text('Choose a PIN'), findsOneWidget);
    await typePin(tester, '1234');
    await typePin(tester, '1234');
    expect(find.text('Change PIN'), findsOneWidget);
    expect((await at(device, 2)).hasPin, isFalse);

    await _press(tester, findStop('profile.save'));
    expect((await at(device, 2)).hasPin, isTrue);
    expect(await device.store.checkPin(raviId, '1234'), isA<PinRight>());
  });

  testWidgets('going back from the choice of a PIN leaves it off', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Ravi');
    await _press(tester, findStop('profile.pin'));
    await _press(tester, findStop('pin.back'));
    expect(find.text('Change PIN'), findsNothing);
    await _press(tester, findStop('profile.save'));
    expect((await at(device, 2)).hasPin, isFalse);
  });

  testWidgets('one with a PIN is changed only by who knows it, who can take it '
      'off', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Maya');
    expect(find.text('PIN for Maya'), findsOneWidget);
    expect(find.text('Edit profile'), findsNothing);
    await typePin(tester, '4711');
    expect(find.text('Edit profile'), findsOneWidget);

    await _press(tester, findStop('profile.pin'));
    await _press(tester, findStop('profile.face-wink'));
    await tester.enterText(find.byType(NfTextField), 'Mia');
    await _press(tester, findStop('profile.save'));
    final changed = await at(device, 1);
    expect(
      (changed.name, changed.picture, changed.hasPin),
      ('Mia', NfFaceLook.wink.name, false),
    );
  });

  testWidgets('it names every service that each profile signs in at itself', (
    tester,
  ) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Ravi');
    final names = tester.widget<NfRow>(
      find.widgetWithText(NfRow, 'Tracker accounts'),
    );
    expect(names.line, 'Trakt, Simkl, MyAnimeList, AniList, TMDB');
  });

  testWidgets('Back changes nothing', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Ravi');
    await _press(tester, findStop('profile.face-wink'));
    await tester.enterText(find.byType(NfTextField), 'Raul');
    await _press(tester, findStop('profile.back'));
    expect(await at(device, 2), three[2]);
  });

  testWidgets('a profile is deleted after a question, and the first one '
      "can't be", (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Akira');
    expect(findStop('profile.delete'), findsNothing);
    await _press(tester, findStop('profile.back'));

    await _press(tester, find.text('Ravi'));
    await _press(tester, findStop('profile.delete'));
    expect(find.text('Delete Ravi?'), findsOneWidget);
    await _press(tester, find.text('Cancel'));
    expect(await device.store.list(), hasLength(3));
    await _press(tester, findStop('profile.delete'));
    await _press(tester, find.text('Delete'));
    expect(await device.store.list(), hasLength(2));
    expect(find.text('Ravi'), findsNothing);
  });

  testWidgets('what could not be saved or deleted can be tried again, and Back '
      'meanwhile closes this page alone', (tester) async {
    final device = Device();
    await device.pumpWho(tester);
    await _edit(tester, 'Ravi');
    // What a store says to a name that it doesn't take.
    device.failure = ArgumentError('a name');
    await tester.enterText(find.byType(NfTextField), 'Raul');
    await _press(tester, findStop('profile.save'));
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    await _press(tester, findStop('profile.delete'));
    await _press(tester, find.text('Delete'));
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(await device.store.list(), hasLength(3));

    device.failure = null;
    final gate = device.gate = Completer();
    await tester.ensureVisible(findStop('profile.save'));
    await tester.tap(findStop('profile.save'));
    await tester.pump();
    await tester.tap(findStop('profile.back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsNothing);
    expect(find.byType(WhoIsWatching), findsOneWidget);
    expect((await at(device, 2)).name, 'Raul');
  });

  testWidgets('the first one goes without a name until it gets one', (
    tester,
  ) async {
    final device = Device(
      profiles: const [Profile(id: Profile.firstId, position: 0)],
      pins: const {},
    );
    await device.pumpWho(tester);
    await _edit(tester, 'Profile 1');
    await _press(tester, findStop('profile.face-tongue'));
    await _press(tester, findStop('profile.save'));
    final first = await at(device, 0);
    expect((first.name, first.picture), (null, 'tongue'));
  });

  testWidgets('a remote gets to every control and to "Save"', (tester) async {
    final device = Device();
    await device.pumpWho(tester, preset: FormFactorPreset.tv, last: raviId);
    await press(tester, 'D');
    expect(focusedStopId(), 'who.edit');
    await press(tester, 'O');
    await press(tester, 'U');
    await tester.pumpAndSettle();
    // Up from the button goes to the nearest: straight to who is wanted.
    while (focusedStopId() != 'who.$raviId') {
      await press(tester, 'R');
    }
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(focusedStopId(), 'profile.face-shades');
    final met = <String?>{};
    for (var i = 0; i < 8; i++) {
      await press(tester, 'D');
      met.add(focusedStopId());
    }
    expect(met, containsAll(['profile.name', 'profile.pin', 'profile.save']));
    await press(tester, 'R');
    expect(focusedStopId(), 'profile.delete');
  });

  testWidgets('on a TV all there is to read is in sight, in larger text too', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
      await Device().pumpWho(
        tester,
        preset: FormFactorPreset.tv,
        locale: locale,
      );
      await _press(tester, findStop('who.edit'));
      await _press(tester, find.text('Ravi'));
      final l10n = lookupAppLocalizations(locale);
      final last = tester.getRect(find.text(l10n.profilePinIsALock));
      expect(last.bottom, lessThanOrEqualTo(540), reason: '$locale');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('the page fits, in large text and from right to left too: '
        '${preset.name}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final locale in const [Locale('en'), Locale('ar')]) {
        await Device().pumpWho(tester, preset: preset, locale: locale);
        await _press(tester, findStop('who.edit'));
        await _press(tester, find.text('Ravi'));
        expect(findStop('profile.save'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}
