/// The bot checks a search's providers met (plan 3G, Ruling 3G-8; R3-72;
/// plan 3I, decisions 12 to 14): [SearchChecks], which follows them for one
/// query, and [SearchCheck], a row a site.
///
/// A page that searches owns one a query: Search's holder (`SearchResults`),
/// and the title page's "Available Sources" (plan 4D). It knows no page, no
/// provider of the app's and no words; the box that shows it is
/// `lib/common/widgets/site_checks_box.dart`.
///
/// A row holds a host, never an address: [HostCheck.host], which the host
/// checks give as a host already (Ruling 3D-13). Its text holds that host,
/// any address in it cut to its host, its state and a count (Ruling 3G-22).
library;

import 'dart:async' show Completer, StreamSubscription, unawaited;

import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:sky_core/sky_core.dart' show redactAddresses;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, HostChecks, checkSourceOfProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// One site's row: the host whose bot check a query's providers met, where
/// that check stands, and whom it names.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its
/// [sectionIds] as a set. Its [toString] holds its host, any address in it
/// cut to its host, its state and how many sections it names.
@immutable
final class SearchCheck {
  const SearchCheck({
    required this.host,
    required this.state,
    this.elsewhere,
    this.movedFrom,
    this.silenced = false,
    this.sectionIds = const {},
    this.nameless = false,
    this.searchingAgain = false,
    this.canUpdate = false,
  });

  /// The host checked, [HostCheck.host]: a host, never an address.
  final String host;

  /// Where its check stands: the host check's own state, and
  /// [HostCheckState.opening] from the press on while a person's Verify
  /// runs.
  final HostCheckState state;

  /// The host the browser was sent to, while [state] is
  /// [HostCheckState.sentElsewhere]; else null.
  final String? elsewhere;

  /// The site [host] moved from, or null.
  final String? movedFrom;

  /// Whether the person asked not to have this check opened by itself
  /// ([HostCheck.silenced]).
  final bool silenced;

  /// The sections it names, by their keys: those whose own requests met the
  /// check.
  final Set<String> sectionIds;

  /// Whether a CloudStream extension its engine couldn't name met it: one
  /// more than [sectionIds], and none of them.
  final bool nameless;

  /// Whether the host cleared and a section that met its check searches.
  final bool searchingAgain;

  /// Whether the device's browser, too old for the check, can be updated
  /// ([HostCheck.canUpdate]): the row's button is then Update.
  final bool canUpdate;

  /// Whether a person can clear it: Verify.
  bool get wantsPerson => state.wantsPerson;

  /// Whether it is still under way: tried by itself, or by a person.
  bool get pending => state.pending;

  @override
  bool operator ==(Object other) =>
      other is SearchCheck &&
      other.host == host &&
      other.state == state &&
      other.elsewhere == elsewhere &&
      other.movedFrom == movedFrom &&
      other.silenced == silenced &&
      setEquals(other.sectionIds, sectionIds) &&
      other.nameless == nameless &&
      other.searchingAgain == searchingAgain &&
      other.canUpdate == canUpdate;

  @override
  int get hashCode => Object.hash(
    host,
    state,
    elsewhere,
    movedFrom,
    silenced,
    Object.hashAllUnordered(sectionIds),
    nameless,
    searchingAgain,
    canUpdate,
  );

  @override
  String toString() =>
      'SearchCheck(${redactAddresses(host)}, ${state.name}, '
      'sections: ${sectionIds.length})';
}

/// The sections whose site's check is under way, by [rows]
/// ([SearchCheck.pending]): one of them that ended without titles may still
/// bring some, so to the eye it still searches. A nameless check marks none.
Set<String> searchSectionsUnderCheck(Iterable<SearchCheck> rows) => {
  for (final row in rows)
    if (row.pending) ...row.sectionIds,
};

/// The sections whose chip says "site check", by [rows], unless they hold
/// titles: those of [searchSectionsUnderCheck], and those whose site needs
/// the person ([SearchCheck.wantsPerson]).
Set<String> searchSectionsAtCheck(Iterable<SearchCheck> rows) => {
  for (final row in rows)
    if (row.pending || row.wantsPerson) ...row.sectionIds,
};

/// One query's bot checks, followed: which sites its providers' requests met
/// a check of since it was submitted, where each stands, a person's Verify,
/// and the sections asked again once a site cleared.
///
/// **Whose checks.** Every check met since the submit by a provider that was
/// asked, whether it still searches or how it ended: a provider behind a
/// check often just fails, or finds nothing. The page gives its sections
/// that were asked, in its scope (`SearchFanOut.askedSections`), and says
/// when they change ([sectionsChanged]). With no check met it holds an empty
/// list, tells nobody, and runs no timer.
///
/// **Its rows** ([rows]), one a host, of the host's latest check:
/// - a host keeps its row until the query ends, a cleared one too, so
///   nothing under the box moves as a site clears. A row goes only while no
///   section in the scope met its check;
/// - in the order the hosts were first met. As the rows are [open]ed, those
///   that need the person come first; while they are open none changes its
///   place, and a new one joins at the end.
///
/// **Its life.** [follow] listens to the host checks' changes, then reads
/// them once (Ruling 3D-32), and reads them again at each change, and once a
/// section with a source not read yet is asked. [leave] ends the listen as
/// the page is left: the rows stay as last read, and [follow] takes it up
/// again. [end] is for good: a new query makes a new one.
///
/// **Verify** ([verify], [verifyAll]) shows a site's check to a person. One
/// that runs is its site's, not its query's: handed from one query's to the
/// next (`after`), it goes on, its host's row there says so, a second press
/// joins it, and its answer goes to the query that stands then. A site's page
/// takes a while to come, and opens over whatever page the person is on: none
/// opens once they have left this one, which nobody [follow]s then.
///
/// **Asked again.** Once a host cleared, by itself or by a person, here or
/// elsewhere, each section that met its check and ended failed, empty or cut
/// short is asked again, once a clear; a check filed under every CloudStream
/// extension counts for each of them. A section that ends only after the
/// clear is asked again as well, since its first request may have failed on
/// the check. By itself a section is asked again twice a query at most, as a
/// site can ask again and again; from a person's Verify that cleared a site
/// of its, that counts anew. Nothing is asked again while the page is away,
/// but for a Verify's answer; nor for a clear from before the submit, as the
/// query's own requests came after it.
final class SearchChecks {
  /// Follows, from [follow] on, the [checks] met at [since] or after, the
  /// query's submit: a time taken before its first request, which may meet a
  /// check at once.
  ///
  /// [sections] gives the query's sections that were asked, in its scope, one
  /// a provider; [askAgain] runs one of them again by its key, an empty one
  /// too, and says whether it runs; [onChange] is told each time [rows] or
  /// [open] changed. [after] is the page's last query's, [end]ed.
  SearchChecks({
    required HostChecks checks,
    required DateTime since,
    required Iterable<SearchSection> Function() sections,
    required bool Function(String sectionId) askAgain,
    required void Function() onChange,
    SearchChecks? after,
  }) : _checks = checks,
       _since = since,
       _sections = sections,
       _askAgain = askAgain,
       _onChange = onChange,
       _verifies = after?._verifies ?? _Verifies() {
    _verifies.query = this;
  }

  /// How often a section is asked again by itself.
  static const _mostOwnAsks = 2;

  final HostChecks _checks;
  final DateTime _since;
  final Iterable<SearchSection> Function() _sections;
  final bool Function(String sectionId) _askAgain;
  final void Function() _onChange;
  final _Verifies _verifies;

  /// Each host's latest check as last read, in the order the query first met
  /// the hosts. One that only sections out of the scope met has no row.
  final _met = <String, HostCheck>{};

  /// The sources [_met] was last read for.
  Set<String> _sourcesRead = const {};

  /// Each section's check source, by its key: made once.
  final _sources = <String, String>{};

  /// The clears each section was asked again after: once a clear.
  final _askedAfter = <(String sectionId, _Clear)>{};

  /// How often each section was asked again by itself, since the last clear
  /// of a site of its that a person brought.
  final _ownAsks = <String, int>{};

  /// The clears a person's Verify brought.
  final _byPerson = <_Clear>{};

  StreamSubscription<void>? _changes;

  /// The hosts in the places they keep while the rows are open: null while
  /// they are closed.
  List<String>? _places;

  List<SearchCheck> _rows = const [];

  /// Whether a pass runs: what it asks again changes the sections meanwhile,
  /// which that same pass takes up at its end.
  bool _passing = false;

  bool _ended = false;

  /// The rows, a site each, in the order they are shown.
  List<SearchCheck> get rows => _rows;

  /// Whether the rows are open: never until the person opens them.
  bool get open => _places != null;

  /// Opens the rows, those that need the person first, or closes them.
  set open(bool open) {
    if (_ended || open == this.open) return;
    _places = open
        ? [
            for (final row in _rows)
              if (row.wantsPerson) row.host,
            for (final row in _rows)
              if (!row.wantsPerson) row.host,
          ]
        : null;
    _rows = _rowsNow();
    _onChange();
  }

  /// Follows the checks from now on, as the page shows: listens to their
  /// changes, then reads them.
  void follow() {
    if (_ended || _changes != null) return;
    _changes = _checks.changes.listen((_) => _pass(read: true));
    _pass(read: true);
  }

  /// Ends the listen, as the page is left, and tells nobody: the rows stay as
  /// last read, until [follow].
  void leave() {
    final changes = _changes;
    _changes = null;
    if (changes != null) unawaited(changes.cancel());
  }

  /// The query's sections changed: one was asked, or ended, or the scope is
  /// another.
  void sectionsChanged() => _pass();

  /// Shows [host]'s check to a person: whether the host cleared. Only one
  /// with a row, not cleared yet, is shown; any other is false at once. A
  /// press while the host's Verify runs gets that one's answer. A check that
  /// can't be shown didn't clear.
  Future<bool> verify(String host) {
    if (_verifies.running[host] case final running?) return running;
    final row = _rowOf(host);
    if (row == null || row.state == HostCheckState.cleared) {
      return Future.value(false);
    }
    final answer = Completer<bool>();
    _verifies.running[host] = answer.future;
    _pass();
    unawaited(_verify(host, answer));
    return answer.future;
  }

  /// Shows each check that needs the person, in the rows' order, one after
  /// the other: a page the person closes, or one that can't be shown, moves on
  /// to the next. One whose Verify runs is waited for, one that no longer
  /// needs the person by its turn left out, and nothing more is shown once the
  /// query has ended, or the page that asked no longer [stands]: asked before
  /// each site but the first, as the person may have left it meanwhile, and a
  /// check opens over whatever page they are on.
  Future<void> verifyAll({required Future<bool> Function() stands}) async {
    bool wanted(SearchCheck row) =>
        row.wantsPerson || _verifies.running.containsKey(row.host);
    final hosts = [
      for (final row in _rows)
        if (wanted(row)) row.host,
    ];
    for (final (index, host) in hosts.indexed) {
      if (index > 0 && !await stands()) return;
      if (_rowOf(host) case final row? when wanted(row)) await verify(host);
    }
  }

  /// Takes back the person's "Don't open this automatically" for [host],
  /// for good, and reads the checks again, as that fires no change.
  void unsilence(String host) {
    if (_ended) return;
    _checks.unsilence(host);
    _pass(read: true);
  }

  /// The query is over: nothing is followed, told or asked any more, and
  /// [rows] is empty. A Verify that runs goes on, for the next query's.
  void end() {
    if (_ended) return;
    leave();
    _ended = true;
    _places = null;
    _rows = const [];
    _met.clear();
  }

  SearchCheck? _rowOf(String host) {
    for (final row in _rows) {
      if (row.host == host) return row;
    }
    return null;
  }

  /// [host]'s Verify, to its answer, told to the query that stands then, and
  /// then to whoever pressed, whatever the query makes of it. A throw is
  /// logged by its type alone, with the host cut from any address in it.
  Future<void> _verify(String host, Completer<bool> answer) async {
    final verifies = _verifies;
    bool cleared;
    try {
      cleared = await _checks.verify(
        host,
        stillWanted: () => verifies.query?._changes != null,
      );
    } on Object catch (error) {
      talker.debug(
        'Search: the check of ${redactAddresses(host)} was not shown '
        '(${error.runtimeType})',
      );
      cleared = false;
    }
    try {
      unawaited(verifies.running.remove(host));
      verifies.query?._pass(read: true, clearedByPerson: cleared ? host : null);
    } finally {
      answer.complete(cleared);
    }
  }

  /// Brings the rows up to date: the checks read again, when [read] or for a
  /// source not read yet, each while the page is followed; then the sections
  /// whose site cleared asked again, [clearedByPerson]'s among them whatever
  /// its check says; then the rows, told should they have changed.
  void _pass({bool read = false, String? clearedByPerson}) {
    if (_ended || _passing) return;
    final List<SearchCheck> rows;
    _passing = true;
    try {
      final sources = {for (final section in _sections()) _sourceOf(section)};
      final live = read || _changes != null;
      if (read || live && !_sourcesRead.containsAll(sources)) {
        _read(sources);
      }
      if (_met[clearedByPerson] case final check?) _countAnew(check);
      if (live) _askCleared();
      rows = _rowsNow();
    } finally {
      _passing = false;
    }
    if (listEquals(rows, _rows)) return;
    _rows = rows;
    _onChange();
  }

  /// Reads the checks that [sources]' requests met since the submit, each
  /// host's latest kept: the one met last, or the later at a tie.
  void _read(Set<String> sources) {
    _sourcesRead = sources;
    for (final check in _checks.since(_since, sources: sources)) {
      final kept = _met[check.host];
      if (kept == null || !check.metAt.isBefore(kept.metAt)) {
        _met[check.host] = check;
      }
    }
  }

  String _sourceOf(SearchSection section) {
    final provider = section.provider;
    return _sources[provider.id] ??= checkSourceOfProvider(
      provider.plugin,
      provider.provider,
    );
  }

  /// [check]'s clear came by a person's Verify: the sections that met it are
  /// asked again whatever was asked before, and what they are asked by
  /// themselves counts from here.
  void _countAnew(HostCheck check) {
    if (!_byPerson.add(_clearOf(check))) return;
    for (final MapEntry(key: sectionId, value: source) in _sources.entries) {
      if (check.metBy(source)) _ownAsks.remove(sectionId);
    }
  }

  /// Asks each section again that ended without titles and met the check of a
  /// host that cleared since the submit, and since it was last asked for one.
  /// The clear of a host whose Verify runs is the person's.
  void _askCleared() {
    final cleared = <HostCheck>[];
    for (final check in _met.values) {
      final clearedSince =
          check.state == HostCheckState.cleared &&
          !check.since.isBefore(_since);
      if (clearedSince && _verifies.running.containsKey(check.host)) {
        _countAnew(check);
      }
      if (clearedSince || _byPerson.contains(_clearOf(check))) {
        cleared.add(check);
      }
    }
    if (cleared.isEmpty) return;
    for (final section in [..._sections()]) {
      if (!_endedWithoutTitles(section)) continue;
      final sectionId = section.provider.id;
      final source = _sourceOf(section);
      final clears = [
        for (final check in cleared)
          if (check.metBy(source))
            if (_clearOf(check) case final clear
                when !_askedAfter.contains((sectionId, clear)))
              clear,
      ];
      if (clears.isEmpty) continue;
      final own = !clears.any(_byPerson.contains);
      final asks = _ownAsks[sectionId] ?? 0;
      if (own && asks >= _mostOwnAsks) continue;
      // One its search doesn't run, its provider gone say, may still run for
      // the same clear later.
      if (!_askAgain(sectionId)) continue;
      for (final clear in clears) {
        _askedAfter.add((sectionId, clear));
      }
      if (own) _ownAsks[sectionId] = asks + 1;
    }
  }

  /// The rows of the checks last read, in the order they are shown.
  List<SearchCheck> _rowsNow() {
    if (_met.isEmpty) return const [];
    final sections = [..._sections()];
    final rows = <String, SearchCheck>{};
    for (final check in _met.values) {
      if (_rowFor(check, sections) case final row?) rows[check.host] = row;
    }
    final places = _places;
    if (places == null) return List.unmodifiable(rows.values);
    for (final host in rows.keys) {
      if (!places.contains(host)) places.add(host);
    }
    return List.unmodifiable([for (final host in places) ?rows[host]]);
  }

  /// [check]'s row for [sections], or null when it has none.
  SearchCheck? _rowFor(HostCheck check, List<SearchSection> sections) {
    final named = <String>{};
    var met = false;
    var searching = false;
    for (final section in sections) {
      final source = _sourceOf(section);
      if (!check.metBy(source)) continue;
      met = true;
      if (check.names(source)) named.add(section.provider.id);
      if (section.status == SearchSectionStatus.searching) searching = true;
    }
    if (!met) return null;
    final cleared = check.state == HostCheckState.cleared;
    final state = !cleared && _verifies.running.containsKey(check.host)
        ? HostCheckState.opening
        : check.state;
    return SearchCheck(
      host: check.host,
      state: state,
      elsewhere: state == HostCheckState.sentElsewhere ? check.elsewhere : null,
      movedFrom: check.movedFrom,
      silenced: check.silenced,
      sectionIds: Set.unmodifiable(named),
      nameless: check.nameless,
      searchingAgain: cleared && searching,
      canUpdate: state == HostCheckState.outdated && check.canUpdate,
    );
  }
}

/// A page's Verifies that run, by host, over its queries: the query that
/// stands takes their answers up.
final class _Verifies {
  final running = <String, Future<bool>>{};
  SearchChecks? query;
}

/// A clear: the host, and when it cleared.
typedef _Clear = (String host, DateTime at);

_Clear _clearOf(HostCheck check) => (check.host, check.since);

/// Whether [section] ended and holds no titles.
bool _endedWithoutTitles(SearchSection section) => switch (section.status) {
  SearchSectionStatus.failed ||
  SearchSectionStatus.none ||
  SearchSectionStatus.cutShort => section.hits.isEmpty,
  SearchSectionStatus.searching || SearchSectionStatus.results => false,
};
