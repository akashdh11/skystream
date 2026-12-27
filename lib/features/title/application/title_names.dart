import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:sky_data/sky_data.dart' show AniZipEpisode;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin;
import 'package:skystream/common/extensions/titles_for_all.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider;
import 'package:skystream/common/metadata/title_ids.dart' show aniListIdIn;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/domain/episode_names.dart';

part 'title_names.g.dart';

/// The names and the pictures that ani.zip has for the episodes of one page's title
/// where its extension sent none (pull request 150): of an anime that came with
/// AniList's or MyAnimeList's id, and only of one that is surely for everybody
/// (4G-R1). None until they have come, and where they may be another title's
/// ([namesIn]).
///
/// They are asked for once, with one request. The page is whole without them: nothing
/// waits, and what fails says nothing and isn't asked again.
///
/// The page holds this. While another page or the player lies over it nothing is
/// asked: what runs ends, and is asked again on the way back.
@Riverpod(retry: neverRetry)
class TitleNames extends _$TitleNames {
  @override
  EpisodeNames build(TitleTarget target, Object routeKey) {
    // Of an extension's title every season is here from the start.
    final seasons = ref.watch(titleSeasonsProvider(target, routeKey));
    if (seasons == null ||
        seasons.kind != TitleKind.series ||
        seasons.title.origin is! ProviderOrigin ||
        !seemsForAll(seasons.title) ||
        !seasons.here.values.any((episodes) => episodes.any(lacksWords))) {
      return EpisodeNames.none;
    }
    final LoadedTitle(:item) = seasons.title;
    final aniListId = aniListIdIn(item);
    final malId = int.tryParse(item.syncData?['mal'] ?? '') ?? 0;
    if (aniListId == null && malId <= 0) return EpisodeNames.none;
    var scope = CallScope();
    var isOver = false;

    Future<List<AniZipEpisode>> theirs(CallScope asked) =>
        withScopeToken(asked, (token) async {
          final client = ref.read(aniListClientProvider);
          if (aniListId == null) {
            return client.episodesOfMyAnimeList(malId, cancelToken: token);
          }
          // The mapping is kept, for whoever looks for MyAnimeList's id next.
          final (_, read) = await client.mappingAndEpisodes(
            aniListId,
            cancelToken: token,
          );
          return read != null
              ? read()
              : client.episodes(aniListId, cancelToken: token);
        });

    Future<void> ask() async {
      final asked = scope;
      // A provider can't be read yet where a page comes back.
      await null;
      if (asked.isCancelled || !ref.mounted) return;
      var names = EpisodeNames.none;
      try {
        if (!await isForAll(seasons.title, ref.read(adultCheckProvider)) ||
            asked.isCancelled) {
          return;
        }
        names = namesIn(
          await theirs(asked),
          here: seasons.here,
          title: item.title,
          year: item.year,
          now: clock.now(),
        );
      } on Object {
        // The episodes stay as they came. The client logs why.
      }
      if (asked.isCancelled || !ref.mounted) return;
      isOver = true;
      if (!names.isEmpty) state = names;
    }

    ref
      ..onCancel(() => scope.cancel())
      ..onResume(() {
        if (isOver || !scope.isCancelled) return;
        scope = CallScope();
        unawaited(ask());
      })
      ..onDispose(() => scope.cancel());
    unawaited(ask());
    return EpisodeNames.none;
  }
}
