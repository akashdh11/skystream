import 'dart:async';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show DriftHttpCacheStore;
import 'package:sky_net/sky_net.dart'
    show
        ClearanceHook,
        DohResolver,
        DohSettings,
        DohStatus,
        HttpCacheStore,
        SkyHttpConfig,
        createSkyDio;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../core/network/clearance/clearance.dart' show Clearance;
import '../data/data_providers.dart';
import 'app_clearance_hook.dart';
import 'doh_settings_store.dart';

part 'net_providers.g.dart';

/// Where the DoH settings are saved: in the app's preferences, where a v2 user's
/// choice is copied to once.
@Riverpod(keepAlive: true)
DohSettingsStore dohSettingsStore(Ref ref) =>
    PrefsDohSettingsStore(ref.watch(preferencesProvider));

/// The DNS-over-HTTPS resolver the app's HTTP clients connect through.
///
/// It follows the settings in [dohSettingsStoreProvider]. Those that are saved
/// are in force from its first read on. Only on the launch after an update from
/// v2 do they come a moment later, once they are copied. It doesn't wait for
/// them: a connection that starts before they are in waits for
/// `DohResolver.ready` in the connection factory, up to the config's
/// `dohReadyGuard`, so that the first requests of a user who has DoH on do not
/// go to a system resolver that is blocked.
///
/// A store that cannot be read counts as DoH off: the resolver is ready, and no
/// connection waits for a load that has failed. Nothing here throws.
///
/// **A change applies at once,** without a restart, and the service is then
/// asked once whether it works (`DohResolver.check`), so that a choice that
/// doesn't is known now, and not after three failed connections (plan 6B, Ruling
/// 6B-R12). Nothing is asked at launch.
///
/// Its lookups go through the resolver's own default client, not through
/// [skyDioProvider]: they are not requests of the app, and go straight to the
/// resolver's endpoint. That client has a 5 second connect and receive
/// timeout, and closes a connection that comes after its connect timeout.
///
/// The resolver is closed, with its client, when the provider is disposed.
@Riverpod(keepAlive: true)
DohResolver dohResolver(Ref ref) {
  final resolver = DohResolver();
  ref.onDispose(resolver.close);
  // Whoever has changed the settings while they load has made them already.
  void goOn(Object error) {
    talker.warning(
      'The DNS over HTTPS settings cannot be read (${error.runtimeType})',
    );
    resolver.apply(resolver.settings);
  }

  try {
    // Read once: one resolver serves the app's clients for as long as they live.
    final store = ref.read(dohSettingsStoreProvider);
    final changes = store.changes.listen((settings) {
      resolver.apply(settings);
      unawaited(resolver.check());
    });
    ref.onDispose(changes.cancel);
    switch (store.load()) {
      case final DohSettings saved:
        resolver.apply(saved);
      case final Future<DohSettings> saved:
        unawaited(saved.then(resolver.apply, onError: goOn));
    }
  } on Object catch (error) {
    goOn(error);
  }
  return resolver;
}

/// The DoH settings in force, there at once and followed.
@Riverpod(keepAlive: true)
DohSettings dohSettings(Ref ref) {
  final resolver = ref.watch(dohResolverProvider);
  final changes = resolver.settingsChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return resolver.settings;
}

/// Whether DoH is in effect right now, there at once and followed.
@Riverpod(keepAlive: true)
DohStatus dohStatus(Ref ref) {
  final resolver = ref.watch(dohResolverProvider);
  final changes = resolver.statusChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return resolver.status;
}

/// How the app's HTTP clients reach its bot-check clearances: the hook that the
/// `ClearanceGate` of a client asks for the interceptor to apply.
///
/// It is the app's clearance system, `Clearance.instance`, and holds nothing
/// of its own. Reading this provider loads nothing; `ClearanceHook.ready` is
/// what starts the loading of the saved clearances if nobody has yet, and every
/// call gives the same loading. A client that was built before the loading
/// finished still gets the clearances, because its gate asks the hook request
/// by request.
@Riverpod(keepAlive: true)
ClearanceHook clearanceHook(Ref ref) => const AppClearanceHook();

/// Adds the clearance headers (the cookies and the user agent a site's bot
/// check earned) to the headers of a request to [Uri].
///
/// It is the same function type as the artwork's `ArtworkHeaderDecorator`, so
/// that this folder does not import the artwork folder. It may give the headers
/// back as they are.
typedef ClearanceHeaders = Map<String, String> Function(
  Uri uri,
  Map<String, String> headers,
);

/// The one place that reads `Clearance.instance` for request headers: the
/// artwork's image requests decorate their headers through it, and a test
/// overrides it.
@Riverpod(keepAlive: true)
ClearanceHeaders clearanceHeaders(Ref ref) => Clearance.instance.withClearance;

/// The app's clearance system itself, `Clearance.instance`, for who asks it more
/// than the two providers above answer: whether a site has let the app in, or
/// which cookies may not leave https.
@Riverpod(keepAlive: true)
Clearance clearance(Ref ref) => Clearance.instance;

/// Where the HTTP cache keeps its responses: a [DriftHttpCacheStore] over the
/// app's database ([appDatabaseProvider]).
///
/// [skyDioProvider] builds its client with whatever this gives, and the
/// requests that opt in to the cache (`HttpCachePolicy`) are answered from it.
/// The type allows null, which a test or start-up can override this provider
/// with: the client then has no cache, and a request is neither read from a
/// store nor written to one, whatever `HttpCachePolicy` it carries.
///
/// Reading this provider reads the database provider, which needs the support
/// directory that start-up overrides: read it only after that. The database
/// itself opens at its first statement, so building the store costs nothing,
/// and [skyDioProvider] is built with its cache from its first read.
@Riverpod(keepAlive: true)
HttpCacheStore? httpCacheStore(Ref ref) =>
    DriftHttpCacheStore(ref.watch(appDatabaseProvider));

/// The app's HTTP client: one for the life of the process, so that its
/// connections stay pooled and alive between requests.
///
/// It is `createSkyDio` over the default `SkyHttpConfig`, joined to the app by
/// three providers:
///
/// - [httpCacheStoreProvider] is the cache. While it gives null the client has
///   none.
/// - [clearanceHookProvider] is the bot-check clearance.
/// - [dohResolverProvider] is where a connection to a host name looks for its
///   address when the user has DNS over HTTPS on.
///
/// Identical GET requests that are in flight together share one network call,
/// and a failed request that is safe to send twice is sent again, twice at
/// most. Pass `ref.cancelToken()` (see `RefCancelToken`) to the request a
/// provider makes, so that it ends with the provider.
///
/// Sharing a call has two consequences for the caller:
///
/// - The request that starts a shared call decides its extras and timeouts for
///   every request that joins it. A request that a person waits for
///   (`ClearanceExtra.personWaiting`) therefore passes
///   `SkyNetExtra.noCoalesce`.
/// - Each request that shares a call applies its own `validateStatus` to the
///   status of the answer. A bot check that stays unsolved comes back as the
///   answer the site gave, and a Cloudflare check is a 403: a caller with the
///   default `validateStatus` gets a `DioException` of type `badResponse` that
///   carries the check's page, where `dioClientProvider`, which does not
///   coalesce, hands the page back as a response. A caller that wants the page
///   as a response whatever its status passes
///   `Options(validateStatus: (_) => true)`, or keeps its request out of
///   coalescing with `SkyNetExtra.noCoalesce`. A check page with a 200 status
///   comes back as a response either way.
///
/// The client is built again when one of the three providers changes. The old
/// client is closed by force then, as when the provider is disposed: the
/// requests still on it fail.
@Riverpod(keepAlive: true)
Dio skyDio(Ref ref) {
  final dio = createSkyDio(
    const SkyHttpConfig(),
    cache: ref.watch(httpCacheStoreProvider),
    clearance: ref.watch(clearanceHookProvider),
    doh: ref.watch(dohResolverProvider),
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
}
