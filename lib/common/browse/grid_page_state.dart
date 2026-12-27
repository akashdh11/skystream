/// What a grid page shows (plan 3B, Ruling 3B-10).
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show redactAddresses;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/failure_reason.dart';

/// Where a grid page stands with its first page.
enum GridPhase {
  /// Page 0 is on its way.
  loading,

  /// Page 0 landed: the grid shows its items, and [GridPageState.paging]
  /// says what comes after them.
  loaded,

  /// The list ended with no items: page 0 landed with none and no page after
  /// it, or with none but more, and the next page brought none (Ruling 3B-46).
  empty,

  /// Page 0 failed, for [GridPageState.reason], or the page after a page 0
  /// with no items did (Ruling 3B-67), or the list came back empty with no
  /// connection. A retry asks for page 0 again.
  failed,

  /// The grid can't be shown: its source has nothing to fetch it from.
  unavailable,
}

/// Where a loaded grid stands with the pages after its first.
enum GridPaging {
  /// Another page may be asked for.
  more,

  /// The next page is on its way.
  loading,

  /// The next page failed, for [GridPageState.reason]. A retry asks for it
  /// again.
  failed,

  /// No page comes after the last one.
  done,
}

/// A grid page's state: where its first page stands, the items loaded so
/// far, where the pages after it stand, why a page failed, which site's check
/// it waits for and whether the device had a connection, the filter in force,
/// and how many times its list was replaced.
///
/// A hand-written value (Ruling 2J-11): equal by every field but
/// [generation], its [items] by `listEquals`, so a widget that watches it
/// sees an unchanged state as unchanged. Its [toString] counts the items, and
/// names none of them, nor [host].
@immutable
final class GridPageState {
  const GridPageState({
    required this.phase,
    this.items = const [],
    this.paging = GridPaging.done,
    this.reason,
    this.host,
    this.offline = false,
    this.filter,
    this.generation = 0,
  });

  /// Where page 0 stands.
  final GridPhase phase;

  /// Every item loaded so far, in order; empty unless [phase] is
  /// [GridPhase.loaded].
  final List<BrowseItem> items;

  /// Where the pages after page 0 stand, at [GridPhase.loaded]; elsewhere,
  /// [GridPaging.done].
  final GridPaging paging;

  /// Why a page failed: page 0, at [GridPhase.failed], or a later one, at
  /// [GridPaging.failed]. Null otherwise.
  final FailureReason? reason;

  /// The host whose check the page that failed waits for, as
  /// `HostChecks.verify` takes it, or null for none: `GridFetchFailed.host`.
  /// While it stands the page offers Verify, and the check's clear asks again.
  final String? host;

  /// Whether the device had no connection as the list failed, at
  /// [GridPhase.failed] alone (plan 3I, decision 22). A [reason] of
  /// [FailureReason.offline] says only that a server couldn't be reached.
  final bool offline;

  /// The filter in force: a `GridFilter.id`, or null for All.
  final String? filter;

  /// How many times the controller has replaced the grid's list (plan 3E,
  /// Ruling 3E-3, I2): it moves by one at page 0's landing, from a first
  /// load, a filter, a retry or a new source, and at a background refresh's
  /// landing, and a later page appended keeps it. 0 unless given. The page's
  /// place rule and its grid's own generation read it.
  ///
  /// **It is left out of [==] and [hashCode]** (N1). The state is otherwise a
  /// value equal by every field, and a replacement whose items are equal
  /// changes nothing on screen: the grid's built cards still match, so
  /// Riverpod's `!=` filter rightly tells nobody of it. The controller keeps
  /// each state it sets all the same, since its write-through heeds no
  /// filter (`listenSelf`).
  final int generation;

  @override
  bool operator ==(Object other) =>
      other is GridPageState &&
      other.phase == phase &&
      other.paging == paging &&
      other.reason == reason &&
      other.host == host &&
      other.offline == offline &&
      other.filter == filter &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    phase,
    Object.hashAll(items),
    paging,
    reason,
    host,
    offline,
    filter,
  );

  @override
  String toString() => redactAddresses(
    'GridPageState(${phase.name}, ${items.length} items, ${paging.name}'
    '${reason == null ? '' : ', ${reason!.name}'}'
    '${offline ? ', no connection' : ''}'
    '${filter == null ? '' : ', filter: $filter'})',
  );
}
