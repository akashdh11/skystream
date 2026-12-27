import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_bookmark.g.dart';

/// Whether the title kept under [key] is bookmarked, as it changes. A store
/// that fails says that it isn't, and nothing of the failure
/// (`title_watch.dart` says why).
@riverpod
Stream<bool> bookmarkKept(Ref ref, String key) {
  return ref
      .watch(bookmarkStoreProvider)
      .watchContains(key)
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (error, _, said) {
            talker.warning(
              'Title page: the bookmark did not come (${error.runtimeType})',
            );
            said.add(false);
          },
        ),
      );
}

/// What Bookmark shows on a title's page: whether the title is in the
/// bookmarks, or null while there is nothing to bookmark: no card has said what
/// the title is, and it hasn't loaded, or it couldn't be loaded and is in none
/// (an add would load it again, and fail).
typedef TitleMark = bool?;

/// Bookmark on one title's page (plan 4B, Task 4B-4).
///
/// The title is bookmarked when the store has a bookmark made from the address
/// it is listed by, as the cards read it (`bookmarkMadeFrom`), or one under the
/// title's own key, which a provider's title has only once it has loaded.
///
/// A press shows at once, and is written at once: Library has the title when the
/// person gets there, and keeps it when the app ends or the site never answers. An
/// add writes what the page has loaded, and no second load is asked for (carry 28).
/// Before the title has landed only its card is known: then the bookmark is kept
/// under the card's address, which opens the title too, and goes under the title's
/// own key as soon as a page of it has loaded, this one or a later one
/// (`BookmarkStore.settle`).
@riverpod
class TitleBookmark extends _$TitleBookmark {
  TitleViewState? _load;

  /// The bookmark made from the title's listing address, and whether the store
  /// has one under the title's key.
  Bookmark? _listed;
  var _isKept = false;

  /// What the person wants, until the store says the same.
  bool? _wanted;
  var _isWriting = false;

  /// Whether this page has kept the title under its card's address.
  var _isEarly = false;

  void Function({required bool wasAdding})? _onFailed;

  bool get _isStored => _listed != null || _isKept;

  @override
  TitleMark build(TitleTarget target, Object routeKey) {
    final address = listingAddressOf(target);
    if (address == null) return null;
    var isBuilding = true;
    void hear(void Function() change) {
      change();
      if (!isBuilding) _show();
    }

    // The key, once it is known: one title, one key.
    String? kept;
    void watchKey(String? key) {
      if (key == null || key == kept) return;
      kept = key;
      ref.listen(
        bookmarkKeptProvider(key),
        (_, next) => hear(() => _isKept = next.value ?? false),
        fireImmediately: true,
      );
    }

    ref
      ..listen(bookmarkMadeFromProvider(address), (_, next) {
        hear(() => _listed = next.value);
        if (!isBuilding) unawaited(_settle());
      }, fireImmediately: true)
      ..listen(titleLoadProvider(target, routeKey), (_, next) {
        hear(() => _load = next);
        watchKey(_keyOf(target, next));
        if (!isBuilding) unawaited(_settle());
      }, fireImmediately: true);
    isBuilding = false;
    return _shown;
  }

  /// What the title is kept as in the bookmarks, for a collection that it goes into:
  /// as the page has loaded it, or as it is kept. Null while neither is known.
  Bookmark? toKeep() => switch (_load) {
    final TitleLoaded load => _rowOf(load) ?? _listed,
    _ => _listed,
  };

  /// Bookmark was pressed. [onFailed] is called when what it asked for couldn't
  /// be written, whether that was to add it or to take it away, and the mark is
  /// back as it was.
  void press({required void Function({required bool wasAdding}) onFailed}) {
    final shown = state;
    if (shown == null) return;
    _onFailed = onFailed;
    _wanted = !shown;
    // First, as what is wanted may be what the store last said, before it has said
    // what the press before this one wrote.
    unawaited(_write());
    _show();
  }

  TitleMark get _shown {
    final load = _load;
    final hasTitle = switch (load) {
      null => false,
      TitleLoaded() => true,
      TitleLoading() || TitleWaiting() => load.seed != null,
      _ => _isStored,
    };
    return hasTitle ? _wanted ?? _isStored : null;
  }

  void _show() {
    if (!_isWriting && _wanted == _isStored) _wanted = null;
    state = _shown;
  }

  /// Writes what the person wants, and what they want by then if they press again
  /// meanwhile, also when they have left the page.
  Future<void> _write() async {
    if (_isWriting) return;
    final store = ref.read(bookmarkStoreProvider);
    bool? written, failed;
    _isWriting = true;
    while (failed == null) {
      final wants = _wanted;
      if (wants == null || wants == written) break;
      try {
        await _keep(store, wants);
        written = wants;
      } on Object catch (error) {
        failed = wants;
        talker.warning(
          'Title page: the bookmark was not written (${error.runtimeType})',
        );
      }
    }
    _isWriting = false;
    if (!ref.mounted) return;
    if (failed != null) return _fail(wasAdding: failed);
    _show();
    return _settle();
  }

  Future<void> _keep(BookmarkStore store, bool isWanted) async {
    final load = _load;
    if (isWanted) {
      final row = _rowOf(load);
      if (row == null) throw StateError('no key');
      _isEarly = load is! TitleLoaded;
      await store.addOrKeep(row);
      return;
    }
    final listed = _listed;
    final keys = {
      if (_isEarly) ?listingAddressOf(target),
      if (load != null) ?_keyOf(target, load),
    }..remove(listed?.url);
    _isEarly = false;
    // With any other of the same title.
    if (listed != null) await store.removeTitle(listed);
    for (final key in keys) {
      await store.remove(key);
    }
  }

  /// Once the title has loaded, a bookmark that is under its card's address goes
  /// under the title's own key, also one that another page left there, or another
  /// device. It opens as well where it is, so when that can't be written it stays
  /// there until the title is opened again.
  Future<void> _settle() async {
    final load = _load;
    if (load is! TitleLoaded || _isWriting) return;
    if (_listed == null && !_isEarly) return;
    final row = _rowOf(load);
    if (row == null) return;
    final cards = {?listingAddressOf(target), ?_listed?.madeFrom};
    // Under one address for both, only what this page wrote lacks something.
    if (!_isEarly) cards.remove(row.url);
    _isEarly = false;
    try {
      final store = ref.read(bookmarkStoreProvider);
      for (final card in cards) {
        await store.settle(card, row);
      }
    } on Object catch (error) {
      talker.warning(
        "Title page: the bookmark didn't get its key (${error.runtimeType})",
      );
    }
  }

  void _fail({required bool wasAdding}) {
    _wanted = null;
    _show();
    _onFailed?.call(wasAdding: wasAdding);
  }

  /// The bookmark of the title as [load] has it: the row the cards' own adds
  /// write ([bookmarkOf]), named and pictured as the page's card showed it. Before the
  /// title has loaded it is what the card says, under the card's address.
  Bookmark? _rowOf(TitleViewState? load) {
    final loaded = load is TitleLoaded ? load.title : null;
    final key = loaded == null
        ? earlyBookmarkKeyOf(target)
        : bookmarkKeyOf(target, loaded);
    final card = load?.seed?.item, item = loaded?.item;
    final title = load?.name ?? item?.title ?? card?.title;
    if (key == null || title == null) return null;
    return bookmarkOf(
      target,
      key,
      title: title,
      posterUrl: _given(card?.posterUrl) ?? item?.posterUrl,
      bannerUrl: _given(card?.backdropUrl) ?? _given(item?.bannerUrl),
      type: card?.type ?? item?.contentType,
      madeFrom: listingAddressOf(target),
    );
  }
}

/// The key [target]'s bookmark is kept under, or null while only the loaded
/// title knows it.
String? _keyOf(TitleTarget target, TitleViewState load) =>
    bookmarkKeyOf(target, load is TitleLoaded ? load.title : null)?.url;

/// [text], or null for a blank one.
String? _given(String? text) =>
    text == null || text.trim().isEmpty ? null : text;
