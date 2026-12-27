// The core loop's seventh case's own rules on the host (plan 2K, Task 2K-16;
// Rulings 2K-16, 2K-29 (1) and 2K-40 (1):
// integration_test/support/real_title.dart), since no host test runs the core
// loop:
// - its title and plugin are Internet Archive's row's in the compatibility
//   suite (compatPinnedPlugins): the query "His Girl Friday 1940", the pick
//   "His Girl Friday" and InternetArchiveProvider;
// - titleIndexOf gives the first title holding the pick, in any case, a
//   title with no name skipped, and -1 for none;
// - playedThrough holds after a first frame with no error or gaveUp since the
//   last open, and playFailureAfter names the first error or gaveUp after the
//   open the first frame came after, which ends the 10 s early;
// - framedOpenAfter is the open the first frame came after, a new one since
//   the play's; gaveUpAfter ends the wait for that frame on a give-up, never
//   on an error (Ruling 2K-56, M3 and M5);
// - realTitleSkip says why the case is skipped: the empty define, the set's
//   problem, or Internet Archive's fate; null when it is pinned or rebuilt,
//   and then realTitleListed is its entry at the set's address.
//
// The sets are written by the fetch tool's own library (FetchedSet.toJson)
// and served by a loopback TestHttpServer, as compat_set_test.dart serves
// them. The QoE events are the player's own QoeLog's, recorded by hand
// through its calls, as play_opens_test.dart records them. Nothing leaves
// the process, and no row's plugin is anyone's but by its name.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/features/player/domain/qoe_log.dart'
    show QoeEvent, QoeEventKind, QoeLog;

import '../../integration_test/compat/compat_set.dart'
    show CompatSet, compatPinnedPlugins;
import '../../integration_test/support/real_title.dart';
import '../../tool/compat/src/compat_fetch.dart'
    show FetchState, FetchedRow, FetchedSet, cloudStreamSystem, fetchedFileName;

/// When the sets here were fetched.
final _fetchedAt = DateTime.utc(2026, 11, 22, 12);

/// A CloudStream row as the fetch writes one in [state]: its file kept, with
/// its size and hash, only when pinned or rebuilt; the listing's [version],
/// which is none for a plugin gone from it; and the fetch's own reason.
FetchedRow _plugin(String name, FetchState state, {int version = 1}) {
  final kept = state == FetchState.pinned || state == FetchState.rebuilt;
  return FetchedRow(
    system: cloudStreamSystem,
    name: name,
    state: state,
    version: state == FetchState.missing ? null : version,
    file: kept ? '$name.cs3' : null,
    size: kept ? 1024 : null,
    hash: kept ? 'ab' * 32 : null,
    reason: switch (state) {
      FetchState.pinned => null,
      FetchState.rebuilt => 'rebuilt at the same version',
      FetchState.movedOn => 'moved on: re-pin',
      FetchState.missing => 'gone from the listing',
      FetchState.failed => 'could not reach host.invalid (SocketException)',
    },
  );
}

/// [rows] as a fetched set's `fetched.json`, as the fetch tool writes it,
/// served under [folder] by a loopback server closed after the test: the
/// set's address, the server's then [folder].
Future<String> _served(List<FetchedRow> rows, {String folder = ''}) async {
  final server = await TestHttpServer.start();
  addTearDown(server.close);
  server.route('$folder/$fetchedFileName', (request) async {
    request.response.headers.contentType = ContentType.json;
    request.response.write(FetchedSet(_fetchedAt, rows).toJson());
    await request.response.close();
  });
  return 'http://${server.base.host}:${server.base.port}$folder';
}

/// The set at [base], once it is checked to be read.
Future<CompatSet> _read(String base) async {
  final set = await CompatSet.read(base);
  expect(set, isNotNull, reason: 'an address was given');
  expect(set!.problem, isNull, reason: 'the set was read');
  return set;
}

/// A log whose clock stands still: no case here reads a time. Once made, it
/// is the newest, as each player screen's log is.
QoeLog _log() => QoeLog(nowMs: () => 0);

/// Records in [log] the open of the title's source [index], as the player
/// records one: the first, a failover to another source, or a reopen of the
/// same one.
void _open(QoeLog log, {int index = 0, String reason = 'first'}) => log.open(
  sourceIndex: index,
  kind: 'file',
  url: 'http://127.0.0.1:8766/film-$index.mp4',
  startAtMs: 0,
  reason: reason,
);

/// The last open in [log].
QoeEvent _lastOpen(QoeLog log) =>
    log.events.lastWhere((event) => event.kind == QoeEventKind.open);

void main() {
  // Each log made here becomes the newest: the one before is put back.
  QoeLog? newest;
  setUp(() => newest = QoeLog.latest);
  tearDown(() => QoeLog.latest = newest);

  test("the real title's query, pick and plugin are Internet Archive's row's "
      'in the compatibility suite', () {
    // "His Girl Friday" alone finds an unrelated show first; with the year it
    // lists the film (Ruling 2K-40 (1)).
    expect(realTitleQuery, 'His Girl Friday 1940');
    expect(realTitlePick, 'His Girl Friday');
    expect(realTitlePlugin, 'InternetArchiveProvider');
    final row = compatPinnedPlugins.singleWhere(
      (plugin) => plugin.internalName == realTitlePlugin,
    );
    expect((row.query, row.pick), (realTitleQuery, realTitlePick));
  });

  test('titleIndexOf takes the first title holding the name, ignoring case, '
      'and -1 for none', () {
    // Internet Archive's answer to the query, as the suite's run saw it: an
    // unrelated title first, then the film, twice (Ruling 2K-40 (1)).
    expect(
      titleIndexOf([
        'Friday Night Fights',
        'His Girl Friday (1940)',
        'His Girl Friday',
      ], realTitlePick),
      1,
    );
    expect(titleIndexOf(['HIS GIRL FRIDAY'], realTitlePick), 0, reason: 'case');
    expect(
      titleIndexOf(['A restored his girl FRIDAY, 1940'], realTitlePick),
      0,
      reason: 'held anywhere in the name',
    );
    expect(
      titleIndexOf(
        ['Girl Friday', 'His Girl', 'His  Girl Friday'],
        'his girl '
        'friday',
      ),
      -1,
    );
    expect(titleIndexOf(const [], realTitlePick), -1);
    // A title with no name, or one of spaces alone, is skipped, as the
    // suite's pick skips one (titleToOpen): an empty name, which every name
    // holds, gives the first title with one.
    expect(titleIndexOf(['', '  ', 'His Girl Friday'], realTitlePick), 2);
    expect(titleIndexOf(['', ' ', 'A Film', 'Another'], ''), 2);
    expect(titleIndexOf(['', ' '], ''), -1);
  });

  test('playedThrough holds after a first frame with no error or gaveUp since '
      'the last open; not before a first frame, not after an error or a '
      'gaveUp, not with no open, and only the events after the last open '
      'count', () {
    final played = _log();
    _open(played);
    played
      ..buffer(const {'cachingMs': 1000})
      ..engine();
    expect(playedThrough(played.events), isFalse, reason: 'no first frame');
    played.firstFrame();
    expect(playedThrough(played.events), isTrue);
    // A stall that ends and a track change end nothing.
    played
      ..stall(4000)
      ..stallEnd()
      ..track(kind: 'audio', id: 1);
    expect(playedThrough(played.events), isTrue);
    played.error('the stream broke', sign: 'stalled');
    expect(playedThrough(played.events), isFalse, reason: 'an error after');

    final gaveUp = _log();
    _open(gaveUp);
    gaveUp
      ..firstFrame()
      ..gaveUp(cause: 'noSourceLeft');
    expect(playedThrough(gaveUp.events), isFalse, reason: 'a gaveUp after');

    // An error before the first frame, on the same open, counts too.
    final erred = _log();
    _open(erred);
    erred
      ..error('the engine failed')
      ..firstFrame();
    expect(playedThrough(erred.events), isFalse, reason: 'an error first');

    expect(playedThrough(const []), isFalse, reason: 'no open');
    final unopened = _log()
      ..buffer(const {'cachingMs': 1000})
      ..engine()
      ..firstFrame();
    expect(playedThrough(unopened.events), isFalse, reason: 'no open');

    // A source that failed, then the next one: its error came before the
    // last open, which plays once its own first frame comes.
    final failover = _log();
    _open(failover);
    failover.error('the first source failed', sign: 'engineError');
    _open(failover, index: 1, reason: 'error');
    expect(playedThrough(failover.events), isFalse, reason: 'not yet framed');
    failover.firstFrame();
    expect(playedThrough(failover.events), isTrue, reason: 'framed after');
    // A source that played, then a reopen of it with no first frame yet.
    final reopened = _log();
    _open(reopened);
    reopened.firstFrame();
    _open(reopened, reason: 'stall');
    expect(playedThrough(reopened.events), isFalse, reason: 'the reopen');
  });

  test('playFailureAfter is the first error or gaveUp after the given open, '
      'across the opens after it; null with neither, and with that open not '
      'there', () {
    final log = _log();
    _open(log);
    log.error('before the open the case watches');
    _open(log, index: 1, reason: 'error');
    final watched = _lastOpen(log);
    log.firstFrame();
    expect(playFailureAfter(log.events, watched), isNull, reason: 'none');
    log
      ..stall(4000)
      ..stallEnd();
    expect(playFailureAfter(log.events, watched), isNull, reason: 'a stall');
    // An error, a failover to the next source, which plays, then a gaveUp:
    // after the watched open, the error, which came before the last open;
    // after the last open, the gaveUp.
    log.error('the source broke', sign: 'stalled');
    _open(log, index: 2, reason: 'error');
    log
      ..firstFrame()
      ..gaveUp(cause: 'sessionCap');
    final first = playFailureAfter(log.events, watched);
    expect(first?.kind, QoeEventKind.error);
    expect(first?.fields['sign'], 'stalled');
    expect(
      playFailureAfter(log.events, _lastOpen(log))?.kind,
      QoeEventKind.gaveUp,
    );
    // A reopen of the watched source, with no error before it, then a
    // gaveUp: the open between them hides nothing.
    final reopened = _log();
    _open(reopened);
    final played = _lastOpen(reopened);
    reopened.firstFrame();
    _open(reopened, reason: 'stall');
    reopened.gaveUp(cause: 'noSourceLeft');
    final gaveUp = playFailureAfter(reopened.events, played);
    expect(gaveUp?.kind, QoeEventKind.gaveUp);
    expect(gaveUp?.fields['cause'], 'noSourceLeft');
    // An open the events lack: another screen's.
    final other = _log();
    _open(other);
    expect(playFailureAfter(log.events, _lastOpen(other)), isNull);
  });

  test('framedOpenAfter is the last open once a first frame follows it, when '
      'it is another than the open kept before the play; null with no open, '
      'for the kept open, and for a new open not framed yet', () {
    expect(framedOpenAfter(const [], null), isNull, reason: 'no open');
    final unopened = _log()
      ..engine()
      ..firstFrame();
    expect(framedOpenAfter(unopened.events, null), isNull, reason: 'no open');

    // The last case's screen, still the newest as Play is pressed: its last
    // open, framed, is the one kept before the play.
    final last = _log();
    _open(last);
    last.firstFrame();
    final kept = _lastOpen(last);
    expect(framedOpenAfter(last.events, kept), isNull, reason: 'the kept open');

    // The title's screen: its open, not framed yet, then framed.
    final title = _log();
    _open(title);
    final opened = _lastOpen(title);
    title.engine();
    expect(framedOpenAfter(title.events, kept), isNull, reason: 'no frame yet');
    title.firstFrame();
    expect(framedOpenAfter(title.events, kept), same(opened), reason: 'framed');
    expect(framedOpenAfter(title.events, null), same(opened), reason: 'none');

    // A failover before the first frame: the next source's open is framed.
    final failover = _log();
    _open(failover);
    failover.error('the first source failed', sign: 'engineError');
    _open(failover, index: 1, reason: 'failover');
    expect(framedOpenAfter(failover.events, kept), isNull, reason: 'neither');
    failover.firstFrame();
    expect(framedOpenAfter(failover.events, kept), same(_lastOpen(failover)));
  });

  test('gaveUpAfter is a gaveUp after the last open, when that open is another '
      'than the one kept before the play; never an error, which a failover '
      'may still recover', () {
    expect(gaveUpAfter(const [], null), isNull, reason: 'no open');

    // The last case's screen: its sources failed and it gave up, then Retry
    // opened again, the open kept before the play; and one given up on after.
    final last = _log();
    _open(last);
    last
      ..error('the WAV failed')
      ..gaveUp(cause: 'noSourceLeft');
    _open(last, reason: 'retry');
    final kept = _lastOpen(last);
    expect(gaveUpAfter(last.events, kept), isNull, reason: 'before the kept');
    last.gaveUp(cause: 'sessionCap');
    expect(gaveUpAfter(last.events, kept), isNull, reason: 'the kept open');

    // The title's screen: an error, a failover, an error, then the give-up.
    final title = _log();
    _open(title);
    title.error('the first source failed', sign: 'engineError');
    expect(gaveUpAfter(title.events, kept), isNull, reason: 'an error');
    _open(title, index: 1, reason: 'failover');
    title.error('the next source failed', sign: 'engineError');
    expect(gaveUpAfter(title.events, kept), isNull, reason: 'an error');
    title.gaveUp(cause: 'noSourceLeft');
    final gaveUp = gaveUpAfter(title.events, kept);
    expect(gaveUp?.kind, QoeEventKind.gaveUp);
    expect(gaveUp?.fields['cause'], 'noSourceLeft');
    expect(gaveUpAfter(title.events, null), same(gaveUp), reason: 'none kept');

    // A give-up before the last open, as Retry's open follows one, is not
    // after it.
    final retried = _log();
    _open(retried);
    retried.gaveUp(cause: 'noSourceLeft');
    _open(retried, reason: 'retry');
    expect(gaveUpAfter(retried.events, kept), isNull, reason: 'before it');
  });

  test("realTitleSkip names the empty define, the unreadable set, and "
      "Internet Archive's fate: moved on, gone, or not fetched; null when it "
      'is pinned or rebuilt', () async {
    expect(realTitleSkip(null), 'COMPAT_SET is empty');
    expect(realTitleSkip(await CompatSet.read('')), 'COMPAT_SET is empty');

    // A set that can't be read: its problem, a fixed phrase, no address.
    final site = await _served(const []);
    for (final (base, problem) in [
      ('$site/none', 'fetched.json answered HTTP 404'),
      ('compat', 'not an http(s) address'),
    ]) {
      expect(realTitleSkip(await CompatSet.read(base)), problem, reason: base);
    }

    // Internet Archive's fate in a set that was read, by its reason, beside a
    // plugin that runs.
    for (final (state, why) in [
      (FetchState.movedOn, 'moved on: re-pin'),
      (FetchState.missing, 'gone from the listing: re-pin'),
      (FetchState.failed, 'not fetched'),
    ]) {
      final set = await _read(
        await _served([
          _plugin('OtherProvider', FetchState.pinned),
          _plugin(realTitlePlugin, state, version: 2),
        ]),
      );
      expect(realTitleSkip(set), why, reason: state.name);
    }
    final lacking = await _read(
      await _served([_plugin('OtherProvider', FetchState.pinned)]),
    );
    expect(realTitleSkip(lacking), 'not fetched', reason: 'a set lacking it');

    for (final state in [FetchState.pinned, FetchState.rebuilt]) {
      final set = await _read(await _served([_plugin(realTitlePlugin, state)]));
      expect(realTitleSkip(set), isNull, reason: state.name);
    }
  });

  test(
    "realTitleListed is Internet Archive's entry at the set's address",
    () async {
      // Served under a folder, as a VM round serves the set under compat/.
      final base = await _served([
        _plugin('OtherProvider', FetchState.pinned, version: 9),
        _plugin(realTitlePlugin, FetchState.pinned, version: 3),
      ], folder: '/compat');
      final listed = realTitleListed(await _read(base));
      expect(
        (listed.internalName, listed.version, listed.url, listed.name),
        (realTitlePlugin, 3, '$base/$realTitlePlugin.cs3', null),
      );

      final rebuilt = realTitleListed(
        await _read(
          await _served([
            _plugin(realTitlePlugin, FetchState.rebuilt, version: 4),
          ]),
        ),
      );
      expect((rebuilt.internalName, rebuilt.version), (realTitlePlugin, 4));

      // A set whose listing lacks it, which realTitleSkip rules out first.
      final movedOn = await _read(
        await _served([
          _plugin(realTitlePlugin, FetchState.movedOn, version: 5),
        ]),
      );
      expect(() => realTitleListed(movedOn), throwsStateError);
    },
  );
}
