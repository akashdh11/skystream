/// What a shelf makes of one stored list, whatever system it is of (plans 6C-4
/// and 6D-5).
library;

import 'extension_shelf.dart';

/// The most extensions a shelf shows of one repository. The rest is left out,
/// and [ShelfList.cut] says so.
const int kShelfMaxItems = 10000;

/// What a repository's or a collection's stored list says, as rows.
final class ShelfList {
  const ShelfList({
    this.name,
    this.description,
    this.items,
    this.at = const {},
    this.follows,
    this.cut = false,
  });

  /// A repository's list of [items], each id once, put in the order of their
  /// names.
  factory ShelfList.ofItems(
    List<ShelfItem> items, {
    String? name,
    String? description,
    bool cut = false,
  }) {
    items.sort(compare);
    return ShelfList(
      name: name,
      description: description,
      items: List.unmodifiable(items),
      at: {for (final (index, item) in items.indexed) item.id.id: index},
      cut: cut,
    );
  }

  /// The order of [items]: by name, whatever its case, for the search text
  /// starts with that, then by id.
  static int compare(ShelfItem a, ShelfItem b) {
    final byName = a.searchText.compareTo(b.searchText);
    return byName != 0 ? byName : a.id.id.compareTo(b.id.id);
  }

  final String? name;
  final String? description;

  /// What a repository lists, by name, each id once; null for a collection.
  final List<ShelfItem>? items;

  /// Where the extension of an id, its `ExtensionId.id`, stands in [items].
  final Map<String, int> at;

  /// The repositories a collection lists, by `addressKeyOf`; null for a
  /// repository.
  final Set<String>? follows;

  /// Whether it lists more than [items] shows.
  final bool cut;

  /// The extension of [id], its `ExtensionId.id`.
  ShelfItem? operator [](String id) => switch (at[id]) {
    final index? => items![index],
    null => null,
  };
}
