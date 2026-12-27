// The link in the code picture of a TV or a computer, over the real router: it
// opens "Phone remote" in Settings, asks, and leaves the digits nowhere.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/remote.dart';
import 'package:skystream/features/remote/presentation/remote_phone_page.dart';

import '../../support/pump_router_app.dart';

final _link = const RemoteInvitation(
  id: 'c0ffee',
  name: 'Living room TV',
  addresses: ['192.168.1.20'],
  port: 40123,
  digits: '048291',
).link();

Future<void> _open(WidgetTester tester, String uri) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

final _question = find.text('Connect this phone to Living room TV?');

void main() {
  testWidgets('a link that starts the app opens the page, asks once, and is '
      'gone after a restart', (tester) async {
    final app = await pumpRouterApp(tester, location: _link);
    await tester.pumpAndSettle();
    expect(app.location, RemoteInvitation.path);
    expect(find.byType(RemotePhonePage), findsOneWidget);
    expect(_question, findsOneWidget);
    expect(app.container.read(openInvitationProvider), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(_question, findsNothing);

    await tester.restartAndRestore();
    await tester.pumpAndSettle();
    expect(app.location, RemoteInvitation.path);
    expect(_question, findsNothing);
  });

  testWidgets('a link to a running app does the same', (tester) async {
    final app = await pumpRouterApp(tester);
    await _open(tester, _link);
    expect(app.location, RemoteInvitation.path);
    expect(_question, findsOneWidget);
  });

  testWidgets('one that is not whole opens the page alone', (tester) async {
    final app = await pumpRouterApp(tester);
    await _open(tester, _link.replaceFirst('192.168.1.20', '8.8.8.8'));
    expect(app.location, RemoteInvitation.path);
    expect(find.byType(RemotePhonePage), findsOneWidget);
    expect(_question, findsNothing);
  });
}
