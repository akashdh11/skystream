import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, kCompletedFraction;
import 'package:sky_data/sky_data.dart'
    show TrackerFailure, TrackerNotFound, TrackerRateLimited, TrackerUnreadable;
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerAccount, TrackerSession;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/title_ids.dart'
    show TitleLookupFailed;
import 'package:skystream/features/accounts/application/tracker_pace.dart'
    show trackerBackoff;
import 'package:skystream/features/accounts/application/tracker_teller.dart';
import 'package:skystream/features/accounts/domain/sync_ids.dart'
    show EpisodeNumbering, numberingOf;
import 'package:skystream/features/accounts/domain/tracker_report.dart';

/// The reports that must not get lost: "watched to its end", and "stopped here"
/// (Rulings 6E-R15 and 6E-R16).
///
/// Both are made at the moment a phone is most likely to lose its network, and a
/// lost one loses the episode for good, while the app's own list shows it
/// watched.
///
/// - **On the disk first.** A report is sent once it is kept, and the queue is
///   kept again after each answer, before the next report goes to that service:
///   a stop that is sent twice is a second play at Trakt, and Android may end
///   the app at any moment.
/// - **It belongs to those who were there** when it was made: every service that
///   isn't "not connected" then and can name the title. A sign-out takes the
///   service off, and one whose sign-in has ended keeps its place.
/// - **And to one account at each** (task 6E-8), the owner of the sign-in it was
///   made under ([TrackerReport.owners]). When somebody else signs in, the
///   service is taken off it; until it is known who has, it waits, and holds up
///   nothing behind it. One without an owner goes, and has whoever is signed in
///   for its owner as soon as that is known.
/// - **Each service by itself.** The four are told at once, each its reports one
///   after another, so one that is down holds up none of the others.
/// - **Only a no to that very report is a try,** [mostRefusals] of them. With no
///   answer, an ended sign-in or a full service it waits, and nothing is counted
///   but the days. What was tried longest ago is next, so a report that a
///   service breaks over isn't in the others' way.
/// - **What has just happened is tried once at once,** as a start is, unless the
///   service asked for quiet: the outage may be over, and a stop doesn't live
///   long enough for a wait of hours.
/// - **In their order,** once the network is back or the service has had its
///   quiet: neither says anything of the report that met it, and an older stop
///   that comes after a newer one would be the place Trakt keeps. For the same
///   title that holds whatever a service says: its newer report waits for the
///   older one, unless that is a stop the service has refused, which goes.
/// - **It ends** after [longestWait], and a stop after [longestStopWait]: by then
///   the same title may have been watched on elsewhere, and Trakt stamps what
///   comes with its own time, so a late stop would take the newer place's.
///
/// No line of its log says what somebody watches (Ruling 6E-R17).
final class TrackerReports {
  /// A queue that lies where [_readKept] and [_keep] say, as one text, null when
  /// it is empty. [_session] gives a service's sign-in, [_teller] tells it, and
  /// [_networkReturns] says when the device has a network again: it is listened to
  /// only while something waits.
  TrackerReports({
    required this._readKept,
    required this._keep,
    required this._session,
    required this._teller,
    required this._networkReturns,
  });

  /// How many wait at most. A longer time without a network drops the oldest.
  static const most = 100;

  /// How many times a service says no to a report before it is let go.
  static const mostRefusals = 20;

  static const longestWait = Duration(days: 7);
  static const longestStopWait = Duration(hours: 1);

  /// No report is older: a TV box without a battery starts in 1970, until it has
  /// asked somebody for the time.
  static final _earliest = DateTime.utc(2026);

  final Future<String?> Function() _readKept;
  final Future<void> Function(String? kept) _keep;
  final TrackerSession Function(Tracker tracker) _session;
  final TrackerTeller _teller;
  final Stream<void> Function() _networkReturns;

  /// What waits, the oldest first.
  final List<_Waiting> _waiting = [];
  int _tries = 0;

  /// Where somebody was signed in at the last look.
  final Set<Tracker> _connected = {};

  /// The services that somebody signed out of before the disk was read.
  final Set<Tracker> _droppedUnread = {};

  /// Whose the sign-ins turned out to be before the disk was read: what lies
  /// there without an owner is theirs, whoever is signed in by then.
  final Map<Tracker, String> _claimedUnread = {};

  final Map<Tracker, Completer<void>> _telling = {};
  Future<void>? _reading;
  bool _isRead = false;

  /// What lies on the disk, or is on its way there by [_writing].
  String? _onDisk;
  Future<bool> _writing = Future.value(true);

  Timer? _timer;
  StreamSubscription<void>? _network;
  bool _closed = false;

  /// What waits, for a test.
  List<TrackerReport> get waiting => [
    for (final waiting in _waiting) waiting.report,
  ];

  /// Keeps a report of [event], and sends it. Nobody has to wait for that: this
  /// completes once the report is on the disk.
  ///
  /// [session] is the viewing's own, one for each. The same event of it is one
  /// report. Where no service is to be told, nothing is kept.
  Future<void> add(
    WatchEvent event,
    MultimediaItem item,
    Episode? episode, {
    required double progress,
    required String session,
  }) async {
    if (_closed) return;
    final key = TrackerReport.keyOf(event, item, episode, session);
    if (_waiting.any((waiting) => waiting.report.key == key)) return;
    // The whole title says it, and the report keeps less.
    final numbering = numberingOf(item, episode);
    final owed = _owedFor(
      event,
      item,
      episode,
      progress: progress,
      numbering: numbering,
    );
    if (owed.isEmpty) return;
    final waiting = _Waiting(
      TrackerReport(
        key: key,
        event: event,
        item: item,
        episode: episode,
        progress: progress,
        numbering: numbering,
        at: clock.now(),
        owed: owed,
        // Of this moment: somebody else may sign in while the disk is read.
        owners: {for (final each in owed) each: ?_session(each).owner},
      ),
      isNew: true,
    );
    // In the list at once, so that a sign-out meanwhile finds it.
    _waiting.add(waiting);
    await _read();
    // The older ones of its title go first, so they are tried once more too.
    for (final older in _waiting) {
      if (older.report.subject == waiting.report.subject) older.renew();
    }
    _dropTooMany();
    await _save();
    waiting.isKept = true;
    unawaited(_tellAll());
  }

  /// Sends what may be sent now. The round of the sign-ins calls it, and so does
  /// whoever hears that a sign-in has changed.
  Future<void> wake() async {
    if (_closed) return;
    _noteSignIns();
    await _read();
    await _tellAll();
  }

  /// Has [tracker] asked whose the sign-in there is, whatever came of the last
  /// question, and then sends what may be sent. The sessions call it after a
  /// sign-in, and in their round for one without an owner.
  Future<void> learnOwner(Tracker tracker) async {
    if (_closed) return;
    _noteSignIns();
    await _askOwner(tracker, anew: true);
    await wake();
  }

  /// Takes [tracker] off every report: somebody signed out there, and the next
  /// one to sign in isn't owed what this one watched.
  Future<void> drop(Tracker tracker) async {
    _takeOff(tracker);
    // What lies on the disk, too, whenever that can be read.
    if (!_isRead) {
      _droppedUnread.add(tracker);
      await _read();
    }
    await _save();
  }

  /// Takes [tracker] off the stops of [item] and its [episode] from before
  /// [heard], when a newer place was made that it has heard of since: an older
  /// one that comes later would be the place it keeps. One that waits for its
  /// owner goes when that is who made the newer place, and else stays.
  Future<void> overtake(
    Tracker tracker,
    MultimediaItem item,
    Episode? episode, {
    required DateTime heard,
  }) async {
    // One of an earlier start may lie on the disk alone.
    await _read();
    final subject = TrackerReport.subjectOf(item, episode);
    var isAny = false;
    for (final waiting in _waiting) {
      final report = waiting.report;
      if (report.event != WatchEvent.stopped ||
          report.subject != subject ||
          !report.at.isBefore(heard)) {
        continue;
      }
      if (_waitsForOwner(tracker, report)) {
        waiting.overtakenIn[tracker] = _session(tracker).signIn;
      } else if (report.owed.remove(tracker)) {
        isAny = true;
      }
    }
    if (!isAny) return;
    _dropSettled();
    await _save();
  }

  /// How many films and episodes that were watched [tracker] hasn't heard of
  /// yet: what a sign-out there loses.
  Future<int> watchedFor(Tracker tracker) async {
    await _read();
    return _waiting
        .where(
          (waiting) =>
              waiting.report.event == WatchEvent.watched &&
              waiting.report.owed.contains(tracker),
        )
        .length;
  }

  /// Sends nothing any more. What waits is on the disk.
  void close() {
    _closed = true;
    _timer?.cancel();
    unawaited(_network?.cancel());
  }

  // -- Who is told ------------------------------------------------------------

  TrackerAccount _accountOf(Tracker tracker) => _session(tracker).account;

  /// Tells the teller of each service that somebody has signed in at since the
  /// last look.
  void _noteSignIns() {
    for (final tracker in Tracker.values) {
      if (_accountOf(tracker) != TrackerAccount.connected) {
        _connected.remove(tracker);
      } else if (_connected.add(tracker)) {
        _teller.signedIn(tracker);
      }
    }
  }

  Set<Tracker> _owedFor(
    WatchEvent event,
    MultimediaItem item,
    Episode? episode, {
    required double progress,
    required EpisodeNumbering numbering,
  }) => {
    for (final tracker in Tracker.values)
      if (_accountOf(tracker) != TrackerAccount.notConnected &&
          _teller.canTell(
            tracker,
            event,
            item,
            episode,
            progress: progress,
            numbering: numbering,
          ))
        tracker,
  };

  void _takeOff(Tracker tracker) {
    for (final waiting in _waiting) {
      waiting.report.owed.remove(tracker);
    }
    _dropSettled();
  }

  // -- Whose it is ------------------------------------------------------------

  Future<void> _askOwner(Tracker tracker, {bool anew = false}) =>
      _teller.learnOwner(
        tracker,
        claim: (owner) => _claim(tracker, owner),
        anew: anew,
      );

  /// Whether [report] is somebody's at [tracker], and nobody knows yet whether
  /// that is who is signed in there.
  bool _waitsForOwner(Tracker tracker, TrackerReport report) =>
      report.owed.contains(tracker) &&
      report.owners.containsKey(tracker) &&
      _session(tracker).owner == null;

  /// Whether something waits at [tracker] until it is known who is signed in
  /// there, and somebody is.
  bool _lacksOwner(Tracker tracker) =>
      _isSignedIn(tracker) &&
      _waiting.any((waiting) => _waitsForOwner(tracker, waiting.report));

  /// The sign-in at [tracker] turned out to be [owner]'s, and so is all that
  /// waits there without one. True once the disk has that too.
  Future<bool> _claim(Tracker tracker, String owner) async {
    _settleOwners();
    if (!_isRead) {
      _claimedUnread.putIfAbsent(tracker, () => owner);
      await _read();
    }
    return _save();
  }

  /// Gives each report that has no owner at a service the one who is signed in
  /// there, once that is known, and takes the service off those of somebody else.
  /// An owner once given stays.
  void _settleOwners() {
    for (final _Waiting(:report, :overtakenIn) in _waiting) {
      report.owed.removeWhere((tracker) {
        final session = _session(tracker);
        final owner = session.owner;
        if (owner == null) return false;
        final isTheirs =
            report.owners.putIfAbsent(tracker, () => owner) == owner;
        return !isTheirs || overtakenIn[tracker] == session.signIn;
      });
    }
  }

  // -- Telling ----------------------------------------------------------------

  /// Tells every service what it is owed and may hear now.
  Future<void> _tellAll() async {
    await Future.wait([
      for (final tracker in Tracker.values) _tellOne(tracker),
    ]);
    await _save();
    _waitForMore();
  }

  /// Tells [tracker], one report after another. Whoever calls while it is at it
  /// waits for the same end: it takes along what has come in.
  Future<void> _tellOne(Tracker tracker) async {
    final running = _telling[tracker];
    if (running != null) return running.future;
    if (_nextFor(tracker) == null && !_mayAskOwner(tracker)) return;
    final over = _telling[tracker] = Completer<void>();
    try {
      while (!_closed) {
        final next = _nextFor(tracker);
        // Before anything is sent: what waits for the owner is older, and the
        // answer may let it go first.
        if (_mayAskOwner(tracker)) {
          await _askOwner(tracker);
          continue;
        }
        if (next == null) return;
        next.setTried(tracker, ++_tries);
        await _tell(tracker, next);
      }
    } finally {
      _telling.remove(tracker);
      over.complete();
      // Another one may hang for a while yet, and this one's next look is due.
      _waitForMore();
    }
  }

  bool _mayAskOwner(Tracker tracker) =>
      _lacksOwner(tracker) && _teller.mayLearnOwner(tracker);

  /// What [tracker] is told next, or null when there is nothing for now.
  _Waiting? _nextFor(Tracker tracker) {
    _settle();
    _Waiting? next;
    for (final waiting in _inTurn(tracker)) {
      if (_waitOf(tracker, waiting) != null) continue;
      if (next == null || waiting.triedAt(tracker) < next.triedAt(tracker)) {
        next = waiting;
      }
    }
    return next;
  }

  /// Whether [tracker] is to hear of [waiting], now or later. An ended sign-in
  /// and one that nobody has looked for keep their reports: the news of a change
  /// wakes them. So does one that isn't known to be the report's owner's.
  bool _isFor(Tracker tracker, _Waiting waiting) {
    final report = waiting.report;
    if (!waiting.isKept || !report.owed.contains(tracker)) return false;
    if (!_isSignedIn(tracker)) return false;
    final owner = _session(tracker).owner;
    return (report.owners[tracker] ?? owner) == owner;
  }

  /// Whether somebody is signed in at [tracker]. One that is stuck is asked: that
  /// is how it gets well again.
  bool _isSignedIn(Tracker tracker) => switch (_accountOf(tracker)) {
    TrackerAccount.connected || TrackerAccount.stuck => true,
    TrackerAccount.unknown ||
    TrackerAccount.notConnected ||
    TrackerAccount.ended => false,
  };

  /// Of each title the oldest report that [tracker] is to hear of.
  Iterable<_Waiting> _inTurn(Tracker tracker) {
    final titles = <String>{};
    return _waiting.where(
      (waiting) =>
          _isFor(tracker, waiting) && titles.add(waiting.report.subject),
    );
  }

  /// Until when [waiting] stays before [tracker] hears of it, or null when it may
  /// now: the service has its pace, which a new report is tried in spite of, the
  /// report its refusals, and the title may have to be looked up first.
  DateTime? _waitOf(Tracker tracker, _Waiting waiting) {
    final now = clock.now();
    var refused = waiting.report.refusals[tracker]?.next;
    // One further off is from before the device's clock was put back.
    if (refused != null &&
        (!refused.isAfter(now) ||
            refused.isAfter(now.add(trackerBackoff(mostRefusals))))) {
      refused = null;
    }
    final pace = _teller.paceOf(tracker);
    DateTime? wait;
    for (final until in [
      waiting.isNewTo(tracker) ? pace.quietUntil : pace.next,
      refused,
      _teller.lookupWait(tracker, waiting.report.item),
    ]) {
      if (until != null && (wait == null || until.isAfter(wait))) wait = until;
    }
    return wait;
  }

  /// The teller takes the sign-in of the moment it is called in, which is the one
  /// that [waiting] was just found to be for: nothing may come between.
  Future<void> _tell(Tracker tracker, _Waiting waiting) async {
    final report = waiting.report;
    final signIn = _session(tracker).signIn;
    try {
      final told = await _teller.tell(
        tracker,
        report.event,
        report.item,
        report.episode,
        progress: report.progress,
        numbering: report.numbering,
        at: report.at,
      );
      report.owed.remove(tracker);
      if (told) {
        report.delivered.add(tracker);
        _noteOvertaken(tracker, report, signIn);
      }
    } on TitleLookupFailed {
      return;
    } on TrackerNotFound {
      _refused(tracker, report);
    } on TrackerUnreadable {
      _refused(tracker, report);
    } on TrackerRateLimited {
      // It keeps its turn: it was only the first to hear of the quiet.
      waiting.tried.remove(tracker);
      return;
    } on TrackerFailure {
      // It says nothing of this report. The service's pace has it.
      return;
    } on Object catch (error) {
      talker.warning(
        '${tracker.title}: a report failed (${error.runtimeType})',
      );
      _refused(tracker, report);
    }
    _dropSettled();
    await _save();
  }

  /// Notes the older stops of the title of [newer] that still wait for their
  /// owner while [tracker] has heard of it, under the sign-in [signIn]: when that
  /// is who they belong to, they come too late. A stop near the end is a play, and
  /// never does.
  void _noteOvertaken(Tracker tracker, TrackerReport newer, int signIn) {
    for (final _Waiting(:report, :overtakenIn) in _waiting) {
      if (_isPlace(report) &&
          report.subject == newer.subject &&
          report.at.isBefore(newer.at) &&
          _waitsForOwner(tracker, report)) {
        overtakenIn[tracker] = signIn;
      }
    }
  }

  /// Whether [report] is a place to go on from, and no more. A stop past the line
  /// is a play at Trakt.
  static bool _isPlace(TrackerReport report) =>
      report.event == WatchEvent.stopped &&
      report.progress < kCompletedFraction;

  /// [tracker] said no to this very [report].
  void _refused(Tracker tracker, TrackerReport report) {
    final count = (report.refusals[tracker]?.count ?? 0) + 1;
    if (count < mostRefusals) {
      report.refusals[tracker] = (
        count: count,
        next: clock.now().add(trackerBackoff(count)),
      );
      return;
    }
    report.owed.remove(tracker);
    talker.warning(
      '${tracker.title}: a report is let go after $count refusals',
    );
  }

  // -- What ends --------------------------------------------------------------

  /// Sets the dates right, and lets go what is too old and what nobody is owed.
  void _settle() {
    final now = clock.now();
    if (!now.isBefore(_earliest)) {
      for (final _Waiting(:report) in _waiting) {
        if (report.at.isBefore(_earliest) || report.at.isAfter(now)) {
          report.at = now;
        }
      }
      final before = _waiting.length;
      _waiting.removeWhere(
        (waiting) =>
            now.difference(waiting.report.at) >
            (waiting.report.event == WatchEvent.stopped
                ? longestStopWait
                : longestWait),
      );
      _sayDropped(before - _waiting.length, 'too old');
    }
    for (final tracker in Tracker.values) {
      if (_accountOf(tracker) != TrackerAccount.notConnected) continue;
      for (final waiting in _waiting) {
        waiting.report.owed.remove(tracker);
      }
    }
    _settleOwners();
    _dropRefusedStops();
    _dropSettled();
  }

  /// Takes a service off a stop it has refused, once it is owed something newer
  /// of the same title: that would wait behind the stop, for hours at last, and
  /// the place it brings overwrites the stop's. Behind one that waits for its
  /// owner nothing waits.
  void _dropRefusedStops() {
    final newer = <(Tracker, String)>{};
    for (final _Waiting(:report) in _waiting.reversed) {
      if (_isPlace(report)) {
        report.owed.removeWhere(
          (tracker) =>
              report.refusals.containsKey(tracker) &&
              !_waitsForOwner(tracker, report) &&
              newer.contains((tracker, report.subject)),
        );
      }
      for (final tracker in report.owed) {
        newer.add((tracker, report.subject));
      }
    }
  }

  /// Lets go the oldest over [most], and before them the oldest that only a
  /// service is owed of which nobody knows whether somebody is signed in. That
  /// may stay so for good, on a Mac whose store refuses every question, and those
  /// reports would push out the ones that can still be sent.
  void _dropTooMany() {
    var over = _waiting.length - most;
    if (over <= 0) return;
    _sayDropped(over, 'too many');
    _waiting.removeWhere((waiting) {
      final isHopeless = waiting.report.owed.every(
        (tracker) => _accountOf(tracker) == TrackerAccount.unknown,
      );
      if (over == 0 || !isHopeless) return false;
      over--;
      return true;
    });
    if (over > 0) _waiting.removeRange(0, over);
  }

  /// Lets go what no service is owed any more.
  void _dropSettled() =>
      _waiting.removeWhere((waiting) => waiting.report.owed.isEmpty);

  void _sayDropped(int count, String why) {
    if (count > 0) talker.warning('The trackers: $count reports dropped, $why');
  }

  // -- The next look ----------------------------------------------------------

  /// Looks again when the first of the reports may be sent, and when the network
  /// comes back.
  void _waitForMore() {
    _timer?.cancel();
    if (_closed) return;
    if (_waiting.isEmpty) {
      unawaited(_network?.cancel());
      _network = null;
      return;
    }
    _network ??= _networkReturns().listen(
      (_) {
        _teller.networkBack();
        for (final waiting in _waiting) {
          waiting.tried.clear();
        }
        unawaited(wake());
      },
      // Where nobody can say, the timer is left.
      onError: (Object _) {},
    );
    final now = clock.now();
    DateTime? soonest;
    for (final tracker in Tracker.values) {
      // One that is being told takes along what is due, and looks again itself.
      if (_telling.containsKey(tracker)) continue;
      final asks = _lacksOwner(tracker) && !_teller.isOwnerUnclear(tracker);
      for (final wait in [
        for (final waiting in _inTurn(tracker)) _waitOf(tracker, waiting),
        if (asks) _teller.ownerWait(tracker),
      ]) {
        final next = wait ?? now;
        if (soonest == null || next.isBefore(soonest)) soonest = next;
      }
    }
    if (soonest == null) return;
    _timer = Timer(soonest.difference(now), () => unawaited(wake()));
  }

  // -- The disk ---------------------------------------------------------------

  Future<void> _read() => _isRead ? Future.value() : _reading ??= _readOnce();

  Future<void> _readOnce() async {
    final String? text;
    try {
      text = await _readKept();
    } on Object catch (error) {
      // Nothing is written over what couldn't be read. The next look reads.
      talker.warning(
        'The trackers: the waiting reports could not be read '
        '(${error.runtimeType})',
      );
      _reading = null;
      return;
    }
    _isRead = true;
    _onDisk = text;
    final keys = {for (final waiting in _waiting) waiting.report.key};
    _waiting.insertAll(0, [
      for (final report in _reportsIn(text))
        if (keys.add(report.key))
          _Waiting(
            report
              ..owed.removeAll(_droppedUnread)
              ..owners.addAll({..._claimedUnread, ...report.owners}),
          )..isKept = true,
    ]);
    _droppedUnread.clear();
    _claimedUnread.clear();
    _dropSettled();
  }

  List<TrackerReport> _reportsIn(String? text) {
    if (text == null || text.isEmpty) return const [];
    final Object? rows;
    try {
      rows = jsonDecode(text);
    } on FormatException {
      talker.warning('The trackers: the waiting reports are no JSON');
      return const [];
    }
    final reports = <TrackerReport>[];
    for (final row in rows is List<Object?> ? rows : const <Object?>[]) {
      try {
        final report = TrackerReport.fromJson(
          row! as Map<String, Object?>,
          owedFor: (report) => _owedFor(
            report.event,
            report.item,
            report.episode,
            progress: report.progress,
            numbering: report.numbering,
          ),
        );
        // Nobody can say how old it is, and a stop goes off within the hour.
        if (report.event == WatchEvent.stopped &&
            report.at.isBefore(_earliest)) {
          continue;
        }
        reports.add(report);
      } on Object catch (error) {
        // One bad row doesn't cost the others.
        talker.warning(
          'The trackers: a waiting report could not be read '
          '(${error.runtimeType})',
        );
      }
    }
    return reports;
  }

  /// Keeps the queue as it is now, and says once that is over whether the disk has
  /// it. The store writes one thing after another, so the last one stays. No
  /// report goes there without its owner where that is known.
  Future<bool> _save() {
    if (!_isRead) return Future.value(false);
    _settleOwners();
    _dropSettled();
    final text = _waiting.isEmpty ? null : jsonEncode(waiting);
    // The same may still be on its way there.
    if (text == _onDisk) return _writing;
    final before = _onDisk;
    _onDisk = text;
    return _writing = _write(text, before);
  }

  Future<bool> _write(String? text, String? before) async {
    try {
      await _keep(text);
      return true;
    } on Object catch (error) {
      if (_onDisk == text) _onDisk = before;
      talker.warning(
        'The trackers: the waiting reports could not be kept '
        '(${error.runtimeType})',
      );
      return false;
    }
  }
}

/// A report in the queue, with what holds for this launch alone.
final class _Waiting {
  _Waiting(this.report, {bool isNew = false})
    : _newTo = {if (isNew) ...report.owed};

  final TrackerReport report;

  /// The services that haven't been asked about it since it was made, or since
  /// [renew]. What was read from the disk is new to none.
  final Set<Tracker> _newTo;

  /// Whether it may be sent: a new one is written to the disk first.
  bool isKept = false;

  /// When it was tried last at each service, as a number that goes up.
  final Map<Tracker, int> tried = {};

  /// The sign-in, by its number, under which each service heard of a newer place
  /// of the title while this one waited for its owner.
  final Map<Tracker, int> overtakenIn = {};

  int triedAt(Tracker tracker) => tried[tracker] ?? 0;

  bool isNewTo(Tracker tracker) => _newTo.contains(tracker);

  /// It is new again to everybody who is owed it, for one try.
  void renew() => _newTo.addAll(report.owed);

  /// [tracker] is asked about it now, as the [turn]th question of all.
  void setTried(Tracker tracker, int turn) {
    tried[tracker] = turn;
    _newTo.remove(tracker);
  }
}
