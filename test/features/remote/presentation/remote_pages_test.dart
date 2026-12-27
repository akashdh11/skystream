// "Phone remote" in Settings on both sides, and the remote itself, over the real
// router: what each shows, and what a press says to the other device. The line
// between them is made up here; remote_session_test.dart has the real one.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfQrCode, NfSlider;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/remote/application/remote_host_control.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';
import 'package:skystream/features/remote/presentation/remote_screen.dart';

import '../../../support/pump_router_app.dart';

import '../support/remote_pages.dart';

Finder _named(String label) => find.bySemanticsLabel(label);

/// Presses [it] once it stands in the middle of the page, under none of its bars.
Future<void> _press(WidgetTester tester, Finder it) async {
  await Scrollable.ensureVisible(tester.element(it), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(it);
}

/// Until a sheet stands, on a page whose search never settles.
Future<void> _slide(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('on a TV and a computer', () {
    testWidgets('it is off at first, and nothing but the switch is there', (
      tester,
    ) async {
      final host = FakeHost(const RemoteHostState());
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: remotePage,
        overrides: hostOverrides(host),
      );
      await tester.pumpAndSettle();
      expect(find.text('Let phones control SkyStream'), findsOneWidget);
      expect(find.byType(NfQrCode), findsNothing);
      await _press(tester, find.text('Let phones control SkyStream'));
      await tester.pumpAndSettle();
      expect(
        app.container.read(preferencesProvider).peek(PrefKeys.phoneRemote),
        isTrue,
      );
    });

    for (final (preset, isTv) in [
      (FormFactorPreset.tv, true),
      (FormFactorPreset.desktop, false),
      (FormFactorPreset.desktopNarrow, false),
    ]) {
      testWidgets('switched on it shows the steps, the digits, the picture '
          'and the phones (${preset.name})', (tester) async {
        final host = FakeHost(openHost);
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          location: remotePage,
          overrides: hostOverrides(
            host,
            phones: [phoneAsha, phoneNameless],
            isTv: isTv,
          ),
        );
        await app.container
            .read(preferencesProvider)
            .set(PrefKeys.phoneRemote, true);
        await tester.pumpAndSettle();
        expect(host.done, ['show digits']);
        expect(find.text('482 916'), findsOneWidget);
        expect(_named('4 8 2 9 1 6'), findsOneWidget);
        expect(find.byType(NfQrCode), findsOneWidget);
        expect(
          find.text(
            'On the phone, open SkyStream, then Settings, Phone remote.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('192.168.1.20:40123'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('A phone'),
          80,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Asha'), findsOneWidget);
        expect(find.text('Connected'), findsOneWidget);
        await _press(tester, find.text('A phone'));
        await tester.pumpAndSettle();
        expect(find.text('Remove A phone?'), findsOneWidget);
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        expect(host.done.last, 'forget two');
      });
    }

    testWidgets('while there is no code its room is kept, and nothing moves as '
        'it comes', (tester) async {
      final host = FakeHost(
        const RemoteHostState(
          isOpen: true,
          id: 'tv',
          name: 'Living room TV',
          port: 40123,
          addresses: ['192.168.1.20'],
        ),
      );
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: remotePage,
        overrides: hostOverrides(host, isTv: false),
      );
      await app.container
          .read(preferencesProvider)
          .set(PrefKeys.phoneRemote, true);
      await tester.pumpAndSettle();
      expect(find.text('••• •••'), findsOneWidget);
      expect(find.byType(NfQrCode), findsNothing);
      final address = find.textContaining('192.168.1.20:40123');
      final camera = find.textContaining('Or scan this');
      final was = (tester.getRect(address), tester.getRect(camera));
      host.becomes(openHost);
      await tester.pumpAndSettle();
      expect(find.text('••• •••'), findsNothing);
      expect(find.text('482 916'), findsOneWidget);
      expect(find.byType(NfQrCode), findsOneWidget);
      expect((tester.getRect(address), tester.getRect(camera)), was);
    });

    testWidgets('after too many wrong codes a press brings a new one', (
      tester,
    ) async {
      final host = FakeHost(
        const RemoteHostState(
          isOpen: true,
          id: 'tv',
          name: 'Living room TV',
          port: 40123,
          addresses: ['192.168.1.20'],
          isSpent: true,
        ),
      );
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: remotePage,
        overrides: hostOverrides(host),
      );
      await app.container
          .read(preferencesProvider)
          .set(PrefKeys.phoneRemote, true);
      await tester.pumpAndSettle();
      expect(find.byType(NfQrCode), findsNothing);
      await tester.tap(find.text('Get a new code'));
      expect(host.done.last, 'new digits');
    });

    testWidgets(
      'one that is turned away for its wrong codes finds a way on: the '
      'code stays for the others, with the button for a new one',
      (tester) async {
        final host = FakeHost(
          const RemoteHostState(
            isOpen: true,
            id: 'tv',
            name: 'Living room TV',
            port: 40123,
            addresses: ['192.168.1.20'],
            digits: '482916',
            isSpent: true,
          ),
        );
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: remotePage,
          overrides: hostOverrides(host),
        );
        await app.container
            .read(preferencesProvider)
            .set(PrefKeys.phoneRemote, true);
        await tester.pumpAndSettle();
        expect(find.text('482 916'), findsOneWidget);
        expect(find.byType(NfQrCode), findsOneWidget);
        await tester.tap(find.text('Get a new code'));
        expect(host.done.last, 'new digits');
      },
    );

    testWidgets('it says what keeps phones away', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final host = FakeHost(openHost);
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: remotePage,
        overrides: hostOverrides(host, isTv: false),
      );
      await app.container
          .read(preferencesProvider)
          .set(PrefKeys.phoneRemote, true);
      await tester.pumpAndSettle();
      expect(find.textContaining('private in Windows'), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('on a phone', () {
    testWidgets('its devices and those around it are listed, and a device '
        'opens the remote', (tester) async {
      final session = FakeSession(RemoteSessionState(device: pairedTv));
      await pumpRouterApp(
        tester,
        location: remotePage,
        overrides: phoneOverrides(
          session,
          devices: [pairedTv],
          // This phone's own name comes back, and so does the TV it knows.
          found: [
            foundMac,
            const NearbyHost(id: 'me', name: 'Me', address: '', port: 1),
            NearbyHost(
              id: pairedTv.id,
              name: pairedTv.name,
              address: pairedTv.address,
              port: pairedTv.port,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Living room TV'), findsOneWidget);
      expect(find.text('Desk'), findsOneWidget);
      expect(find.text('Me'), findsNothing);
      await tester.tap(find.text('Living room TV'));
      await tester.pumpAndSettle();
      expect(find.byType(RemoteScreen), findsOneWidget);
      expect(session.done, ['use tv', 'hold']);
      await tester.tap(_named('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(RemoteScreen), findsNothing);
      expect(session.done.last, 'let go');
    });

    testWidgets('the sixth digit connects, and wrong ones are said', (
      tester,
    ) async {
      final session = FakeSession(const RemoteSessionState())
        ..refusal = RemoteRefusal.digits;
      await pumpRouterApp(
        tester,
        location: remotePage,
        overrides: phoneOverrides(session, found: [foundMac]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desk'));
      await tester.pumpAndSettle();
      expect(find.text('Type the six digits that Desk shows.'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '12345');
      await tester.pumpAndSettle();
      expect(session.done, isEmpty);
      await tester.enterText(find.byType(EditableText), '123456');
      await tester.pumpAndSettle();
      expect(session.done, ['pair mac']);
      expect(find.textContaining('That code is wrong'), findsOneWidget);
      session.refusal = null;
      await tester.enterText(find.byType(EditableText), '౪654321'.substring(1));
      await tester.pumpAndSettle();
      expect(find.byType(RemoteScreen), findsOneWidget);
    });

    for (final (name, devices, words) in [
      (
        'a code picture only asks, and connects after a yes',
        const <PairedDevice>[],
        'It can then control SkyStream there.',
      ),
      (
        'one that names a device of the person\'s says so',
        [pairedTv],
        'Living room TV is already connected.',
      ),
      (
        'so does one whose name only looks like it',
        [pairedTv.called('living room\u200c TV', isTv: true)],
        'Living room TV is already connected.',
      ),
    ]) {
      testWidgets(name, (tester) async {
        final session = FakeSession(const RemoteSessionState());
        final app = await pumpRouterApp(
          tester,
          location: remotePage,
          overrides: phoneOverrides(session, devices: devices),
        );
        app.container
            .read(openInvitationProvider.notifier)
            .put(
              const RemoteInvitation(
                id: 'another',
                name: 'Living room TV',
                addresses: ['192.168.1.66', '10.0.0.66'],
                port: 40123,
                digits: '482916',
              ),
            );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Connect this phone to Living room TV?'), findsOne);
        expect(find.textContaining(words), findsOneWidget);
        expect(
          find.textContaining('\n\n192.168.1.66:40123\n10.0.0.66:40123'),
          findsOneWidget,
        );
        expect(session.done, isEmpty);
        await tester.tap(find.text('Connect'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(session.done.first, 'pair another');
        expect(find.text('Connecting to Living room TV…'), findsOneWidget);
        expect(find.byType(RemoteScreen), findsOneWidget);
      });
    }

    testWidgets('one that comes while the page asks for something else waits '
        'for it', (tester) async {
      final app = await pumpRouterApp(
        tester,
        location: remotePage,
        overrides: phoneOverrides(FakeSession(const RemoteSessionState())),
      );
      await tester.tap(find.text('Type an address'));
      await tester.pumpAndSettle();
      app.container
          .read(openInvitationProvider.notifier)
          .put(kitchenInvitation);
      await tester.pumpAndSettle();
      expect(find.text('Connect this phone to Kitchen TV?'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Connect this phone to Kitchen TV?'), findsOneWidget);
    });

    testWidgets('an address that is typed leads to the digits', (tester) async {
      final session = FakeSession(const RemoteSessionState());
      final app = await pumpRouterApp(
        tester,
        overrides: phoneOverrides(session, fault: null),
      );
      app.container.read(appRouterProvider).go(remotePage);
      await _slide(tester);
      expect(find.text('Looking for TVs and computers…'), findsOneWidget);
      await tester.tap(find.text('Type an address'));
      await _slide(tester);
      Future<void> ask(String address) async {
        await tester.enterText(find.byType(EditableText), address);
        await tester.tap(find.text('Next'));
        await _slide(tester);
      }

      await ask('example.com:80');
      expect(
        find.text("That isn't an address on a home network"),
        findsOneWidget,
      );
      await ask('192.168.1.99:40123');
      expect(
        find.text("SkyStream doesn't answer at this address"),
        findsOneWidget,
      );
      await ask('192.168.1.30:40123');
      expect(session.done, [
        'ask 192.168.1.99:40123',
        'ask 192.168.1.30:40123',
      ]);
      expect(find.text('Type the six digits that Desk shows.'), findsOneWidget);
    });

    testWidgets('a refused permission is said, with the way to it', (
      tester,
    ) async {
      await pumpRouterApp(
        tester,
        location: remotePage,
        overrides: phoneOverrides(
          FakeSession(const RemoteSessionState()),
          fault: NearbyFault.denied,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining("isn't allowed to find"), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
    });
  });

  group('the remote', () {
    testWidgets('a key is down for as long as the finger is', (tester) async {
      final session = await pumpRemote(tester, connected());
      final finger = await tester.startGesture(
        tester.getCenter(_named('Right')),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(session.sent, [
        const KeyOrder(RemoteKey.right, isDown: true).toJson(),
      ]);
      await finger.up();
      expect(
        session.sent.last,
        const KeyOrder(RemoteKey.right, isDown: false).toJson(),
      );
      session.sent.clear();
      await tester.tap(_named('Back'));
      await tester.tap(_named('Home').last);
      await tester.tap(_named('Search').last);
      expect(session.sent, [
        for (final button in RemoteButton.values) ButtonOrder(button).toJson(),
      ]);
    });

    testWidgets('left is on the left in every language', (tester) async {
      await pumpRemote(tester, connected(), textDirection: TextDirection.rtl);
      expect(
        tester.getCenter(find.byKey(const ValueKey(RemoteKey.left))).dx,
        lessThan(tester.getCenter(find.byKey(const ValueKey(RemoteKey.ok))).dx),
      );
    });

    testWidgets('five small buttons stand in one row, for a film with several '
        'voices too', (tester) async {
      await pumpRemote(
        tester,
        connected(
          film: playingRemote.film,
          pace: playingRemote.pace,
          tracks: const TracksNews(
            subtitles: [RemoteTrack(id: '0', name: 'English', isOn: true)],
            audio: [
              RemoteTrack(id: '0', name: 'English', isOn: true),
              RemoteTrack(id: '1', name: 'Kannada'),
            ],
          ),
        ),
      );
      final tops = {
        for (final name in ['Subtitles', 'Audio', 'Volume', 'Next', 'Buttons'])
          tester.getTopLeft(find.text(name)).dy,
      };
      expect(tops, hasLength(1));
    });

    testWidgets('while something plays its controls are there, and the '
        'arrows a press away', (tester) async {
      final session = await pumpRemote(tester, playingRemote);
      expect(find.text('Glass Harbor'), findsOneWidget);
      expect(find.text('Playing on Living room TV'), findsOneWidget);
      expect(find.text('5:12'), findsOneWidget);
      expect(find.text('14:48'), findsOneWidget);
      await tester.tap(_named('Pause'));
      await tester.tap(_named('Forward 10 seconds'));
      await tester.ensureVisible(_named('Next'));
      await tester.tap(_named('Next'));
      expect(session.sent, [
        const FilmActOrder(FilmOrder.pause).toJson(),
        const JumpByOrder(Duration(seconds: 10)).toJson(),
        const FilmActOrder(FilmOrder.next).toJson(),
      ]);
      session.sent.clear();

      await tester.tap(_named('Subtitles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hindi'));
      await tester.pumpAndSettle();
      expect(session.sent, [const SubtitleOrder('1').toJson()]);
      session.sent.clear();

      // A drag says where it ends, once.
      final bar = find.byType(NfSlider);
      await tester.drag(bar, const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(session.sent, hasLength(1));
      await tester.pump(const Duration(seconds: 2));

      await tester.ensureVisible(_named('Buttons'));
      await tester.tap(_named('Buttons'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey(RemoteKey.ok)), findsOneWidget);
      await tester.tap(find.text('Glass Harbor'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey(RemoteKey.ok)), findsNothing);
    });

    testWidgets('what is typed goes out as it is typed, and its end', (
      tester,
    ) async {
      final session = await pumpRemote(tester, connected());
      await tester.tap(_named('Keyboard'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'glass');
      await tester.pump(const Duration(milliseconds: 200));
      expect(session.sent, [const TextOrder('glass').toJson()]);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(
        session.sent.last,
        const TextOrder('glass', isDone: true).toJson(),
      );
      expect(find.byType(EditableText), findsNothing);
    });

    for (final (name, field, isObscured) in [
      (
        'a password',
        const FieldNews(
          isOpen: true,
          isHidden: true,
          isSecret: true,
          number: 4,
        ),
        true,
      ),
      (
        'an address',
        const FieldNews(isOpen: true, isHidden: true, number: 4),
        false,
      ),
    ]) {
      testWidgets('for $name the keyboard learns nothing, and what stands '
          'there stays there', (tester) async {
        final session = await pumpRemote(tester, connected(field: field));
        await tester.tap(_named('Keyboard'));
        await tester.pumpAndSettle();
        final text = tester.widget<EditableText>(find.byType(EditableText));
        expect(text.obscureText, isObscured);
        expect(text.keyboardType, TextInputType.url);
        expect(
          find.text("What stands there already isn't shown here."),
          findsOneWidget,
        );
        await tester.enterText(find.byType(EditableText), 'abc');
        await tester.pump(const Duration(milliseconds: 200));
        expect(session.sent, [const TextOrder('abc', only: 4).toJson()]);
        // The focus goes to another field there: this one has no more to say.
        session.becomes(
          connected(field: const FieldNews(isOpen: true, number: 5)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(EditableText), findsNothing);
        expect(session.sent, hasLength(1));
      });
    }

    testWidgets('a code picture that the camera brings meanwhile closes it, '
        'with what lies over it, and asks', (tester) async {
      final session = await pumpRemote(tester, connected());
      await tester.tap(find.text('Living room TV').last);
      await tester.pumpAndSettle();
      expect(find.text('Remove'), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(RemoteScreen)))
          .read(openInvitationProvider.notifier)
          .put(kitchenInvitation);
      await tester.pumpAndSettle();
      expect(find.byType(RemoteScreen), findsNothing);
      expect(find.text('Connect this phone to Kitchen TV?'), findsOneWidget);
      expect(session.done.last, 'let go');
    });

    testWidgets('a device that has forgotten the phone is connected again '
        'there', (tester) async {
      final session = await pumpRemote(
        tester,
        RemoteSessionState(
          device: pairedTv,
          link: RemoteLink.lost,
          why: RemoteRefusal.unknown,
        ),
      );
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '482916');
      await tester.pumpAndSettle();
      expect(session.done, contains('pair tv'));
      expect(find.byKey(const ValueKey(RemoteKey.ok)), findsOneWidget);
    });

    testWidgets('a line that is lost says why, and a press tries '
        'again', (tester) async {
      final session = await pumpRemote(
        tester,
        RemoteSessionState(
          device: pairedTv,
          link: RemoteLink.lost,
          why: RemoteRefusal.unreachable,
        ),
      );
      expect(
        find.textContaining("Living room TV doesn't answer"),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      expect(session.done.last, 'again');
      session.becomes(
        RemoteSessionState(device: pairedTv, link: RemoteLink.connecting),
      );
      await tester.pump();
      expect(find.text('Connecting to Living room TV…'), findsOneWidget);
    });

    testWidgets('it can be taken off the list there', (tester) async {
      await pumpRemote(tester, connected());
      await tester.tap(find.text('Living room TV').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Remove Living room TV?'), findsOneWidget);
    });

    for (final (name, size, scale) in [
      ('a small phone', const Size(320, 568), 1.0),
      ('a small phone at 200 %', const Size(320, 568), 2.0),
      ('a phone on its side', const Size(667, 375), 1.0),
      ('a phone on its side at 200 %', const Size(667, 375), 2.0),
    ]) {
      testWidgets('nothing runs over on $name', (tester) async {
        final session = await pumpRemote(tester, playingRemote);
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_named('Buttons'));
        await tester.pump();
        await tester.tap(_named('Buttons'));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey(RemoteKey.ok)), findsOneWidget);
        session.becomes(connected());
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
