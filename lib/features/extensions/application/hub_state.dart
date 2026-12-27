import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';

/// What a hub's page shows (plan 6C, §4), as `HubController` gives it.
///
/// **Each part is watched by itself,** with a `select`: the status line watches
/// [status], the list how its rows stand, and each row its own. A row that says
/// the same is the very same object in the next state (`hubRowsOf`), so a step
/// of a pass draws the status line and one row again.
@immutable
final class HubState {
  const HubState({
    this.rows = const HubRows(isReading: true),
    HubRows? hub,
    this.status,
    this.query = '',
    this.isResult = false,
    this.searchable = 0,
    this.isChecking = false,
    this.isSafeStart = false,
    this.isOff = false,
    this.canCheck = true,
    this.hasFailed = false,
    this.mayWantSignIn = false,
    this.detail,
    this.repository,
  }) : hub = hub ?? rows;

  /// What the hub shows: itself, or what a search found in all of it
  /// ([isResult]).
  final HubRows rows;

  /// The hub itself, also while a search shows [rows]: its list goes on beside
  /// what was found, where there is room for both.
  final HubRows hub;

  /// What the status line says; null while there is nothing to say.
  final HubStatus? status;

  /// What the search field holds, as it was typed: a page built anew, after a
  /// turn or another tab, starts with it.
  final String query;

  /// Whether [rows] are what a search found, and not the hub.
  final bool isResult;

  /// How many extensions a search looks through; 0 while that isn't known.
  final int searchable;

  /// Whether a person's check runs or waits for its turn, so that the button
  /// has nothing to add. The hub's own check, a background pass and a reading of
  /// lists give way to one.
  final bool isChecking;

  /// Whether this launch leaves the extensions out: nothing can be added,
  /// installed or checked.
  final bool isSafeStart;

  /// Whether the person has switched the whole system off (plan 6D, R13).
  /// Everything stays where it is, and can be removed; what installs, updates,
  /// checks or sets up an extension is dimmed until it is on again.
  final bool isOff;

  /// Whether there is a repository to check, or it isn't known yet: without one
  /// there is no "Check for updates", nor while the system is off.
  final bool canCheck;

  /// Whether the page couldn't be read at all, so that nothing stands on it.
  final bool hasFailed;

  /// Whether something here failed for what a Wi-Fi's sign-in may lie behind
  /// ([hubMayWantSignIn]), and no check runs: the page asks the system then.
  final bool mayWantSignIn;

  /// The detail that is open; null while none is (6C-7).
  final HubDetail? detail;

  /// What the open page of one repository shows; null while none is (6C-8).
  final HubRepositoryPage? repository;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubState &&
          other.rows == rows &&
          other.hub == hub &&
          other.status == status &&
          other.query == query &&
          other.isResult == isResult &&
          other.searchable == searchable &&
          other.isChecking == isChecking &&
          other.isSafeStart == isSafeStart &&
          other.isOff == isOff &&
          other.canCheck == canCheck &&
          other.hasFailed == hasFailed &&
          other.mayWantSignIn == mayWantSignIn &&
          other.detail == detail &&
          other.repository == repository;

  @override
  int get hashCode => Object.hash(
    rows,
    status,
    query,
    isResult,
    searchable,
    isChecking,
    isSafeStart,
    isOff,
    canCheck,
    hasFailed,
    mayWantSignIn,
    detail,
    repository,
  );

  @override
  String toString() =>
      'HubState($rows, $status, $searchable to search'
      '${query.isEmpty ? '' : ', searching'}'
      '${isChecking ? ', checking' : ''}'
      '${isSafeStart ? ', safe start' : ''}'
      '${isOff ? ', off' : ''}'
      '${canCheck ? '' : ', nothing to check'}'
      '${hasFailed ? ', failed' : ''}'
      '${mayWantSignIn ? ', a sign-in may help' : ''}'
      '${detail == null ? '' : ', a detail'}'
      '${repository == null ? '' : ', $repository'})';
}
