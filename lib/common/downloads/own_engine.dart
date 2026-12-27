/// Our own engine as this system's executor, in an isolate of the app (plan 5B,
/// R1 and R3), on the desktops. Android has it without a screen
/// (`android_downloads.dart`).
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show DownloadExecutor, EngineLimits, IsolateExecutor;
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/site_check.dart'
    show internetWitnesses;
import 'package:skystream/common/net/offline_probe.dart' show OfflineProbe;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'own_engine.g.dart';

/// Makes our own engine, and tells it when a setting or the network changes.
final class OwnEngine extends EngineHome {
  OwnEngine({
    required super.support,
    required super.settings,
    required super.changes,
    required super.films,
    required this._network,
    super.atWork,
    this._limits = const EngineLimits(),
  });

  /// Whether the system has a network, each time that this changes, and also
  /// when it has another one. It is first listened to when there is an engine.
  final Stream<bool> Function() _network;
  final EngineLimits _limits;

  @override
  DownloadExecutor makeEngine() => IsolateExecutor(
    folder: path,
    settings: settings,
    witnesses: internetWitnesses,
    limits: _limits,
    onFault: EngineHome.onFault,
  );

  @override
  List<StreamSubscription<void>> follow() => [
    _network().listen(
      (isThere) => engine?.network(isThere: isThere),
      // It isn't always noticed anyway, so the engine tries by itself too.
      onError: (Object error) => talker.warning(
        'Downloads: the network is not followed (${error.runtimeType})',
      ),
    ),
  ];
}

/// Whether the system has a network, each time that it says something of it, as
/// [OfflineProbe] judges that: Windows says that there is none behind a VPN or a
/// firewall, too. A test hands in its own [said] and [probe].
Stream<bool> networkChanges({
  Stream<List<ConnectivityResult>>? said,
  OfflineProbe? probe,
}) {
  final judge = probe ?? OfflineProbe();
  return (said ?? Connectivity().onConnectivityChanged).asyncMap(
    (now) async => !await judge.isNone(now),
  );
}

/// The app's [OwnEngine].
@Riverpod(keepAlive: true)
OwnEngine ownEngine(Ref ref) {
  final home = engineHomeOf(ref);
  final engine = OwnEngine(
    support: home.support,
    settings: home.settings,
    changes: home.changes,
    films: home.films,
    network: networkChanges,
  );
  ref.onDispose(engine.dispose);
  return engine;
}
