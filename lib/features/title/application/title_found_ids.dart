import 'dart:async' show Completer, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StremioTitle,
        TitleTarget,
        TmdbKind;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/titles_for_all.dart';
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show onTmdbKeyChange;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/title/application/title_addition.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_found_ids.g.dart';

/// The ids found for one page's title that its source didn't send (plan 4D,
/// 4D-R13), or null while there are none.
///
/// They are looked for once, in the background, when the title has loaded, and
/// go to the player with whatever is played from then on. Nothing on the page
/// shows them, waits for them or says that they are missing, and what was
/// pressed before they came is played without.
///
/// A page that was opened from TMDB's has them with it ([KnownTitle]). Where its title
/// is surely that one, nobody is asked, and a play does wait for them ([whenCame]): they
/// are there once the extension has said that it is for everybody, some milliseconds
/// after the title. Else Play on TMDB's page, which opens this one to play at once,
/// would leave the film on the watchlist and tell the trackers nothing.
///
/// A provider's title is looked up by its name, more strictly than what its page is
/// filled with ([TitleAddition]): that can be the whole show's where the provider has
/// one season of it, and an episode would be marked as another season's. A TMDB title
/// needs its AniList id alone, for skipping: one opened from AniList has it, one opened
/// again from the history has not. A Stremio title's add-on sends one of them mostly,
/// and TMDB the others with what else it adds.
///
/// Nothing is looked up for a title for adults, nor for one of an extension that
/// brings those, or of a provider that has said nothing of it (4G-R1).
///
/// The page holds this. While another page or the player lies over it nothing is
/// asked: what runs ends, and is asked again on the way back. So is a title that
/// was looked up by its name in vain when there is another TMDB key.
@Riverpod(retry: neverRetry)
class TitleFoundIds extends _$TitleFoundIds {
  Completer<void>? _coming;

  /// Ends once it is known whether the ids that came with the page go with its title.
  /// Null where none did, or once that is known.
  Future<void>? whenCame() =>
      (_coming?.isCompleted ?? true) ? null : _coming!.future;

  @override
  TitleIds? build(TitleTarget target, Object routeKey) {
    final loaded = ref.watch(
      titleLoadProvider(
        target,
        routeKey,
      ).select((load) => load is TitleLoaded ? load : null),
    );
    final title = loaded?.title;
    // Held while the title loads, too: what came is kept for when it is there.
    final added = target is! StremioTitle
        ? null
        : ref.watch(
            titleAdditionProvider(
              target,
              routeKey,
            ).select((added) => added.addition),
          );
    _settle();
    if (title == null || title.origin is SavedOrigin || !seemsForAll(title)) {
      return null;
    }
    var scope = CallScope();
    var isDone = false;
    final known = title.origin is ProviderOrigin ? loaded?.seed?.known : null;
    final its = idsOfKnown(playedItemOf(title), known);
    if (its != null) _coming = Completer<void>();

    Future<void> find() async {
      final own = scope;
      // A provider can't be read yet where a page comes back.
      await null;
      if (own.isCancelled || !ref.mounted) return;
      try {
        if (!await isForAll(title, ref.read(adultCheckProvider))) {
          isDone = true;
          return;
        }
        if (own.isCancelled || !ref.mounted) return;
        if (its != null) state = its;
        _settle();
        final item = playedItemOf(title);
        final found = ref
            .read(titleIdFinderProvider)
            .find(
              added?.ids.on(item) ?? item,
              isAnime: added?.isOneAnimeEntry ?? _isOneAnimeEntry(title),
              known: known,
              scope: own,
            );
        await for (final ids in found) {
          if (own.isCancelled || !ref.mounted) return;
          state = TitleIds(
            tmdbId: added?.ids.tmdbId ?? ids.tmdbId,
            imdbId: added?.ids.imdbId ?? ids.imdbId,
            aniListId: ids.aniListId,
          );
        }
      } on Object {
        // No key, no network, or an answer nobody can read: the title is played
        // without, as before. TMDB's client logs why.
      } finally {
        _settle();
      }
      if (!own.isCancelled) isDone = true;
    }

    void resume() {
      if (isDone || !scope.isCancelled) return;
      scope = CallScope();
      unawaited(find());
    }

    ref
      ..onCancel(() => scope.cancel())
      ..onResume(resume)
      ..onDispose(() {
        scope.cancel();
        _settle();
      });
    onTmdbKeyChange(ref, () {
      final MultimediaItem(:tmdbId, :imdbId) = title.item;
      if (state != null || tmdbId != null || imdbId != null) return;
      scope.cancel();
      isDone = false;
      if (!ref.isPaused) resume();
    });
    unawaited(find());
    return added?.ids;
  }

  /// Nobody has to wait for what came with the page any longer.
  void _settle() {
    if (_coming case final coming? when !coming.isCompleted) coming.complete();
  }
}

/// Whether one AniList entry can stand for [title]: it is an anime's film, or its
/// episodes are all of its first season. TMDB says of none that it is an anime:
/// there it is a Japanese title, and a film with actors is none at AniList.
bool _isOneAnimeEntry(LoadedTitle title) => switch (title.origin) {
  TmdbOrigin(:final kind, :final seasons) =>
    title.facts?.originalLanguage == 'ja' &&
        (kind == TmdbKind.movie ||
            seasons.where((number) => number > 0).length == 1),
  ProviderOrigin() =>
    title.item.contentType == MultimediaContentType.anime &&
        (title.item.episodes ?? const <Episode>[]).every(
          (episode) => episode.season <= 1,
        ),
  _ => false,
};
