/// A card's bookmark (plan 3E, Ruling 3E-11; R3-15; 3D's M16(b), 3K's M8):
/// its state, read by the address the card lists the title by, and the
/// toggle that adds and removes it.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        MultimediaContentType,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbTitle,
        kTmdbItemSource,
        titleKeyOf;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, kStremioItemSource;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/browse/saved_title_target.dart'
    show kAniListItemSource;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/provider_labels.dart'
    show stampOfProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show
        AniListOrigin,
        LoadedTitle,
        ProviderOrigin,
        ResolutionReady,
        SavedOrigin,
        TitleService,
        TmdbOrigin,
        titleServiceProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'bookmark_toggle.g.dart';

/// The bookmark of the title that a card or a slide lists by [address], or
/// null when there is none, as it changes (`BookmarkStore.watchMadeFrom`): the
/// newest made from that address or kept under it. So a browse surface reads a
/// title's bookmark state with nothing loaded. One for each address, so a card
/// or a slide watches its own (rule 8), and none is kept once nothing watches
/// it.
@riverpod
Stream<Bookmark?> bookmarkMadeFrom(Ref ref, String address) =>
    ref.watch(bookmarkStoreProvider).watchMadeFrom(address);

/// What adds a card's title to the bookmarks, and removes it.
abstract interface class BookmarkToggle {
  /// Bookmarks [item]'s title, made from [madeFrom], the address its card or
  /// slide lists it by, and says whether it did, at once: a load that its key needs
  /// runs on under [scope]. It never throws: a failure answers false, and writes
  /// nothing.
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  });

  /// Removes [bookmark], by its key.
  Future<void> remove(Bookmark bookmark);
}

/// [BookmarkToggle] over the bookmarks, the title service and the
/// searchable-providers view that [bookmarks], [titles] and [view] give,
/// each read at the call, never kept (3A's and 3K's rule).
///
/// ## The key (R3-15, D2)
///
/// A bookmark is keyed by the title's history key, the one key history and
/// progress reads use, or, for a title nothing plays, by its address:
/// - **a Stremio or a TMDB title's** is `titleKeyOf(target)`, which the
///   target holds: it is added at once, with nothing loaded;
/// - **a provider title's** is its details address, which its load gives:
///   the title service resolves it in the view and loads it under the add's
///   scope, at `onScreen`, as a person waits (`TitleService.load`), and it is
///   goes under the loaded item's address once that load answers;
/// - **an AniList title's** is the TMDB title its checked load opened (a
///   [TmdbOrigin]'s item address). A title shown from AniList's own details
///   (an [AniListOrigin]) is keyed by its address, `anilist:<id>`, the form
///   v2's rows used: nothing plays it, so it has no history or progress key
///   to join (plan 3F, Ruling 3F-51). The TMDB key still comes only from the
///   checked load, never from `tmdbTitleOfAniList`'s guess (3K's M8).
///
/// A title whose key needs a load is bookmarked before it, under the address its
/// card lists it by, which opens it too ([earlyBookmarkKeyOf]): Library has it when
/// the person gets there, however slow the site is. It goes under its key as the
/// load answers (`BookmarkStore.settle`). With a provider or a view that isn't
/// ready, a load that fails or answers nothing, or a [CallScope] cancelled
/// meanwhile, it stays where it is until its page has loaded.
///
/// No key, and a scope cancelled before the add, answer false and write nothing. A
/// load or a write that throws is logged once, by the title's kind and the
/// failure's type alone, with no address, title or message (rule 3; Ruling 3E-42,
/// M3), unless its scope was cancelled.
///
/// ## The row
///
/// `Bookmark(url: the key, title: the card's, posterUrl: its poster or '',
/// bannerUrl: its backdrop, contentType: its type's name, else the loaded
/// item's, else other, provider: the loaded item's stamp, addedAtMs: now,
/// madeFrom: madeFrom)`, and what opens it from Library (`savedTitleTarget`):
/// the source of a title that is no provider's, with an add-on's type for it
/// and the add-on's ref. A title that is bookmarked already keeps its row and
/// its place, but for madeFrom (`BookmarkStore.addOrKeep`). No add writes a
/// bookmark with no address it was made from (3D's M16(b)): a blank one is
/// none, so it adds nothing. No TMDB key reaches the row (3A's D1): a TMDB
/// title is keyed by its history key, and the art addresses are the card's own,
/// as its source gave them.
final class AppBookmarkToggle implements BookmarkToggle {
  /// A toggle over what [bookmarks], [titles] and [view] give at each call.
  AppBookmarkToggle({
    required BookmarkStore Function() bookmarks,
    required TitleService Function() titles,
    required SearchableProviders? Function() view,
  }) : _bookmarks = bookmarks,
       _titles = titles,
       _view = view;

  final BookmarkStore Function() _bookmarks;
  final TitleService Function() _titles;

  /// The searchable-providers view as it stands, or null before its first
  /// value.
  final SearchableProviders? Function() _view;

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async {
    if (madeFrom.trim().isEmpty || scope.isCancelled) return false;
    final target = item.target;
    final known = bookmarkKeyOf(target, null);
    final key = known ?? earlyBookmarkKeyOf(target);
    if (key == null) return false;
    Bookmark rowUnder(BookmarkKey key) => bookmarkOf(
      target,
      key,
      title: item.title,
      posterUrl: item.posterUrl,
      bannerUrl: item.backdropUrl,
      type: item.type,
      madeFrom: madeFrom,
    );
    try {
      // The one of this profile, also for what the load tells later.
      final store = _bookmarks();
      // Whether it was there already is no matter here: it is bookmarked now.
      await store.addOrKeep(rowUnder(key));
      if (known == null) {
        unawaited(
          _settle(
            target,
            scope,
            (known) => store.settle(key.url, rowUnder(known)),
          ),
        );
      }
      return true;
    } on Object catch (error) {
      // Nothing is written, and the caller says so. Logged by its type, as Home's
      // and the grid's failures are.
      talker.warning(
        'Bookmarks: adding a ${target.runtimeType} failed '
        '(${error.runtimeType})',
      );
      return false;
    }
  }

  @override
  Future<void> remove(Bookmark bookmark) => _bookmarks().removeTitle(bookmark);

  /// Loads [target] under a scope of its own made from [parent], and hands [keep] the
  /// key that only the load knows. Without one the bookmark stays as it is.
  Future<void> _settle(
    TitleTarget target,
    CallScope parent,
    Future<void> Function(BookmarkKey key) keep,
  ) async {
    final scope = CallScope(parent: parent);
    try {
      final view = _view();
      if (view == null) return;
      final titles = _titles();
      if (titles.resolve(target, view) case final ResolutionReady ready) {
        final loaded = await titles.load(target, ready, scope: scope);
        final key = bookmarkKeyOf(target, loaded);
        if (key != null && !scope.isCancelled) await keep(key);
      }
    } on Object catch (error) {
      if (!scope.isCancelled) {
        talker.warning(
          'Bookmarks: the key of a ${target.runtimeType} did not come '
          '(${error.runtimeType})',
        );
      }
    } finally {
      scope.detach();
    }
  }
}

/// The key a title's bookmark is kept under, and what else its load tells of
/// the row: where the title comes from, the provider's stamp and its type.
typedef BookmarkKey = ({
  String url,
  String? source,
  String? provider,
  MultimediaContentType? type,
});

/// The key of [target]'s bookmark ([AppBookmarkToggle], "The key"): a Stremio
/// and a TMDB title's without a load, any other's from [loaded]. Null for a
/// title that has none, and while only its load knows it.
BookmarkKey? bookmarkKeyOf(TitleTarget target, LoadedTitle? loaded) {
  switch (target) {
    case StremioTitle() || TmdbTitle():
      final key = titleKeyOf(target);
      if (key == null) return null;
      return (
        url: key,
        source: target is TmdbTitle ? kTmdbItemSource : kStremioItemSource,
        provider: null,
        type: null,
      );
    case ProviderTitle() || AniListTitle():
      if (loaded == null) return null;
      // A provider title's details address; an AniList title's TMDB key
      // from its checked load, never the guess's (3K's M8), else, shown
      // from AniList's own details, its address, anilist:<id>, the form
      // v2's rows used: nothing plays it, so it has no history or
      // progress key to join (plan 3F, Ruling 3F-51).
      final (:isKeyed, :source) = switch (loaded.origin) {
        ProviderOrigin() ||
        SavedOrigin() => (isKeyed: target is ProviderTitle, source: null),
        TmdbOrigin() => (
          isKeyed: target is AniListTitle,
          source: kTmdbItemSource,
        ),
        AniListOrigin() => (
          isKeyed: target is AniListTitle,
          source: kAniListItemSource,
        ),
        _ => (isKeyed: false, source: null),
      };
      final item = loaded.item;
      if (!isKeyed || item.url.trim().isEmpty) return null;
      return (
        url: item.url,
        source: source,
        provider: item.provider,
        type: item.contentType,
      );
  }
}

/// The key of [target]'s bookmark for as long as only its load knows the right one
/// ([bookmarkKeyOf]): the address that its card lists it by, and what opens it from
/// there. Null for a title that has no address.
BookmarkKey? earlyBookmarkKeyOf(TitleTarget target) {
  final address = listingAddressOf(target);
  return address == null
      ? null
      : bookmarkKeyOf(target, null) ??
            (
              url: address,
              source: target is AniListTitle ? kAniListItemSource : null,
              provider: switch (target) {
                ProviderTitle(:final plugin, :final provider) =>
                  stampOfProvider(
                    ProviderOrigin(plugin: plugin, provider: provider),
                  ),
                _ => null,
              },
              type: null,
            );
}

/// The bookmark of [target], kept under [key], as [AppBookmarkToggle]'s "The
/// row" has it: with the card's words, pictures and [type], else what the load
/// said. Added now, and made from [madeFrom], the address it is listed by.
Bookmark bookmarkOf(
  TitleTarget target,
  BookmarkKey key, {
  required String title,
  required String? posterUrl,
  required String? bannerUrl,
  required MultimediaContentType? type,
  required String? madeFrom,
}) {
  final (:addonType, :addonRef) = switch (target) {
    StremioTitle(:final type, :final addonRef) => (
      addonType: type,
      addonRef: addonRef,
    ),
    _ => (addonType: null, addonRef: null),
  };
  return Bookmark(
    url: key.url,
    title: title,
    posterUrl: posterUrl ?? '',
    bannerUrl: bannerUrl,
    contentType: (type ?? key.type ?? MultimediaContentType.other).name,
    provider: key.provider,
    addedAtMs: clock.now().millisecondsSinceEpoch,
    madeFrom: madeFrom,
    source: key.source,
    addonType: addonType,
    addonRef: addonRef,
  );
}

/// The app's [BookmarkToggle]: [AppBookmarkToggle] over the bookmarks, the
/// title service and the searchable-providers view, each read at each call.
/// A test replaces it.
@Riverpod(keepAlive: true)
BookmarkToggle bookmarkToggle(Ref ref) => AppBookmarkToggle(
  bookmarks: () => ref.read(bookmarkStoreProvider),
  titles: () => ref.read(titleServiceProvider),
  view: () => ref.read(searchableProvidersProvider).value,
);
