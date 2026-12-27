import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show ProxyGateway;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart' show clearanceProvider;
import 'package:skystream/core/services/local_proxy_service.dart';

import '../known_servers.dart';
import 'proxy_gateway.dart';

part 'proxy_providers.g.dart';

/// The way to the local proxy for every engine: what `deliveryFor` answers
/// `ViaProxy` for goes to its `wrap`. Reading this starts nothing, and builds
/// no extension runtime: that is asked for when a source needs its interceptor.
@Riverpod(keepAlive: true)
ProxyGateway proxyGateway(Ref ref) {
  final proxy = ref.watch(localProxyProvider);
  final known = ref.watch(knownServersProvider);
  proxy
    ..knows(known.habits)
    ..onHabit = known.keepHabit;
  ref.onDispose(() => proxy.onHabit = null);
  final gateway = LocalProxyGateway(
    proxy: proxy,
    known: known,
    httpsOnlyIn: ref.watch(clearanceProvider).httpsOnlyIn,
    holdInterceptor: (handle) async {
      final hold = await ref
          .read(cloudStreamRuntimeProvider)
          .holdVideo(handle, endpoint: true);
      final endpoint = hold?.endpoint;
      if (hold == null || endpoint == null) {
        hold?.close();
        return null;
      }
      return InterceptorHold(
        port: endpoint.port,
        token: endpoint.token,
        close: hold.close,
      );
    },
  );
  ref.onDispose(gateway.close);
  return gateway;
}
