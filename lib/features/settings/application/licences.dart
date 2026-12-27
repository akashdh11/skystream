import 'package:flutter/foundation.dart'
    show LicenseEntry, LicenseParagraph, LicenseRegistry, immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/riverpod/never_retry.dart';

part 'licences.g.dart';

/// The app's own package, whose licence stands first.
const String kOwnPackage = 'skystream';

/// Something the app is made of, and the licences it came under.
@immutable
final class LicencedPackage {
  /// The package [name] under [entries].
  const LicencedPackage(this.name, this.entries);

  /// What it is called, as its makers write it.
  final String name;

  /// Its licences, in the order in which Flutter has them. Never empty.
  final List<LicenseEntry> entries;
}

/// All that the app is made of (plan 6F, R5): the app itself, then the rest by
/// name.
///
/// They come from Flutter's registry: the bundle's own file, which has every Dart
/// package, Flutter's engine and `licenses/third_party.txt`, and what start-up
/// registers. The bundle's is unpacked and split on a worker.
@Riverpod(retry: neverRetry)
Future<List<LicencedPackage>> licencedPackages(Ref ref) async {
  final byName = <String, List<LicenseEntry>>{};
  final busy = Stopwatch()..start();
  await for (final entry in LicenseRegistry.licenses) {
    if (busy.elapsed >= _slice) {
      await Future<void>.delayed(Duration.zero);
      busy.reset();
    }
    for (final name in entry.packages) {
      (byName[name] ??= []).add(entry);
    }
  }
  final own = byName.remove(kOwnPackage);
  final others = [
    for (final MapEntry(key: name, value: entries) in byName.entries)
      (name.toLowerCase(), LicencedPackage(name, entries)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [
    if (own != null) LicencedPackage(kOwnPackage, own),
    for (final (_, package) in others) package,
  ];
}

/// How long licences are gathered or split before the event loop has its turn.
const Duration _slice = Duration(milliseconds: 6);

/// The paragraphs of each of [entries].
///
/// Flutter splits a licence into paragraphs at the moment one asks for them. One
/// is short work, the longest having 35,000 characters, and ICU has over 500, so
/// between two of them the event loop has its turn whenever [_slice] is over.
Future<List<List<LicenseParagraph>>> licenceParagraphs(
  List<LicenseEntry> entries,
) async {
  final all = <List<LicenseParagraph>>[];
  final busy = Stopwatch()..start();
  for (final entry in entries) {
    if (busy.elapsed >= _slice) {
      await Future<void>.delayed(Duration.zero);
      busy.reset();
    }
    all.add(entry.paragraphs.toList());
  }
  return all;
}
