import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, TitleTarget;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_addon_search.g.dart';

/// Whose links "Search add-ons" asks for on a title's page: an [episode]
/// of its [season], as the page counts them, or the film for null.
typedef AddonSearch = ({Episode? episode, int? season});

/// What "Search add-ons" looks for (plan 4D, 4D-R8), or null until that is known:
/// what Play would play, and once the person has picked a season, the first of
/// that.
@riverpod
AddonSearch? titleAddonSearch(Ref ref, TitleTarget target, Object routeKey) {
  final plan = ref.watch(titlePlanProvider(target, routeKey));
  final open = ref.watch(
    titleShelfProvider(target, routeKey).select(
      (shelf) => shelf == null
          ? null
          : (kind: shelf.kind, season: shelf.season, isPicked: shelf.isPicked),
    ),
  );
  if (plan == null || open == null) return null;
  final playing = plan is PlayThis ? plan.episode : null;
  if (open.kind != TitleKind.series) return (episode: playing, season: null);
  final seasons = ref.watch(titleSeasonsProvider(target, routeKey));
  final episode = !open.isPicked && playing != null
      ? playing
      : seasons?.here[open.season]?.firstOrNull ?? playing;
  return (
    episode: episode,
    season: episode == null || seasons == null
        ? null
        : seasonNumberIn(seasons.numbers, episode),
  );
}
