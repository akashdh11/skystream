import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sync.dart' show ServerCheck, checkServer;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

part 'server_asker.g.dart';

/// Asks what is at an address that somebody typed, before it is kept.
typedef ServerAsker = Future<ServerCheck> Function(ServerAddress address);

@riverpod
ServerAsker serverAsker(Ref ref) {
  final dio = ref.watch(skyDioProvider);
  return (address) => checkServer(dio, address);
}
