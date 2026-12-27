// The test looks into it.
// ignore_for_file: riverpod_lint/avoid_public_notifier_properties
import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_data/sync.dart';
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/common/sync/server_in_use.dart'
    show keepServer, skyStreamServerProvider;
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/common/sync/this_device.dart';

/// A sync that asks nobody: each press waits until the test answers it.
class StandInSync extends Sync {
  StandInSync([this.first = const SyncState()]);

  final SyncState first;

  /// What was pressed, in its order.
  final List<String> asked = [];

  late Completer<SyncInvitation> invitation;
  late Completer<SyncTrouble?> joined;

  /// The profiles whose PIN was given, as the last press said.
  Set<String> unlocked = const {};

  /// How often its page was opened.
  int looks = 0;

  /// Whether whoever pressed last has gone since.
  bool hasLeft = false;

  void _watch(Future<void>? left) {
    hasLeft = false;
    left?.then((_) => hasLeft = true).ignore();
  }

  /// What [endEverywhere] answers.
  bool isReached = true;

  /// Whether the device refuses to keep or to give up a key.
  bool isFull = false, refusesToLeave = false;

  @override
  SyncState build() => first;

  void show(SyncState next) => state = next;

  @override
  void start() => asked.add('start');

  @override
  void look() => looks++;

  @override
  Future<void> turnOn() async {
    asked.add('on');
    if (isFull) throw StateError('made up');
    state = const SyncState(isOn: true);
  }

  @override
  Future<SyncInvitation> invite({
    required Set<String> unlocked,
    Future<void>? left,
  }) {
    asked.add('invite');
    this.unlocked = unlocked;
    _watch(left);
    return (invitation = Completer()).future;
  }

  @override
  Future<SyncTrouble?> join(
    String code, {
    required Set<String> unlocked,
    Future<void>? left,
  }) {
    asked.add('join $code');
    this.unlocked = unlocked;
    _watch(left);
    return (joined = Completer()).future;
  }

  @override
  Future<SyncTrouble?> joinElsewhere(
    ServerAddress server,
    String code, {
    required Set<String> unlocked,
    Future<void>? left,
  }) async {
    asked.add('join $code over ${server.name}');
    this.unlocked = unlocked;
    _watch(left);
    final trouble = await (joined = Completer()).future;
    if (trouble == null) {
      final ours = ref.read(skyStreamServerProvider);
      await keepServer(ref.read(preferencesProvider), server, ours: ours);
    }
    return trouble;
  }

  @override
  void hasJoined() => state = const SyncState(isOn: true);

  @override
  Future<void> endHere() async {
    asked.add('end here');
    if (isFull) throw StateError('made up');
    state = const SyncState();
  }

  @override
  Future<void> leave() async {
    asked.add('leave');
    if (refusesToLeave) throw StateError('made up');
    state = const SyncState();
  }

  @override
  Future<bool> endEverywhere() async {
    asked.add('everywhere');
    if (isReached) state = const SyncState();
    return isReached;
  }

  @override
  Future<void> addonsAreAdded(Set<String> names) async {
    asked.add('added ${names.join(' ')}');
    state = SyncState(isOn: state.isOn, others: state.others);
  }
}

/// SkyStream's server, as far as these tests know.
final ServerAddress madeUpServer = ServerAddress.of('https://ours.example')!;

/// The app with [sync], in a build that has a server unless [isOffered] says no.
/// With [isHeld] in a launch after failed ones.
List<Override> standInSync(
  StandInSync sync, {
  bool isOffered = true,
  bool isHeld = false,
}) => [
  safeStartDecisionProvider.overrideWithValue(
    SafeStartDecision(skipExtensions: isHeld, failedStarts: isHeld ? 2 : 0),
  ),
  skyStreamServerProvider.overrideWithValue(isOffered ? madeUpServer : null),
  syncProvider.overrideWith(() => sync),
  profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
  thisDeviceProvider.overrideWith(
    (ref) async => (name: 'Made-up phone', kind: SyncDeviceKind.phone),
  ),
];

/// Another device of a person's.
SyncDevice madeUpDevice(
  String name, {
  String id = 'a1',
  SyncDeviceKind kind = SyncDeviceKind.tv,
  DateTime? seenAt,
}) => SyncDevice(id: id, name: name, kind: kind, seenAt: seenAt);
