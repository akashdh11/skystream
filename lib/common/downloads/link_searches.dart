/// Which download's link is looked for next, and when (plan 5D, R13 and R15).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:sky_core/sky_core.dart' show Pausable, StreamResult;
import 'package:sky_data/sky_data.dart' show DownloadRecord;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_link.dart' show DebridFetch;
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/common/extensions/debrid_service.dart' show DebridWhy;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// A download whose link is looked for, or is to be.
final class LinkNeed {
  LinkNeed({
    required this.title,
    required this.since,
    required this.isFirst,
    this.isAsked = false,
    this.isDebrid = false,
    this.wait,
  });

  /// The title that its download is of. Whoever says nothing for one episode
  /// says nothing for the next one either.
  final String title;

  /// When its download was made, in milliseconds since the epoch.
  final int since;

  /// Whether it never had a link.
  final bool isFirst;

  /// Whether a person has just asked for it.
  final bool isAsked;

  /// Whether the person's debrid service is to make its link.
  final bool isDebrid;

  /// What debrid fetches for it, or null when it doesn't. It outlives the app, in
  /// the row.
  DebridFetch? wait;

  /// Until debrid is looked at again.
  final _Rest _atDebrid = _Rest();

  /// Whether debrid may be sent once more what it was sent before: a person has
  /// asked, and nobody has asked debrid since.
  late bool _isSentAnew = isAsked;

  /// While its link is being looked for.
  CallScope? _scope;

  /// Whether the app was out of sight meanwhile.
  bool _wasHeld = false;

  /// Whether it was looked for already.
  bool _wasLookedFor = false;

  /// How often nobody could be asked, or answered, and how long it rests then
  /// itself: only for one that [_hasOld].
  int _unanswered = 0;
  final _Rest _rest = _Rest();

  /// Whether it can wait until its download's turn is near.
  bool get _isLast => isFirst && !isAsked;

  /// Whether a person waits, and the old link is still there to be tried. That
  /// is better than minutes in which nothing happens, so it takes one pause of
  /// its own, and says nothing of the others of its title.
  bool get _hasOld => isAsked && !isFirst;

  /// Whether a person asks, and nobody has looked yet: that waits for no pause.
  bool get _isNew => isAsked && !_wasLookedFor;

  /// Why its download fails when there is no link.
  DownloadProblem get problem =>
      isFirst ? DownloadProblem.noLink : DownloadProblem.linkExpired;
}

/// Looks for the links that downloads need, **one after the other:** an
/// extension's site is asked no more than a person would.
///
/// The oldest comes first that has lost its link or that a person waits for.
/// Then come those that never had one, and only when no download with a link
/// waits for its place: so a link is minutes old when it is used, and not hours.
///
/// An answer that says nothing ([NotNow]) comes again later, after pauses that
/// grow. They hold up that title alone, and it comes after the others then: one
/// whose extension never loads is in nobody's way. Only without the internet
/// all wait.
///
/// Many an extension says "none" when its site is down. So a title that has none
/// [nonesMost] times in a row rests in between too, before its whole season has
/// failed.
///
/// While the app is out of sight ([pause]) nobody is asked, for the extensions
/// rest then too.
///
/// **What debrid has to fetch first** holds up nobody: that download is looked at
/// again by itself, at growing distances ([untilNextLook]), for a day. Of those
/// that never had a link only [atDebridMost] are fetched at a time, so that a
/// long season doesn't fill the person's account.
final class LinkSearches implements Pausable {
  LinkSearches({
    required this._finder,
    required this._isNear,
    required this._isInCompany,
    required this._onLook,
    required this._onAnswer,
    required this._onLater,
    required this._pauses,
    this._roomFor = _unknownRoom,
    this._onChange,
    this._onLooking,
  });

  final LinkFinder _finder;

  /// Whether a link that is found now for a download of [title] is used soon.
  final bool Function(String title) _isNear;
  final bool Function(StreamResult link) _isInCompany;

  /// The search for a download begins: what is known of it, or null when it
  /// needs no link any more.
  final Future<DownloadRecord?> Function(String id, LinkNeed need) _onLook;

  /// What came of it: a [LinkFound] or a [NoLinkFound]. Whoever is told [drop]s
  /// the need, in the same turn in which it is answered.
  final Future<void> Function(String id, LinkNeed need, LinkSearch answer)
  _onAnswer;

  /// Nobody could say anything, and the search comes again.
  final Future<void> Function(String id, LinkNeed need, NotNowReason why)
  _onLater;

  /// How long to wait after an answer that says nothing. The last one stays,
  /// where only the device is in the way. A site that is asked after each of
  /// them, and still doesn't answer, has no link in the end.
  final List<Duration> _pauses;

  /// How many bytes the film of a download may have where it goes, or null when
  /// nobody knows.
  final Future<int?> Function(DownloadRecord record) _roomFor;

  static Future<int?> _unknownRoom(DownloadRecord _) async => null;

  /// Another link is needed, or one less ([isNotEmpty]).
  final void Function()? _onChange;

  /// Hears each time that a link begins to be looked for, and once none is.
  final void Function({required bool isLooking})? _onLooking;

  final Map<String, LinkNeed> _needs = {};

  /// What came of the last searches, for each title that needs a link.
  final Map<String, _Title> _titles = {};
  final _Rest _offline = _Rest();
  bool _isLooking = false;
  int _adding = 0;
  bool _isHeld = false;
  bool _isClosed = false;

  /// How many of a title have none, one after the other, before it rests.
  static const int nonesMost = 3;

  /// How many debrid may be fetching when the next one is asked for by itself.
  static const int atDebridMost = 3;

  /// How long until debrid is looked at again for a file that it has been fetching
  /// [since] then: after 2, 5, 15, 30 and 60 minutes, then every 2 hours, and for
  /// the last time after a day. Null when that is over.
  static Duration? untilNextLook(Duration since) {
    const day = Duration(days: 1);
    if (since >= day) return null;
    // A device's clock can be set back.
    final past = since.isNegative ? Duration.zero : since;
    var look = Duration.zero;
    for (final minutes in const [2, 5, 15, 30, 60]) {
      look += Duration(minutes: minutes);
      if (look > past) return look - past;
    }
    while (look <= past) {
      look += const Duration(hours: 2);
    }
    return (look < day ? look : day) - past;
  }

  /// Whether a link is needed for any.
  bool get isNotEmpty => _needs.isNotEmpty;

  /// Whether a link is needed for [id].
  bool contains(String id) => _needs.containsKey(id);

  /// Those that need a link.
  List<String> get ids => [..._needs.keys];

  /// Those whose link the person's debrid service is to make.
  List<String> get idsOfDebrid => [
    for (final MapEntry(key: id, value: need) in _needs.entries)
      if (need.isDebrid) id,
  ];

  /// What is needed for [id], if anything is.
  LinkNeed? operator [](String id) => _needs[id];

  /// A link is needed for [id] from now on, in the way of [need].
  void add(String id, LinkNeed need) {
    _drop(id);
    _needs[id] = need;
    _titles[need.title] ??= _Title();
    _onChange?.call();
  }

  /// Looks for none before [work] is done, which adds several: else the first
  /// one would be whichever is added first, and not the oldest.
  Future<void> adding(Future<void> Function() work) async {
    _adding++;
    try {
      await work();
    } finally {
      _adding--;
      look();
    }
  }

  /// None is needed for [id] any more. A search for it ends.
  void drop(String id) {
    if (_drop(id)) _onChange?.call();
  }

  bool _drop(String id) {
    final need = _needs.remove(id);
    if (need == null) return false;
    need._scope?.cancel();
    need._rest.end();
    need._atDebrid.end();
    if (!_needs.values.any((other) => other.title == need.title)) {
      _titles.remove(need.title)?.rest.end();
    }
    return true;
  }

  /// Looks for the next one, if one is needed and nothing is in the way.
  void look() {
    if (_isLooking || _isHeld || _isClosed || _adding > 0) return;
    final id = _next();
    if (id == null) return;
    _isLooking = true;
    _onLooking?.call(isLooking: true);
    unawaited(
      _lookFor(id, _needs[id]!).whenComplete(() {
        _isLooking = false;
        look();
        if (!_isLooking) _onLooking?.call(isLooking: false);
      }),
    );
  }

  @override
  void pause() {
    _isHeld = true;
    for (final need in _needs.values) {
      need._wasHeld = true;
    }
  }

  /// What debrid fetches isn't looked at any sooner for it.
  @override
  void resume() {
    _isHeld = false;
    _offline.end();
    for (final rest in [
      for (final title in _titles.values) title.rest,
      for (final need in _needs.values) need._rest,
    ]) {
      rest.end();
    }
    look();
  }

  void close() {
    _isClosed = true;
    _offline.end();
    [..._needs.keys].forEach(drop);
  }

  String? _next() {
    final near = <String, bool>{};
    bool isNear(String title) => near[title] ??= _isNear(title);
    final fetched = _needs.values.where((it) => it.wait != null);
    final isDebridFull = fetched.length >= atDebridMost;
    String? next;
    for (final MapEntry(key: id, value: need) in _needs.entries) {
      if (need._atDebrid.isOn) continue;
      final isNewThere = need.isDebrid && need.wait == null;
      if (isDebridFull && isNewThere && need._isLast) continue;
      final rest = need._hasOld ? need._rest : _titles[need.title]!.rest;
      if (!need._isNew && (_offline.isOn || rest.isOn)) continue;
      final best = _needs[next];
      if (best != null && !_isBefore(need, best)) continue;
      if (need._isLast && !isNear(need.title)) continue;
      next = id;
    }
    return next;
  }

  bool _isBefore(LinkNeed need, LinkNeed other) {
    if (need._isLast != other._isLast) return other._isLast;
    final later = _titles[need.title]!.timesLater;
    final othersLater = _titles[other.title]!.timesLater;
    return later != othersLater
        ? later < othersLater
        : need.since < other.since;
  }

  /// It never throws: whoever is told of anything sees to that.
  Future<void> _lookFor(String id, LinkNeed need) async {
    final scope = need._scope = CallScope();
    need
      .._wasHeld = false
      .._wasLookedFor = true;
    bool isStill() => identical(_needs[id], need) && !scope.isCancelled;
    final record = await _onLook(id, need);
    if (!isStill()) return;
    if (record == null) return drop(id);
    final answer = await _find(record, need, scope);
    if (!isStill()) return;
    if (answer case NotNow(why: NotNowReason.noInternet)) {
      // It has reached nobody.
    } else {
      need._isSentAnew = false;
    }
    if (_whyLater(need, answer) case final why?) {
      need._scope = null;
      return _onLater(id, need, why);
    }
    await _onAnswer(id, need, switch (answer) {
      // The room is the better word than "no link".
      NotNow(:final tooLarge?) => tooLarge,
      NotNow(why: NotNowReason.debridFetches) => const DebridCant(
        DebridWhy.fetching,
      ),
      NotNow() => const NoLinkFound(),
      _ => answer,
    });
    // It wasn't written down. Else the same would be looked for again at once.
    if (isStill()) drop(id);
  }

  Future<LinkSearch> _find(
    DownloadRecord record,
    LinkNeed need,
    CallScope scope,
  ) async {
    try {
      return await Future.any([
        _finder.find(
          WantedLink.of(
            record,
            room: await _roomFor(record),
            isAsked: need.isAsked,
            isSentAnew: need._isSentAnew,
          ),
          isInCompany: _isInCompany,
          scope: scope,
        ),
        // The next one doesn't wait for an extension that takes its time to
        // stop. What it says then counts for nothing.
        scope.whenCancelled.then((_) => const NoLinkFound()),
      ]);
    } on Object catch (error) {
      talker.warning('Downloads: no link was looked for: ${error.runtimeType}');
      return const NoLinkFound();
    }
  }

  /// Why [answer] says nothing, or null when it says something. Its title rests
  /// now, if it is to.
  NotNowReason? _whyLater(LinkNeed need, LinkSearch answer) {
    // It wasn't asked while the extensions rested, or only half. It goes on when
    // the app is back, and not sooner.
    if (need._wasHeld && answer is! LinkFound) return NotNowReason.timeUp;
    final title = _titles[need.title]!;
    if (answer case NotNow(why: NotNowReason.noInternet)) {
      _restFor(_offline, _offline.times);
      return NotNowReason.noInternet;
    }
    _offline.end();
    switch (answer) {
      case LinkFound():
        title
          ..timesLater = 0
          ..timesUp = 0
          ..nones = 0
          ..rest.end();
        return null;
      case NoLinkFound():
        title
          ..timesLater = 0
          ..timesUp = 0
          ..nones += 1;
        final more = title.nones - nonesMost;
        if (more >= 0 && more < _pauses.length) _restFor(title.rest, more);
        return null;
      // Debrid's word says nothing of the others' links.
      case DebridCant(why: DebridWhy.fetching, :final torrent):
        return _waitForDebrid(
          need,
          torrent,
          // The same one, though its add-on may just not be loaded.
          torrent != null && torrent.url == need.wait?.torrent?.url
              ? need.wait
              : null,
        );
      // A look without news: nobody has given it up.
      case NotNow(why: NotNowReason.debridFetches) when need.wait != null:
        return _waitForDebrid(need, need.wait?.torrent, need.wait);
      case DebridCant():
        return null;
      case NotNow(:final why):
        if (need._hasOld) {
          if (++need._unanswered > 1) return null;
          _restFor(need._rest, 0);
          return why;
        }
        title.timesLater++;
        if (why == NotNowReason.timeUp && ++title.timesUp > _pauses.length) {
          // The next one of this title gets one pause of its own: this one may be
          // the only one that nobody has.
          title.timesUp = _pauses.length - 1;
          return null;
        }
        _restFor(title.rest, title.timesLater - 1);
        return why;
    }
  }

  /// Has debrid looked at again later for [need], or answers null when its day is
  /// over. [same] is the wait before, when it was for this [torrent] too.
  NotNowReason? _waitForDebrid(
    LinkNeed need,
    StreamResult? torrent,
    DebridFetch? same,
  ) {
    final now = clock.now().millisecondsSinceEpoch;
    // A clock that was ahead has been put right: the day begins anew.
    final since = math.min(need.wait?.sinceMs ?? now, now);
    final next = untilNextLook(Duration(milliseconds: now - since));
    if (next == null) return null;
    need
      ..wait = DebridFetch(
        sinceMs: since,
        torrent: torrent,
        addonRef: same?.addonRef,
        isChosen: same?.isChosen ?? false,
      )
      .._atDebrid.begin(next, look);
    return NotNowReason.debridFetches;
  }

  void _restFor(_Rest rest, int times) =>
      rest.begin(_pauses[math.min(times, _pauses.length - 1)], look);
}

/// What came of the last searches for one title.
final class _Title {
  /// How often in a row nobody could be asked, or answered.
  int timesLater = 0;

  /// How often of these somebody was asked.
  int timesUp = 0;

  /// How many in a row have no link.
  int nones = 0;

  final _Rest rest = _Rest();
}

/// A pause in which nobody is asked.
final class _Rest {
  Timer? _timer;

  /// How many there were since the last that was ended.
  int times = 0;

  bool get isOn => _timer != null;

  void begin(Duration time, void Function() onOver) {
    times++;
    _timer?.cancel();
    _timer = Timer(time, () {
      _timer = null;
      onOver();
    });
  }

  void end() {
    _timer?.cancel();
    _timer = null;
    times = 0;
  }
}
