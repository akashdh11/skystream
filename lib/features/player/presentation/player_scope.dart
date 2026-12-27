import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// [builder] for a route opened from [context], with the providers [context]
/// has.
///
/// The panel and the player's dialogs are routes of their own: they stand
/// beside the player's page and not under it, so what the page scopes for
/// itself (`player_providers.dart`) would be out of their reach.
///
/// [builder] alone where [context] has no `ProviderScope` above it.
WidgetBuilder inPlayerScopeOf(BuildContext context, WidgetBuilder builder) {
  // Now, not as the route builds: whoever opened it can be gone by then.
  final container = context
      .findAncestorWidgetOfExactType<UncontrolledProviderScope>()
      ?.container;
  if (container == null) return builder;
  return (_) => UncontrolledProviderScope(
    container: container,
    child: Builder(builder: builder),
  );
}
