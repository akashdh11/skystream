import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/title_facts.dart' show TitleTrailer;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/title/application/title_addition.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/title_extras.dart'
    show trailersOf;

part 'title_trailers.g.dart';

/// The videos one page's title has to show, in their order (plan 4D, 4D-R2);
/// none until it has loaded, and none for a provider's title that came with trailers
/// of its own, which have only addresses (`MultimediaItem.trailers`).
///
/// An extension's title has those the extension sent, or, where that sent none, those
/// that TMDB has of it ([TitleAddition]).
///
/// They are the load's own from the first frame. Where TMDB's page in the app's
/// language brought no trailer, the English ones are asked for once, in the
/// background, and come in their place (`TitleService.trailers`). The title
/// itself doesn't change with them. When that fails nothing is said, and
/// nothing is asked again.
@Riverpod(retry: neverRetry)
class TitleTrailers extends _$TitleTrailers {
  @override
  List<TitleTrailer> build(TitleTarget target, Object routeKey) {
    final title = ref
        .watch(
          titleLoadProvider(
            target,
            routeKey,
          ).select((load) => load is TitleLoaded ? load : null),
        )
        ?.title;
    if (title == null || title.origin is SavedOrigin) return const [];
    final own = title.facts?.trailers ?? const <TitleTrailer>[];
    if (title.origin case StremioOrigin() || ProviderOrigin()) {
      if (own.isNotEmpty) return own;
      if (trailersOf(title.item.trailers).isNotEmpty) return const [];
      return ref.watch(
            titleAdditionProvider(
              target,
              routeKey,
            ).select((added) => added.addition?.facts.trailers),
          ) ??
          const [];
    }
    final scope = CallScope();
    ref.onDispose(scope.cancel);
    unawaited(_ask(ref.read(titleServiceProvider), title, scope));
    return own;
  }

  Future<void> _ask(
    TitleService service,
    LoadedTitle title,
    CallScope scope,
  ) async {
    try {
      final all = await service.trailers(title, scope: scope);
      if (ref.mounted && !scope.isCancelled) state = all;
    } on Object {
      // The page has what the load brought. TMDB's client logs why.
    }
  }
}
