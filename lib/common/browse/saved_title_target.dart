/// What a saved title opens (plan 5A, R17): one answer for a title in the
/// history, a bookmark and a download.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionSystem,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbTitle,
        kTmdbItemSource,
        parseTmdbKey;
import 'package:sky_data/sky_data.dart'
    show Bookmark, DownloadRecord, DownloadRow, ExtensionIds, HistoryEntry;
import 'package:sky_extensions/sky_extensions.dart' show kStremioItemSource;
import 'package:skystream/common/extensions/provider_labels.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableProviders, SearchableState;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;

/// The `source` of an AniList title that no TMDB title was found for. Its key
/// is `anilist:<id>`.
const String kAniListItemSource = 'anilist';

/// What the person's own data says of a title, as far as it decides what opens
/// it. It holds no add-on's address, which can have a person's key in it.
@immutable
final class SavedTitle {
  const SavedTitle({
    required this.key,
    required this.title,
    required this.contentType,
    this.source,
    this.addonType,
    this.addonRef,
    this.stamp,
  });

  /// What plays, as the history will have it.
  SavedTitle.ofItem(MultimediaItem item)
    : this(
        key: item.url,
        title: item.title,
        contentType: item.contentType.name,
        source: item.source,
        addonType: item.addonType,
        addonRef: _refOf(item.addonUrl),
        stamp: item.provider,
      );

  SavedTitle.ofHistory(HistoryEntry row)
    : this(
        key: row.titleUrl,
        title: row.title,
        contentType: row.contentType,
        source: row.source,
        addonType: row.addonType,
        addonRef: _refOf(row.addonUrl),
        stamp: row.provider,
      );

  SavedTitle.ofBookmark(Bookmark bookmark)
    : this(
        key: bookmark.url,
        title: bookmark.title,
        contentType: bookmark.contentType,
        source: bookmark.source,
        addonType: bookmark.addonType,
        addonRef: bookmark.addonRef,
        stamp: bookmark.provider,
      );

  SavedTitle.ofDownload(DownloadRow row)
    : this(
        key: _keyOf(row.titleUrl, row.key?.title),
        title: row.title,
        contentType: row.contentType.name,
        source: row.source,
        addonType: row.addonType,
        addonRef: _refOf(row.addonUrl),
        stamp: row.provider,
      );

  SavedTitle.ofRecord(DownloadRecord record)
    : this(
        key: _keyOf(record.title.url, record.key.title),
        title: record.title.title,
        contentType: record.title.contentType.name,
        source: record.title.source,
        addonType: record.title.addonType,
        addonRef: _refOf(record.title.addonUrl),
        stamp: record.title.provider,
      );

  /// The title's address, or its id at TMDB, AniList or an add-on.
  final String key;

  /// Its name, which its page shows until it has loaded.
  final String title;

  /// `MultimediaContentType.name`.
  final String contentType;

  /// `MultimediaItem.source`: null for a provider's title, and for much of what
  /// v2 saved.
  final String? source;

  /// The type its add-on lists it by.
  final String? addonType;

  /// Its add-on ([stremioAddonRef]), or null for any that knows it.
  final String? addonRef;

  /// The provider it was saved from: an id, or in some of v2's rows a name.
  final String? stamp;

  /// A download without an address opens by its TMDB key. Without that it goes
  /// by its name, and a name opens nothing.
  static String _keyOf(String address, String? key) {
    if (address.trim().isNotEmpty) return address;
    return key == null || parseTmdbKey(key) == null ? '' : key;
  }

  static String? _refOf(String? addonUrl) =>
      addonUrl == null || addonUrl.trim().isEmpty
      ? null
      : stremioAddonRef(ExtensionIds.stremio(addonUrl));
}

/// What opens [saved], or null when nothing can. The first that fits:
/// 1. **What it says itself:** a TMDB title, an add-on's, or AniList's, each
///    with a key of its kind.
/// 2. **The provider its stamp names** in [view], by its id or, as v2 stamped
///    some, by a name that only one has.
/// 3. **An add-on's title from v2.8,** which wrote no source: its key is an
///    add-on's id, and its stamp is an add-on's or its id is IMDb's. It is
///    asked of every add-on.
/// 4. **The provider its stamp reads as,** installed or not, if the stamp is a
///    provider's own id or the key a web address. When it isn't installed, the
///    page says so.
///
/// So a title without a stamp, or with what the player writes in its place, has
/// no provider; and a file, a torrent or a name opens nothing.
///
/// A [view] can only add an answer or make it better: what opens without one
/// opens with any. It never throws, and nothing it gives holds an address of an
/// add-on.
TitleTarget? savedTitleTarget(SavedTitle saved, {SearchableProviders? view}) {
  final SavedTitle(:key, :title, :source, :stamp) = saved;
  if (key.trim().isEmpty) return null;
  switch (source) {
    case kTmdbItemSource:
      if (parseTmdbKey(key) case (
        :final kind,
        :final id,
        season: null,
        episode: null,
      )) {
        return TmdbTitle(kind, id, name: title);
      }
    case kStremioItemSource:
      return _addonTitle(saved);
    case kAniListItemSource:
      if (_aniListKey.firstMatch(key) case final match?) {
        return AniListTitle(int.parse(match[1]!), name: title);
      }
  }
  if (stamp == null || stamp.trim().isEmpty) return null;
  final installed = view == null ? null : providerEntryOfStamp(stamp, view);
  if (installed == null && _isFromAnAddon(saved, stamp, view)) {
    return _addonTitle(saved);
  }
  if (isPlaceholderStamp(stamp)) return null;
  final origin = switch (installed) {
    null => providerOriginOfStamp(stamp),
    // A plugin whose providers aren't known yet. Its page waits for them, and
    // the one that has the plugin's name is the one that was meant.
    SearchableProvider(system: ExtensionSystem.cloudstream, provider: null) =>
      ProviderOrigin(plugin: installed.plugin, provider: stamp),
    _ => ProviderOrigin(plugin: installed.plugin, provider: installed.provider),
  };
  if (origin == null) return null;
  final provider = origin.provider;
  // No location keeps a sub-provider without a name (`pkg::`).
  if (provider != null && provider.trim().isEmpty) return null;
  if (installed == null && !isProviderId(stamp) && !_webAddress.hasMatch(key)) {
    return null;
  }
  return ProviderTitle(origin.plugin, key, provider: provider, name: title);
}

/// Whether nobody can say yet what opens [saved]: its stamp reads as the name of
/// a provider, and [view] has none of that name but doesn't know them all. An
/// extension still loads, this launch leaves them out
/// ([SearchableProviders.safeStart]), or there is no [view] so far.
///
/// Until then [savedTitleTarget] gives nothing for such a title, or a page that
/// says its extension isn't installed.
bool waitsForProviders(SavedTitle saved, SearchableProviders? view) {
  final SavedTitle(:key, :stamp) = saved;
  if (stamp == null || isPlaceholderStamp(stamp) || isProviderId(stamp)) {
    return false;
  }
  if (key.trim().isEmpty || _file.hasMatch(key)) return false;
  // It says itself what it is, or an add-on has it.
  final target = savedTitleTarget(saved, view: view);
  if (target != null && target is! ProviderTitle) return false;
  if (view == null || view.safeStart) return true;
  if (providerEntryOfStamp(stamp, view) != null) return false;
  if (view.stremioPending && !_noAddonsId.hasMatch(key)) return true;
  return view.providers.any((entry) => entry.state == SearchableState.pending);
}

/// A file, a torrent, or a download that v2 had lost the title of.
final RegExp _file = RegExp(
  r'^(file|content|magnet|v2):|^[/\\]|^[a-z]:[/\\]',
  caseSensitive: false,
);

/// The one spelling of an AniList title's key: an id of one to nine digits,
/// without a zero in front.
final RegExp _aniListKey = RegExp(r'^anilist:([1-9][0-9]{0,8})$');

final RegExp _webAddress = RegExp('^https?://', caseSensitive: false);

/// IMDb's id of a title, which most add-ons know.
final RegExp _imdbId = RegExp(r'^tt\d+$');

/// What no add-on has as an id: an address, a file, a torrent, a download that
/// v2 had lost the title of (`v2:<task>`), and a name.
final RegExp _noAddonsId = RegExp(
  r'^(https?|file|content|magnet|v2):|^[/\\]|^[a-z]:[/\\]|\s',
  caseSensitive: false,
);

/// Whether v2.8 saved [saved] from an add-on: see [savedTitleTarget], 3.
bool _isFromAnAddon(SavedTitle saved, String stamp, SearchableProviders? view) {
  final SavedTitle(:key, :source) = saved;
  final hasSource = source != null && source.trim().isNotEmpty;
  if (hasSource || _noAddonsId.hasMatch(key)) return false;
  return isAddonStamp(stamp, view: view) ||
      _imdbId.hasMatch(key) &&
          !isPlaceholderStamp(stamp) &&
          !isProviderId(stamp);
}

StremioTitle _addonTitle(SavedTitle saved) {
  final SavedTitle(:addonType, :contentType) = saved;
  return StremioTitle(
    addonType != null && addonType.trim().isNotEmpty
        ? addonType
        : switch (contentType) {
            'series' || 'anime' => 'series',
            _ => 'movie',
          },
    saved.key,
    addonRef: saved.addonRef,
    name: saved.title,
  );
}
