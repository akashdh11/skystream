/// Checks for `sky_net`'s interfaces, for the tests of the packages that
/// implement them.
///
/// This library is not part of `package:sky_net/sky_net.dart`. It imports no
/// test package: a check reports a failure by throwing, so it runs inside
/// whichever test framework calls it.
library;

export 'src/cache/http_cache_conformance.dart'
    show checkHttpCacheStoreConformance;
