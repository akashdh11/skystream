import 'dart:typed_data';

import '../plain.dart';
import 'versioned_file.dart';

/// What a site has said to an engine, and still goes for the next one.
final class SiteWait with Plain {
  const SiteWait({this.busyUntil, this.oneByOneUntil, this.lastAsked});

  factory SiteWait.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return SiteWait(
      busyUntil: from.maybeMoment('until'),
      oneByOneUntil: from.maybeMoment('oneByOne'),
      lastAsked: from.maybe('last'),
    );
  }

  /// Until when it is busy. It counts as busy after that too, until it gives
  /// something: then one film at a time is asked for.
  final DateTime? busyUntil;

  /// Until when it counts as one that gives one film at a time. It said so
  /// once, and nobody would ever find out that it gives more by now.
  final DateTime? oneByOneUntil;

  /// The film that it was asked for last. The one behind it is next.
  final String? lastAsked;

  @override
  Map<String, Object?> toPlain() => {
    'until': ?busyUntil?.millisecondsSinceEpoch,
    'oneByOne': ?oneByOneUntil?.millisecondsSinceEpoch,
    'last': ?lastAsked,
  };
}

/// What only the engine knew when it left: the file `waits.json` beside the
/// recipes (plan 5C, R4). The next engine reads it once, and it is gone.
///
/// Without it each new engine would ask a busy site for all its films at once,
/// and the day after which a dead site has failed would never end.
final class EngineWaits with Plain {
  const EngineWaits({
    this.sites = const {},
    this.tries = const {},
    this.noInternetSince,
    this.noInternetLast,
  });

  factory EngineWaits.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    Map<Object?, Object?> map(String name) => from.maybe(name) ?? const {};
    return EngineWaits(
      sites: {
        for (final MapEntry(:key, :value) in map('sites').entries)
          _text(key): SiteWait.fromPlain(value),
      },
      tries: {
        for (final MapEntry(:key, :value) in map('tries').entries)
          _text(key): value is int && value >= 0
              ? value
              : throw const NotReadable(),
      },
      noInternetSince: from.maybeMoment('noInternetSince'),
      noInternetLast: from.maybeMoment('noInternetLast'),
    );
  }

  /// The version this app writes, and the newest it can read.
  static const int version = 1;

  /// What stands in [bytes], the ones of a `waits.json`. Nothing, when nobody
  /// can read it: then a site is asked once more than it had to be.
  static EngineWaits read(Uint8List? bytes) => switch (readVersioned(
    bytes,
    version: version,
    read: EngineWaits.fromPlain,
  )) {
    FileFound(:final value) => value,
    _ => const EngineWaits(),
  };

  /// What each site has said, by its name.
  final Map<String, SiteWait> sites;

  /// How many tries in a row have brought nothing, by the film's id. Its journal
  /// knows them only when it was the film itself that was tried.
  final Map<String, int> tries;

  /// Since when there has been a network that leads nowhere.
  final DateTime? noInternetSince;

  /// When that was found out last.
  final DateTime? noInternetLast;

  /// Whether there is nothing to write down.
  bool get isEmpty => sites.isEmpty && tries.isEmpty && noInternetSince == null;

  /// The file's bytes.
  Uint8List toBytes() => versionedBytes(version, toPlain());

  @override
  Map<String, Object?> toPlain() => {
    'sites': {
      for (final MapEntry(:key, :value) in sites.entries) key: value.toPlain(),
    },
    'tries': tries,
    'noInternetSince': ?noInternetSince?.millisecondsSinceEpoch,
    'noInternetLast': ?noInternetLast?.millisecondsSinceEpoch,
  };

  /// Nothing of the sites' names.
  @override
  String toString() => 'EngineWaits(${sites.length}, ${tries.length})';

  static String _text(Object? key) =>
      key is String ? key : throw const NotReadable();
}
