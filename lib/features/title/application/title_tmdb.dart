import 'dart:async' show StreamSubscription;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        MultimediaContentType,
        MultimediaItem,
        TitleTarget,
        TmdbKind,
        kTmdbItemSource,
        parseTmdbKey;
import 'package:sky_data/sky_data.dart' show TmdbRef, TmdbTitleState;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin, SavedOrigin, StremioOrigin;
import 'package:skystream/common/extensions/titles_for_all.dart' show isForAll;
import 'package:skystream/common/metadata/title_ids.dart' show sentImdbIdOf;
import 'package:skystream/common/net/ref_cancel_token.dart';
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/features/title/application/title_found_ids.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_tmdb.g.dart';

/// Which title of TMDB's the page shows, for somebody who is signed in there (batch 2,
/// part B). Null while nobody is, and for a title that isn't surely one of TMDB's or not
/// for everybody ([isForAll]): nothing is asked for it, and nothing shows.
///
/// Many an extension sends IMDb's number and no other. Then TMDB is asked once which of
/// its titles that is, while the page is there. It fails when TMDB can't be asked.
@Riverpod(retry: neverRetry)
Future<TmdbRef?> titleTmdb(Ref ref, TitleTarget target, Object routeKey) async {
  final account = ref.watch(signedInTmdbAccountProvider);
  if (account == null) return null;
  final title = ref.watch(
    titleLoadProvider(
      target,
      routeKey,
    ).select((load) => load is TitleLoaded ? load.title : null),
  );
  if (title == null || title.origin is SavedOrigin) return null;
  final found = ref.watch(
    titleFoundIdsProvider(target, routeKey).select((ids) => ids?.tmdbId),
  );
  final its = tmdbRefOf(title.item, found: found);
  final kind = _kindOf(title.item);
  final imdbId = switch (title.origin) {
    ProviderOrigin() || StremioOrigin() => sentImdbIdOf(title.item),
    _ => null,
  };
  if (its == null && (kind == null || imdbId == null)) return null;
  final cancelToken = ref.cancelToken();
  if (!await isForAll(title, ref.read(adultCheckProvider))) return null;
  if (its != null) return its;
  final named = await account.titleOf(
    imdbId!,
    prefer: kind!,
    cancelToken: cancelToken,
  );
  // An episode's number finds its series, and that isn't the film on the page.
  return named?.kind == kind ? named : null;
}

/// Which title of TMDB's [item] is, by what it says itself or else by the id [found] for
/// it, or null when that isn't certain.
///
/// TMDB numbers films and series apart. An anime can be either, so an id that its source
/// sent with it says nothing here; one that was [found] is a series', as an anime is only
/// looked up among those (`TitleIdFinder`). A film with several episodes is a series whose
/// extension doesn't say so.
TmdbRef? tmdbRefOf(MultimediaItem item, {int? found}) {
  if (item.source == kTmdbItemSource) {
    return switch (parseTmdbKey(item.url)) {
      (:final kind, :final id, season: null, episode: null) => TmdbRef(
        kind,
        id,
      ),
      _ => null,
    };
  }
  final id = item.tmdbId ?? found;
  if (id == null || id <= 0) return null;
  if (item.contentType == MultimediaContentType.anime && item.tmdbId != null) {
    return null;
  }
  final kind = _kindOf(item);
  return kind == null ? null : TmdbRef(kind, id);
}

/// Among which of TMDB's titles [item] is looked for, or null where it is none there.
TmdbKind? _kindOf(MultimediaItem item) => switch (item.contentType) {
  MultimediaContentType.movie when (item.episodes?.length ?? 0) > 1 => null,
  MultimediaContentType.movie => TmdbKind.movie,
  MultimediaContentType.series || MultimediaContentType.anime => TmdbKind.tv,
  MultimediaContentType.livestream || MultimediaContentType.other => null,
};

/// What somebody's account at TMDB says of [title], or null while nobody is signed in.
///
/// It is asked once for as long as a page of the title is open, and follows what the app
/// changes there meanwhile.
@Riverpod(retry: neverRetry)
class TmdbStateOfTitle extends _$TmdbStateOfTitle {
  @override
  Future<TmdbTitleState?> build(TmdbRef title) async {
    final account = ref.watch(signedInTmdbAccountProvider);
    if (account == null) return null;
    // Those that came before the answer, which may be older than they are.
    final heard = <TmdbAccountChange>[];
    final StreamSubscription<TmdbAccountChange> changes;
    changes = account.changes.where((it) => it.title == title).listen((change) {
      heard.add(change);
      if (state case AsyncData(:final value?)) {
        state = AsyncData(change.on(value));
      }
    });
    ref.onDispose(changes.cancel);
    final said = await account.stateOf(title, cancelToken: ref.cancelToken());
    return heard.fold<TmdbTitleState>(
      said,
      (state, change) => change.on(state),
    );
  }
}
