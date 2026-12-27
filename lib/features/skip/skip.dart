/// What the rest of the app may import from the Skip feature: the parts of an
/// episode that can be skipped, and the two services that know them.
library;

export 'data/anime_skip_service.dart' show animeSkipServiceProvider;
export 'data/intro_db_service.dart' show introDbServiceProvider;
export 'data/skip_service.dart' show SkipSegment, SkipType;
