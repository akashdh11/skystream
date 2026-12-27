import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import '../files/engine_disk.dart';
import '../files/journal.dart';
import '../files/mark.dart';
import '../files/part_record.dart';
import '../files/places.dart';
import '../files/stream_parts.dart';
import '../files/stream_stand.dart';
import '../files/versioned_file.dart';
import '../hls/hls_list.dart';
import '../hls/joiner.dart';
import '../hls/mp4_joiner.dart';
import '../hls/ts_joiner.dart';
import '../hls/ts_packets.dart';
import '../plain.dart';
import '../port.dart';
import 'ahead_room.dart';
import 'answer.dart';
import 'asker.dart';
import 'ending.dart';
import 'part.dart';
import 'part_fetch.dart';
import 'run.dart';
import 'site_cookies.dart';
import 'stop_sign.dart';
import 'stream_lists.dart';

/// Loads one stream, and makes one file of it: from the lists of its link to its
/// place (plan 5D, R1 and R7 to R10).
///
/// Its parts are fetched several at a time, and joined and written in their
/// order. The journal then says after which part the file stands and all that
/// the next one needs ([StreamStand]), so a kill costs the parts under way.
///
/// **Nothing is left out.** A part that doesn't come, or that can't be joined,
/// ends the run: a film with a hole that nobody mentions is worse.
///
/// **And nothing is taken for a part that is none.** Where a link has died, some
/// sites answer each of its addresses with one and the same clip. So two parts
/// in a row that are the same bytes are as good as a refusal, and the first of
/// them, which is in the file by then, goes again ([_takeBack]).
final class StreamRun extends DownloadRun {
  /// All streams share one [room] for what waits for its turn. Without one this
  /// run has its own. How many [lines] the site gives is kept by whoever runs
  /// the film again.
  StreamRun(
    super.folder,
    super.recipe, {
    required this._asker,
    AheadRoom? room,
    LinesGiven? lines,
    super.limits,
    super.isInCompany,
    super.mayOpen,
    super.onStep,
    super.closing,
  }) : _room = room ?? AheadRoom(() => limits.aheadBytes),
       _lines = lines ?? LinesGiven();

  final Asker _asker;
  final AheadRoom _room;
  final LinesGiven _lines;
  final StopSign _stop = StopSign();
  final SiteCookies _cookies = SiteCookies();
  late final PartSource _source = PartSource(
    _asker,
    SiteLink.ofLists(recipe),
    cookies: _cookies,
    room: _room,
    limits: limits,
    aside: aside,
    isInCompany: () => isInCompany() || connections > 1,
    onBytes: _came,
  );

  /// What the lists have said. It counts until a part is refused.
  StreamParts? _parts;

  /// Whether [_parts] stand on the disk.
  bool _areKept = false;

  /// Whether the lists may be read once more when a part is refused: when they
  /// come from the disk, or have brought a part since they were read.
  bool _mayReadAgain = false;

  /// How often it had been aside when the lists were read ([Aside.times]).
  int _readIn = 0;

  /// Whether it has rested since. Addresses can die in that time.
  bool get _hasRested => aside.times != _readIn;

  /// Ends when it leaves its lines while it waits for a part.
  Completer<void>? _left;

  /// How many breaks lie before each part: the picture's, then each sound's.
  List<List<int>> _breaks = const [];

  /// When each part of the same lists begins.
  List<List<Duration>> _starts = const [];

  /// In which order the parts are needed, and which one is next.
  List<({int? sound, int part})> _steps = const [];
  int _next = 0;

  /// The parts that are fetched or wait for their turn, by their step.
  final Map<int, PartFetch> _ahead = {};

  /// How often each step has come damaged.
  final Map<int, int> _damaged = {};

  /// In place of a step: the headers that an mp4 begins with.
  static const int _heads = -1;

  Joiner? _joiner;

  /// The file `places`, for an mp4.
  Places? _places;

  /// How many parts of the picture are written, how long the file is with them
  /// and how long they play.
  int _count = 0;
  int _length = 0;
  Duration _time = Duration.zero;

  /// Whether the file is this stream's, from its first byte on.
  bool _isBegun = false;

  /// Whether what is there has been compared with [_parts], and is another
  /// film's. It stays until the first part of these has come.
  bool _isAnother = false;

  /// What the journal may say, once the bytes are safe.
  StreamStand? _stand;

  /// What came last of each list, the picture's first.
  List<_LastPart> _last = const [];

  /// How many parts were there when the lists were last read anew. When the new
  /// addresses have led no further, they are refused as well.
  int _readBehind = -1;

  /// The step that was refused beside others, while it is asked for alone.
  int? _alone;
  int _received = 0;

  @override
  int get bytes =>
      (part?.have.bytes ?? 0) +
      _ahead.values.fold(0, (sum, fetch) => sum + fetch.held);

  /// The film's size when all of it is there, and a guess before that: as large
  /// as makes what is written the share of the playing time that it is.
  @override
  int? get total => super.total ?? _guess;

  @override
  bool get isSizeGuess => super.total == null && _guess != null;

  int? get _guess {
    final parts = _parts;
    if (parts == null) return part?.journal.stream?.total;
    final all = parts.length.inMilliseconds;
    final there = _time.inMilliseconds;
    return there > 0
        ? math.max(_length, _length * all ~/ there)
        : parts.sizeGuess;
  }

  @override
  int get connections => math.max(1, _open);

  int get _open => _ahead.values.where((fetch) => !fetch.isOver).length;

  @override
  int get received => _received;

  @override
  bool get isArriving => _received > 0;

  @override
  bool get wantsOne => _lines.isOne;

  @override
  bool get isStopped => _stop.isGiven;

  @override
  void halt() {
    _stop.give();
    _ahead.values.forEach(_letGo);
    _source.leave().ignore();
  }

  static void _letGo(PartFetch fetch) => fetch.letGo();

  /// Its parts are small. What has come of them waits in memory, and where a
  /// site gives no stretch only that much comes once more.
  @override
  bool get canStepAside => true;

  @override
  void leaveLines() {
    _source.leaveLines();
    if (_left case final left? when !left.isCompleted) left.complete();
  }

  /// The places first, as always ([_syncWhenDue]).
  @override
  Future<void> keepAll(Part part) async {
    await _places?.sync();
    await super.keepAll(part);
  }

  /// Leaves the lines, and makes the places last that the journal is about to
  /// count.
  @override
  Future<void> leave() async {
    _dropAhead();
    await _source.leave();
    final places = _places;
    _places = null;
    if (places == null) return;
    try {
      await places.sync();
    } on DiskException {
      // The journal goes on saying what was there before.
      _stand = null;
    }
    try {
      await places.close();
    } on DiskException {
      // What counts was synced.
    }
  }

  /// Adds how far the file is, as soon as the journal lists all of that.
  @override
  Journal further(Journal journal) => switch (_stand) {
    final stand? when stand.isIn(journal.have) =>
      journal.withStream(stand).broughtBy(recipe.linkMark),
    _ => journal,
  };

  @override
  Future<FilmEnd> load(Part part) async {
    _parts = null;
    _joiner = null;
    while (true) {
      if (isStopped) return const FilmPaused();
      try {
        final end = part.size != null && part.firstGap == null
            ? await _putIntoPlace(part)
            : _parts == null
            ? await _findParts(part)
            : _joiner == null
            ? await _begin(part)
            : _next < _steps.length
            ? await _takeNext(part)
            : await _finish(part);
        if (end != null) return end;
      } on PartCutShort {
        // Somebody has cut the part. What the journal says of it is no longer
        // true, so it begins anew.
        await leave();
        await part.sync();
        _joiner = null;
      }
    }
  }

  // -- Its lists -------------------------------------------------------------

  /// Takes up the lists that are kept, or reads the link's.
  Future<FilmEnd?> _findParts(Part part) async {
    final kept = switch (await folder.streamParts(recipe.id)) {
      FileFound(:final value) => value,
      _ => null,
    };
    if (kept != null && kept.link == recipe.linkMark) {
      _take(kept, areKept: true);
      _mayReadAgain = true;
      return null;
    }
    final stand = part.journal.stream;
    final isTheirs =
        kept != null && stand != null && _isOf(part, stand, by: kept);
    return _read(
      part,
      before: isTheirs ? kept : null,
      stand: isTheirs ? stand : null,
    );
  }

  /// Whether the file is as [stand] says, and the parts are counted [by] these.
  static bool _isOf(Part part, StreamStand stand, {required StreamParts by}) =>
      stand.list == by.id && stand.isIn(part.have);

  /// Reads the lists of the link. When they cut the same film as those [before],
  /// by which the file is as [stand] says, it goes on, if what came last is the
  /// same as well ([_goOnWith]). Else it begins anew, but not for a mere clip.
  Future<FilmEnd?> _read(
    Part part, {
    required StreamParts? before,
    required StreamStand? stand,
  }) async {
    await rest(part);
    if (isStopped) return const FilmPaused();
    _readIn = aside.times;
    _mayReadAgain = false;
    _isAnother = false;
    final text = await folder.madeUpList(recipe.id, link: recipe.linkMark);
    final look = await StreamLists(_asker, cookies: _cookies).look(
      SiteLink.ofLists(recipe),
      recipe.wish,
      mark: recipe.linkMark,
      text: text,
      inCompany: isInCompany(),
      stop: _stop,
    );
    if (isStopped) return const FilmPaused();
    switch (look) {
      case StreamRefused():
        return const FilmStopped(StopReason.playlist);
      case StreamIsFilm(:final link):
        return FilmIsWhole(link, cookies: _cookies, isMadeUp: text != null);
      case StreamNotRead(:final verdict, :final isHeldBack):
        return _endOf(verdict, isHeldBack: isHeldBack);
      case StreamFound(:final parts)
          when before != null &&
              stand != null &&
              parts.length < before.length * limits.clipShare &&
              !isJustChosen(part.journal):
        // Many a dead link has the list of a short clip. What is there isn't
        // given up for that.
        return _endOf(
          Refused(status: 200, inCompany: isInCompany()),
          isHeldBack: false,
        );
      case StreamFound(:final parts):
        // Another film, unless it turns out to be a clip ([_clear]).
        if (before == null || stand == null || !parts.cutsLike(before)) {
          _take(parts);
          _isAnother = before != null && stand != null;
          _joiner = null;
          return null;
        }
        return _goOnWith(parts, part, before: before, stand: stand);
    }
  }

  /// Goes on with the other list [parts] where the file is as [stand] says, if
  /// what came last is the same there. The very last can be a clip, which only
  /// the part behind it would have shown: then the file goes back to before that,
  /// if what came last until then is the same.
  Future<FilmEnd?> _goOnWith(
    StreamParts parts,
    Part part, {
    required StreamParts before,
    required StreamStand stand,
  }) async {
    for (final stood in [stand, ?stand.before]) {
      if (stood.parts == 0) continue;
      final others = await _othersIn(parts, stood);
      if (isStopped) return const FilmPaused();
      switch (others) {
        case Came(it: []):
          await _goBackTo(part, stood);
          final same = parts.after(before);
          await folder.writeStreamParts(recipe.id, same);
          _take(same, areKept: true);
          return null;
        case Came(it: [final other, ...]):
          // The one that has just come can be the clip as well. Nothing goes for
          // that.
          if (await _endOfClip(other.list, other.part) case final end?) {
            return end;
          }
        case CameDamaged():
          // Under a lock a clip only looks damaged.
          return await _endOfClip(parts.picture, stood.parts - 1) ??
              _endOfLook(others);
        case NotCame(verdict: Refused()) when _hasRested:
          // The addresses of this list have died during the rest.
          return _read(part, before: before, stand: stand);
        case final NotHere not:
          return _endOfLook(not);
      }
    }
    _take(parts);
    _isAnother = true;
    _joiner = null;
    return null;
  }

  /// The first one that isn't the same in the list [parts] among the last parts
  /// that have come when the file is as [stood], of the picture and of each
  /// sound. None when all are.
  Future<Fetched<List<({HlsMedia list, int part})>>> _othersIn(
    StreamParts parts,
    StreamStand stood,
  ) async {
    for (final (list, part, mark) in [
      (parts.picture, stood.parts - 1, stood.last),
      for (final (k, (:part, :mark)) in stood.sounds.indexed)
        if (mark != null) (parts.sounds[k].list, part, mark),
    ]) {
      switch (await _markAt(list.parts[part])) {
        case Came(:final it):
          if (it != mark) return Came([(list: list, part: part)]);
        case final NotHere not:
          return not;
      }
    }
    return const Came([]);
  }

  /// By what [part] is known again, which is fetched for that alone.
  Future<Fetched<String>> _markAt(HlsPart part) async {
    final fetch = _source.fetch(part)..takesItsTurn();
    final fetched = await fetch.done;
    fetch.letGo();
    return switch (fetched) {
      Came(:final it) => Came(_markOf(it.bytes)),
      final NotHere not => not,
    };
  }

  /// How the run ends when a part that was only to be looked at isn't here. What
  /// is there stays.
  FilmEnd _endOfLook(NotHere not) => switch (not) {
    NotCame(:final verdict, :final isHeldBack) => _endOf(
      verdict,
      isHeldBack: isHeldBack,
    ),
    CameTooLarge() => const FilmStopped(StopReason.playlist),
    CameDamaged() ||
    NotWanted() => _cutBy(const TryAgain(TryAgainReason.notUnderstood)),
  };

  void _take(StreamParts parts, {bool areKept = false}) {
    _parts = parts;
    _areKept = areKept;
    _source.forget();
    _damaged.clear();
    _starts = [
      startsOf(parts.picture),
      for (final sound in parts.sounds) startsOf(sound.list),
    ];
    _breaks = [
      stretchesOf(parts.picture),
      for (final sound in parts.sounds)
        stretchesOf(sound.list, picture: parts.picture),
    ];
  }

  // -- Its file --------------------------------------------------------------

  /// Takes up the file where the journal says that it stands, or prepares a new
  /// one. What is there stays until the first part of that has come.
  Future<FilmEnd?> _begin(Part part) async {
    final parts = _parts!;
    final stand = part.journal.stream;
    _dropAhead();
    _count = 0;
    _length = 0;
    _time = Duration.zero;
    if (stand != null && _isOf(part, stand, by: parts)) {
      if (await _joinerOf(stand) case final joiner?) {
        if (part.have.end > stand.length || part.size != null) {
          await part.cutBackTo(
            stand.length,
            change: (journal) => journal.sized(null),
          );
        }
        _joiner = joiner;
        _isBegun = true;
        _count = stand.parts;
        _length = stand.length;
        _stand = stand;
        // Nobody knows any more how the file stood before each of these.
        final before = stand.before ?? stand.withBefore(null);
        _last = [
          _LastPart(
            part: stand.parts - 1,
            mark: stand.last,
            stood: {stand.parts - 1: before},
          ),
          for (var k = 0; k < parts.sounds.length; k++)
            switch (stand.sounds.elementAtOrNull(k)) {
              // It can have come a moment early, with nothing of it in the file.
              (:final part, mark: final mark?) => _LastPart(
                stood: {joiner.soundFrom(k): before, part: before},
                marks: {part: mark},
              ),
              _ => _LastPart(stood: {joiner.soundFrom(k): before}),
            },
        ];
        _goOn();
        return null;
      }
    }

    final Joiner joiner;
    if (parts.isMp4) {
      final heads = <Uint8List>[];
      for (final list in [
        parts.picture,
        for (final sound in parts.sounds) sound.list,
      ]) {
        switch (await _source.head(list.parts.first.head!)) {
          case Came(:final it):
            heads.add(it);
          case final NotHere not:
            return _after(not, part);
        }
      }
      if (isStopped) return const FilmPaused();
      final [head, ...soundHeads] = heads;
      final inTs = heads.where(isTsHead).length;
      if (inTs > 0 && inTs < heads.length) {
        return _afterFault(JoinFault.anotherFormat, part);
      }
      try {
        joiner = inTs > 0
            ? _tsJoiner()
            : Mp4Joiner(
                head: head,
                soundHeads: soundHeads,
                languages: [for (final sound in parts.sounds) sound.language],
                parts: parts.picture.parts.length,
              );
      } on JoinFault catch (fault) {
        return _afterFault(fault, part);
      }
    } else {
      joiner = _tsJoiner();
    }
    _joiner = joiner;
    _isBegun = false;
    _last = [for (var k = 0; k <= parts.sounds.length; k++) _LastPart()];
    _goOn();
    return null;
  }

  TsJoiner _tsJoiner() => TsJoiner(
    languages: [for (final sound in _parts!.sounds) sound.language],
    length: _parts!.picture.reach,
  );

  /// The joiner as [stand] says, with the places that it needs. Null when one of
  /// the two can't be read any more.
  Future<Joiner?> _joinerOf(StreamStand stand) async {
    final parts = _parts!;
    try {
      // Only an mp4 has something in front that is filled in at the end.
      if (stand.room.isEmpty) {
        return TsJoiner.fromPlain(
          stand.joiner,
          languages: [for (final sound in parts.sounds) sound.language],
          length: parts.picture.reach,
        );
      }
      final joiner = Mp4Joiner.fromPlain(stand.joiner);
      _places = await folder.openPlaces(recipe.id, count: stand.parts);
      return _places == null ? null : joiner;
    } on NotReadable {
      return null;
    }
  }

  /// Works out what is needed next, from what is written.
  void _goOn() {
    final parts = _parts!;
    final joiner = _joiner!;
    _alone = null;
    _time = parts.picture.parts
        .take(_count)
        .fold(Duration.zero, (sum, part) => sum + part.time);
    _next = 0;
    _steps = joinOrder(
      parts.picture,
      [for (final sound in parts.sounds) sound.list],
      from: _count,
      soundsFrom: [
        for (var k = 0; k < parts.sounds.length; k++) joiner.soundFrom(k),
      ],
    ).toList();
  }

  /// Takes the next part, once it is there, and writes what it became.
  Future<FilmEnd?> _takeNext(Part part) async {
    _fetchMore();
    final step = _next;
    final fetch = _ahead[step]!;
    final left = _left = Completer<void>();
    if (aside.isOn) left.complete();
    await Future.any([fetch.done, left.future]);
    if (!fetch.isOver) await rest(part, orUntil: fetch.done);
    final fetched = await fetch.done;
    if (isStopped) return const FilmPaused();
    switch (fetched) {
      case Came(:final it):
        if (_alone == step) {
          // The site gives it, but not beside others.
          _alone = null;
          _lines.fell(mayOpen());
        } else {
          _lines.came();
        }
        final needed = _steps[step];
        final mark = _markOf(it.bytes);
        if (_isRepeated(needed, mark)) return _takeBack(part, needed);
        try {
          final end = await _join(part, needed, it, mark);
          if (end != null) return end;
        } on JoinFault catch (fault) {
          return _afterFault(fault, part, step: step);
        }
        _ahead.remove(step)?.letGo();
        _next++;
        _mayReadAgain = true;
        await _syncWhenDue(part);
        return null;
      case NotCame() when fetch.hadCompany && _alone == null:
        // That can be meant for the company. Alone it is a verdict.
        await _goOnAlone(step);
        return null;
      case final NotHere not:
        _alone = null;
        _ahead.remove(step)?.letGo();
        return _after(not, part, step: step);
    }
  }

  /// Joins what has come for [step], known by its [mark], and writes it when it
  /// is of the picture. Throws a [JoinFault], with which nothing has changed.
  Future<FilmEnd?> _join(
    Part part,
    ({int? sound, int part}) step,
    StreamPart it,
    String mark,
  ) async {
    final joiner = _joiner!;
    final stood = _isBegun && _stand != null
        ? _stand!.withBefore(null)
        : StreamStand.nothing(_parts!.id);
    if (step.sound case final sound?) {
      final hasTime = joiner.addSound(sound, step.part, it);
      // Frames that don't say when they are heard are the same bytes in all of a
      // long silence.
      _last[sound + 1].add(step.part, mark, stood, isOnlyOne: hasTime);
      return null;
    }
    final joined = joiner.addPicture(it);
    if (!_isBegun) {
      final end = await _clear(part);
      if (end != null) return end;
    }
    await _write(part, _length, joined.bytes);
    _places?.add(joined.place);
    _length += joined.bytes.length;
    _count = step.part + 1;
    _time += _parts!.picture.parts[step.part].time;
    // Parts with nothing in them are all alike.
    final isEmpty = joined.bytes.isEmpty;
    _last.first.add(step.part, mark, stood, isOnlyOne: !isEmpty);
    _stand = StreamStand(
      list: _parts!.id,
      parts: _count,
      length: _length,
      joiner: joiner.toPlain(),
      room: joiner.room,
      last: mark,
      sounds: [
        for (var k = 0; k < _parts!.sounds.length; k++)
          (part: math.max(0, _last[k + 1].part), mark: _last[k + 1].lastMark),
      ],
      total: _guess,
      before: _before(),
    );
    return null;
  }

  // -- The same clip in the place of each part --------------------------------

  /// Whether what has come for [step] is what came for the part before it, by its
  /// [mark], although the list has them at two places. No two parts of a film
  /// are: each says when it is seen or heard. Over a break a list may repeat a
  /// slate.
  bool _isRepeated(({int? sound, int part}) step, String mark) {
    final (:sound, part: index) = step;
    final last = _last[sound == null ? 0 : sound + 1];
    final list = sound == null ? _parts!.picture : _parts!.sounds[sound].list;
    return last.part == index - 1 &&
        last.mark == mark &&
        _areApart(list, index - 1, index);
  }

  /// Whether the parts [one] and [next] of [list] follow each other without a
  /// break, and lie at two places. Where they have the same address, the list
  /// means the same bytes.
  static bool _areApart(HlsMedia list, int one, int next) {
    if (one < 0 || next >= list.parts.length) return false;
    final a = list.parts[one], b = list.parts[next];
    return !b.isAfterBreak && (a.address != b.address || a.range != b.range);
  }

  /// How the file stood before the first part that may still turn out to be a
  /// clip: the picture's last one, or one of a sound that is in the file.
  StreamStand _before() {
    final picture = _last.first..forget(before: _count - 1);
    var first = picture.stoodBefore(_count - 1)!;
    for (var k = 0; k < _parts!.sounds.length; k++) {
      final from = _joiner!.soundFrom(k);
      final last = _last[k + 1]..forget(before: from);
      final stood = last.stoodBefore(from);
      if (stood != null && stood.parts < first.parts) first = stood;
    }
    return first;
  }

  /// What follows when the part of [step] is the same as the one before it: the
  /// link is dead, and the site sends something else in the place of all that it
  /// names. The first of the two was taken for a part, so the file goes back to
  /// where it was without it, and the next link gives that part anew.
  Future<FilmEnd?> _takeBack(Part part, ({int? sound, int part}) step) async {
    final row = step.sound == null ? 0 : step.sound! + 1;
    var stood = _last[row].stoodBefore(step.part - 1)!;
    // The last part of another list can be a clip as well, which nobody knows
    // yet.
    if (_stand?.before case final older? when older.parts < stood.parts) {
      stood = stood.withBefore(older);
    }
    if (_isBegun) await _goBackTo(part, stood);
    _joiner = null;
    // A new list can have new addresses, as for any refusal.
    return _after(NotCame(_aClip), part);
  }

  /// Takes the file back to where it was as [stood] says, which can be where it
  /// is. The next step begins there ([_begin]).
  Future<void> _goBackTo(Part part, StreamStand stood) async {
    // What stays must be safe before the journal goes back to it.
    await _places?.sync();
    await part.sync(change: further);
    await _places?.close();
    _places = null;
    final isEmpty = stood.parts == 0;
    await part.cutBackTo(
      stood.length,
      change: (journal) =>
          journal.sized(null).withStream(isEmpty ? null : stood),
    );
    _stand = isEmpty ? null : stood;
    _count = stood.parts;
    _joiner = null;
  }

  /// The verdict on a clip in the place of a part.
  Refused get _aClip => Refused(status: 200, inCompany: isInCompany());

  /// Whether [list] leads to one clip in the place of its parts. Two of them in
  /// a row show that, without a break between them: those that are the nearest to
  /// the part [near]. They are compared as they come, since nobody locks such a
  /// clip, and need not fit the film.
  Future<Fetched<bool>> _isClip(HlsMedia list, int near) async {
    final last = list.parts.length - 1;
    final one = [
      for (var off = 0; off <= last; off++) ...[near + off, near - 1 - off],
    ].where((one) => _areApart(list, one, one + 1)).firstOrNull;
    if (one == null) return const Came(false);
    await _leaveOthers();
    final marks = <String>{};
    for (final HlsPart(:address, :time, :range) in [
      list.parts[one],
      list.parts[one + 1],
    ]) {
      switch (await _markAt(HlsPart(address, time: time, range: range))) {
        case Came(:final it):
          marks.add(it);
        case final NotHere not:
          return not;
      }
    }
    return Came(marks.length == 1);
  }

  /// How the run ends when [list] leads to one clip near the part [near], or to
  /// nothing. Null when it leads to parts.
  Future<FilmEnd?> _endOfClip(HlsMedia list, int near) async {
    final isClip = await _isClip(list, near);
    if (isStopped) return const FilmPaused();
    return switch (isClip) {
      Came(it: true) => _endOf(_aClip, isHeldBack: false),
      Came() => null,
      final NotHere not => _endOfLook(not),
    };
  }

  /// The picture's last part that is there, or was before this list came.
  int _lastThere(Part part) {
    final there = (_stand ?? part.journal.stream)?.parts ?? 0;
    return math.min(math.max(there, 1), _parts!.picture.parts.length) - 1;
  }

  /// Gives up what was at the part's place, now that the first part of this
  /// stream has come, and writes the file's beginning.
  Future<FilmEnd?> _clear(Part part) async {
    final parts = _parts!;
    final journal = part.journal;
    final isAnother = part.have.isNotEmpty;
    final isChosen = isJustChosen(journal);
    if (isAnother) {
      // What is there isn't given up for a clip.
      final end = await _endOfClip(parts.picture, _lastThere(part));
      if (end != null) return end;
      if (!isChosen && !mayBeginAnew(journal)) {
        return const FilmStopped(StopReason.other);
      }
    }
    if (!_areKept) {
      // From here on the journal's old count is none of these parts'.
      await folder.writeStreamParts(recipe.id, parts);
      _areKept = true;
    }
    Journal cleared(Journal journal) => journal
        .withStream(null)
        .sized(null)
        .withRestarts(
          isChosen
              ? 0
              : isAnother
              ? journal.restarts + 1
              : journal.restarts,
        )
        .broughtBy(recipe.linkMark);
    _stand = null;
    if (isAnother) {
      _readBehind = -1;
      await part.cutBackTo(0, change: cleared);
    } else {
      await part.note(cleared);
    }
    await _places?.close();
    _places = _joiner is Mp4Joiner
        ? await folder.openPlaces(recipe.id, count: 0)
        : null;
    final begin = _joiner!.begin();
    var at = 0;
    for (final (:from, :to) in [
      ..._joiner!.room,
      (from: begin.length, to: begin.length),
    ]) {
      final end = math.min(from, begin.length);
      if (end > at) await _write(part, at, begin.sublist(at, end));
      at = math.max(at, to);
    }
    _length = begin.length;
    _isBegun = true;
    return null;
  }

  /// Writes the file's end and what was left free, and with that it is whole.
  Future<FilmEnd?> _finish(Part part) async {
    await _places?.sync();
    final JoinedEnd end;
    try {
      end = _joiner!.finish(await _places?.all() ?? const <JoinedPlace>[]);
    } on JoinFault catch (fault) {
      return _afterFault(fault, part);
    }
    final (:tail, :fill) = end;
    await _write(part, _length, tail);
    for (final (:at, :bytes) in fill) {
      await _write(part, at, bytes);
    }
    final size = _length + tail.length;
    await part.sync(change: (journal) => further(journal).sized(size));
    return null;
  }

  Future<FilmEnd> _putIntoPlace(Part part) async {
    final size = part.size!;
    final first = await part.read(0, limits.firstLookBytes);
    return FilmDone(
      await part.putIntoPlace(endingByBytes(first) ?? '.ts'),
      size: size,
    );
  }

  /// Writes what of [bytes] isn't there yet: a kill can have come between two
  /// stretches that are only filled in at the end.
  Future<void> _write(Part part, int at, Uint8List bytes) async {
    var done = 0;
    while (done < bytes.length) {
      final (:isThere, :to) = part.have.stretchAt(at + done);
      final end = math.min(
        math.min(bytes.length, to == null ? bytes.length : to - at),
        isThere ? bytes.length : done + limits.stretchBytes,
      );
      if (!isThere) {
        await part.write(at + done, Uint8List.sublistView(bytes, done, end));
      }
      done = end;
    }
  }

  /// The places first: the journal must never count one that isn't there.
  Future<void> _syncWhenDue(Part part) async {
    if (!part.syncIsDue) return;
    await _places?.sync();
    await part.syncWhenDue(change: further);
  }

  // -- Its lines -------------------------------------------------------------

  /// Opens as many lines as there may be, for the parts that are needed next.
  void _fetchMore() {
    if (isStopped || _steps.isEmpty) return;
    // Where one of several was refused, no more are sent after it. What that
    // means is found out when its turn comes.
    final hasFailed = _ahead.values.any((fetch) => fetch.hasFailed);
    final lines = _alone != null ? 1 : math.max(1, _lines.of(mayOpen()));
    for (var step = _next; step < _steps.length; step++) {
      final isNext = step == _next;
      if (_ahead[step] case final fetch?) {
        if (isNext) fetch.takesItsTurn();
        continue;
      }
      if (!isNext && (hasFailed || _open >= lines || _room.isFull)) return;
      final (:sound, part: index) = _steps[step];
      final list = sound == null ? _parts!.picture : _parts!.sounds[sound].list;
      final row = sound == null ? 0 : sound + 1;
      final fetch = _ahead[step] = _source.fetch(
        list.parts[index],
        stretch: _breaks[row][index],
        at: _starts[row][index],
      );
      if (isNext) fetch.takesItsTurn();
      _watch(fetch).ignore();
    }
  }

  /// Puts another part on the line of [fetch] when that has come.
  Future<void> _watch(PartFetch fetch) async {
    if (_open > 1) {
      for (final open in _ahead.values) {
        if (!open.isOver) open.hadCompany = true;
      }
    }
    await fetch.done;
    if (_ahead.containsValue(fetch)) _fetchMore();
  }

  /// Asks for [step] alone.
  Future<void> _goOnAlone(int step) {
    _alone = step;
    return _leaveOthers();
  }

  /// Leaves all lines but for what has come already, and waits until the site
  /// has forgotten them.
  Future<void> _leaveOthers() async {
    if (_ahead.values.every((fetch) => fetch.isOver && !fetch.hasFailed)) {
      return;
    }
    for (final step in [..._ahead.keys]) {
      final fetch = _ahead[step]!;
      if (fetch.isOver && !fetch.hasFailed) continue;
      _ahead.remove(step);
      fetch.letGo();
    }
    await _stop.rest(limits.cutPause);
  }

  void _dropAhead() {
    _ahead.values.forEach(_letGo);
    _ahead.clear();
  }

  void _came(int count) {
    _received += count;
    tell(FilmStep.served);
    if (_joiner != null) tell(FilmStep.grows);
  }

  // -- What goes wrong -------------------------------------------------------

  /// What follows when something that is needed now isn't there: of the part of
  /// [step], or of the headers for all. Null means that it is tried anew.
  Future<FilmEnd?> _after(NotHere not, Part part, {int step = _heads}) async {
    if (isStopped) return const FilmPaused();
    switch (not) {
      case NotCame(verdict: Refused())
          when (_hasRested || _mayReadAgain && _count > _readBehind) &&
              (_isBegun || !_isAnother):
        // The addresses in a list die earlier than the link itself. Beside
        // another film of the site only new ones show what a refusal means. Not
        // where the list is another film's than what is there: the next one
        // would no longer be compared with that.
        _dropAhead();
        _readBehind = _count;
        return _read(part, before: _parts, stand: _count > 0 ? _stand : null);
      case NotCame(:final verdict, :final isHeldBack):
        return _endOf(verdict, isHeldBack: isHeldBack);
      case CameTooLarge():
        return const FilmStopped(StopReason.playlist);
      case CameDamaged():
        return _afterFault(JoinFault.broken, part, step: step);
      case NotWanted():
        // Only a stop does that.
        return const FilmPaused();
    }
  }

  /// What follows a [fault] in what has come for the next step. A damaged part
  /// is fetched a few times more, with its key.
  Future<FilmEnd?> _afterFault(
    JoinFault fault,
    Part part, {
    int step = _heads,
  }) async {
    if (fault == JoinFault.broken) {
      final times = _damaged[step] = (_damaged[step] ?? 0) + 1;
      if (times < limits.damagedMost) {
        _ahead.remove(step)?.letGo();
        _source.forget();
        return null;
      }
    }
    // A dead link's clip can be of any kind, and is damaged where the parts have
    // a lock.
    final (:sound, part: index) = step == _heads
        ? (sound: null, part: _lastThere(part))
        : _steps[step];
    final list = sound == null ? _parts!.picture : _parts!.sounds[sound].list;
    final isClip = await _isClip(list, index);
    if (isStopped) return const FilmPaused();
    switch (isClip) {
      case Came(it: true):
        return _after(NotCame(_aClip), part);
      case NotCame(verdict: Refused()) && final not:
        return _after(not, part);
      case _:
    }
    if (fault == JoinFault.anotherFormat && _parts!.isCarriedOn) {
      // The file's beginning is another link's. By itself this one can still have
      // one format from its beginning to its end, so it gets a file of its own.
      _take(_parts!.begunAnew());
      _joiner = null;
      return null;
    }
    return FilmStopped(
      fault == JoinFault.broken ? StopReason.other : StopReason.playlist,
    );
  }

  /// How the run ends with this [verdict] on something that it needs.
  FilmEnd _endOf(Verdict verdict, {required bool isHeldBack}) =>
      switch (verdict) {
        TryAgain() => _cutBy(verdict),
        BotCheck() => const FilmStopped(StopReason.botCheck),
        Refused(inCompany: true) => const FilmRefusedInCompany(),
        // No other link would help: the site wants a sign-in that we don't hand
        // to a host that only a list has named.
        Refused(status: 401 || 403) when isHeldBack => const FilmStopped(
          StopReason.playlist,
        ),
        PlaylistInstead() => const FilmStopped(StopReason.playlist),
        // A film in the place of a list is as good as a refusal.
        Refused() ||
        FilmFollows() ||
        AskAgain() => const FilmStopped(StopReason.refused),
      };

  /// What is there stays, however the site gives it.
  FilmCut _cutBy(TryAgain why) => cutBy(why, ranges: true);

  /// By what a part is known again. All of it would take a weak TV as long as
  /// opening its lock.
  static String _markOf(Uint8List bytes) => markOf([
    '${bytes.length} '.codeUnits,
    Uint8List.sublistView(bytes, 0, math.min(bytes.length, _marked)),
    Uint8List.sublistView(bytes, math.max(0, bytes.length - _marked)),
  ]);

  static const int _marked = 256 * 1024;
}

/// What has come last of one of a stream's lists, and how the file stood before
/// that.
final class _LastPart {
  _LastPart({
    this.part = -1,
    this.mark,
    Map<int, StreamStand> stood = const {},
    Map<int, String> marks = const {},
  }) : _stood = {...stood},
       _marks = {...marks};

  /// The last part, and by what it is known when it comes twice. Null when
  /// others can be the same.
  int part;
  String? mark;

  /// How the file stood before each part of which something can be in it.
  final Map<int, StreamStand> _stood;

  /// By what each of them is known again.
  final Map<int, String> _marks;

  /// In place of a mark, when a part has come twice and one of the two was
  /// something else, a dead link's clip for example. The file can have some of
  /// either, so no other list may go on behind it.
  static const String _notOne = '';

  /// Notes that [part] has come, known by its [mark], when the file was as
  /// [stood]. One that comes once more after a stop had been in the file before
  /// that. [isOnlyOne] says whether no other part can be the same.
  void add(
    int part,
    String mark,
    StreamStand stood, {
    required bool isOnlyOne,
  }) {
    _stood.putIfAbsent(part, () => stood);
    _marks[part] = switch (_marks[part]) {
      final first? when first != mark => _notOne,
      _ => mark,
    };
    this
      ..part = part
      ..mark = isOnlyOne ? mark : null;
  }

  StreamStand? stoodBefore(int part) => _stood[part];

  /// By what the last part is known again, also when others can be the same.
  String? get lastMark => _marks[part];

  void forget({required int before}) {
    _stood.removeWhere((part, _) => part < before);
    _marks.removeWhere((part, _) => part < before);
  }
}

/// How many lines at once a site gives one stream, as far as that has shown. It
/// outlives a run: after a pause the site is still the same.
///
/// A site that gives one line refuses a part beside others and gives the very
/// same one alone ([fell]). But so does one that has had enough for a moment, and
/// a film has a thousand parts. So half as many are tried then, and twice as many
/// again after parts that have come well; ever more seldom, where that goes
/// wrong.
final class LinesGiven {
  /// How many there may be. Null while nothing speaks against more.
  int? _most;

  /// How many parts have come well since that has changed, and how many it takes
  /// to try more.
  int _well = 0;
  int _enough = _enoughAtFirst;

  /// Whether the last change was a try of more.
  bool _hasTried = false;

  static const int _enoughAtFirst = 20;

  /// The step behind this is as many as there may be.
  static const int _mostCounted = 8;

  bool get isOne => _most == 1;

  /// How many of [lines] there may be.
  int of(int lines) => math.min(lines, _most ?? lines);

  /// A part has come.
  void came() {
    final most = _most;
    if (most == null || ++_well < _enough) return;
    _well = 0;
    _hasTried = true;
    _most = most < _mostCounted ? most * 2 : null;
    if (_most == null) _enough = _enoughAtFirst;
  }

  /// A part was refused beside others, of which there may have been [lines], and
  /// has come alone: half of them are tried from now on.
  void fell(int lines) {
    if (_most != null && _hasTried) _enough *= 2;
    _hasTried = false;
    _most = math.max(1, of(lines) ~/ 2);
    _well = 0;
  }
}
