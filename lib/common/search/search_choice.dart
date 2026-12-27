/// What a person chose to ask of in Search (plan 3I, decisions 2 to 4): films
/// and shows or live channels, and one provider or all of them. What a query is
/// asked of follows from it and from the providers there are
/// ([SearchChoice.scopeIn]).
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        kNuvioSectionId;
import 'package:skystream/common/search/search_scope.dart';

/// The choice, for the session: Movies & Shows or Live TV ([live]), and one
/// provider ([only]) or none. The one provider wins over the first half, which
/// is kept and holds again once the provider goes.
///
/// **A choice never ends because something still loads.** Live TV ends once
/// every provider is known and none is live only. The one provider ends once
/// its plugin is known without it, or gone; while the plugin loads, as in an
/// update, it stays, by the name it was chosen by. [within] says what is left
/// of a choice, and the scope is that of what is left.
@immutable
final class SearchChoice {
  /// Movies & Shows of every provider, unless said otherwise.
  const SearchChoice({this.live = false, this.only});

  /// Whether live channels are asked for, and not films and shows.
  final bool live;

  /// The one provider asked, or null for all.
  final ChosenProvider? only;

  /// This choice with the first half [live].
  SearchChoice withLive({required bool live}) =>
      SearchChoice(live: live, only: only);

  /// This choice with the one provider [entry], or none for null.
  SearchChoice withOnly(SearchableProvider? entry) => SearchChoice(
    live: live,
    only: entry == null ? null : ChosenProvider.of(entry),
  );

  /// What is left of this choice among [view]'s providers: all of it before the
  /// view has a value.
  SearchChoice within(SearchableProviders? view) {
    if (view == null) return this;
    final left = SearchChoice(
      live:
          live &&
          view.providers.any(
            (entry) => entry.liveOnly || entry.state == SearchableState.pending,
          ),
      only: switch (only) {
        final only?
            when view.entryFor(only.plugin, provider: only.provider) != null =>
          only,
        _ => null,
      },
    );
    return left == this ? this : left;
  }

  /// The scope a query runs under among [view]'s providers: the one provider's;
  /// else the live-only ones alone under Live TV; else, with providers of both
  /// sorts listed, every one but the live-only; else everything. Nuvio's entry
  /// counts only while TMDB can be asked ([tmdb]): it finds nothing without.
  SearchScope scopeIn(SearchableProviders? view, {required bool tmdb}) {
    final left = within(view);
    if (left.only case final only?) {
      return SearchScope.only(only.id, plugin: only.plugin);
    }
    if (left.live) return const SearchScope.live();
    return hasBothSorts([
          for (final entry in view?.providers ?? const <SearchableProvider>[])
            if (tmdb || entry.id != kNuvioSectionId) entry,
        ])
        ? const SearchScope.titles()
        : const SearchScope.all();
  }

  @override
  bool operator ==(Object other) =>
      other is SearchChoice && other.live == live && other.only == only;

  @override
  int get hashCode => Object.hash(live, only);

  @override
  String toString() => 'SearchChoice(live: $live, only: ${only?.id})';
}

/// The one provider a person chose, by what still names it while its plugin
/// loads.
@immutable
final class ChosenProvider {
  /// The provider that [id], [plugin] and [provider] tell, called [name]: one that
  /// another page shows, which may still be loading, so that no entry is its own.
  const ChosenProvider({
    required this.id,
    required this.plugin,
    required this.provider,
    required this.name,
  });

  /// [entry], chosen.
  ChosenProvider.of(SearchableProvider entry)
    : id = entry.id,
      plugin = entry.plugin,
      provider = entry.provider,
      name = entry.name;

  /// Its section's id ([SearchableProvider.id]), never an address.
  final String id;

  /// Its plugin.
  final ExtensionId plugin;

  /// The provider within [plugin] ([SearchableProvider.provider]).
  final String? provider;

  /// The name it was chosen by.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is ChosenProvider &&
      other.id == id &&
      other.plugin == plugin &&
      other.provider == provider &&
      other.name == name;

  @override
  int get hashCode => Object.hash(id, plugin, provider, name);
}

/// Whether [providers] hold both sorts: one that is live only, and one that
/// isn't. With one sort there is nothing to choose.
bool hasBothSorts(List<SearchableProvider> providers) =>
    providers.any((entry) => entry.liveOnly) &&
    providers.any((entry) => !entry.liveOnly);
