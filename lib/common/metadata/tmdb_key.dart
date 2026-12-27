import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart' show PrefKeys, TmdbBlocked, TmdbClient;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/settings/settings.dart' show SettingsReader;

part 'tmdb_key.g.dart';

/// Whose key TMDB is asked with, in the order in which they win
/// (`TmdbConfig.apiKey`).
enum TmdbKeyOwner {
  /// The person's own, from Settings.
  person,

  /// The one they once gave Nuvio.
  nuvio,

  /// The one this build came with.
  build,

  /// There is none, so TMDB answers nothing.
  nobody;

  /// Whose key wins when [own] is the person's and [nuvio] is Nuvio's, each null
  /// or blank when there is none, in a build that has one or not.
  static TmdbKeyOwner of({
    required String? own,
    required String? nuvio,
    bool built = TmdbConfig.buildTimeApiKey != '',
  }) {
    if (own != null && own.trim().isNotEmpty) return person;
    if (nuvio != null && nuvio.trim().isNotEmpty) return TmdbKeyOwner.nuvio;
    return built ? build : nobody;
  }
}

/// Counts the changes of the key that TMDB is asked with, for whatever has
/// failed without a good one and asks again once there may be one: Explore, and
/// an open title page (plan 6E, Ruling 6E-R11).
///
/// Its number means nothing: whoever listens hears that there was a change. A
/// call reads the key itself, so nothing else has to follow this.
@Riverpod(keepAlive: true)
class TmdbKeyChanges extends _$TmdbKeyChanges {
  @override
  int build() => 0;

  void _tell() => state++;
}

/// Calls [changed] at each change of the key for as long as [ref]'s provider
/// lives, also while nobody looks at it.
///
/// `ref.listen` would keep a change back until somebody looks again, and tell
/// it in the middle of that page's build, where no state may change.
void onTmdbKeyChange(Ref ref, void Function() changed) {
  final heard = ref.container.listen(
    tmdbKeyChangesProvider,
    (_, _) => changed(),
  );
  ref.onDispose(heard.close);
}

/// Keeps [key] as the person's own, and puts it in force at once. An empty one
/// goes back to the next in line ([TmdbKeyOwner]).
///
/// It fails when [key] couldn't be stored: it is in force all the same, until the
/// app closes.
Future<void> keepTmdbKey(SettingsReader read, String key) {
  final own = key.trim();
  final stored = read(preferencesProvider)
      .set(PrefKeys.tmdbApiKey, own.isEmpty ? null : own);
  TmdbConfig.setUserApiKey(own);
  read(tmdbKeyChangesProvider.notifier)._tell();
  return stored;
}

/// Removes the key that Nuvio was once given, at once and everywhere: its
/// scrapers, and the rest of the app, which used it where there was no other
/// (Ruling 6E-R12).
///
/// It fails when that couldn't be stored: the key comes back at the next launch.
Future<void> forgetNuvioTmdbKey(SettingsReader read) {
  final stored = read(preferencesProvider).set(PrefKeys.nuvioTmdbApiKey, null);
  TmdbConfig.setNuvioApiKey(null);
  read(tmdbKeyChangesProvider.notifier)._tell();
  return stored;
}

/// Asks TMDB whether it takes a key, before it is kept.
typedef TmdbKeyCheck = Future<ServiceCheck> Function(
  String key, {
  Future<void>? stopped,
});

/// Asks through the client that every other call to TMDB goes through, with the
/// key in question in place of the one in force.
@Riverpod(keepAlive: true)
TmdbKeyCheck tmdbKeyCheck(Ref ref) => (key, {stopped}) async {
  final endpoints = ref.read(tmdbEndpointsProvider);
  var blocked = false;
  final check = await askService(
    ref.read(skyDioProvider),
    (dio) async {
      final tmdb = TmdbClient(
        dio: () => dio,
        apiKey: () => key,
        endpoints: endpoints,
      );
      try {
        await tmdb.checkKey();
      } on TmdbBlocked {
        // A network or a region that refuses TMDB, in a few plain words.
        blocked = true;
        rethrow;
      }
      return true;
    },
    refusal: (status) => status == 401 ? ServiceRefusal.key : null,
    stopped: stopped,
  );
  return blocked ? const ServiceNotChecked(ServiceSilence.blocked) : check;
};
