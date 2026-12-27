/// What a page can know of a system's passes (plan 6C-3, R6 and R14): whether
/// one runs or waits for its turn, how far it is, and how the last one ended.
/// `extensionPassProvider` gives it, one for each system.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogItemState,
        CatalogItemStep,
        CatalogListChange,
        CatalogSystemReport;

/// Who a pass is for.
enum ExtensionPassKind {
  /// A person who asked whether there is anything new.
  check,

  /// A page that was opened, whose lists nobody has read yet.
  reading,

  /// Nobody: the app looks by itself, every six hours.
  background,
}

/// One system's passes, as they are now.
@immutable
final class ExtensionPassState {
  const ExtensionPassState({this.run, this.last, this.changes = const {}});

  /// The pass that runs, or waits for its turn; null when there is none. A
  /// reading is one once it has found a list to fetch.
  final ExtensionPassRun? run;

  /// How the system's last check ended, a person's or the app's own; null
  /// before the first one of this launch. One that was stopped leaves it as it
  /// was, and so does a reading of lists.
  final ExtensionPassResult? last;

  /// What the checks of this launch changed in the repositories' lists and
  /// nobody has been told yet (`ExtensionUpdates.toldChanges`), by the stored
  /// address, which can hold a key: [toString] leaves it out.
  final Map<String, CatalogListChange> changes;

  /// Whether a person's check runs, or waits for its turn.
  bool get checking => run?.kind == ExtensionPassKind.check;

  @override
  bool operator ==(Object other) =>
      other is ExtensionPassState &&
      other.run == run &&
      other.last == last &&
      mapEquals(other.changes, changes);

  @override
  int get hashCode => Object.hash(run, last, changes.length);

  @override
  String toString() => 'ExtensionPassState($run, last: $last)';
}

/// A pass that runs, or waits for its turn.
@immutable
final class ExtensionPassRun {
  const ExtensionPassRun({
    required this.kind,
    this.only,
    this.waiting = false,
    this.checked = 0,
    this.total = 0,
    this.items = const [],
  });

  final ExtensionPassKind kind;

  /// The one repository it is about, by its stored address; null for all. It
  /// can hold a key: it is never shown, and [toString] leaves it out.
  final String? only;

  /// Whether it waits for another one to end.
  final bool waiting;

  /// How many repositories have been looked at, of [total], which can grow.
  final int checked;
  final int total;

  /// The extensions it brings to a new version, in the order they came up, each
  /// as far as it is. One that came to nothing is not among them.
  final List<CatalogItemStep> items;

  /// Those of [items] that are being fetched now.
  Iterable<CatalogItemStep> get updating =>
      items.where((item) => item.state == CatalogItemState.updating);

  @override
  bool operator ==(Object other) =>
      other is ExtensionPassRun &&
      other.kind == kind &&
      other.only == only &&
      other.waiting == waiting &&
      other.checked == checked &&
      other.total == total &&
      listEquals(other.items, items);

  @override
  int get hashCode =>
      Object.hash(kind, only, waiting, checked, total, Object.hashAll(items));

  @override
  String toString() =>
      'ExtensionPassRun(${kind.name}, ${only == null ? 'all' : 'one'}, '
      '${waiting ? 'waiting' : '$checked of $total'}, ${items.length} items)';
}

/// How a system's check ended.
@immutable
final class ExtensionPassResult {
  const ExtensionPassResult({
    required this.kind,
    required this.report,
    required this.at,
    this.only,
  });

  final ExtensionPassKind kind;

  /// The one repository it was about, by its stored address; null for all. It
  /// can hold a key: it is never shown, and [toString] leaves it out.
  final String? only;

  /// What it did.
  final CatalogSystemReport report;

  /// When it ended.
  final DateTime at;

  @override
  String toString() =>
      'ExtensionPassResult(${kind.name}, ${only == null ? 'all' : 'one'}, $at)';
}
