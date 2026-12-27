// A Wi-Fi that first wants a sign-in on a page: who is asked on each system, and
// what opens then. Apple's page is a server on this machine, and NetworkManager a
// bus of the test's own.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodCall, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/loopback.dart' show LoopbackOnly;
import 'package:skystream/common/net/apple_sign_in.dart';
import 'package:skystream/common/net/sign_in_probe.dart';
import 'package:skystream/common/net/sign_in_source.dart';

import '../../support/browser_probe.dart';
import '../../support/fake_sign_in_probe.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  /// What the source under test has opened, and what the browser answers.
  final opened = <Uri>[];
  var opens = true;
  Future<bool> open(Uri address) async {
    opened.add(address);
    return opens;
  }

  setUp(() {
    opened.clear();
    opens = true;
  });

  group('the probe', () {
    test('asks each time it is asked, and those at the same moment share one '
        'ask', () async {
      final source = _Source();
      final probe = SystemSignInProbe(source);
      expect(source.asks, isEmpty);
      final answers = Future.wait([
        for (var i = 0; i < 40; i++) probe.isWanted(),
      ]);
      expect(source.asks, hasLength(1));
      source.asks.single.complete(true);
      expect(await answers, everyElement(isTrue));

      final again = probe.isWanted();
      expect(source.asks, hasLength(2));
      source.asks.last.complete(false);
      expect(await again, isFalse);
    });

    test('takes an error, at once or later, for a no', () async {
      final source = _Source();
      final probe = SystemSignInProbe(source);
      final failed = probe.isWanted();
      source.asks.single.completeError(StateError('gone'));
      expect(await failed, isFalse);
      expect(await probe.open(), isTrue);

      source.fails = true;
      expect(await probe.isWanted(), isFalse);
      expect(await probe.open(), isFalse);
      source.fails = false;
      expect(await probe.open(), isTrue);
    });

    test(
      "every other test's device wants no sign-in, and asks nobody",
      () async {
        final asked = _runner(messenger, (_) => true);
        final container = ProviderContainer.test();
        final probe = container.read(signInProbeProvider);
        expect(await probe.isWanted(), isFalse);
        expect(await probe.open(), isFalse);
        expect(asked, isEmpty);
      },
    );

    test('only on an iPhone, an iPad and a Mac does an ask go out to the '
        'network', () {
      final before = debugSignInSource;
      debugSignInSource = null;
      addTearDown(() => debugSignInSource = before);
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final system in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = system;
        final probe = ProviderContainer.test().read(signInProbeProvider);
        expect(
          probe.asksTheNetwork,
          system == TargetPlatform.iOS || system == TargetPlatform.macOS,
          reason: '$system',
        );
      }
      expect(FakeSignInProbe().asksTheNetwork, isFalse);
      expect(FakeSignInProbe(asksTheNetwork: true).asksTheNetwork, isTrue);
    });

    test('each system has its own way to tell, and is asked nothing at the '
        'start', () async {
      final asked = _runner(messenger, (_) => true);
      final before = debugSignInSource;
      debugSignInSource = null;
      addTearDown(() => debugSignInSource = before);
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final (system, isIts) in <(TargetPlatform, Matcher)>[
        (TargetPlatform.android, isA<AndroidSignIn>()),
        (TargetPlatform.windows, isA<WindowsSignIn>()),
        (TargetPlatform.linux, isA<LinuxSignIn>()),
        (TargetPlatform.iOS, isA<AppleSignIn>()),
        (TargetPlatform.macOS, isA<AppleSignIn>()),
        (TargetPlatform.fuchsia, isA<NoSignIn>()),
      ]) {
        debugDefaultTargetPlatformOverride = system;
        expect(signInSourceOfThisDevice(), isIts, reason: '$system');
        final probe = ProviderContainer.test().read(signInProbeProvider);
        await pumpEventQueue();
        expect(asked, isEmpty, reason: '$system');
        if (system == TargetPlatform.android) {
          expect(await probe.isWanted(), isTrue);
          asked.clear();
        }
      }
    });
  });

  group('Android and Windows', () {
    test(
      'say it over the runner, and Android opens its own settings',
      () async {
        Object? answer = true;
        final asked = _runner(messenger, (_) => answer);
        const android = AndroidSignIn();
        final windows = WindowsSignIn(open: open);
        expect(await android.isWanted(), isTrue);
        expect(await windows.isWanted(), isTrue);
        expect(await android.open(), isTrue);
        expect(asked, ['isWanted', 'isWanted', 'open']);
        for (final said in [false, null]) {
          answer = said;
          expect(await android.isWanted(), isFalse);
          expect(await windows.isWanted(), isFalse);
          expect(await android.open(), isFalse);
        }
      },
    );

    test('each runner answers by the name the app uses', () {
      const android = 'android/app/src/main/kotlin/dev/akash/cloudstream';
      for (final (runner, methods) in const [
        ('$android/SignIn.kt', ['"isWanted"', '"open"']),
        ('windows/runner/flutter_window.cpp', ['"isWanted"']),
      ]) {
        final source = File(runner).readAsStringSync();
        for (final name in ['"${signInChannel.name}"', ...methods]) {
          expect(source, contains(name), reason: runner);
        }
      }
      expect(
        File('$android/MainActivity.kt').readAsStringSync(),
        contains('SignIn.register('),
      );
    });

    test('Windows opens the address that it opens itself', () async {
      final asked = _runner(messenger, (_) => true);
      final windows = WindowsSignIn(open: open);
      expect(await windows.open(), isTrue);
      expect(opened, [Uri.parse('http://www.msftconnecttest.com/redirect')]);
      opens = false;
      expect(await windows.open(), isFalse);
      expect(asked, isEmpty);
    });

    test('without the runner, or where it fails, nothing is wanted', () async {
      for (final source in const <SignInSource>[
        AndroidSignIn(),
        WindowsSignIn(),
      ]) {
        final probe = SystemSignInProbe(source);
        expect(await probe.isWanted(), isFalse);
        _runner(messenger, (_) => throw PlatformException(code: 'no'));
        expect(await probe.isWanted(), isFalse);
        messenger.setMockMethodCallHandler(signInChannel, null);
      }
      expect(await SystemSignInProbe(const AndroidSignIn()).open(), isFalse);
    });

    testWidgets('one that never answers is waited for no longer than two '
        'seconds', (tester) async {
      _runner(messenger, (_) => Completer<bool>().future);
      for (final ask in [
        SystemSignInProbe(const AndroidSignIn()).isWanted,
        SystemSignInProbe(const AndroidSignIn()).open,
        SystemSignInProbe(const WindowsSignIn()).isWanted,
      ]) {
        bool? answer;
        unawaited(ask().then((said) => answer = said));
        await tester.pump(
          const Duration(seconds: 2) - const Duration(milliseconds: 1),
        );
        expect(answer, isNull);
        await tester.pump(const Duration(milliseconds: 1));
        expect(answer, isFalse);
      }
    });

    testWidgets('an address goes out as every link of the app does', (
      tester,
    ) async {
      final browser = BrowserProbe(tester);
      expect(await const WindowsSignIn().open(), isTrue);
      expect(browser.opened, hasLength(1));
      expect(browser.onlyApps, isFalse);
      browser.answer = () async => throw PlatformException(code: 'none');
      expect(await const WindowsSignIn().open(), isFalse);
    });
  });

  group('Linux', () {
    late Directory folder;
    late DBusServer bus;
    late DBusAddress address;
    final clients = <DBusClient>[];

    setUp(() async {
      // A socket's path may have about a hundred signs.
      folder = await Directory('/tmp').createTemp('sign_in');
      bus = DBusServer();
      address = await bus.listenAddress(
        DBusAddress.unix(path: '${folder.path}/s'),
      );
    });
    tearDown(() async {
      for (final client in clients) {
        await client.close();
      }
      clients.clear();
      await bus.close();
      await folder.delete(recursive: true);
    });

    /// Signs in as somebody, which the package can't find out by itself on a Mac.
    DBusClient client() {
      final client = DBusClient(
        address,
        authClient: DBusAuthClient(uid: '1000'),
      );
      clients.add(client);
      return client;
    }

    LinuxSignIn linux() => LinuxSignIn(system: client, open: open);

    Future<_NetworkManager> manager(Map<String, DBusValue> says) async {
      final its = client();
      final manager = _NetworkManager(says);
      await its.requestName('org.freedesktop.NetworkManager');
      await its.registerObject(manager);
      return manager;
    }

    test('only what NetworkManager calls a portal wants a sign-in', () async {
      final its = await manager({});
      for (final (connectivity, wanted) in const [
        (0, false), // Unknown.
        (1, false), // None.
        (2, true), // Portal.
        (3, false), // Limited.
        (4, false), // Full.
      ]) {
        its.says['Connectivity'] = DBusUint32(connectivity);
        expect(await linux().isWanted(), wanted, reason: '$connectivity');
      }
    });

    test('with its check switched off, or without the property, nobody '
        'knows', () async {
      const portal = DBusUint32(2);
      final its = await manager({
        'Connectivity': portal,
        'ConnectivityCheckEnabled': const DBusBoolean(true),
      });
      expect(await linux().isWanted(), isTrue);
      for (final says in <Map<String, DBusValue>>[
        {
          'Connectivity': portal,
          'ConnectivityCheckEnabled': const DBusBoolean(false),
        },
        {'ConnectivityCheckEnabled': const DBusBoolean(true)},
        {'Connectivity': const DBusString('2')},
      ]) {
        its.says = says;
        expect(await linux().isWanted(), isFalse, reason: '$says');
      }
    });

    test('its own page is opened, where it names one on the web', () async {
      final its = await manager({
        'Connectivity': const DBusUint32(2),
        'ConnectivityCheckUri': const DBusString('http://check.example.org/'),
      });
      expect(await linux().open(), isTrue);
      expect(opened, [Uri.parse('http://check.example.org/')]);
      opens = false;
      expect(await linux().open(), isFalse);
      opens = true;
      opened.clear();
      for (final uri in <DBusValue?>[
        null,
        const DBusString(''),
        const DBusString('file:///etc/hosts'),
        const DBusUint32(1),
      ]) {
        its.says = {'Connectivity': const DBusUint32(2)};
        if (uri != null) its.says['ConnectivityCheckUri'] = uri;
        expect(await linux().open(), isFalse, reason: '$uri');
      }
      expect(opened, isEmpty);
    });

    test('without NetworkManager, or without a bus, nothing is wanted, and '
        'no connection stays open', () async {
      final watcher = client();
      Future<int> connected() async => (await watcher.listNames())
          .where((name) => name.startsWith(':'))
          .length;
      final before = await connected();
      final alone = SystemSignInProbe(linux());
      expect(await alone.isWanted(), isFalse);
      expect(await alone.open(), isFalse);
      await pumpEventQueue();
      expect(await connected(), before);

      final nowhere = SystemSignInProbe(
        LinuxSignIn(
          system: () => DBusClient(DBusAddress.unix(path: '${folder.path}/no')),
          open: open,
        ),
      );
      expect(await nowhere.isWanted(), isFalse);
      expect(await nowhere.open(), isFalse);
      expect(opened, isEmpty);
    });

    test('one that never answers is waited for no longer than two '
        'seconds', () async {
      final its = await manager({'Connectivity': const DBusUint32(2)});
      its.answers = false;
      final clock = _Clock(const Duration(seconds: 2));
      final wanted = clock.run(SystemSignInProbe(linux()).isWanted);
      await its.asked.future;
      clock.strike();
      expect(await wanted, isFalse);
    });
  });

  group('iPhone, iPad and Mac', () {
    /// Apple's own page, as the network that wants no sign-in lets it through.
    const known =
        '<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>';
    const page = '/hotspot-detect.html';
    late _Server server;

    setUp(() async {
      // flutter_test's own answers every request with a 400.
      final before = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = before);
      server = await _Server.start();
      addTearDown(server.stop);
    });

    /// A device on Wi-Fi, or as [types] says, that asks [server] for Apple's page.
    AppleSignIn apple({
      Future<List<ConnectivityResult>> Function()? types,
      Future<List<InternetAddress>> Function(String host)? lookup,
    }) => AppleSignIn(
      known: server.at(page),
      types: types ?? () async => const [ConnectivityResult.wifi],
      lookup: lookup ?? (_) async => [InternetAddress.loopbackIPv4],
      open: open,
    );

    test("Apple's known page wants no sign-in", () async {
      for (final body in [
        known,
        '$known\n',
        known.toLowerCase().replaceAll('success', 'Success'),
        'Success',
      ]) {
        server.answers[page] = _answer(200, body: body);
        final it = apple();
        expect(await it.isWanted(), isFalse, reason: body);
        expect(await it.open(), isFalse);
      }
      expect(server.heads, hasLength(4));
      expect(opened, isEmpty);
    });

    test('a redirect to another host wants one, and the address it led to '
        'opens', () async {
      final hotel = server.at('/login?room=1', host: 'localhost');
      server.answers[page] = _answer(302, headers: ['Location: $hotel']);
      server.answers['/login?room=1'] = _answer(200, body: 'Welcome');
      final it = apple();
      expect(await it.isWanted(), isTrue);
      expect(opened, isEmpty);
      expect(await it.open(), isTrue);
      expect(opened, [hotel]);
      opens = false;
      expect(await it.open(), isFalse);
    });

    test('every redirect is followed by hand, five of them', () async {
      final first = server.at('/1', host: 'localhost');
      server.answers[page] = _answer(301, headers: ['Location: $first']);
      for (final (index, status) in const [302, 303, 307, 308].indexed) {
        server.answers['/${index + 1}'] = _answer(
          status,
          headers: ['Location: ${index + 2}'],
        );
      }
      server.answers['/5'] = _answer(200, body: 'Welcome');
      final it = apple();
      expect(await it.isWanted(), isTrue);
      await it.open();
      expect(opened.single, server.at('/5', host: 'localhost'));

      // One that leads on for ever is no known page either.
      server.heads.clear();
      server.answers['/5'] = _answer(302, headers: ['Location: /5']);
      expect(await it.isWanted(), isTrue);
      expect(server.heads, hasLength(6));
      await it.open();
      expect(opened.last, server.at('/5', host: 'localhost'));
    });

    test('a redirect that ends at the known page wants none', () async {
      final further = server.at('/further', host: 'localhost');
      server.answers[page] = _answer(301, headers: ['Location: $further']);
      server.answers['/further'] = _answer(200, body: known);
      final it = apple();
      expect(await it.isWanted(), isFalse);
      expect(await it.open(), isFalse);
    });

    test('a page of its own in place of the known one wants a sign-in, and '
        'opens where it stands', () async {
      for (final (status, body) in [
        (200, '<html><body>Welcome to the hotel</body></html>'),
        (200, '<html><head><title>Success</title></head></html>'),
        (200, '<body>Success: you are nearly online</body>'),
        (200, ''),
        (511, known),
        (511, ''),
      ]) {
        server.answers[page] = _answer(status, body: body);
        final it = apple();
        expect(await it.isWanted(), isTrue, reason: '$status $body');
        await it.open();
        expect(opened, [server.at(page)]);
        opened.clear();
      }
    });

    test('a long page is not read to its end', () async {
      server.answers[page] =
          '${_head(200, ['Content-Length: 1000000000'])}${'a' * 100000}';
      server.keepsOpen = true;
      final it = apple();
      expect(await it.isWanted(), isTrue);
    });

    test('no answer, or one that says nothing, wants none', () async {
      final it = SystemSignInProbe(apple());
      for (final status in [204, 304, 400, 403, 404, 500, 503]) {
        server.answers[page] = _answer(status);
        expect(await it.isWanted(), isFalse, reason: '$status');
      }
      // It hangs up.
      server.answers[page] = '';
      expect(await it.isWanted(), isFalse);
      // It leads nowhere on the web.
      for (final to in ['', 'Location: tel:123', 'Location: app://x/y']) {
        server.answers[page] = _answer(302, headers: [if (to != '') to]);
        expect(await it.isWanted(), isFalse, reason: to);
      }
      await server.stop();
      expect(await it.isWanted(), isFalse);
      expect(await it.open(), isFalse);
      expect(opened, isEmpty);
    });

    test('silence is waited out for five seconds in all, and wants '
        'none', () async {
      final clock = _Clock(const Duration(seconds: 5));
      final arrived = server.arrival;
      final wanted = clock.run(SystemSignInProbe(apple()).isWanted);
      await arrived;
      clock.strike();
      expect(await wanted, isFalse);

      // The platform's own answer counts into it.
      final never = apple(types: () => Completer<Never>().future);
      final held = clock.run(SystemSignInProbe(never).isWanted);
      await pumpEventQueue();
      clock.strike();
      expect(await held, isFalse);
    });

    test('once it was led on, whatever comes there, a sign-in is '
        'wanted', () async {
      final hotel = server.at('/login', host: 'localhost');
      server.answers[page] = _answer(302, headers: ['Location: $hotel']);
      for (final answer in ['', _answer(403), _answer(500)]) {
        server.answers['/login'] = answer;
        final it = apple();
        expect(await it.isWanted(), isTrue, reason: answer);
        await it.open();
        expect(opened, [hotel]);
        opened.clear();
      }

      // Silence there, until the time is up.
      server.answers['/login'] = null;
      server.heads.clear();
      final it = apple();
      final clock = _Clock(const Duration(seconds: 5));
      final arrived = server.arrival.then((_) => server.arrival);
      final wanted = clock.run(it.isWanted);
      await arrived;
      clock.strike();
      expect(await wanted, isTrue);
      await it.open();
      expect(opened, [hotel]);
    });

    test('a page in the network itself is not asked for: a phone would ask '
        'the person about devices nearby', () async {
      for (final (address, nearby) in const [
        ('10.0.0.1', true),
        ('172.16.0.1', true),
        ('172.31.255.1', true),
        ('192.168.1.1', true),
        ('169.254.1.1', true),
        ('100.64.0.1', true),
        ('fe80::1', true),
        ('fd00::1', true),
        ('1.1.1.1', false),
        ('172.32.0.1', false),
        ('100.128.0.1', false),
        ('192.0.2.1', false),
        ('2001:db8::1', false),
      ]) {
        final hotel = server.at('/login', host: 'localhost');
        server.answers[page] = _answer(302, headers: ['Location: $hotel']);
        server.answers['/login'] = _answer(200, body: 'Welcome');
        server.heads.clear();
        final it = apple(lookup: (_) async => [InternetAddress(address)]);
        expect(await it.isWanted(), isTrue, reason: address);
        expect(server.heads, hasLength(nearby ? 1 : 2), reason: address);
        await it.open();
        expect(opened, [hotel]);
        opened.clear();
      }
    });

    test('only a device on Wi-Fi asks', () async {
      server.answers[page] = _answer(200, body: 'Welcome');
      for (final (types, asks) in const [
        ([ConnectivityResult.wifi], true),
        ([ConnectivityResult.wifi, ConnectivityResult.vpn], true),
        ([ConnectivityResult.mobile], false),
        ([ConnectivityResult.ethernet], false),
        ([ConnectivityResult.none], false),
        (<ConnectivityResult>[], false),
      ]) {
        server.heads.clear();
        expect(await apple(types: () async => types).isWanted(), asks);
        expect(server.heads, hasLength(asks ? 1 : 0), reason: '$types');
      }
    });

    test(
      'the page is kept for the button until the known one is seen',
      () async {
        final it = SystemSignInProbe(apple());
        server.answers[page] = _answer(200, body: 'Welcome');
        expect(await it.isWanted(), isTrue);
        server.answers[page] = '';
        expect(await it.isWanted(), isFalse);
        expect(await it.open(), isTrue);
        server.answers[page] = _answer(200, body: known);
        expect(await it.isWanted(), isFalse);
        expect(await it.open(), isFalse);
        expect(opened, hasLength(1));
      },
    );

    test('nothing in a request tells who asks', () async {
      final hotel = server.at('/login', host: 'localhost');
      server.answers[page] = _answer(
        302,
        headers: ['Location: $hotel', 'Set-Cookie: who=me; Path=/'],
      );
      server.answers['/login'] = _answer(
        302,
        headers: ['Location: /again', 'Set-Cookie: who=me; Path=/'],
      );
      server.answers['/again'] = _answer(200, body: 'Welcome');
      expect(await apple().isWanted(), isTrue);
      // The whole of it, to the letter.
      final port = hotel.port;
      expect(server.heads, [
        'GET $page HTTP/1.1\r\nconnection: close\r\n'
            'host: 127.0.0.1:$port\r\n\r\n',
        for (final path in ['/login', '/again'])
          'GET $path HTTP/1.1\r\nconnection: close\r\n'
              'host: localhost:$port\r\n\r\n',
      ]);
    });

    test("it goes past the computer's proxy", () async {
      HttpOverrides.global = _ProxyAsked();
      server.answers[page] = _answer(200, body: 'Welcome');
      expect(await apple().isWanted(), isTrue);
    });

    test("it is Apple's page that is asked, over plain http", () async {
      final guard = IOOverrides.current! as LoopbackOnly;
      final before = guard.refused.length;
      final it = AppleSignIn(
        types: () async => const [ConnectivityResult.wifi],
        open: open,
      );
      expect(await it.isWanted(), isFalse);
      expect(guard.refused.skip(before), ['captive.apple.com']);
    });
  });
}

/// Answers for the runner on the channel, until the test's end, and gives back
/// what it is asked.
List<String> _runner(
  TestDefaultBinaryMessenger messenger,
  FutureOr<Object?> Function(MethodCall call) answer,
) {
  final asked = <String>[];
  messenger.setMockMethodCallHandler(signInChannel, (call) async {
    asked.add(call.method);
    return answer(call);
  });
  addTearDown(() => messenger.setMockMethodCallHandler(signInChannel, null));
  return asked;
}

/// The head of an answer, with [headers] as lines.
String _head(int status, List<String> headers) => [
  'HTTP/1.1 $status Said',
  ...headers,
  'Connection: close',
  '\r\n',
].join('\r\n');

/// An answer, whole.
String _answer(
  int status, {
  List<String> headers = const [],
  String body = '',
}) =>
    '${_head(status, [...headers, if (status != 204 && status != 304) 'Content-Length: ${body.length}'])}'
    '$body';

/// A source whose answers the test gives.
final class _Source implements SignInSource {
  final List<Completer<bool>> asks = [];
  bool fails = false;

  @override
  bool get asksTheNetwork => false;

  @override
  Future<bool> isWanted() {
    if (fails) throw StateError('gone');
    asks.add(Completer());
    return asks.last.future;
  }

  @override
  Future<bool> open() => fails ? throw StateError('gone') : Future.value(true);
}

/// NetworkManager's end, with the properties the test gives it.
final class _NetworkManager extends DBusObject {
  _NetworkManager(this.says)
    : super(DBusObjectPath('/org/freedesktop/NetworkManager'));

  Map<String, DBusValue> says;

  /// Whether it answers at all.
  bool answers = true;

  /// Over once it was asked.
  final Completer<void> asked = Completer();

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) {
    expect(interface, 'org.freedesktop.NetworkManager');
    if (!asked.isCompleted) asked.complete();
    return answers
        ? Future.value(DBusGetAllPropertiesResponse(says))
        : Completer<DBusMethodResponse>().future;
  }
}

/// A server on this machine that answers each path as told, and keeps what it
/// was asked, to the letter.
final class _Server {
  _Server._(this._socket) {
    _socket.listen(_serve);
  }

  static Future<_Server> start() async =>
      _Server._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _socket;
  final List<Socket> _open = [];
  final StreamController<void> _arrivals = StreamController.broadcast(
    sync: true,
  );

  /// The answer for a path, whole. An empty one hangs up, and one for a path
  /// that isn't here never comes.
  final Map<String, String?> answers = {};

  /// The heads of the requests, in order.
  final List<String> heads = [];

  /// Whether a connection stays open after its answer.
  bool keepsOpen = false;

  /// Over with the next request.
  Future<void> get arrival => _arrivals.stream.first;

  Uri at(String path, {String host = '127.0.0.1'}) =>
      Uri.parse('http://$host:${_socket.port}$path');

  void _serve(Socket socket) {
    _open.add(socket);
    unawaited(socket.done.then((_) {}, onError: (Object _) {}));
    var head = '';
    socket.listen((bytes) {
      head += latin1.decode(bytes);
      if (!head.endsWith('\r\n\r\n')) return;
      heads.add(head);
      _arrivals.add(null);
      final answer = answers[head.split(' ')[1]];
      if (answer == null) return;
      socket.write(answer);
      if (!keepsOpen) unawaited(socket.close());
    }, onError: (Object _) {});
  }

  Future<void> stop() async {
    await _socket.close();
    for (final socket in _open) {
      socket.destroy();
    }
  }
}

/// A clock for the one wait of [length], which is over when the test says so.
/// Every other timer runs as it does.
final class _Clock {
  _Clock(this.length);

  final Duration length;
  _HeldTimer? _wait;

  T run<T>(T Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (_, parent, zone, duration, callback) {
        if (duration != length) {
          return parent.createTimer(zone, duration, callback);
        }
        return _wait = _HeldTimer(callback);
      },
    ),
  );

  /// The wait is over. It fails where nobody waits for so long.
  void strike() {
    final wait = _wait!;
    _wait = null;
    expect(wait.isActive, isTrue, reason: 'the answer was here before');
    // As with a timer that runs out: what comes after it is too late.
    wait.cancel();
    wait.callback();
  }
}

final class _HeldTimer implements Timer {
  _HeldTimer(this.callback);

  final void Function() callback;

  @override
  bool isActive = true;

  @override
  int get tick => 0;

  @override
  void cancel() => isActive = false;
}

/// A computer whose proxy nobody may ask for.
final class _ProxyAsked extends HttpOverrides {
  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      fail('the proxy was asked for');
}
