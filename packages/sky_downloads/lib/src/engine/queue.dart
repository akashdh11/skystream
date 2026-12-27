import 'package:collection/collection.dart';

import '../files/engine_waits.dart' show SiteWait;

/// Which film is next (plan 5B, R4).
///
/// The oldest first: one that was tried again or has waited has its old place.
/// It knows of each site what that allows. It has no clock and starts nothing:
/// it is told the time, and whoever asks starts what it names.
final class FilmQueue {
  FilmQueue({
    required this.filmsAtOnce,
    this._waitMost = const Duration(hours: 1),
  });

  /// How many films run at once. A lower number stops none of them.
  int filmsAtOnce;

  /// The longest that anything waits. When a time is further away than that,
  /// somebody has set the clock back.
  final Duration _waitMost;

  final Map<String, _Film> _films = {};
  final Map<String, _Site> _sites = {};

  /// Puts the film [id] into the queue, or changes since [when] it may start. It
  /// gives its place back, when it has one.
  ///
  /// One that [waitsForWord] doesn't start by itself at all, until somebody
  /// says so ([hurry]).
  void put(
    String id, {
    required DateTime added,
    required String site,
    DateTime? when,
    bool waitsForWord = false,
  }) {
    leave(id);
    _films[id] = _Film(id, added: added, site: site)
      ..notBefore = when
      ..waitsForWord = waitsForWord;
    _sites.putIfAbsent(site, _Site.new);
  }

  /// Takes the film [id] out: it is done, was paused, or has ended.
  void leave(String id) {
    final film = _films.remove(id);
    if (film == null) return;
    final site = _sites[film.site]!..toAskAlone.remove(id);
    if (site.asked == id) {
      site.asked = null;
      if (site.isOrdered) site.waitOn();
    }
    if (site.wanted == id) {
      // Taken back before its turn has come.
      site.wanted = null;
      if (site.asked == null) site.waitOn();
    }
    if (film.isAtWork && site.isBusyBeside) {
      // It had no room for another one beside this, and now it may have.
      site
        ..busyUntil = _longAgo
        ..isBusyBeside = false;
    }
    // What else was learnt of a site stays, as long as this queue lives.
  }

  /// Takes the next film that can start at the time [now], and gives it a place.
  /// Null when none can.
  String? take(DateTime now) {
    if (atWork.length >= filmsAtOnce) return null;
    final film = _inOrder.firstWhereOrNull((film) => _mayStart(film, now));
    if (film == null) return null;
    final site = _sites[film.site]!;
    if (site.busyUntil != null) {
      site
        ..asked = film.id
        ..isOrdered = film.id == site.wanted
        ..lastAsked = film
        ..wanted = null;
    }
    film.isAtWork = true;
    return film.id;
  }

  /// The site has sent something of the film [id]. Whether it was busy until
  /// now: that is over then for all its films.
  ///
  /// When it had refused this one beside another, it gives one at a time.
  bool served(String id) {
    final site = _siteOf(id);
    if (site == null) return false;
    final wasBusy = site.busyUntil != null;
    site
      ..busyUntil = null
      ..isBusyBeside = false
      ..heldUntil = null
      ..isOrdered = false
      ..asked = null
      ..lastAsked = null;
    if (site.toAskAlone.contains(id)) {
      // Refused beside another one, and given when it was alone.
      site
        ..isOneByOne = true
        ..oneByOneUntil = null
        ..toAskAlone.clear();
    }
    return wasBusy;
  }

  /// The site has refused the film [id] while it gave another one. It is asked
  /// for again when no other film of the site runs, and until then none starts.
  void refusedInCompany(String id) {
    final film = _films[id];
    if (film == null) return;
    film.isAtWork = false;
    final site = _sites[film.site]!;
    if (!site.isOneByOne) site.toAskAlone.add(id);
  }

  /// The site has told the film [id] that it is busy until [until], which goes
  /// for all of its films. Then one of them is asked, each time the next one.
  ///
  /// Whether that is news at the time [now]: films that ran side by side are
  /// told it together, and that is one time. When it was asked because the person
  /// has started this film, that is no news for the others: they wait on as long
  /// as before, or eight that are started one after the other would use up each
  /// other's tries within a minute.
  ///
  /// [isBeside] says that the site is giving another film meanwhile. Then it is
  /// asked again as soon as that one has ended.
  bool siteIsBusy(
    String id, {
    required DateTime until,
    required DateTime now,
    bool isBeside = false,
  }) {
    final film = _films[id];
    if (film == null) return false;
    film.isAtWork = false;
    final site = _sites[film.site]!;
    final isOrdered = site.isOrdered && site.asked == id;
    if (isOrdered) site.waitOn();
    final before = site.busyUntil;
    final isWaitedFor = _isAhead(before, now);
    site
      ..busyUntil = isWaitedFor && before!.isAfter(until) ? before : until
      ..isBusyBeside = isBeside
      ..heldUntil = null
      ..asked = null
      ..lastAsked = film
      ..toAskAlone.remove(id);
    return !isWaitedFor && !isOrdered;
  }

  /// The person has started the film [id]. When its site has said that it is
  /// busy, it is asked once more, and for this film.
  void askNow(String id) {
    final site = _siteOf(id);
    if (site?.busyUntil == null) return;
    if (site!.busyUntil != _longAgo) site.heldUntil = site.busyUntil;
    site
      ..busyUntil = _longAgo
      ..wanted = id;
  }

  /// The films [ids] may start at once, whatever they wait for themselves.
  void hurry(Iterable<String> ids) {
    for (final id in ids) {
      _films[id]
        ?..notBefore = null
        ..waitsForWord = false;
    }
  }

  /// What the sites have said that still counts, by their names. A next engine
  /// needs it ([know]), or it would ask a busy site for all its films at once.
  ///
  /// It is right when no film has a place any more, at the time [now].
  Map<String, SiteWait> sitesAt(DateTime now) => {
    for (final MapEntry(key: name, value: site) in _sites.entries)
      if (site.busyUntil != null || site.isOneByOne)
        name: SiteWait(
          busyUntil: site.busyUntil,
          oneByOneUntil: site.isOneByOne
              ? site.oneByOneUntil ?? now.add(_oneByOneFor)
              : null,
          lastAsked: site.lastAsked?.id,
        ),
  };

  /// Takes up what an engine before this one has heard of the [sites]. The films
  /// are in the queue by then.
  void know(Map<String, SiteWait> sites, {required DateTime now}) {
    for (final MapEntry(key: name, value: wait) in sites.entries) {
      final until = wait.oneByOneUntil;
      final isOneByOne = until != null && until.isAfter(now);
      _sites.putIfAbsent(name, _Site.new)
        ..busyUntil = wait.busyUntil
        ..isOneByOne = isOneByOne
        ..oneByOneUntil = isOneByOne ? until : null
        ..lastAsked = _films[wait.lastAsked];
    }
  }

  /// The films that have a place.
  Iterable<String> get atWork =>
      _films.values.where((film) => film.isAtWork).map((film) => film.id);

  bool _isAtWork(String site) =>
      _films.values.any((film) => film.isAtWork && film.site == site);

  /// The other films of the same site that have no place.
  List<String> waitingBeside(String id) => [
    for (final film in _films.values)
      if (film.site == _films[id]?.site && film.id != id && !film.isAtWork)
        film.id,
  ];

  /// Whether the film [id] can't start although there may be a place: it waits
  /// for its time, or for its site.
  bool isHeld(String id, DateTime now) {
    final film = _films[id];
    return film != null && !film.isAtWork && !_mayStart(film, now);
  }

  /// When to ask again although nothing has happened. Null when only something
  /// that happens can change anything.
  DateTime? wakeAt(DateTime now) => [
    for (final film in _films.values)
      if (!film.isAtWork && !film.waitsForWord)
        for (final time in [film.notBefore, _sites[film.site]!.busyUntil])
          if (time != null && _isAhead(time, now)) time,
  ].minOrNull;

  static final DateTime _longAgo = DateTime.utc(1970);

  /// How long the engines after this one take a site for one that gives one film
  /// at a time.
  static const Duration _oneByOneFor = Duration(days: 1);

  Iterable<_Film> get _inOrder => _films.values.sorted(_Film.compare);

  _Site? _siteOf(String id) => _sites[_films[id]?.site];

  bool _isAhead(DateTime? time, DateTime now) =>
      time != null && time.isAfter(now) && !time.isAfter(now.add(_waitMost));

  /// Whether [film] doesn't wait for anything of its own.
  bool _isDue(_Film film, DateTime now) =>
      !film.waitsForWord && !_isAhead(film.notBefore, now);

  bool _mayStart(_Film film, DateTime now) {
    if (film.isAtWork || !_isDue(film, now)) return false;
    final site = _sites[film.site]!;
    if (_isAhead(site.busyUntil, now)) return false;
    final isFree = !_isAtWork(film.site);
    if (site.toAskAlone.firstOrNull case final first?) {
      return isFree && film.id == first;
    }
    if (site.isOneByOne && !isFree) return false;
    if (site.busyUntil != null) {
      return site.asked == null && film == _nextToAsk(film.site, site, now);
    }
    return true;
  }

  /// The one behind the last that was asked, so that a dead link among them
  /// doesn't hold up the others.
  _Film? _nextToAsk(String name, _Site site, DateTime now) {
    final waiting = _inOrder.where(
      (film) => film.site == name && !film.isAtWork && _isDue(film, now),
    );
    final last = site.lastAsked;
    return waiting.firstWhereOrNull((film) => film.id == site.wanted) ??
        waiting.firstWhereOrNull(
          (film) => last == null || _Film.compare(film, last) > 0,
        ) ??
        waiting.firstOrNull;
  }
}

final class _Film {
  _Film(this.id, {required this.added, required this.site});

  final String id;
  final DateTime added;
  final String site;
  DateTime? notBefore;

  /// Whether no time lets it start, only a word from outside.
  bool waitsForWord = false;
  bool isAtWork = false;

  static int compare(_Film a, _Film b) {
    final byTime = a.added.compareTo(b.added);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }
}

/// What a site allows.
final class _Site {
  /// Whether it gives one film at a time.
  bool isOneByOne = false;

  /// Until when, when an engine before this one has found that out.
  DateTime? oneByOneUntil;

  /// The films that it has refused beside another one, in that order.
  final Set<String> toAskAlone = {};

  /// Until when it has said that it is busy. It stays so until it gives
  /// something, and then one film at a time is asked.
  DateTime? busyUntil;

  /// Whether it was giving another film when it said so.
  bool isBusyBeside = false;

  /// How long it was to be left alone, when a person's start came in between.
  DateTime? heldUntil;

  /// The film that is being asked for meanwhile.
  String? asked;

  /// Whether it is asked for because the person has started it.
  bool isOrdered = false;

  /// The last one that was asked.
  _Film? lastAsked;

  /// The one that the person has started since.
  String? wanted;

  /// What the person has started is over: the others wait as long as before.
  void waitOn() {
    busyUntil = heldUntil ?? busyUntil;
    heldUntil = null;
    isOrdered = false;
  }
}
