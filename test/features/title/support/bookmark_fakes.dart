// The bookmarks of the title page's tests (plan 4B, Task 4B-4): what the store
// has, by the test, and what was written to it.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;

import 'watch_fakes.dart';

/// The bookmarks, by the key they are kept under. Each write answers at once,
/// unless [failure] is set, which it then fails with.
final class FakeBookmarks extends Fake implements BookmarkStore {
  FakeBookmarks([List<Bookmark> rows = const []])
    : rows = Said({for (final row in rows) row.url: row});

  final Said<Map<String, Bookmark>> rows;

  /// Every write that was asked for: "+ key", "- key" and "key > key".
  final writes = <String>[];

  Object? failure;

  @override
  Future<bool> addOrKeep(Bookmark b) async {
    writes.add('+ ${b.url}');
    if (failure case final failure?) throw failure;
    if (rows.value.containsKey(b.url)) return false;
    rows.say({...rows.value, b.url: b});
    return true;
  }

  @override
  Future<void> settle(String early, Bookmark b) async {
    if (failure case final failure?) throw failure;
    if (rows.value[early]?.madeFrom != early) return;
    writes.add('$early > ${b.url}');
    rows.say({
      ...{...rows.value}..remove(early),
      b.url: b,
    });
  }

  @override
  Future<void> remove(String url) async {
    writes.add('- $url');
    if (failure case final failure?) throw failure;
    rows.say({...rows.value}..remove(url));
  }

  @override
  Future<List<Bookmark>> removeTitle(Bookmark b) async {
    final gone = [
      for (final row in rows.value.values)
        if ({
          b.url,
          ?b.madeFrom,
        }.intersection({row.url, row.madeFrom}).isNotEmpty)
          row,
    ];
    for (final row in gone) {
      await remove(row.url);
    }
    return gone;
  }

  @override
  Future<bool> contains(String url) async => rows.value.containsKey(url);

  @override
  Stream<bool> watchContains(String url) =>
      rows.stream().map((rows) => rows.containsKey(url)).distinct();

  @override
  Stream<Bookmark?> watchMadeFrom(String address) => rows
      .stream()
      .map(
        (rows) =>
            rows.values.where((row) => row.madeFrom == address).firstOrNull,
      )
      .distinct();
}

/// A bookmark of [url], made from the address [madeFrom].
Bookmark bookmarkOf(String url, {String? madeFrom}) => Bookmark(
  url: url,
  title: 'Glass Harbor',
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 1000,
  madeFrom: madeFrom,
);
