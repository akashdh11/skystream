import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppNavigator;

part 'app_navigator_provider.g.dart';

/// How a feature moves around the app: the [AppNavigator] port. A feature
/// reads this provider and never names a route or a router. Only the player is
/// opened another way: through `PlayerGate`, which opens no second one.
///
/// `lib/app` supplies the navigator: `navigationOverrides()` overrides this
/// provider with the router's adapter before the first frame. Until then the
/// provider throws a [StateError], which a reader gets wrapped in Riverpod's
/// `ProviderException`: never catch it by its own type.
@Riverpod(keepAlive: true)
AppNavigator appNavigator(Ref ref) => throw StateError(
  'appNavigatorProvider is overridden by navigationOverrides() in lib/app',
);
