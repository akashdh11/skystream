import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_net/sky_net.dart' show ServerAddress, kSyncServer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;

part 'server_in_use.g.dart';

/// SkyStream's own server, or null in a build that names none.
@Riverpod(keepAlive: true)
ServerAddress? skyStreamServer(Ref ref) => ServerAddress.of(kSyncServer);

/// The server that the sync and the watch parties of this device go over:
/// SkyStream's, or the one that somebody has entered (`docs/own-server.md`). Null
/// where there is neither: then the app offers neither a sync nor a party.
///
/// An entry that can't be read is none too, and not SkyStream's: whoever has
/// entered one doesn't want that.
///
/// A device in a sync leaves that one before this changes: `moveSync` does both.
@Riverpod(keepAlive: true)
class ServerInUse extends _$ServerInUse {
  @override
  ServerAddress? build() => keptServer(
    ref.watch(preferencesProvider),
    ours: ref.watch(skyStreamServerProvider),
  );

  /// Has them go over [server] from now on, or over SkyStream's for null. When it
  /// can't be kept, this fails, and the one of before is in use.
  Future<void> use(ServerAddress? server) async {
    final settings = ref.read(preferencesProvider);
    final ours = ref.read(skyStreamServerProvider);
    final before = settings.peek(PrefKeys.syncServer);
    final next = server ?? ours;
    try {
      await keepServer(settings, next, ours: ours);
    } on Object {
      // It would stand there until the next start all the same.
      await settings.set(PrefKeys.syncServer, before).catchError((_) {});
      rethrow;
    }
    if (ref.mounted) state = next;
  }

  /// Has them go over the server that is kept: a sync that was joined over another
  /// one has kept that with itself.
  void useKept() => state = keptServer(
    ref.read(preferencesProvider),
    ours: ref.read(skyStreamServerProvider),
  );
}

/// The server of a person's own that this device uses, or null where it is
/// SkyStream's or there is none.
@Riverpod(keepAlive: true)
ServerAddress? ownServer(Ref ref) => switch (ref.watch(serverInUseProvider)) {
  final server? when server != ref.watch(skyStreamServerProvider) => server,
  _ => null,
};

/// The server that [settings] name, where SkyStream's is [ours]. Null for none,
/// and for an entry that can't be read.
ServerAddress? keptServer(
  Preferences settings, {
  required ServerAddress? ours,
}) => switch (settings.peek(PrefKeys.syncServer)) {
  final text? => ServerAddress.of(text),
  null => ours,
};

/// Keeps [server] for the next start. SkyStream's is kept as nothing, so that a
/// later app may know another address for it.
Future<void> keepServer(
  Preferences settings,
  ServerAddress? server, {
  required ServerAddress? ours,
}) => settings.set(PrefKeys.syncServer, server == ours ? null : server?.text);
