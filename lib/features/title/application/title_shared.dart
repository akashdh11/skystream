import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:sky_core/sky_core.dart' show PlayerLaunch, ProviderTitle;
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show providerLaunchOf;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/domain/play_plan.dart'
    show PlayThis, resumeAt;

/// What Play would play now, as another device is told of it.
@immutable
final class TitleToShare {
  const TitleToShare(this.title, {this.launch, this.left});

  final SharedTitle title;

  /// What opens it here without a pick by hand: a provider's title.
  final PlayerLaunch? launch;

  /// Where Play would go on here ("Resume"), for a TV that goes on with it. Null
  /// where it starts from the beginning. A party has nothing of it: it begins at
  /// the start.
  final LeftPlace? left;
}

/// What [page] shares: the film, or the episode that Play goes on with. Null while
/// that isn't known, and for a channel, which nobody shares, nor a title that stands
/// in as it was saved: its files are this device's.
TitleToShare? titleToShare(WidgetRef ref, TitlePageKey page) {
  final load = ref.read(page.load);
  final plan = ref.read(page.plan);
  if (load is! TitleLoaded || load.instead != null || plan is! PlayThis) {
    return null;
  }
  final title = load.title;
  if (titleKindOf(title) == TitleKind.live) return null;
  final request = SourcesRequest(title: title, episode: plan.episode);
  return TitleToShare(
    SharedTitle.of(
      page.target,
      title.item,
      episode: request.playedEpisode,
      originalName: title.facts?.originalTitle,
    ),
    launch: page.target is ProviderTitle
        ? providerLaunchOf(request, ids: ref.read(page.foundIds))
        : null,
    left: switch (ref.read(page.watch)?.pointOf(plan.episode)) {
      (:final positionMs, :final durationMs, :final atMs)
          when resumeAt(positionMs, durationMs) != null =>
        (place: Duration(milliseconds: positionMs), atMs: atMs),
      _ => null,
    },
  );
}
