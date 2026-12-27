/// Which sections a query is asked of (plan 3G, Ruling 3G-6; plan 3I, decision
/// 2). The search fan-out narrows and widens a running query to it, and
/// `SearchResults` holds the query's. What a person chose, from which it is
/// worked out, is `SearchChoice`.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show ExtensionId, redactAddresses;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableState;

/// Which sections a query is asked of, each by its provider's entry.
///
/// Hand-written values (Ruling 2J-11): equal by kind, id and plugin.
@immutable
sealed class SearchScope {
  const SearchScope();

  /// Every section.
  const factory SearchScope.all() = SearchScopeAll;

  /// Every section but those with live channels alone: Movies & Shows.
  const factory SearchScope.titles() = SearchScopeTitles;

  /// The sections with live channels alone: Live TV.
  const factory SearchScope.live() = SearchScopeLive;

  /// The section keyed [sectionId] alone, and what stands in for it while its
  /// [plugin] loads.
  const factory SearchScope.only(String sectionId, {ExtensionId? plugin}) =
      SearchScopeOnly;

  /// Whether [provider]'s section is in the scope.
  bool includes(SearchableProvider provider);

  /// The kind of scope it is, in a word.
  String get kind;

  @override
  String toString() => 'SearchScope.$kind()';
}

/// Every section.
final class SearchScopeAll extends SearchScope {
  const SearchScopeAll();

  @override
  String get kind => 'all';

  @override
  bool includes(SearchableProvider provider) => true;

  @override
  bool operator ==(Object other) => other is SearchScopeAll;

  @override
  int get hashCode => (SearchScopeAll).hashCode;
}

/// Every section but those with live channels alone. A provider whose plugin
/// still loads counts by the kinds its entry has meanwhile, films where nothing
/// tells them.
final class SearchScopeTitles extends SearchScope {
  const SearchScopeTitles();

  @override
  String get kind => 'titles';

  @override
  bool includes(SearchableProvider provider) => !provider.liveOnly;

  @override
  bool operator ==(Object other) => other is SearchScopeTitles;

  @override
  int get hashCode => (SearchScopeTitles).hashCode;
}

/// The sections with live channels alone.
final class SearchScopeLive extends SearchScope {
  const SearchScopeLive();

  @override
  String get kind => 'live';

  @override
  bool includes(SearchableProvider provider) => provider.liveOnly;

  @override
  bool operator ==(Object other) => other is SearchScopeLive;

  @override
  int get hashCode => (SearchScopeLive).hashCode;
}

/// The section keyed [sectionId] alone.
///
/// With its [plugin], the one entry that stands for the whole plugin while it
/// loads, or once it couldn't, is in the scope too: the provider isn't listed
/// then, and that entry's section stands where the provider's will.
///
/// Its [toString] holds its id, any address in it cut to its host: a
/// CloudStream id carries its provider's own name, which is the plugin's
/// text.
final class SearchScopeOnly extends SearchScope {
  const SearchScopeOnly(this.sectionId, {this.plugin});

  /// A section's id, the searchable-providers view's: never an address. A
  /// Stremio add-on's is `stremio:<ref>`.
  final String sectionId;

  /// The section's plugin, or null for the section alone.
  final ExtensionId? plugin;

  @override
  String get kind => 'only';

  @override
  bool includes(SearchableProvider provider) =>
      provider.id == sectionId || standsIn(provider);

  /// Whether [provider] stands for the whole [plugin] while the section's own
  /// provider isn't known.
  bool standsIn(SearchableProvider provider) =>
      provider.id != sectionId &&
      provider.plugin == plugin &&
      provider.provider == null &&
      provider.state != SearchableState.ready;

  @override
  bool operator ==(Object other) =>
      other is SearchScopeOnly &&
      other.sectionId == sectionId &&
      other.plugin == plugin;

  @override
  int get hashCode => Object.hash(SearchScopeOnly, sectionId, plugin);

  @override
  String toString() => 'SearchScope.only(${redactAddresses(sectionId)})';
}
