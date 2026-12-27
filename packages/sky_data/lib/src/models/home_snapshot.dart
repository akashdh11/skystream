import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show redactAddresses;

/// What Home showed of one provider, kept so that the next start can show it
/// before the provider answers again (plan 3D, Ruling 3D-5): its sections, in
/// the provider's order, each with its titles' words and addresses.
///
/// It keeps no request header and no target: the provider's id and each
/// title's own address make the target again. The caller stamps [savedAtMs];
/// the store reads no clock. Equality covers every field.
@immutable
final class HomeSnapshot {
  /// [providerId]'s home as [sections], saved at [savedAtMs]. [sections] is
  /// copied.
  HomeSnapshot({
    required this.providerId,
    required this.plugin,
    required this.savedAtMs,
    required List<HomeSnapshotSection> sections,
  }) : sections = List.unmodifiable(sections);

  /// The provider's id in the Home-providers view: `skystream:<pkg>`,
  /// `skystream:<pkg>::<sub>` or `cs3:<plugin id>/<name>`.
  final String providerId;

  /// The `ExtensionId.key` of the plugin that serves the provider, by which a
  /// removed plugin's snapshots go (`HomeSnapshotStore.retainPlugins`).
  final String plugin;

  /// When the home was saved, in milliseconds since the epoch.
  final int savedAtMs;

  /// The home's sections, in the provider's order. Cannot be modified.
  final List<HomeSnapshotSection> sections;

  @override
  bool operator ==(Object other) =>
      other is HomeSnapshot &&
      other.providerId == providerId &&
      other.plugin == plugin &&
      other.savedAtMs == savedAtMs &&
      const ListEquality<HomeSnapshotSection>().equals(
        other.sections,
        sections,
      );

  @override
  int get hashCode => Object.hash(
    providerId,
    plugin,
    savedAtMs,
    const ListEquality<HomeSnapshotSection>().hash(sections),
  );

  /// The provider's id and the counts, never a title or an address (an id is
  /// cut to its host should it hold one), and never the plugin's key, which
  /// is not logged.
  @override
  String toString() {
    final titles = sections.fold(0, (n, s) => n + s.items.length);
    return 'HomeSnapshot(${redactAddresses(providerId)}, '
        '${sections.length} sections, $titles titles)';
  }
}

/// One section of a [HomeSnapshot]: its [key], its titles, in order, and the
/// shape its cards had.
@immutable
final class HomeSnapshotSection {
  /// The section [key] with [items]. [items] is copied.
  HomeSnapshotSection(
    this.key,
    List<HomeSnapshotItem> items, {
    this.wide,
    this.judgeAgain = false,
  }) : assert(
         wide != null || !judgeAgain,
         'only a known shape is judged again',
       ),
       items = List.unmodifiable(items);

  /// The section's key as the provider gave it: its name, which a section's
  /// own grid is matched by.
  final String key;

  /// The section's titles, in order. Cannot be modified.
  final List<HomeSnapshotItem> items;

  /// Whether its cards are wide, or posters; null when nobody knew.
  final bool? wide;

  /// Whether [wide] is of before its first picture changed, and so to be judged
  /// again.
  final bool judgeAgain;

  @override
  bool operator ==(Object other) =>
      other is HomeSnapshotSection &&
      other.key == key &&
      const ListEquality<HomeSnapshotItem>().equals(other.items, items) &&
      other.wide == wide &&
      other.judgeAgain == judgeAgain;

  @override
  int get hashCode => Object.hash(
    key,
    const ListEquality<HomeSnapshotItem>().hash(items),
    wide,
    judgeAgain,
  );

  /// The key and the count, with an address in the key cut to its host.
  @override
  String toString() =>
      'HomeSnapshotSection(${redactAddresses(key)}, ${items.length} titles)';
}

/// One title of a [HomeSnapshotSection]: its words and its addresses, and no
/// request header.
///
/// Equality covers every field. A score JSON cannot hold (NaN, or an
/// infinity) reads as none ([score]), as the body leaves it out, so equality,
/// the hash and the body agree, and a title reads back equal to the one saved.
@immutable
final class HomeSnapshotItem {
  const HomeSnapshotItem({
    required this.address,
    required this.title,
    this.posterUrl,
    this.backdropUrl,
    this.logoUrl,
    this.type,
    this.year,
    this._score,
  });

  /// The title's address on its provider: with the provider's id, what makes
  /// its target again.
  final String address;

  /// The title's name.
  final String title;

  final String? posterUrl;
  final String? backdropUrl;
  final String? logoUrl;

  /// The title's content type, as the provider gave it, such as `movie`.
  final String? type;
  final int? year;

  /// The title's score: null for none, and for one JSON cannot hold.
  double? get score => _score != null && _score.isFinite ? _score : null;

  final double? _score;

  @override
  bool operator ==(Object other) =>
      other is HomeSnapshotItem &&
      other.address == address &&
      other.title == title &&
      other.posterUrl == posterUrl &&
      other.backdropUrl == backdropUrl &&
      other.logoUrl == logoUrl &&
      other.type == type &&
      other.year == year &&
      other.score == score;

  @override
  int get hashCode => Object.hash(
    address,
    title,
    posterUrl,
    backdropUrl,
    logoUrl,
    type,
    year,
    score,
  );

  /// The title and its address's host alone, never the whole address, which
  /// can carry a token in its path or its query; an address that names no
  /// host shows none. An address in the title is cut to its host.
  @override
  String toString() {
    final host = Uri.tryParse(address.trim())?.host ?? '';
    return 'HomeSnapshotItem(${redactAddresses(title)}'
        '${host.isEmpty ? '' : ', $host'})';
  }
}
