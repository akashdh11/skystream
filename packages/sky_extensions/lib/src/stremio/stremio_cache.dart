/// The answers a Stremio fetcher keeps (Ruling 2G-6): in memory, each for its
/// kind's time, least recently used first out, bounded by RAM class.
///
/// v2's cache (`addon_client.dart:47-98`) dropped its first 30 keys at 120
/// whatever their size or use, and never served a stored null. This one
/// keeps absent answers as answers, and weighs each answer as its body times
/// what its kind's objects weigh against it.
library;

import 'dart:collection';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show RamClass;

import '../js/ports.dart' show kExtensionHttpMaxBytes;
import 'stremio_address.dart';

/// What an answer is, which sets how long it is kept.
enum StremioAnswerKind {
  /// An add-on's manifest.
  manifest,

  /// A catalog page, a search's included.
  catalog,

  /// A title's meta.
  meta,

  /// A title's streams, fetched only inside a walk (Ruling 2G-7).
  stream,

  /// A title's subtitles from one add-on.
  subtitles,

  /// One type's search of Cinemeta for a title's IMDb id.
  imdb,

  /// Stremio's directory of community add-ons.
  directory;

  /// How long an answer of this kind is kept: v2's times (Ruling 2G-6).
  Duration get ttl => switch (this) {
    manifest => const Duration(hours: 6),
    catalog => const Duration(minutes: 15),
    meta => const Duration(minutes: 45),
    stream => const Duration(minutes: 5),
    subtitles => const Duration(minutes: 30),
    imdb => const Duration(hours: 12),
    directory => const Duration(hours: 3),
  };

  /// What a found answer of this kind weighs in the cache for each byte of
  /// its body: its parsed objects weigh more than the body they came from
  /// (the final review's M1, measured on the 64-bit VM: 500 streams 2.8 to
  /// 5.4 times their body, emoji titles being two-byte strings and each
  /// stream keeping its words; a 3,000-item catalog 1.6 times). So a stream
  /// answer weighs 4 times its body; a meta, a catalog or subtitles 2 times;
  /// every other kind once.
  int get weightPerByte => switch (this) {
    stream => 4,
    meta || catalog || subtitles => 2,
    manifest || imdb || directory => 1,
  };
}

/// An add-on's answer to one request: [StremioFound] or [StremioAbsent].
sealed class StremioAnswer<T> {
  const StremioAnswer();
}

/// An answer that holds a value.
final class StremioFound<T> extends StremioAnswer<T> {
  const StremioFound(this.value);

  final T value;
}

/// "Nothing here" (Ruling 2G-5): a 404, an empty body, or an answer its
/// parser does not take.
final class StremioAbsent<T> extends StremioAnswer<T> {
  const StremioAbsent({this.notFound = false, this.empty = false});

  /// Whether the site said so itself, with a 404.
  final bool notFound;

  /// Whether the body was empty, or white space alone.
  final bool empty;
}

/// How much a [StremioAnswerCache] holds (Ruling 2G-6), and how much of an
/// answer's body the fetcher reads.
@immutable
final class StremioCacheLimits {
  const StremioCacheLimits({
    required this.entries,
    required this.bytes,
    this.bodyBytes = kExtensionHttpMaxBytes,
  });

  /// The limits for a device of [ramClass]: 128, 256 or 512 answers, and 4,
  /// 8 or 16 MiB of them, for a low, mid or high class; and bodies of at
  /// most 4, 8 or 8 MiB.
  factory StremioCacheLimits.forRamClass(RamClass ramClass) =>
      switch (ramClass) {
        RamClass.low => const StremioCacheLimits(
          entries: 128,
          bytes: 4 * 1024 * 1024,
          bodyBytes: 4 * 1024 * 1024,
        ),
        RamClass.mid => const StremioCacheLimits(
          entries: 256,
          bytes: 8 * 1024 * 1024,
          bodyBytes: 8 * 1024 * 1024,
        ),
        RamClass.high => const StremioCacheLimits(
          entries: 512,
          bytes: 16 * 1024 * 1024,
          bodyBytes: 8 * 1024 * 1024,
        ),
      };

  /// The most answers kept.
  final int entries;

  /// The most bytes of answers kept, each weighing what its writer says: the
  /// fetcher weighs a found answer as its body's length times its kind's
  /// [StremioAnswerKind.weightPerByte], and an absent one as 64 bytes.
  final int bytes;

  /// The most of an answer's body the fetcher reads, for every kind but a
  /// manifest, which keeps its own 1 MiB (`kStremioManifestMaxBytes`): a
  /// longer body is refused, and its request ended (the final review's M3).
  /// Each large answer is held twice over while it is read, then decoded
  /// into a tree two or three times its size, and a low device's four slots
  /// may read several at once. The port's 8 MiB unless given.
  final int bodyBytes;
}

/// The answers a fetcher keeps, by kind and address.
///
/// - An answer expires at its kind's [StremioAnswerKind.ttl] from its write,
///   by [Clock]: a read from then on misses, and drops it.
/// - The least recently used goes first, a read and a write each making an
///   answer the most recently used.
/// - After a write, answers go until both [StremioCacheLimits] bounds hold.
///   An answer that alone weighs more than the byte bound is not kept, and
///   pushes out nothing.
final class StremioAnswerCache {
  /// A cache bounded by [limits], reading the time from [clock], the real one
  /// unless given.
  StremioAnswerCache({required this._limits, Clock? clock})
    : _clock = clock ?? const Clock();

  final StremioCacheLimits _limits;
  final Clock _clock;

  /// The answers by `<kind>:<address>`, least recently used first. A plain
  /// map of strings: nothing here has a custom equality.
  final LinkedHashMap<String, _Entry> _entries = LinkedHashMap();
  int _bytes = 0;

  /// The kinds an add-on's [invalidate] reaches: its resources, each named in
  /// an address as the kind is (`/catalog/`, `/meta/`, `/stream/`,
  /// `/subtitles/`).
  static const _resources = {
    StremioAnswerKind.catalog,
    StremioAnswerKind.meta,
    StremioAnswerKind.stream,
    StremioAnswerKind.subtitles,
  };

  /// The answer kept for [kind] at [url], which becomes the most recently
  /// used; null when none is kept, or the one kept has expired.
  StremioAnswer<Object?>? read(StremioAnswerKind kind, Uri url) {
    final key = _keyOf(kind, url);
    final entry = _entries.remove(key);
    if (entry == null) return null;
    if (!_clock.now().isBefore(entry.expires)) {
      _bytes -= entry.weight;
      return null;
    }
    _entries[key] = entry;
    return entry.answer;
  }

  /// Keeps [answer] for [kind] at [url] as the most recently used, weighing
  /// [weight] bytes, in place of the answer kept there before. Then the least
  /// recently used go until both bounds hold.
  void write(
    StremioAnswerKind kind,
    Uri url,
    StremioAnswer<Object?> answer, {
    required int weight,
  }) {
    final key = _keyOf(kind, url);
    _remove(key);
    // It would push out every other answer and then itself.
    if (weight > _limits.bytes) return;
    _entries[key] = _Entry(
      kind: kind,
      address: '$url',
      answer: answer,
      weight: weight,
      expires: _clock.now().add(kind.ttl),
    );
    _bytes += weight;
    while (_entries.isNotEmpty &&
        (_entries.length > _limits.entries || _bytes > _limits.bytes)) {
      _remove(_entries.keys.first);
    }
  }

  /// Drops the resource answers (catalogs, meta, streams, subtitles) of the
  /// add-on at [manifestUrl]: those whose address starts with its base
  /// ([StremioAddress.baseOf]), a slash, the resource the answer's kind names
  /// and a slash, as `<base>/catalog/`. v2's bare prefix also reached another
  /// add-on whose base extends this one's, and a base and a slash alone
  /// would still reach an add-on nested under one at a host's root.
  ///
  /// An address is kept as `Uri` writes it, with its host in lower case and
  /// its escapes normalised, so the prefix is matched as written and as `Uri`
  /// writes it.
  void invalidate(String manifestUrl) {
    final base = StremioAddress.baseOf(manifestUrl);
    final prefixes = {
      for (final kind in _resources)
        kind: {
          '$base/${kind.name}/',
          ?Uri.tryParse('$base/${kind.name}/')?.toString(),
        },
    };
    final doomed = [
      for (final MapEntry(:key, value: entry) in _entries.entries)
        if (prefixes[entry.kind]?.any(entry.address.startsWith) ?? false) key,
    ];
    doomed.forEach(_remove);
  }

  /// Drops every answer.
  void clear() {
    _entries.clear();
    _bytes = 0;
  }

  /// How many answers are kept, expired ones not yet read included.
  int get length => _entries.length;

  /// What the answers kept weigh together.
  int get bytes => _bytes;

  void _remove(String key) {
    final entry = _entries.remove(key);
    if (entry != null) _bytes -= entry.weight;
  }

  static String _keyOf(StremioAnswerKind kind, Uri url) => '${kind.name}:$url';
}

/// One answer kept.
final class _Entry {
  const _Entry({
    required this.kind,
    required this.address,
    required this.answer,
    required this.weight,
    required this.expires,
  });

  final StremioAnswerKind kind;
  final String address;
  final StremioAnswer<Object?> answer;
  final int weight;
  final DateTime expires;
}
