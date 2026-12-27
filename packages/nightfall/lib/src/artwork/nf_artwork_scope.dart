import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/widgets.dart' show BuildContext, InheritedWidget;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;

import 'artwork_kind.dart' show ArtworkUrlResolver;

/// What artwork needs from the app: the [ArtworkUrlResolver] that picks the
/// rendition to fetch, and the [BaseCacheManager] that fetches and keeps it.
///
/// The kit knows no image host and fetches nothing. `SkyStreamApp` installs the
/// scope, with the app's resolver and cache manager, above everything that
/// shows or precaches artwork.
class NfArtworkScope extends InheritedWidget {
  const NfArtworkScope({
    super.key,
    required this.resolver,
    required this.cacheManager,
    required super.child,
  });

  /// Turns an artwork URL into the URL of the rendition that fits.
  final ArtworkUrlResolver resolver;

  /// Fetches the files that artwork shows and keeps them on disk.
  final BaseCacheManager cacheManager;

  /// The scope above [context], which [context] then depends on, or null when
  /// there is none.
  static NfArtworkScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NfArtworkScope>();

  /// The scope above [context], which [context] then depends on.
  ///
  /// Throws a [FlutterError] when there is none.
  static NfArtworkScope of(BuildContext context) {
    final scope = maybeOf(context);
    if (scope == null) {
      throw FlutterError(
        'NfArtwork and precacheArtwork need an NfArtworkScope above them; '
        'SkyStreamApp installs one',
      );
    }
    return scope;
  }

  /// Dependents are told when the resolver or the cache manager is another
  /// object, since the artwork they show was asked of the old ones.
  @override
  bool updateShouldNotify(NfArtworkScope oldWidget) =>
      !identical(resolver, oldWidget.resolver) ||
      !identical(cacheManager, oldWidget.cacheManager);
}
