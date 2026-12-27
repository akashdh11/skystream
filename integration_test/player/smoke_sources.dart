/// The real-world smoke's sources (spec 7.2; research B 1.3-1.5): the public
/// test streams every run plays, and the day's list the scenario server serves
/// at `/_control/smoke` from a git-ignored file (`build/qoe/smoke.json`), so
/// nothing secret is committed or compiled in. Two of the day's kinds can be
/// [smokeLocal], served in the suite's own process (plan 2I, Ruling 2I-15).
/// Pure, so `test/integration_support/smoke_sources_test.dart` pins it.
///
/// A report names a source by its id, its kind and its host alone: a link's
/// path, query and headers can carry tokens.
library;

import 'package:sky_core/sky_core.dart';

import '../support/synthetic_extensions.dart' show SyntheticExtensions;

/// What a `skystream` source's `repository`, or a `stremio` source's
/// `manifest`, says to be served in the suite's own process (plan 2I, Ruling
/// 2I-15), so that the smoke installs nobody's extension:
/// - a local `skystream` source is SkyStream's own template, as
///   `integration_test/support/template_repository.dart` serves it, searched
///   for `example`;
/// - a local `stremio` source is the film of the synthetic add-on that
///   `integration_test/support/synthetic_extensions.dart` serves.
///
/// Neither needs another field, and both play the scenario server's
/// `hls/master.m3u8` (`smoke_links.dart`). A link or a CloudStream source is
/// never local: CloudStream's test plugin plays nothing (Ruling 2J-20), so
/// its play is the core loop's device case.
const String smokeLocal = 'local';

/// SkyStream's template's package, as `assets/plugins/plugin.json` names it,
/// and what a local `skystream` source searches it for: both of its results
/// hold the word. The smoke's tests hold the package to the bundle's.
const String _templatePlugin = 'dev.akash.stars.template';
const String _templateQuery = 'example';

/// How a smoke source reaches its links.
enum SmokeKind {
  /// A public test stream built into the suite.
  public,

  /// A link as it is, with its headers.
  link,

  /// A CloudStream extension, installed from its repository and searched.
  cloudstream,

  /// A SkyStream plugin, installed from its repository and searched:
  /// SkyStream's template for a [smokeLocal] repository.
  skystream,

  /// A Stremio add-on, installed from its manifest and asked for a title:
  /// the synthetic add-on's film for a [smokeLocal] manifest.
  stremio,
}

/// One smoke source: a link, or a recipe the suite resolves through the app's
/// own provider code.
class SmokeSource {
  const SmokeSource({
    required this.id,
    required this.kind,
    this.url = '',
    this.headers = const {},
    this.live = false,
    this.repository = '',
    this.plugin = '',
    this.query = '',
    this.preferHls = false,
    this.manifest = '',
    this.type = '',
    this.imdb = '',
    this.season,
    this.episode,
  });

  /// What its report line is named after: `smoke-<id>`.
  final String id;
  final SmokeKind kind;

  /// A link's address and the headers it needs.
  final String url;
  final Map<String, String> headers;

  /// A live channel, opened and judged as live.
  final bool live;

  /// A recipe's repository ([smokeLocal] for SkyStream's template), its
  /// plugin (a CloudStream internal name or a SkyStream package name), and
  /// what it is searched for.
  final String repository;
  final String plugin;
  final String query;

  /// Whether the recipe's HLS links are tried first.
  final bool preferHls;

  /// A Stremio add-on's manifest ([smokeLocal] for the synthetic add-on),
  /// and the title it is asked for: its type (`movie` or `series`), its IMDb
  /// id, and a series' episode.
  final String manifest;
  final String type;
  final String imdb;
  final int? season;
  final int? episode;

  /// A link's stream, handed to the player as a source sheet hands one in.
  StreamResult get stream => StreamResult(
    url: url,
    source: 'Smoke $id',
    providerName: 'QoE',
    headers: headers.isEmpty ? null : headers,
  );
}

/// The public streams every smoke run plays (Decision 7; research B 1.3,
/// checked 2026-10-16): Mux's ladder with its audio muxed in, Apple's advanced
/// TS sample with three audio renditions and captions, and Apple's basic 16:9
/// sample with byte-range segments and two audio renditions.
const List<SmokeSource> publicSmokeStreams = [
  SmokeSource(
    id: 'mux',
    kind: SmokeKind.public,
    url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
  ),
  SmokeSource(
    id: 'apple-ts',
    kind: SmokeKind.public,
    url: 'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8',
  ),
  SmokeSource(
    id: 'apple-16x9',
    kind: SmokeKind.public,
    url: 'https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8',
  ),
];

/// An entry of the day's list that can't be used, and why.
typedef SmokeSkip = ({String id, String why});

/// The day's sources in [body], `/_control/smoke`'s answer: a list of
/// entries, or an object holding them under `sources`. An entry that can't be
/// used is skipped with why, as is a second one under an id already taken or
/// one under a public stream's id, and a link or a CloudStream source that
/// says [smokeLocal]. Anything else has no sources.
({List<SmokeSource> sources, List<SmokeSkip> skipped}) parseSmokeSources(
  Object? body,
) {
  final entries = switch (body) {
    final List<Object?> list => list,
    {'sources': final List<Object?> list} => list,
    _ => const <Object?>[],
  };
  final sources = <SmokeSource>[];
  final skipped = <SmokeSkip>[];
  final taken = {for (final s in publicSmokeStreams) s.id};
  for (final (index, entry) in entries.indexed) {
    final fallbackId = '#${index + 1}';
    if (entry is! Map) {
      skipped.add((id: fallbackId, why: 'not an object'));
      continue;
    }
    final id = entry['id'];
    if (id is! String || !_id.hasMatch(id)) {
      skipped.add((
        id: fallbackId,
        why: "no id of letters, digits, '.', '_' or '-' (up to 40)",
      ));
      continue;
    }
    if (publicSmokeStreams.any((s) => s.id == id)) {
      skipped.add((id: id, why: 'id of a built-in stream'));
      continue;
    }
    if (taken.contains(id)) {
      skipped.add((id: id, why: 'id used twice'));
      continue;
    }
    try {
      sources.add(_source(id, entry));
      taken.add(id);
    } on FormatException catch (e) {
      skipped.add((id: id, why: e.message));
    }
  }
  return (sources: sources, skipped: skipped);
}

final RegExp _id = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$');

/// [entry] as a source, or a [FormatException] saying what is wrong. A local
/// source ([smokeLocal]) needs no other field, and takes none but `live` and,
/// for SkyStream, `prefer`.
SmokeSource _source(String id, Map<Object?, Object?> entry) {
  String text(String key) {
    final value = entry[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('no $key');
    }
    return value.trim();
  }

  bool local(String key) => switch (entry[key]) {
    final String value => value.trim() == smokeLocal,
    _ => false,
  };

  String web(String key) {
    final value = entry[key];
    final uri = value is String ? Uri.tryParse(value.trim()) : null;
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw FormatException(
        key == 'url' ? 'no http(s) url' : 'no http(s) $key',
      );
    }
    return (value as String).trim();
  }

  final live = switch (entry['live']) {
    null => false,
    final bool value => value,
    _ => throw const FormatException('live is not true or false'),
  };
  final preferHls = switch (entry['prefer']) {
    null => false,
    'hls' => true,
    _ => throw const FormatException("prefer is not 'hls'"),
  };
  switch (entry['kind']) {
    case 'link':
      if (local('url')) {
        throw const FormatException(
          'no local link: local is a skystream repository or a stremio '
          'manifest',
        );
      }
      final headers = entry['headers'];
      if (headers != null &&
          (headers is! Map ||
              headers.entries.any(
                (h) => h.key is! String || h.value is! String,
              ))) {
        throw const FormatException('headers are not names with text');
      }
      return SmokeSource(
        id: id,
        kind: SmokeKind.link,
        url: web('url'),
        headers: headers == null
            ? const {}
            : Map<String, String>.from(headers as Map),
        live: live,
      );
    case 'cloudstream':
    case 'skystream':
      final cloudStream = entry['kind'] == 'cloudstream';
      if (local('repository')) {
        if (cloudStream) {
          throw const FormatException(
            "no local cloudstream source: CloudStream's test plugin plays "
            'nothing',
          );
        }
        return SmokeSource(
          id: id,
          kind: SmokeKind.skystream,
          repository: smokeLocal,
          plugin: _templatePlugin,
          query: _templateQuery,
          live: live,
          preferHls: preferHls,
        );
      }
      return SmokeSource(
        id: id,
        kind: cloudStream ? SmokeKind.cloudstream : SmokeKind.skystream,
        repository: web('repository'),
        plugin: text('plugin'),
        query: text('query'),
        live: live,
        preferHls: preferHls,
      );
    case 'stremio':
      if (local('manifest')) {
        return SmokeSource(
          id: id,
          kind: SmokeKind.stremio,
          manifest: smokeLocal,
          type: 'movie',
          imdb: SyntheticExtensions.filmId,
          live: live,
        );
      }
      final type = entry['type'];
      if (type != 'movie' && type != 'series') {
        throw const FormatException("type is not 'movie' or 'series'");
      }
      final imdb = entry['imdb'];
      if (imdb is! String || !RegExp(r'^tt\d+$').hasMatch(imdb)) {
        throw const FormatException('no IMDb id (tt…)');
      }
      int? number(String key) {
        final value = entry[key];
        if (value == null) return type == 'series' ? 1 : null;
        if (value is! int || value < 1) {
          throw FormatException('$key is not a number from 1');
        }
        return value;
      }

      return SmokeSource(
        id: id,
        kind: SmokeKind.stremio,
        manifest: web('manifest'),
        type: type as String,
        imdb: imdb,
        season: number('season'),
        episode: number('episode'),
        live: live,
      );
    case final kind:
      throw FormatException("unknown kind '$kind'");
  }
}

/// [url]'s host alone, for the report: never its path, query or headers.
String smokeHost(String url) => Uri.tryParse(url)?.host ?? '';

/// [error]'s first line, for a source's verdict: a magnet named only so, and
/// every other address reduced to its host (a path or a query can carry a
/// token), cut at 200 characters.
String smokeFailure(Object error) {
  final line = '$error'
      .trim()
      .split('\n')
      .first
      .trim()
      .replaceAll(RegExp(r'magnet:\?\S+'), 'magnet')
      .replaceAllMapped(
        RegExp(r'''\b[a-z][a-z0-9+.-]*://[^\s'"<>()]+''', caseSensitive: false),
        (m) => switch (smokeHost(m[0]!)) {
          '' => '<address>',
          final host => host,
        },
      );
  return line.length > 200 ? '${line.substring(0, 200)}…' : line;
}

/// The verdict of a source that ran its whole sequence, from the QoE events
/// of its screen, read after the leave: played, unless the screen ended on
/// its failed frame (`end` with `why: failed`). Then it failed, in the words
/// of the last error logged with no sign: recovery's detection logs its
/// errors with the sign it read and goes on, and so does a media that never
/// reached a native player (the screen mounts a new one); the failed frame's
/// error carries none. Addresses are cut to their hosts.
String smokeVerdict(
  Iterable<({String kind, Map<String, Object?> fields})> events,
) {
  final end = events.where((e) => e.kind == 'end').lastOrNull;
  if (end?.fields['why'] != 'failed') return 'played';
  final last = events
      .where((e) => e.kind == 'error' && e.fields['sign'] == null)
      .lastOrNull;
  return 'failed: ${smokeFailure(last?.fields['detail'] ?? 'the screen gave up')}';
}

/// The QoE events a smoke line lists, from the open on: every reopen, wait,
/// failover and error, with when it came ([t], ms) and what it was in one
/// word or line (its reason, label, sign or detail), addresses cut to their
/// hosts. A failed source's line lists them too, so it can be read.
List<Map<String, Object?>> smokeEvents(
  Iterable<({String kind, int t, Map<String, Object?> fields})> events,
) => [
  for (final e in events)
    if (const {'reopen', 'wait', 'failover', 'error'}.contains(e.kind))
      {
        'kind': e.kind,
        'atMs': e.t,
        'reason': switch (e.fields) {
          {'reason': final Object reason} => '$reason',
          {'label': final Object label} => '$label',
          {'sign': final Object sign} => '$sign',
          {'detail': final Object detail} => smokeFailure(detail),
          _ => null,
        },
      },
];

/// [links] in the order a recipe's source hands them to the player: its HLS
/// links first when [preferHls] (an adaptive master, or an `.m3u8` address),
/// each group in the order it came.
List<StreamResult> smokeOrder(
  List<StreamResult> links, {
  required bool preferHls,
}) {
  if (!preferHls) return links;
  bool hls(StreamResult s) =>
      s.quality == 0 || s.url.toLowerCase().contains('.m3u8');
  return [...links.where(hls), ...links.where((s) => !hls(s))];
}
