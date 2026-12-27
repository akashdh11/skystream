/// What a Nuvio run answers (plan 2E-3): the envelope the scraper's wrapper
/// gives back, read by [parseNuvioRun], a parser the pool's worker applies to
/// the run's value before it answers (Ruling 2D-42), so a large answer is
/// never read on the calling isolate.
///
/// The wrapper answers v2's envelopes (facts-v2 §2.2): `{streams: [...]}`
/// from a run, `{layout: [...]}` from a settings run, and `{error: <text>}`
/// when the scraper threw or had no entry point.
library;

import 'dart:convert';

import 'package:meta/meta.dart';

import '../stremio/stremio_json.dart';
import 'nuvio_facts.dart' show NuvioScraperName;
import 'nuvio_models.dart';

/// The most streams a run's answer keeps (Ruling 2E-7): the first 500 that
/// have something to play. v2 kept every one. The caps on each stream's text
/// and on the answer's subtitles are beside the models (`nuvio_models.dart`).
const int kNuvioMaxStreams = 500;

/// The most of an `error` that is no text kept: its rendering, JSON or its
/// type, is cut to 500 characters (Ruling 2E-19).
const int kNuvioMaxErrorRenderLength = 500;

/// What a run answered: its streams, its settings form, or its error.
@immutable
sealed class NuvioRunAnswer {
  const NuvioRunAnswer();
}

/// A run's streams, not yet stamped with their scraper
/// ([NuvioStream.foundBy]): at most [kNuvioMaxStreams], with at most
/// [kNuvioMaxSubtitles] subtitles among them.
final class NuvioStreamsAnswer extends NuvioRunAnswer {
  const NuvioStreamsAnswer(this.streams);

  final List<NuvioStream> streams;
}

/// A settings run's form.
final class NuvioLayoutAnswer extends NuvioRunAnswer {
  const NuvioLayoutAnswer(this.layout);

  final List<NuvioSettingsField> layout;
}

/// The scraper's own error, in its words: the runtime fails the run as
/// `ExtensionFailed` with it (Ruling 2E-9), whose message is redacted.
final class NuvioErrorAnswer extends NuvioRunAnswer {
  const NuvioErrorAnswer(this.message);

  /// What the scraper said. It may quote a key or an address: never log it
  /// as it is.
  final String message;

  /// Names the kind only: [message] may hold a secret.
  @override
  String toString() => 'NuvioErrorAnswer';
}

/// Reads a run's [value], the envelope as the worker's JSON decode gives it,
/// as a [NuvioRunAnswer] (a `JsKeyedResultParser`: top-level, so the worker
/// runs it, with its scraper's name for the key). It never throws.
///
/// - **`{error}`** that is not null is a [NuvioErrorAnswer], whatever else
///   the envelope holds, as v2 failed the run on any `error` (Ruling 2E-19):
///   text as it is, and any other value rendered as its JSON, or as its type
///   when it has none, cut to [kNuvioMaxErrorRenderLength].
/// - **`{layout}`** is a [NuvioLayoutAnswer] of
///   [NuvioSettingsField.parseLayout]: a value that is no list is an empty
///   form, as v2's settings run read one.
/// - **`{streams}`** is a [NuvioStreamsAnswer]: each entry read by
///   [NuvioStream.fromJson], those with nothing to play dropped, and one
///   that is no map, or that fails, skipped alone (v2 failed the whole run on
///   one). The first [kNuvioMaxStreams] kept are the answer, and they share
///   one budget of [kNuvioMaxSubtitles] subtitles, in order. What they say of
///   themselves is read without [scraperName], when that is given.
/// - **Anything else,** a value that is no map included, is an empty
///   [NuvioStreamsAnswer], as v2 read a `streams` that was no list.
Object? parseNuvioRun(Object? value, [String scraperName = '']) {
  try {
    final envelope = asMap(value);
    if (envelope == null) return const NuvioStreamsAnswer([]);
    final error = envelope['error'];
    if (error != null) return NuvioErrorAnswer(_errorText(error));
    if (envelope.containsKey('layout')) {
      return NuvioLayoutAnswer(
        NuvioSettingsField.parseLayout(envelope['layout']),
      );
    }
    return NuvioStreamsAnswer(
      _streamsOf(envelope['streams'], NuvioScraperName(scraperName)),
    );
  } on Object {
    // Nothing a scraper answers may fail its run's parse.
    return const NuvioStreamsAnswer([]);
  }
}

/// [error] as the run's error: text as it is; any other value as its JSON,
/// or its type when it has none, cut to [kNuvioMaxErrorRenderLength]. (v2
/// used `toString()`, which printed a map as `{code: 403}`.)
String _errorText(Object error) {
  if (error is String) return error;
  String rendered;
  try {
    rendered = jsonEncode(error);
  } on Object {
    rendered = '${error.runtimeType}';
  }
  return cutText(rendered, kNuvioMaxErrorRenderLength);
}

/// The streams [raw] lists, all [writtenBy] one scraper: the first
/// [kNuvioMaxStreams] that read, sharing [kNuvioMaxSubtitles] subtitles.
List<NuvioStream> _streamsOf(Object? raw, NuvioScraperName writtenBy) {
  final list = asList(raw);
  if (list == null) return const [];
  final out = <NuvioStream>[];
  var subtitles = kNuvioMaxSubtitles;
  for (final entry in list) {
    if (out.length >= kNuvioMaxStreams) break;
    try {
      final map = asMap(entry);
      if (map == null) continue;
      final stream = NuvioStream.fromJson(
        map,
        maxSubtitles: subtitles,
        writtenBy: writtenBy,
      );
      if (stream == null) continue;
      out.add(stream);
      subtitles -= stream.subtitles.length;
    } on Object {
      // One junk entry must not sink the run.
    }
  }
  return out;
}
