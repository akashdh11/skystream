// The link in the code picture of "Add a device", over the real router: it asks
// before anything happens, and its code stays out of what the router keeps, what
// is saved for a restart, the log and a report.
import 'dart:convert' show latin1;

import 'package:flutter/foundation.dart' show FlutterErrorDetails;
import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfTextField;
import 'package:sky_core/sky_core.dart'
    show CrashKind, CrashRecord, DeviceFacts, LogLevel;
import 'package:sky_data/sync.dart' show SyncTrouble;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/common/diagnostics/app_report.dart';
import 'package:skystream/common/diagnostics/log_tail.dart' show LoggedEntry;
import 'package:skystream/common/sync/sync.dart' show SyncState;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/sync/sync.dart' show SyncLink;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../features/sync/support/stand_in_sync.dart';
import '../../support/link_reports.dart';
import '../../support/pump_router_app.dart';
import '../../support/test_logging.dart';

final _l10n = AppLocalizationsEn();

const _code = 'K7QM4TXA92RD';
final String _link = SyncLink.of(_code);

/// Whether [text] holds the code, however it is written.
bool _hasCode(String text) =>
    text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '').contains(_code);

/// Sends [uri] to the app as the platform does.
Future<void> _send(WidgetTester tester, String uri) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
      ),
      (_) {},
    );

/// Looks into all that is kept or sent, now.
Future<void> _expectNowhere(WidgetTester tester, RouterHarness app) async {
  final router = app.router;
  final inForce = router.routerDelegate.currentConfiguration;
  for (final text in [
    '${router.routeInformationProvider.value.uri}',
    '${router.routeInformationProvider.value.state}',
    '${inForce.uri}',
    '$inForce',
    '${router.state.uri}',
  ]) {
    expect(_hasCode(text), isFalse, reason: 'the router has it');
  }

  final saved = await tester.getRestorationData();
  // ignore: invalid_use_of_protected_member
  final bytes = latin1.decode(saved.binary!);
  expect(bytes, contains('/settings'), reason: 'the place is saved');
  expect(_hasCode(bytes), isFalse, reason: 'a restart would find it');

  final logged = [
    '${[for (final data in talker.history) data.message]}',
  ];
  expect(logged.any(_hasCode), isFalse, reason: 'the log has it');

  // The most that an error can tell of a page: all its widgets.
  final report = appReport(
    head: ReportHead(
      app: 'SkyStream',
      system: 'made up',
      device: const DeviceFacts(
        isTv: false,
        isDesktopOs: false,
        osLowRamFlag: false,
        is32BitUserland: false,
        totalRamMb: 8000,
      ),
      written: DateTime.utc(2026),
    ),
    crashes: [
      CrashRecord(
        time: DateTime.utc(2026),
        kind: CrashKind.flutter,
        message: tester.binding.rootElement!.toStringDeep(),
      ),
    ],
    log: [
      for (final text in logged)
        LoggedEntry(time: DateTime.utc(2026), level: LogLevel.info, text: text),
    ],
  );
  expect(report, contains('EditableText'), reason: 'the form is in it');
  expect(_hasCode(report), isFalse, reason: 'a report has it');
}

void main() {
  Future<void> look(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> press(WidgetTester tester, String label) async {
    final button = find.widgetWithText(NfButton, label).last;
    // With the wide letters of the tests a question is longer than a phone.
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await look(tester);
  }

  for (final isCold in [true, false]) {
    testLogging('a link ${isCold ? 'that starts the app' : 'to a running app'} '
        'asks first, and its code is kept nowhere', (tester) async {
      final sync = StandInSync();
      final app = await pumpRouterApp(
        tester,
        location: isCold ? _link : null,
        overrides: standInSync(sync),
      );
      if (!isCold) await _send(tester, _link);
      await look(tester);
      expect(app.location, startsWith('/settings'));
      expect(find.text(_l10n.syncAskTitle), findsOneWidget);
      expect(focusedStopId(), 'confirm.cancel');
      expect(sync.asked, isEmpty);

      await press(tester, _l10n.syncConnect);
      expect(sync.asked, ['join $_code']);
      sync.joined.complete(SyncTrouble.unreachable);
      await look(tester);
      expect(
        tester.widget<NfTextField>(find.byType(NfTextField)).error,
        _l10n.syncUnreachable,
      );
      await _expectNowhere(tester, app);
    });
  }

  group("over somebody's own server", () {
    final own = ServerAddress.of('https://own.example')!;
    final link = SyncLink.of(_code, server: own);

    testWidgets('the question names it, and only a yes goes there', (
      tester,
    ) async {
      final sync = StandInSync();
      final app = await pumpRouterApp(tester, overrides: standInSync(sync));
      final said = find.textContaining(_l10n.syncAskServer('own.example'));
      await _send(tester, link);
      await look(tester);
      expect(said, findsOneWidget);
      expect(focusedStopId(), 'confirm.cancel');
      await press(tester, _l10n.cancel);
      expect(find.byType(NfTextField), findsNothing);
      expect(sync.asked, isEmpty);

      await _send(tester, link);
      await look(tester);
      await press(tester, _l10n.syncConnect);
      expect(sync.asked, ['join $_code over own.example']);
      sync.joined.complete(SyncTrouble.wrongCode);
      await look(tester);
      expect(
        tester.widget<NfTextField>(find.byType(NfTextField)).error,
        _l10n.syncCodeWrong,
      );
      expect(find.text(_l10n.syncOtherServer(_l10n.server)), findsNothing);
      await _expectNowhere(tester, app);
      expect('${app.router.state.uri}', isNot(contains('own')));
    });

    testWidgets('a build without a server joins one there', (tester) async {
      final sync = StandInSync();
      await pumpRouterApp(
        tester,
        overrides: standInSync(sync, isOffered: false),
      );
      await _send(tester, link);
      await look(tester);
      await press(tester, _l10n.syncConnect);
      expect(sync.asked, ['join $_code over own.example']);
      sync.joined.complete(null);
      await look(tester);
      expect(find.text(_l10n.syncJoined), findsOneWidget);
      expect(find.text(_l10n.serverLineOwn('own.example')), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets(
      'of two links the second is asked over the first, and once it is '
      'taken the first is asked anew',
      (tester) async {
        final sync = StandInSync();
        await pumpRouterApp(tester, overrides: standInSync(sync));
        final toOwn = find.textContaining(_l10n.syncAskServer('own.example'));
        final toOurs = find.textContaining(_l10n.syncAskServerOurs);
        await _send(tester, _link);
        await look(tester);
        expect(find.text(_l10n.syncAskTitle), findsOneWidget);
        expect(toOurs, findsNothing, reason: 'it is in use');
        await _send(tester, link);
        await look(tester);
        expect(toOwn, findsOneWidget);
        await press(tester, _l10n.syncConnect);
        sync.joined.complete(null);
        await look(tester);
        expect(sync.asked, ['join $_code over own.example']);
        // The first one's question, which said nothing of a server. What tells that
        // the device has joined stands over its buttons for a while.
        expect(toOwn, findsNothing);
        await tester.pump(const Duration(seconds: 10));
        await look(tester);
        await press(tester, _l10n.syncConnect);
        expect(sync.asked, hasLength(1));
        expect(toOurs, findsOneWidget, reason: 'it would go back');
        // Somebody has come meanwhile.
        sync.show(SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]));
        await press(tester, _l10n.syncConnect);
        expect(sync.asked, hasLength(1));
        expect(find.text(_l10n.syncAskTitle), findsNothing);
        expect(find.text(_l10n.syncAlready), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 10));
      },
    );

    testWidgets('one whose server can’t be read opens the page alone', (
      tester,
    ) async {
      final sync = StandInSync();
      await pumpRouterApp(tester, overrides: standInSync(sync));
      await _send(tester, '$_link&server=http%3A%2F%2Fown.example');
      await look(tester);
      expect(find.text(_l10n.syncAskTitle), findsNothing);
      expect(sync.asked, isEmpty);
    });
  });

  testWidgets('a no asks nobody', (tester) async {
    final sync = StandInSync();
    await pumpRouterApp(tester, overrides: standInSync(sync));
    await _send(tester, _link);
    await look(tester);
    await press(tester, _l10n.cancel);
    expect(find.byType(NfTextField), findsNothing);
    expect(sync.asked, isEmpty);
  });

  testWidgets('a device that shares with others already stays where it '
      'is', (tester) async {
    final sync = StandInSync(
      SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]),
    );
    await pumpRouterApp(tester, overrides: standInSync(sync));
    await _send(tester, _link);
    await look(tester);
    expect(find.text(_l10n.syncAskTitle), findsNothing);
    expect(find.text(_l10n.syncAlready), findsOneWidget);
    expect(sync.asked, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('without a server, or without a code, it opens the page '
      'alone', (tester) async {
    final sync = StandInSync();
    final app = await pumpRouterApp(
      tester,
      overrides: standInSync(sync, isOffered: false),
    );
    for (final link in [_link, '${_link}2']) {
      await _send(tester, link);
      await look(tester);
      expect(app.location, startsWith('/settings'));
      expect(app.router.state.uri.hasQuery, isFalse);
      expect(find.text(_l10n.syncAskTitle), findsNothing);
      // The row says it, and so does a toast for a link that is one.
      expect(
        find.text(_l10n.serverLineNone),
        link == _link ? findsNWidgets(2) : findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 10));
    }
    expect(tester.takeException(), isNull);
  });

  // `%FF` is no UTF-8: the query does not decode, and go_router and the
  // framework report that outside the app.
  testWidgets('one that has no text behind the code asks nothing', (
    tester,
  ) async {
    var sync = StandInSync();
    void expectNothingAsked(
      RouterHarness app,
      List<FlutterErrorDetails> reports,
    ) {
      expect(reports.where((report) => !outsideTheApp(report)), isEmpty);
      expect(tester.takeException(), isNull);
      expect(app.router.state.uri.hasQuery, isFalse);
      expect(find.text(_l10n.syncAskTitle), findsNothing);
      expect(sync.asked, isEmpty);
    }

    final link = '$_link&x=%FF';
    late RouterHarness app;
    final cold = await reportsDuring(() async {
      app = await pumpRouterApp(
        tester,
        location: link,
        overrides: standInSync(sync),
      );
      await look(tester);
    });
    expectNothingAsked(app, cold);
    // Another start of the app makes its own.
    sync = StandInSync();
    app = await pumpRouterApp(
      tester,
      location: '/search',
      overrides: standInSync(sync),
    );
    final warm = await reportsDuring(() async {
      await _send(tester, link);
      await look(tester);
    });
    expectNothingAsked(app, warm);
  });
}
