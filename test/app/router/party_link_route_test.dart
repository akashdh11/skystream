// An invitation to a watch party on somebody's own server, over the real router: it
// opens the form and goes nowhere by itself, and its code stays out of what the
// router keeps and of what is saved for a restart.
import 'dart:convert' show latin1;

import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfTextField;
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/features/party/application/party_session.dart'
    show partySessionProvider;
import 'package:skystream/features/party/domain/party_room.dart'
    show PartyPerson;
import 'package:skystream/features/party/party.dart' show PartyInvitation;

import '../../features/party/support/party_stage.dart';
import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/pump_router_app.dart';

final String _link = PartyInvitation('M4K7PX2Q', own).link;

bool _hasCode(String text) =>
    text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '').contains('M4K7PX2Q');

Future<void> _send(WidgetTester tester, String uri) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
      ),
      (_) {},
    );

void main() {
  for (final isCold in [true, false]) {
    testWidgets('one ${isCold ? 'that starts the app' : 'to a running app'} '
        'stands in the form', (tester) async {
      final stage = PartyStage();
      final app = await pumpRouterApp(
        tester,
        location: isCold ? _link : null,
        // Also in a build without a server.
        overrides: stage.overridesOf(hasServer: isCold, hasRouter: true),
      );
      if (!isCold) await _send(tester, _link);
      await settle(tester, 12);
      expect(app.location, startsWith('/settings'));
      expect(findStop('party-code'), findsOneWidget);
      expect(
        find.text('This watch party is on the server own.example.'),
        findsOneWidget,
      );
      expect(stage.codes, isEmpty, reason: 'nobody was asked');

      final router = app.router;
      for (final text in [
        '${router.routeInformationProvider.value.uri}',
        '${router.routerDelegate.currentConfiguration}',
        '${router.state.uri}',
      ]) {
        expect(_hasCode(text), isFalse);
        expect(text, isNot(contains('own.example')));
      }
      final saved = await tester.getRestorationData();
      // ignore: invalid_use_of_protected_member
      final bytes = latin1.decode(saved.binary!);
      expect(bytes, contains('/settings'));
      expect(_hasCode(bytes), isFalse);
      expect(
        _hasCode(tester.binding.rootElement!.toStringDeep()),
        isFalse,
        reason: 'a report can hold all widgets',
      );
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 20);
    });
  }

  testWidgets('one that isn’t whole opens the page alone', (tester) async {
    final stage = PartyStage();
    final app = await pumpRouterApp(
      tester,
      overrides: stage.overridesOf(hasRouter: true),
    );
    for (final link in [
      'skystreamapp://open/settings/general?party=M4K7PX2Q',
      'skystreamapp://open/settings/general?server=http%3A%2F%2Fown.example&party=M4K7PX2Q',
    ]) {
      await _send(tester, link);
      await settle(tester, 12);
      expect(app.location, startsWith('/settings'));
      expect(app.router.state.uri.queryParameters, isNot(contains('party')));
      expect(find.byType(NfTextField), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 20);
  });

  testWidgets(
    'one that takes the party’s film away leaves the way back to it',
    (tester) async {
      final stage = PartyStage();
      final app = await pumpRouterApp(
        tester,
        overrides: stage.overridesOf(hasRouter: true),
      );
      final host = stage.friend('Ravi', isHost: true);
      await settle(tester);
      host.line.pick(film, at: Duration.zero, plays: true);
      final party = app.container.read(partySessionProvider.notifier)
        ..join('AAAA2222', me: const PartyPerson('Mira'));
      await settle(tester);
      stage.finder.finds();
      await settle(tester, 12);
      for (var i = 0; i < 2; i++) {
        expect(find.byType(PlayerProbe), findsOneWidget);
        await _send(tester, 'skystreamapp://open/home');
        await settle(tester, 12);
        expect(find.byType(PlayerProbe), findsNothing);
        final going = app.container.read(partySessionProvider)!;
        expect(going.state.hasLeft, isTrue);
        party.comeBack();
        await settle(tester, 12);
      }
      expect(find.byType(PlayerProbe), findsOneWidget);
      party.leave();
      stage.end();
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 20);
    },
  );
}
