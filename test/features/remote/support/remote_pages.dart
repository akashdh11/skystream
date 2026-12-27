// The two sides of "Phone remote" for tests of its pages, over the real router,
// with a line between them that is made up.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/features/remote/application/remote_host_control.dart';
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';
import 'package:skystream/features/remote/presentation/remote_screen.dart';

import '../../../support/pump_router_app.dart';

/// "Phone remote" in Settings.
const remotePage = '/settings/remote';

final _key = Uint8List(32);

/// Two phones that a TV knows; the second one gave no name.
final phoneAsha = PairedPhone(id: 'one', name: 'Asha', key: _key);
final phoneNameless = PairedPhone(id: 'two', key: _key);

/// A TV that a phone knows.
final pairedTv = PairedDevice(
  id: 'tv',
  name: 'Living room TV',
  isTv: true,
  address: '192.168.1.20',
  port: 40123,
  key: _key,
);

/// A computer that a phone finds on the network.
const foundMac = NearbyHost(
  id: 'mac',
  name: 'Desk',
  address: '192.168.1.30',
  port: 40123,
);

/// What the code picture of another TV says.
const kitchenInvitation = RemoteInvitation(
  id: 'kitchen',
  name: 'Kitchen TV',
  addresses: ['192.168.1.66'],
  port: 40123,
  digits: '482916',
);

/// A TV that is open to phones, with the first one connected.
const openHost = RemoteHostState(
  isOpen: true,
  id: 'tv',
  name: 'Living room TV',
  port: 40123,
  addresses: ['192.168.1.20'],
  digits: '482916',
  connected: {'one'},
);

/// The stored pairings, in memory.
class FakePairings extends PairingsStore {
  FakePairings(this._first);
  final RemotePairings _first;

  @override
  Future<RemotePairings> build() async => _first;

  @override
  Future<void> change(RemotePairings Function(RemotePairings now) how) async =>
      state = AsyncData(how(await future));
}

/// The side that is steered; it notes in [done] what it was told.
class FakeHost extends RemoteHostControl {
  FakeHost(this._first);
  final RemoteHostState _first;
  final List<String> done = [];

  @override
  RemoteHostState build() => _first;

  @override
  Future<void> lookAgain() async {}

  @override
  void showDigits({required bool isOpen}) =>
      done.add(isOpen ? 'show digits' : 'hide digits');

  @override
  void newDigits() => done.add('new digits');

  void becomes(RemoteHostState next) => state = next;

  @override
  Future<void> forget(String phoneId) async => done.add('forget $phoneId');

  @override
  Future<void> switchTo({required bool isOn}) async => done.add('switch $isOn');
}

/// The line of a phone; what was sent stands in [sent], the rest in [done].
class FakeSession extends RemoteSession {
  FakeSession(this._first);
  final RemoteSessionState _first;
  final List<Map<String, Object?>> sent = [];
  final List<String> done = [];
  // ignore: riverpod_lint/avoid_public_notifier_properties
  RemoteRefusal? refusal;

  @override
  RemoteSessionState build() => _first;

  @override
  void Function() hold() {
    done.add('hold');
    return () => done.add('let go');
  }

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// How often it was asked to watch for a film: the shell asks, not the pages.
  int watches = 0;

  @override
  void watchFilm() => watches++;

  @override
  void use(PairedDevice device) {
    done.add('use ${device.id}');
    state = connected(device: device);
  }

  @override
  void again() => done.add('again');

  @override
  void send(RemoteOrder order) => sent.add(order.toJson());

  @override
  Future<RemoteRefusal?> pair(
    NearbyHost host,
    String digits, {
    List<String> alsoAt = const [],
  }) async {
    done.add('pair ${host.id}');
    if (refusal == null) {
      state = connected(
        device: PairedDevice(
          id: host.id,
          name: host.name,
          address: host.address,
          port: host.port,
          key: _key,
        ),
      );
    }
    return refusal;
  }

  @override
  Future<NearbyHost?> hostAt(String address, int port) async {
    done.add('ask $address:$port');
    return address == foundMac.address ? foundMac : null;
  }

  void becomes(RemoteSessionState next) => state = next;
}

/// A phone that is connected.
RemoteSessionState connected({
  PairedDevice? device,
  RemoteFilm? film,
  PaceNews pace = const PaceNews(),
  TracksNews tracks = const TracksNews(),
  VolumeNews volume = const VolumeNews(level: 30),
  FieldNews field = const FieldNews(isOpen: false),
}) => RemoteSessionState(
  device: device ?? pairedTv,
  link: RemoteLink.on,
  film: film,
  pace: pace,
  paceAt: DateTime(2026),
  tracks: tracks,
  volume: volume,
  field: field,
);

/// A phone that is connected to a TV with an episode on it.
final playingRemote = connected(
  film: const RemoteFilm(
    name: 'Glass Harbor',
    line: 'S2 E4 · The Pier',
    length: Duration(minutes: 14, seconds: 48),
    hasNext: true,
  ),
  pace: const PaceNews(
    stage: RemoteStage.ready,
    place: Duration(minutes: 5, seconds: 12),
  ),
  tracks: const TracksNews(
    subtitles: [
      RemoteTrack(id: '0', name: 'English', isOn: true),
      RemoteTrack(id: '1', name: 'Hindi'),
    ],
  ),
);

DeviceFacts _facts({bool isTv = false, bool isDesktop = false}) => DeviceFacts(
  isTv: isTv,
  isDesktopOs: isDesktop,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A TV, or a computer unless [isTv].
List<Override> hostOverrides(
  FakeHost host, {
  List<PairedPhone> phones = const [],
  bool isTv = true,
}) => [
  deviceFactsProvider.overrideWithValue(_facts(isTv: isTv, isDesktop: !isTv)),
  remoteHostControlProvider.overrideWith(() => host),
  pairingsStoreProvider.overrideWith(
    () => FakePairings(RemotePairings(id: 'tv', phones: phones)),
  ),
];

/// A phone.
List<Override> phoneOverrides(
  FakeSession session, {
  List<PairedDevice> devices = const [],
  List<NearbyHost> found = const [],
  // A page that looks and finds nobody has a spinner, which never settles.
  NearbyFault? fault = NearbyFault.unavailable,
}) => [
  deviceFactsProvider.overrideWithValue(_facts()),
  remoteSessionProvider.overrideWith(() => session),
  pairingsStoreProvider.overrideWith(
    () => FakePairings(RemotePairings(id: 'me', devices: devices)),
  ),
  foundHostsProvider.overrideWith(
    (_) => fault == null || found.isNotEmpty
        ? Stream.value(found)
        : Stream.error(fault),
  ),
  networkSettingsProvider.overrideWithValue(() async {}),
];

/// The remote on the screen of a phone that knows [pairedTv], in the [state] given.
Future<FakeSession> pumpRemote(
  WidgetTester tester,
  RemoteSessionState state, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  final session = FakeSession(state);
  await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: textDirection,
    location: remotePage,
    overrides: phoneOverrides(session, devices: [pairedTv]),
  );
  await tester.pumpAndSettle();
  unawaited(showRemote(tester.element(find.text('Living room TV').first)));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(find.byType(RemoteScreen), findsOneWidget);
  return session;
}
