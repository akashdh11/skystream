import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sky_net/sky_net.dart' show isPlaylist;

import '../files/journal.dart';
import '../files/part_record.dart';
import '../limits.dart';
import '../port.dart';
import 'answer.dart';
import 'asker.dart';
import 'connection.dart';
import 'ending.dart';
import 'film_body.dart';
import 'part.dart';
import 'run.dart';
import 'side_by_side.dart';
import 'site_cookies.dart';

export 'run.dart';

/// Loads one film, from where its part stands to its place.
///
/// It begins with one connection, which settles whether what is there is the
/// film that the site sends now. A large one then goes on with as many as it may
/// have, if the site gives ranges ([SideBySide]). When that goes wrong it goes on
/// with one, and only what that one is told counts.
///
/// **What stands behind each step** (plan 5B's R5 to R7): nothing is written
/// behind bytes that weren't compared with what the site sends now, and they are
/// given up only from the place on at which the two differ.
final class FilmRun extends DownloadRun {
  /// A run for what [recipe] says, or for the film at another [link] that this
  /// has led to. The [cookies] are those that were set on the way there.
  FilmRun(
    super.folder,
    super.recipe, {
    required Asker asker,
    SiteLink? link,
    SiteCookies? cookies,
    super.limits,
    super.isInCompany,
    super.mayOpen,
    super.onStep,
    super.closing,
  }) : _connect = _connector(
         asker,
         link ?? SiteLink.of(recipe),
         cookies: cookies,
         limits: limits,
       ),
       _isKnownFilm = link != null;

  final Connection Function() _connect;

  /// Whether a list has led here. A second one is none of a film's.
  final bool _isKnownFilm;

  late final Connection _connection = _connect();

  /// The place behind the last byte that this run has written itself. What lies
  /// before it needs no comparing in the same run.
  int? _written;

  /// Whether this run knows that what is there is the film that the site sends.
  bool _isSettled = false;

  /// Whether several connections didn't work out in this run.
  bool _fell = false;
  bool _wantsOne = false;

  /// The several connections, while they work.
  SideBySide? _side;

  /// The last answer that the film came with. It knows what the site calls it.
  Answered? _last;

  static Connection Function() _connector(
    Asker asker,
    SiteLink link, {
    required SiteCookies? cookies,
    required EngineLimits limits,
  }) =>
      () => Connection(asker, link, cookies: cookies, limits: limits);

  @override
  int get bytes =>
      (part?.have.bytes ?? 0) + _connection.inHand + (_side?.inHand ?? 0);

  @override
  int get connections => math.max(1, _side?.open ?? 1);

  @override
  int get received => _received + _connection.inHand + (_side?.received ?? 0);
  int _received = 0;

  @override
  bool get isArriving => _last != null;

  @override
  bool get wantsOne => _wantsOne;

  @override
  bool get isStopped => _connection.isStopped;

  @override
  void halt() {
    _connection.stop();
    _side?.stop();
  }

  @override
  Future<void> leave() => _connection.leave();

  @override
  bool get canStepAside => switch (part) {
    null => true,
    final part => part.have.isEmpty || part.journal.ranges == true,
  };

  @override
  void leaveLines() {
    _connection.hangUp();
    _side?.stop();
  }

  /// Loads what is missing, one gap after the other, and gives the film its
  /// name.
  @override
  Future<FilmEnd> load(Part part) async {
    _written = null;
    _isSettled = false;
    while (true) {
      try {
        // One that is all there only needs its name, and no line for that.
        if (part.firstGap != null) await rest(part);
        if (isStopped) return const FilmPaused();
        final end = part.firstGap == null
            ? await _putIntoPlace(part)
            : _wantsSeveral(part)
            ? await _fillSideBySide(part)
            : await _fill(part);
        if (end != null) return end;
      } on PartCutShort {
        // Somebody has cut the part. What is left counts, and is compared.
        await _connection.leave();
        await part.sync();
        _written = null;
        _isSettled = false;
      }
    }
  }

  Future<FilmEnd> _putIntoPlace(Part part) async {
    final first = await part.read(0, limits.firstLookBytes);
    final ending =
        _last?.endingOf(first) ??
        endingOf(first, addresses: [?Uri.tryParse(recipe.address)]);
    final size = part.size!;
    return FilmDone(await part.putIntoPlace(ending), size: size);
  }

  /// Whether several connections are worth it: in a large film, of which more
  /// than one piece is missing.
  bool _wantsSeveral(Part part) {
    final size = part.size;
    return _isSettled &&
        !_fell &&
        size != null &&
        size >= limits.severalFromBytes &&
        size - part.have.bytes > limits.pieceBytes &&
        part.journal.ranges == true &&
        mayOpen() > 1;
  }

  Future<FilmEnd?> _fillSideBySide(Part part) async {
    final side = _side = SideBySide(
      part,
      connect: _connect,
      mayOpen: mayOpen,
      written: _written,
      limits: limits,
    );
    _written = null;
    try {
      switch (await side.run()) {
        case SideEnd.nothingLeft:
          break;
        case SideEnd.stopped:
          // Or they were only left for a while.
          return isStopped ? const FilmPaused() : null;
        case SideEnd.fell:
          _fell = true;
          // The site counts those that were closed for a little longer.
          await _connection.rest(limits.cutPause);
        case SideEnd.differs:
          _isSettled = false;
          final isBack = await _goBackTo(
            side.differsAt,
            part,
            size: part.size,
            ranges: true,
          );
          if (!isBack) return const FilmStopped(StopReason.other);
      }
    } finally {
      _received += side.received;
      _side = null;
    }
    return null;
  }

  /// Loads from the first gap on, as far as one answer goes. Null means that it
  /// goes on: there is another gap, or the film is whole.
  Future<FilmEnd?> _fill(Part part) async {
    final (from: gapAt, to: gapEnd) = part.firstGap!;
    final size = part.size;
    // What this run has just written is the film that the site sends now. Only
    // an end that nobody has named is looked at once more.
    final isOurs = size != null && _written == gapAt;
    final backs = [
      if (isOurs) 0,
      limits.compareBytes,
      ...limits.compareFurther,
      gapAt,
    ];
    for (final back in backs) {
      // It can have left its line while the last answer was compared.
      await rest(part);
      if (isStopped) return const FilmPaused();
      final from = math.max(0, gapAt - back);
      final asides = aside.times;
      final answered = await _connection.ask(
        _standingOf(part),
        from: from,
        // What is there behind the gap is compared too. It may have come from
        // elsewhere.
        until: gapEnd == null || size == null || gapEnd == size
            ? null
            : math.min(gapEnd + limits.compareBytes, size),
      );
      if (isStopped) return const FilmPaused();
      if (aside.times != asides) _connection.hangUp();
      final verdict = answered.verdict;
      if (_fell && _isFromTheSite(verdict)) _wantsOne = true;
      switch (verdict) {
        case TryAgain():
          return cutBy(verdict);
        case BotCheck():
          return const FilmStopped(StopReason.botCheck);
        case PlaylistInstead() when _isKnownFilm:
          return const FilmStopped(StopReason.playlist);
        case PlaylistInstead():
          return await _mayBecomeStream(part)
              ? const FilmIsStream()
              : const FilmStopped(StopReason.refused);
        case Refused(:final inCompany):
          return inCompany
              ? const FilmRefusedInCompany()
              : const FilmStopped(StopReason.refused);
        case AskAgain():
          throw StateError('An asker asks again itself.');
        case FilmFollows():
          final taken = await _take(
            part,
            answered,
            verdict,
            gapAt: gapAt,
            asides: asides,
          );
          if (!taken.isTooNear) return taken.end;
      }
    }
    throw StateError('From its first byte on a film is always settled.');
  }

  /// Whether a stream may take the place of what is there, or lead to the very
  /// film that is there in part. Not of any other film's part:
  /// a link that has brought one and now has a list is as good as dead, unless
  /// somebody has just chosen it. What v2 has left can be such a list itself.
  Future<bool> _mayBecomeStream(Part part) async {
    if (part.have.isEmpty ||
        part.journal.stream != null ||
        part.journal.isOfList ||
        isJustChosen(part.journal)) {
      return true;
    }
    return isPlaylist(Uri(), null, await part.read(0, limits.firstLookBytes));
  }

  /// Takes what an answer brings: compares it with what is there, and writes
  /// what is missing, until the line is cut or left ([Aside.times] was [asides]
  /// when it was opened). It is too near when the two differ and there is too little
  /// before that place to say up to where they are the same.
  Future<({FilmEnd? end, bool isTooNear})> _take(
    Part part,
    Answered answered,
    FilmFollows film, {
    required int gapAt,
    required int asides,
  }) async {
    ({FilmEnd? end, bool isTooNear}) ended(FilmEnd? end) =>
        (end: end, isTooNear: false);
    const wentBackTooOften = FilmStopped(StopReason.other);

    var goal = gapAt;
    var isSettled = false;
    if (film is AnotherFilm) {
      if (!await _goBackTo(0, part, size: film.size, ranges: film.ranges)) {
        return ended(wentBackTooOften);
      }
      goal = 0;
      isSettled = _isSettled = true;
    }
    var at = film.from;
    while (true) {
      final Uint8List? piece;
      try {
        piece = await _connection.next();
      } on CutLine {
        if (!isStopped && aside.times != asides) {
          // It was left for a film that is being watched.
          await _connection.leave();
          return ended(null);
        }
        return ended(
          isStopped
              ? const FilmPaused()
              : cutBy(const TryAgain(TryAgainReason.cut), ranges: film.ranges),
        );
      }
      if (piece == null) break;
      _last = answered;
      _received += piece.length;
      tell(FilmStep.served);
      var done = 0;
      while (done < piece.length) {
        final place = at + done;
        final (:isThere, :to) = part.have.stretchAt(place);
        final end = math.min(piece.length, to == null ? piece.length : to - at);
        final stretch = Uint8List.sublistView(piece, done, end);
        if (!isThere) {
          if (!isSettled) await _settle(part, film);
          isSettled = _isSettled = true;
          if (part.size case final size? when place + stretch.length > size) {
            // The film is longer than a site has said once, and nobody says now
            // how long. Its end is looked for anew.
            await part.note((journal) => journal.sized(null));
          }
          await part.write(place, stretch);
          _written = place + stretch.length;
          if (_fell) _wantsOne = true;
          tell(FilmStep.grows);
        } else if (await part.firstDifference(place, stretch)
            case final differs?) {
          if (_mayBeAClip(part, film, differs)) {
            await _connection.leave();
            return ended(
              isInCompany()
                  ? const FilmRefusedInCompany()
                  : const FilmStopped(StopReason.refused),
            );
          }
          final isTooNear =
              film.from > 0 && differs - film.from < limits.compareBytes;
          if (isTooNear) {
            await _connection.leave();
            return (end: null, isTooNear: true);
          }
          final isBack = await _goBackTo(
            differs,
            part,
            size: film.size,
            ranges: film.ranges,
          );
          if (!isBack) return ended(wentBackTooOften);
          goal = math.min(goal, differs);
          isSettled = _isSettled = true;
          done = differs - at;
          continue;
        }
        done = end;
      }
      at += piece.length;
      await part.syncWhenDue();
      if (_wantsSeveral(part)) {
        // The film is settled, and this answer would run into others' pieces.
        await _connection.leave();
        return ended(null);
      }
    }

    // The answer is over. It has to have come to where something was missing.
    if (at < goal && at != film.size) {
      return ended(cutBy(_nothingNew, ranges: film.ranges));
    }
    if (!isSettled) await _settle(part, film);
    if (part.size == null) {
      // Nobody has said how long the film is. Its end is sure when the site has
      // marked it, or when another answer ends at the same place.
      final isSure = film.until == null && _connection.isEndSure;
      if (isSure || at <= goal) {
        await part.sync();
        await part.note((journal) => journal.sized(at));
      }
      return ended(null);
    }
    final isFurther = at > goal || part.firstGap == null;
    return ended(isFurther ? null : cutBy(_nothingNew, ranges: film.ranges));
  }

  /// Whether what is sent could be a short clip in the place of a film that is
  /// gone: it is another one than ours from the byte [differs] on, in our first
  /// half, and nobody says how long it is. A clip whose length is known was
  /// refused before a byte of it was read. Our part isn't given up for it.
  bool _mayBeAClip(Part part, FilmFollows film, int differs) {
    return film.size == null &&
        !film.ranges &&
        differs < (part.size ?? _leastOf(part)) * limits.clipShare &&
        !isJustChosen(part.journal);
  }

  static const TryAgain _nothingNew = TryAgain(TryAgainReason.notUnderstood);

  /// Notes what the site says of [film], now that it is known to be the one that
  /// is there in part.
  Future<void> _settle(Part part, FilmFollows film) {
    final size = film.size ?? part.size;
    Journal change(Journal journal) => journal
        .withStream(null, isOfList: _isKnownFilm)
        .sized(size)
        .withRanges(film.ranges)
        .broughtBy(recipe.linkMark);
    // What another downloader has left can be longer than the film.
    return size != null && part.have.end > size
        ? part.cutBackTo(size, change: change)
        : part.note(change);
  }

  /// Gives up what lies behind the byte [place], from which on the site sends
  /// something else, of this [size]. False when nothing was done, since that has
  /// happened too often: a site that sends another film each time would load for
  /// ever.
  Future<bool> _goBackTo(
    int place,
    Part part, {
    required int? size,
    required bool ranges,
  }) async {
    final journal = part.journal;
    final isChosen = isJustChosen(journal);
    final mayGoBack = place < limits.compareBytes
        ? mayBeginAnew(journal)
        : journal.restarts + 1 < limits.goesBackMost;
    if (!isChosen && !mayGoBack) return false;
    final restarts = isChosen ? 0 : journal.restarts + 1;
    await part.cutBackTo(
      place,
      change: (journal) => journal
          .withStream(null, isOfList: _isKnownFilm)
          .sized(size)
          .withRanges(ranges)
          .withRestarts(restarts)
          .broughtBy(recipe.linkMark),
    );
    _written = null;
    return true;
  }

  /// How long the film of [part] is at least ([Standing.least]). What the app
  /// knows of another link says nothing of one that was just chosen.
  int _leastOf(Part part) =>
      math.max(part.have.end, recipe.justChosen ? 0 : recipe.size ?? 0);

  Standing _standingOf(Part part) {
    // Right after several a refusal can still be meant for them.
    final inCompany = isInCompany() || _fell && _written == null;
    return part.have.isEmpty
        ? Standing.nothing(least: _leastOf(part), inCompany: inCompany)
        : Standing.part(
            size: part.size,
            least: _leastOf(part),
            justChosen: isJustChosen(part.journal),
            inCompany: inCompany,
          );
  }

  /// Whether somebody has answered at all.
  static bool _isFromTheSite(Verdict verdict) => switch (verdict) {
    TryAgain(:final why) =>
      why != TryAgainReason.unreachable && why != TryAgainReason.cut,
    _ => true,
  };
}
