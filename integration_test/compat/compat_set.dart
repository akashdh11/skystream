/// The device suite's rules (plan 2K, Task 2K-8 and its fix round; Rulings
/// 2K-4, 2K-5, 2K-30 (M8), 2K-40 and 2K-41), each pinned by a host test, so
/// the entry (`compat_test.dart`), which no host test runs, holds none of
/// its own:
/// - its gate ([compatTests], [compatSkip]);
/// - the pinned rows it runs ([compatPinnedPlugins], [compatTemplatePin]);
/// - the fetched set as it reads it: `COMPAT_SET`'s `fetched.json`, in the
///   shape `tool/compat/src/compat_fetch.dart` writes, read with that tool's
///   own reader ([FetchedSet.parse]);
/// - what it rules for each network row before the row runs ([skipBefore],
///   [ruledRow]);
/// - what a failed row's case says ([rowFailure]).
///
/// - **No fetched set:** `COMPAT_SET` empty ([CompatSet.read] gives null), or
///   its `fetched.json` unreadable ([CompatSet.problem]). The pinned rows are
///   skipped "no fetched set".
/// - **A pinned row by its fetched state** ([CompatSet.fateOf]):
///   - `pinned` runs;
///   - `rebuilt` runs, noted "rebuilt at the same version"
///     ([CompatSet.noteOf]);
///   - `movedOn` fails "moved on: re-pin";
///   - `missing` fails "gone from the listing: re-pin";
///   - `failed`, or a row the set lacks or names no kept file for, is skipped
///     "not fetched".
/// - **No network:** a network row the set lets run, pinned or built-in, is
///   skipped "no network" when the suite's probe failed ([skipBefore]).
/// - A row so ruled never runs, and every check it has reads its reason
///   ([ruledRow]).
///
/// The suite serves the set from the address it is given at run time, so
/// nothing of the set is in the repository: its CloudStream listing names
/// each kept plugin at `<base>/<file>` ([CompatSet.cloudStream]), and its
/// Nuvio manifest names the template's copy there ([CompatSet.nuvioTemplate]).
library;

import 'dart:convert';
import 'dart:io';

import '../../tool/compat/src/compat_fetch.dart'
    show
        FetchState,
        FetchedRow,
        FetchedSet,
        cloudStreamSystem,
        fetchedFileName,
        nuvioSystem;

import 'package:sky_core/sky_core.dart' show ExtensionSystem;

import '../support/synthetic_set.dart' show CloudStreamListed;
import 'compat_row.dart';

/// The define the device suite runs under: `--dart-define=COMPAT_E2E=true`
/// (Ruling 2K-4).
const String compatDefine = 'COMPAT_E2E';

/// Whether the device suite runs: [compatDefine] given true. Without it,
/// every case skips ([compatSkip]) and nothing is set up
/// (`CompatRig.openUnderGate`), so CI's smoke builds, starts and skips the
/// suite.
const bool compatTests = bool.fromEnvironment(compatDefine);

/// Why each of the device suite's cases skips without [compatDefine]; null
/// under it.
const String? compatSkip = compatTests
    ? null
    : 'the compatibility suite runs with --dart-define=$compatDefine=true';

/// A pinned CloudStream plugin's row: its internal name, as the pins and the
/// set name it; the query its search asks; the title it picks, when it picks
/// one ([pick], Ruling 2K-40); and whether its sources must give a link.
typedef CompatPinnedPlugin = ({
  String internalName,
  String query,
  String? pick,
  bool linksExpected,
});

/// The pinned CloudStream plugins the device suite runs, in Ruling 2K-4's
/// order, each with its query (Ruling 2K-4; a query that finds nothing may
/// change at a run). `tool/compat/pins.yaml` names the same five, which a
/// host test checks.
/// - Internet Archive searches "His Girl Friday 1940" and picks "His Girl
///   Friday": its first result for the title alone is an unrelated show
///   (Ruling 2K-40).
/// - Twitch's sources may give no link: a live channel may be offline. Its
///   check passes on a call that ends without a failure (Ruling 2K-40).
const compatPinnedPlugins = <CompatPinnedPlugin>[
  (
    internalName: 'InternetArchiveProvider',
    query: 'His Girl Friday 1940',
    pick: 'His Girl Friday',
    linksExpected: true,
  ),
  (
    internalName: 'DailymotionProvider',
    query: 'nasa',
    pick: null,
    linksExpected: true,
  ),
  (
    internalName: 'InvidiousProvider',
    query: 'nasa',
    pick: null,
    linksExpected: true,
  ),
  (
    internalName: 'TwitchProvider',
    query: 'music',
    pick: null,
    linksExpected: false,
  ),
  (
    internalName: 'YoutubeProvider',
    query: 'nasa',
    pick: null,
    linksExpected: true,
  ),
];

/// The Nuvio template's name in the set: its pinned path, as
/// `tool/compat/pins.yaml` gives it, which a host test checks.
const compatTemplatePin = 'providers/_template.js';

/// A network row, as the suite rules it before it runs (Ruling 2K-30, M8):
/// [run]'s row when [skipBefore] lets it run; else a row of [system]'s
/// [name] with [checks], none of them run, every check taking the result
/// skipBefore gives: a skip ([CompatRow.skipAll]), or a failure
/// ([CompatRow.failAll]), so a moved-on pin fails every check. A pinned row
/// ([pinned], its name in the set) carries the set's note, run or not
/// ([CompatSet.noteOf]).
///
/// [run] is called only for a row that runs: a moved-on plugin's driver
/// never runs. [system], [name] and [checks] are those of the row [run]
/// gives, so a row ruled before it runs reads as its driver's would.
Future<CompatRow> ruledRow(
  CompatSet? set, {
  required ExtensionSystem system,
  required String name,
  required Set<CompatCheck> checks,
  String? pinned,
  required bool networkUp,
  required Future<CompatRow> Function() run,
}) async {
  final before = skipBefore(set, pinned: pinned, networkUp: networkUp);
  final row = before == null
      ? await run()
      : _taking(CompatRow(system, name, checks: checks), before);
  final note = pinned == null ? null : set?.noteOf(pinned);
  if (note != null) row.note = note;
  return row;
}

/// [row], none of its checks run, every check taking [fate]: a skip or a
/// failure the suite rules before the row runs ([skipBefore]).
CompatRow _taking(CompatRow row, CompatResult fate) {
  switch (fate) {
    case CompatSkipped(:final reason):
      row.skipAll(reason);
    case CompatFailed(:final reason):
      row.failAll(reason);
    case CompatPassed() || CompatNotApplicable():
      throw ArgumentError.value(fate, 'fate', 'is no skip and no failure');
  }
  return row;
}

/// What a failed row's case says (Ruling 2K-41, m2): the row's id and the
/// first check that failed, `<system>:<name> failed at <check>`, short, and
/// never its `COMPAT` line, which the case prints once. Null for a row that
/// passed or was skipped, whose case passes.
String? rowFailure(CompatRow row) {
  if (row.outcome != CompatOutcome.failed) return null;
  final failed = row.results.entries
      .firstWhere((entry) => entry.value is CompatFailed)
      .key;
  return '${row.system.name}:${row.name} failed at ${failed.name}';
}

// What a pinned row takes before it runs: Ruling 2K-4's fixed phrases.
const _noSet = 'no fetched set';
const _notFetched = 'not fetched';
const _movedOn = 'moved on: re-pin';
const _gone = 'gone from the listing: re-pin';
const _rebuilt = 'rebuilt at the same version';
const _noNetwork = 'no network';

/// How long reading `fetched.json` may take, connecting included.
const _readBound = Duration(seconds: 30);

/// The fetched set as the suite reads it: COMPAT_SET's fetched.json, the
/// shape tool/compat/src/compat_fetch.dart writes.
final class CompatSet {
  CompatSet._(this._base, this._rows, this.problem);

  /// A set that could not be read, for [problem].
  CompatSet._unread(String problem) : this._('', const [], problem);

  /// Null when [base] is empty; a CompatSet whose [problem] is set when it
  /// cannot be read.
  ///
  /// [base] is the set's folder as served, an http(s) address
  /// (`http://127.0.0.1:PORT2`, `http://10.211.55.2:PORT/compat`), with or
  /// without a slash after it. Its `fetched.json` is read with dart:io's own
  /// client, within 30 s.
  static Future<CompatSet?> read(String base) async {
    if (base.isEmpty) return null;
    final folder = base.replaceFirst(RegExp(r'/+$'), '');
    final address = Uri.tryParse('$folder/$fetchedFileName');
    if (address == null ||
        !(address.isScheme('http') || address.isScheme('https')) ||
        address.host.isEmpty) {
      return CompatSet._unread('not an http(s) address');
    }
    final client = HttpClient()..connectionTimeout = _readBound;
    try {
      final (status, text) = await _get(client, address).timeout(_readBound);
      if (status != HttpStatus.ok) {
        return CompatSet._unread('$fetchedFileName answered HTTP $status');
      }
      return CompatSet._(folder, FetchedSet.parse(text).rows, null);
    } on FormatException {
      return CompatSet._unread('$fetchedFileName is not a fetched set');
    } on Exception catch (error) {
      // The type alone: an error's message can hold an address.
      return CompatSet._unread(
        '$fetchedFileName could not be read (${error.runtimeType})',
      );
    } finally {
      client.close(force: true);
    }
  }

  /// The set's folder, as given, with no slash after it.
  final String _base;

  /// The set's rows, in its order.
  final List<FetchedRow> _rows;

  /// Why the set could not be read: a fixed phrase, with an answer's status
  /// or an error's type, never an address or an error's message. Null for a
  /// set that was read. A set with a problem is no fetched set: its pinned
  /// rows are skipped "no fetched set", and it lists nothing.
  final String? problem;

  /// A pinned row's fate: null to run it, else the result its every check
  /// takes.
  ///
  /// [name] is the row's name in the set: a CloudStream plugin's internal
  /// name, or the Nuvio template's path. A pinned or rebuilt row runs; a
  /// moved-on one fails "moved on: re-pin" and a missing one "gone from the
  /// listing: re-pin"; a failed one, one with no kept file to run, and one
  /// the set lacks are skipped "not fetched". Every row of a set with a
  /// [problem] is skipped "no fetched set".
  CompatResult? fateOf(String name) {
    if (problem != null) return const CompatSkipped(_noSet);
    final row = _rowNamed(name);
    if (row != null && _runs(row)) return null;
    return switch (row?.state) {
      FetchState.movedOn => const CompatFailed(_movedOn),
      FetchState.missing => const CompatFailed(_gone),
      _ => const CompatSkipped(_notFetched),
    };
  }

  /// What a pinned row's line notes, when anything: "rebuilt at the same
  /// version" for a rebuilt row, whose file matches the listing's own hash at
  /// the pinned version (Review Focus 1).
  String? noteOf(String name) =>
      problem == null && _rowNamed(name)?.state == FetchState.rebuilt
      ? _rebuilt
      : null;

  /// The CloudStream plugins the suite's listing names: the pinned and
  /// rebuilt rows alone, in the set's order, each at its version, its `url`
  /// `<base>/<file>`.
  List<CloudStreamListed> get cloudStream => List.unmodifiable([
    for (final row in _rows)
      if (row.system == cloudStreamSystem && _runs(row))
        CloudStreamListed(
          internalName: row.name,
          version: row.version!,
          url: _at(row.file!),
        ),
  ]);

  /// Where the Nuvio template's copy is, `<base>/<file>`, when the set holds
  /// a pinned or rebuilt one; else null.
  String? get nuvioTemplate {
    for (final row in _rows) {
      if (row.system == nuvioSystem && _runs(row)) return _at(row.file!);
    }
    return null;
  }

  /// The first row named [name], or null.
  FetchedRow? _rowNamed(String name) {
    for (final row in _rows) {
      if (row.name == name) return row;
    }
    return null;
  }

  /// Whether [row] can run: pinned or rebuilt, with its file kept, and, for a
  /// CloudStream plugin, the version its listing offers it at.
  static bool _runs(FetchedRow row) =>
      (row.state == FetchState.pinned || row.state == FetchState.rebuilt) &&
      row.file != null &&
      (row.system != cloudStreamSystem || row.version != null);

  /// [file]'s address in the set's folder.
  String _at(String file) => '$_base/${Uri.encodeComponent(file)}';

  /// The status of a GET of [address], and its body, as text, when 200.
  static Future<(int, String)> _get(HttpClient client, Uri address) async {
    final response = await (await client.getUrl(address)).close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      return (response.statusCode, '');
    }
    return (response.statusCode, await utf8.decodeStream(response));
  }
}

/// What a network row takes before it runs (Ruling 2K-30, M8): a pinned row
/// ([pinned], its name) reads the set first, "no fetched set" without one,
/// else its fate; then any row reads "no network" when [networkUp] is false.
/// Null runs it.
///
/// So a pinned row with no set, or one the set fails or skips, reads that
/// whatever the network: only a row the set lets run is skipped "no network".
/// A built-in ([pinned] null) reads the network alone.
CompatResult? skipBefore(
  CompatSet? set, {
  String? pinned,
  required bool networkUp,
}) {
  if (pinned != null) {
    if (set == null) return const CompatSkipped(_noSet);
    final fate = set.fateOf(pinned);
    if (fate != null) return fate;
  }
  if (!networkUp) return const CompatSkipped(_noNetwork);
  return null;
}
