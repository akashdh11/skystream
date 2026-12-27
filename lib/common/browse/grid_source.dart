import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show TitleTarget, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;

/// Where a grid page's items come from (plan 3B, Ruling 3B-9): what its
/// layout needs before any data, and how each page of items is fetched.
/// `gridSourceProvider` gives each grid its source.
///
/// **Everything the layout needs is synchronous**: [title], [subtitle],
/// [filters], [initialFilter] and [captionLines]. So the page's header, its
/// filter row and its rows' extent are final at its first build (OV3 §4.4,
/// rule 5), and only the items wait for [fetch].
abstract interface class GridSource {
  /// The header's title, or null for the target's name.
  String? get title;

  /// What the header shows under its title, such as the name of the add-on
  /// whose catalog it is (SRCH-23), or null for nothing.
  String? get subtitle;

  /// The filters the page offers, single-choice and in order, without "All",
  /// which the page puts first. Empty for no filter row.
  List<GridFilter> get filters;

  /// The filter in force as the page opens: a [GridFilter.id], the target's
  /// own, as a catalog's genre is, or null for All.
  String? get initialFilter;

  /// How many caption lines a card has: 2 when the cards show a year, else 1
  /// (R3-25).
  int get captionLines;

  /// The page [request] asks for.
  ///
  /// The source decides [GridBatch.more]: no more after a short page or an
  /// empty one, or when its service says so, as AniList's flag does (R3-49,
  /// R3-51).
  ///
  /// An empty page ends the list. After page 0, a page with no items is the
  /// last, whatever [GridBatch.more] says, and the page asks for none after
  /// it (Ruling 3B-46). So a source that drops items of its own, by
  /// de-duplication or a filter it applies itself, asks its service for the
  /// next page itself, rather than answering an empty page while more come.
  ///
  /// A source whose service repeats titles from page to page, as a Stremio
  /// add-on may, leaves out those the list has already
  /// ([GridRequest.holds]), and says how many entries the service sent
  /// ([GridBatch.sent]), which its next page starts after
  /// ([GridRequest.sent]).
  ///
  /// It throws a [GridFailure], or lets an `ExtensionFailure` through, which
  /// the page reads by its reason (`failureReasonOf`). Anything else shows as
  /// [FailureReason.other], and is logged by its type. Once
  /// [GridRequest.scope] is cancelled, what the source gives is dropped: an
  /// `ExtensionCancelled` the page asked for so changes nothing, while one it
  /// didn't ask for is a failure like any other (Ruling 3B-41).
  ///
  /// The source ends the page's calls before it answers: once its future
  /// completes, nothing it started for the page runs on under
  /// [GridRequest.scope]. The page cancels that scope all the same when its
  /// next page settles, when the grid starts again, and when it goes.
  ///
  /// The scope is the page's: a source never cancels the scope it is handed.
  /// A page whose scope is cancelled is dropped, so a source that cancelled
  /// its own would leave the page loading for good.
  ///
  /// It may answer at once, as a `SynchronousFuture` from a cache does: the
  /// page lands after the turn that asked for it, as any other does.
  Future<GridBatch> fetch(GridRequest request);
}

/// The source of a grid that is an add-on's own list, as a catalog's is: the
/// header shows the add-on's icon beside its name, the [subtitle] (SRCH-23).
abstract interface class AddonGridSource implements GridSource {
  /// The address of the add-on's icon, or null when it names none. It can
  /// hold the person's key, as the add-on's own address can: it is for the
  /// picture alone, and never printed.
  String? get addonIcon;
}

/// The source of a grid that asks every add-on the person has switched on, as
/// Explore's search over them does. It is [GridUnavailable] only where none is:
/// the page says that there are no add-ons, with a button to them, and not that
/// nothing was found, as nobody was asked.
abstract interface class EveryAddonGridSource implements GridSource {}

/// One page a grid asks its source for.
@immutable
final class GridRequest {
  const GridRequest({
    required this.page,
    required this.loaded,
    required this.filter,
    required this.scope,
    this.background = false,
    this._sent,
    this._holds,
  });

  /// The page's number, counted from 0.
  final int page;

  /// How many items the pages before it gave: where a source that skips
  /// starts the page (R3-51).
  final int loaded;

  final int? _sent;

  /// How many entries the service sent for the pages before it, those that
  /// gave no item included: the pages' [GridBatch.sent] in all, and where a
  /// source that skips by its service's own count starts the page (plan 3S,
  /// decision 25). [loaded], unless the pager says otherwise.
  int get sent => _sent ?? loaded;

  final bool Function(TitleTarget title)? _holds;

  /// Whether the list the page is for has [title] already, whatever its
  /// listing calls it (`sameTitleOf`). While a stale list is fetched again
  /// behind the one that shows, that is the new list, never the one that
  /// shows. No title, unless the pager says otherwise.
  bool holds(TitleTarget title) => _holds?.call(title) ?? false;

  /// The filter in force: a [GridFilter.id], or null for All.
  final String? filter;

  /// Cancelled when the page is no longer wanted: the page's calls hang from
  /// it (rule 11).
  final CallScope scope;

  /// Whether nobody is waiting for the page (plan 3E, Ruling 3E-3, M9): true
  /// for the pages a stale kept list is fetched again with, in the
  /// background; false, the default, for a page a person asked for.
  ///
  /// A source maps it to its calls' priority where it has one, an extension
  /// call's at `CallPriority.background`, which yields to a person's taps
  /// (rule 11).
  final bool background;

  /// The page, its count, its filter and whether it is a background one,
  /// never the scope.
  @override
  String toString() => redactAddresses(
    'GridRequest(page: $page, loaded: $loaded, filter: $filter, '
    'background: $background)',
  );
}

/// What a page gave: its [items], in order, whether a page comes after them,
/// and how many entries the service sent for it.
@immutable
final class GridBatch {
  const GridBatch({required this.items, required this.more, this._sent});

  /// The page's items, in order.
  final List<BrowseItem> items;

  /// Whether a page comes after this one.
  final bool more;

  final int? _sent;

  /// How many entries the service sent for the page, those that gave no item
  /// included: one the source couldn't read, or a title the list has already
  /// (plan 3S, decision 25). As many as its [items], unless the source says
  /// otherwise: one whose service numbers its pages may count those instead.
  int get sent => _sent ?? items.length;

  /// How many items, and whether more come: never the items.
  @override
  String toString() => 'GridBatch(${items.length} items, more: $more)';
}

/// One choice of a grid's filter row: a chip.
@immutable
final class GridFilter {
  const GridFilter({required this.id, required this.label});

  /// What a request carries as its [GridRequest.filter].
  final String id;

  /// What the chip says.
  final String label;

  @override
  String toString() => redactAddresses('GridFilter($id, $label)');
}

/// Why a grid's page failed, as its source says it. A source may also let an
/// `ExtensionFailure` through.
@immutable
sealed class GridFailure implements Exception {
  const GridFailure();
}

/// The page failed, for [reason].
final class GridFetchFailed extends GridFailure {
  const GridFetchFailed(this.reason, {this.host});

  /// Why, as the page tells the person.
  final FailureReason reason;

  /// What `HostChecks.verify` takes, when the page waits for a site's check
  /// that a person can pass or that is under way: the grid then offers Verify
  /// beside Retry, and asks again by itself once the check clears. With none,
  /// Retry is all there is. Only a source over an extension has one.
  final String? host;

  /// Never the host.
  @override
  String toString() => 'GridFetchFailed(${reason.name})';
}

/// The grid can't be shown at all: its source has nothing to fetch it from,
/// as a provider section's has none for a provider that can't be shown.
final class GridUnavailable extends GridFailure {
  const GridUnavailable();

  @override
  String toString() => 'GridUnavailable';
}

/// The source of a grid that can't be shown (Ruling 3B-9): every [fetch]
/// throws [GridUnavailable], and the page says the list isn't available.
///
/// It has no title, no subtitle and no filter, and one caption line. It is a
/// provider section's source for a provider that can't be shown, or under
/// safe start (Ruling 3E-16), and a Search section's for a section the
/// searchable-providers view has no place for (Ruling 3G-69).
final class UnavailableGridSource implements GridSource {
  const UnavailableGridSource();

  @override
  String? get title => null;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 1;

  @override
  Future<GridBatch> fetch(GridRequest request) async =>
      throw const GridUnavailable();
}

/// The source of an add-on's grid while the add-on is switched off or no
/// longer installed (plan 3S, Task 3S-9), or this launch leaves extensions
/// out: unavailable as any other, and the page says so, with a button to the
/// add-ons.
final class AddonGoneGridSource extends UnavailableGridSource {
  const AddonGoneGridSource();
}
