import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

/// What the removal of one repository does to the extensions that are there
/// (plan 6C, 6C-R15), as `ExtensionCatalog.planRemoval` says it before it
/// happens and `removeRepository` does it: both have it from the same rule.
///
/// An installed extension that is in none of the three sets stays as it is.
/// Only SkyStream's ever [moves] or [stays]: another system's extension is its
/// repository's alone.
@immutable
final class CatalogRemoval {
  CatalogRemoval({
    Iterable<ExtensionId> goes = const [],
    Iterable<ExtensionId> moves = const [],
    this.to,
    Iterable<ExtensionId> stays = const [],
    Iterable<String> collections = const [],
  }) : goes = Set.unmodifiable(goes),
       moves = Set.unmodifiable(moves),
       stays = Set.unmodifiable(stays),
       collections = Set.unmodifiable(collections),
       assert(moves.isEmpty == (to == null), 'one that moves goes somewhere');

  /// Uninstalled with it. A Nuvio repository's scrapers aren't installed: the
  /// ones that are on there, and run no more.
  final Set<ExtensionId> goes;

  /// Stay installed, and get their updates from [to] from then on: another
  /// repository that says it is the same one.
  final Set<ExtensionId> moves;

  /// The stored address of the repository [moves] go to; null when none does. It
  /// can hold a key: it is never shown nor logged.
  final String? to;

  /// Stay installed, without updates until a repository claims them: that they
  /// came from this one was only a guess (Ruling 2H-5).
  final Set<ExtensionId> stays;

  /// The stored addresses of the collections that go too: each had listed
  /// nothing else that is still here.
  final Set<String> collections;

  @override
  bool operator ==(Object other) =>
      other is CatalogRemoval &&
      _same(other.goes, goes) &&
      _same(other.moves, moves) &&
      other.to == to &&
      _same(other.stays, stays) &&
      _same(other.collections, collections);

  static bool _same(Set<Object> a, Set<Object> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(goes),
    Object.hashAllUnordered(moves),
    to,
    Object.hashAllUnordered(stays),
    Object.hashAllUnordered(collections),
  );

  /// By its numbers alone.
  @override
  String toString() =>
      'CatalogRemoval(${goes.length} go, ${moves.length} move, '
      '${stays.length} stay, ${collections.length} collections)';
}

/// A removal that would do something else by now than the person was told, so it
/// did nothing: [now] is what it would do.
final class CatalogRemovalChanged implements Exception {
  const CatalogRemovalChanged(this.now);

  final CatalogRemoval now;

  @override
  String toString() => 'CatalogRemovalChanged($now)';
}
