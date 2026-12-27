import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'network_is_metered_provider.g.dart';

/// Whether the link is metered, for a feature that would fetch something by
/// itself (plan 6C, R7). It asks the platform at each call and not before.
///
/// `lib/app` owns the probe (`NetworkCostProbe`), so this provider only names
/// the seam, and start-up overrides it. **Until then, and whenever the probe
/// fails or says nothing, nobody knows,** and whoever asks fetches nothing: a
/// person's mobile data isn't spent on a guess. The app's probe never fails,
/// though: where the platform's own check does, it says "not metered"
/// (`ConnectivityCostProbe`).
@Riverpod(keepAlive: true)
Future<bool> Function() networkIsMetered(Ref ref) =>
    () async => throw UnimplementedError(
      'networkIsMeteredProvider is overridden by lib/app at start-up',
    );
