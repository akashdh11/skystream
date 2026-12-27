/// Compile-time TMDB constants, and the image sizes: high-res or standard, as
/// the app picks with [configure].
///
/// The image size is a global because TMDB URLs are produced by pure utility
/// functions (`AppImageFallbacks`) and by model constructors (`TmdbDetails`,
/// `MultimediaItem.fromTmdb`) that have no Riverpod `Ref`, and device class
/// does not change at runtime. `sky_core` knows no device: the app says through
/// [configure] whether this one needs high-res sources.
///
/// Standard sizes apply until [configure] says otherwise, so anything that runs
/// before it — the first frame on cold start — gets the sizes a phone gets.
class TmdbConfig {
  /// TMDB API key baked in at build time, passed with
  /// `flutter run --dart-define=TMDB_API_KEY=...`.
  ///
  /// Only the fallback for when the user has not configured a key.
  static const String buildTimeApiKey = String.fromEnvironment('TMDB_API_KEY');

  /// User-supplied key from Settings, mirrored here from storage at boot by [setUserApiKey].
  static String _userApiKey = '';

  /// User-supplied key from Nuvio plugins screen, mirrored here by [setNuvioApiKey].
  static String _nuvioApiKey = '';

  /// The effective TMDB key: Settings first, then Nuvio plugins, then the
  /// build-time developer key.
  static String get apiKey {
    if (_userApiKey.isNotEmpty) {
      return _userApiKey;
    } else if (_nuvioApiKey.isNotEmpty) {
      return _nuvioApiKey;
    } else {
      return buildTimeApiKey;
    }
  }

  /// True when the key came from the user (Settings or Nuvio plugins) rather than the build.
  static bool get usingUserApiKey =>
      _userApiKey.isNotEmpty || _nuvioApiKey.isNotEmpty;

  /// Called at boot and whenever the user saves a new key in Settings.
  static void setUserApiKey(String? key) {
    _userApiKey = key?.trim() ?? '';
  }

  /// Called at boot and whenever the user saves a new key in Nuvio plugins screen.
  static void setNuvioApiKey(String? key) {
    _nuvioApiKey = key?.trim() ?? '';
  }

  static const String baseUrl = 'https://api.themoviedb.org/3';

  /// TMDB's API hosts, in lower case: [baseUrl]'s, and `api.tmdb.org`, which
  /// serves the same API where `themoviedb.org` is blocked (plan 3A, Rulings
  /// 3A-27, 3A-57 and 3A-59). A TMDB address holds its key in its query, so
  /// this one list says where the key may be, for all who ask:
  /// - what sends an extension's request, which skips the clearance for either
  ///   host (`lib/common/extensions/app_extension_http.dart`);
  /// - the clearance's interceptor, which leaves an answer from one of them
  ///   alone, wherever its request was first sent, so that a check met there
  ///   files nothing;
  /// - the clearance's store, whose load drops a record that released v2.9.0
  ///   filed with a TMDB address whole, key included.
  static const Set<String> apiHosts = {'api.themoviedb.org', 'api.tmdb.org'};

  /// Whether [host] is one of [apiHosts], whatever its case, with its trailing
  /// dots dropped however many: a name ending in a dot is the same host fully
  /// qualified, and TLS takes it (plan 3A's final fix wave, item 22). Any
  /// other host is none, a lookalike such as `api.themoviedb.org.evil.test`
  /// among them.
  static bool isApiHost(String host) {
    var end = host.length;
    while (end > 0 && host.codeUnitAt(end - 1) == 0x2E) {
      end--;
    }
    return apiHosts.contains(host.substring(0, end).toLowerCase());
  }

  /// TMDB's image root: an art address is this, `/`, a size such as `w500`,
  /// and TMDB's path. The sizes below are built on it, and so are the metadata
  /// clients' art addresses (plan 3A, Ruling 3A-12).
  static const String imageRoot = 'https://image.tmdb.org/t/p';

  static bool _highRes = false;

  /// Picks the image sizes: high-res sources when [highRes] is true, standard
  /// ones otherwise. May be called again; the last call wins.
  ///
  /// The app passes true on a TV (4K panels upscale `w1280` ~3× and look soft)
  /// and on a desktop OS (retina displays at large hero sizes hit the same
  /// wall). Tablet stays on standard sizes: iPad-class screens render posters
  /// at ~200 dp wide, where `w500` is already adequate at 2× DPR.
  static void configure({required bool highRes}) => _highRes = highRes;

  /// A high-res device gets `original`, TMDB's max, typically ≥ 1920 px wide.
  static String get backdropSizeUrl =>
      '$imageRoot/${_highRes ? 'original' : 'w1280'}';

  static String get posterSizeUrl => '$imageRoot/${_highRes ? 'w780' : 'w500'}';

  /// Cast head-shot and thumbnail size.
  static String get profileSizeUrl =>
      '$imageRoot/${_highRes ? 'h632' : 'w185'}';

  /// Generic fallback for logos, stills and anything without its own size.
  static String get imageBaseUrl => posterSizeUrl;
}
