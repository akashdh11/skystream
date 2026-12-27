/// What a pass tells while it runs (plan 6C-3, R6).
library;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

/// One thing a pass did, told as it happens (`CatalogPass.onStep`): it is
/// written already, but for [CatalogItemState.updating].
@immutable
sealed class CatalogStep {
  const CatalogStep();
}

/// [checked] of [total] repositories have been looked at, whatever came of it.
/// It is told once with none as the pass begins, and [total] grows when a
/// collection newly lists some.
final class CatalogChecked extends CatalogStep {
  const CatalogChecked(this.checked, this.total);

  final int checked;
  final int total;

  @override
  bool operator ==(Object other) =>
      other is CatalogChecked &&
      other.checked == checked &&
      other.total == total;

  @override
  int get hashCode => Object.hash(checked, total);

  @override
  String toString() => 'CatalogChecked($checked of $total)';
}

/// How far a pass is with one extension.
enum CatalogItemState {
  /// Its new version is being fetched.
  updating,

  /// It is installed.
  updated,

  /// It failed, and its failure is stored.
  failed,

  /// It came to nothing and nothing was stored: somebody removed it, or
  /// installed it, in the meantime.
  dropped,
}

/// The pass brings [id], named [name], to [version], and is as far as [state]
/// says. Each [CatalogItemState.updating] is followed by one of the others,
/// unless the pass ends first. An extension that needs no fetch of its own (a
/// Nuvio scraper, a Stremio add-on) is told once, as updated.
final class CatalogItemStep extends CatalogStep {
  const CatalogItemStep({
    required this.id,
    required this.name,
    required this.version,
    required this.state,
  });

  /// A Stremio add-on's is its address, which can hold a key: never logged.
  final ExtensionId id;
  final String name;
  final String version;
  final CatalogItemState state;

  @override
  bool operator ==(Object other) =>
      other is CatalogItemStep &&
      other.id == id &&
      other.name == name &&
      other.version == version &&
      other.state == state;

  @override
  int get hashCode => Object.hash(id, name, version, state);

  /// Its name and its version are a repository's own words: they stay out.
  @override
  String toString() => 'CatalogItemStep(${id.label}, ${state.name})';
}
