// The remote opened from elsewhere than its page in Settings: from the title's page,
// and from the message that a title was sent, whatever is on the screen by then.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/remote/remote_overrides.dart';
import 'package:skystream/common/remote/play_on.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/presentation/remote_screen.dart';

import '../../features/remote/support/remote_pages.dart';
import '../../support/pump_router_app.dart';

void main() {
  late FakeSession session;

  Future<PlayOn> phone(WidgetTester tester) async {
    session = FakeSession(connected());
    final app = await pumpRouterApp(
      tester,
      overrides: [
        ...phoneOverrides(session, devices: [pairedTv]),
        ...remoteOverrides(),
      ],
    );
    await tester.pump();
    // Not in the `return`: its type would be asked of the provider then.
    final tv = app.container.read(playOnProvider);
    return tv!;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets(
    'it stands over Home, once, and comes again after it was closed',
    (tester) async {
      final tv = await phone(tester);
      tv
        ..openRemote()
        ..openRemote();
      await settle(tester);
      expect(find.byType(RemoteScreen), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close'));
      await settle(tester);
      expect(find.byType(RemoteScreen), findsNothing);
      tv.openRemote();
      await settle(tester);
      expect(find.byType(RemoteScreen), findsOneWidget);
    },
  );

  testWidgets('nothing opens for a device that was removed meanwhile', (
    tester,
  ) async {
    final tv = await phone(tester);
    session.becomes(const RemoteSessionState());
    await tester.pump();
    tv.openRemote();
    await settle(tester);
    expect(find.byType(RemoteScreen), findsNothing);
  });
}
