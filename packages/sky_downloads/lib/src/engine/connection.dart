import 'dart:async';
import 'dart:typed_data';

import '../limits.dart';
import 'answer.dart';
import 'asker.dart';
import 'film_body.dart';
import 'site_cookies.dart';
import 'stop_sign.dart';

/// One connection to a film's site: it asks, reads, and hands over what comes.
///
/// It gathers what trickles in, so that a slow disk isn't asked to write a few
/// bytes at a time, but not for longer than a second. It holds no more than one
/// stretch of it and the piece after that. While nobody asks for the [next], the
/// site waits.
final class Connection {
  Connection(
    this._asker,
    this._link, {
    this._limits = const EngineLimits(),
    this._cookies,
  });

  final Asker _asker;
  final SiteLink _link;
  final SiteCookies? _cookies;
  final EngineLimits _limits;

  FilmBody? _body;
  final StopSign _stop = StopSign();
  bool _isCut = false;

  /// What has come and wasn't given yet.
  final BytesBuilder _waiting = BytesBuilder(copy: false);

  /// The piece that is on its way. A [next] that hands over what there is leaves
  /// it to the one after.
  Future<Uint8List?>? _coming;

  /// Whether [stop] was called.
  bool get isStopped => _stop.isGiven;

  /// How many bytes have come that [next] hasn't given yet.
  int get inHand => _waiting.length;

  /// Whether an end of what comes is the end that the site has named
  /// ([FilmBody.isEndSure]).
  bool get isEndSure => _body?.isEndSure ?? false;

  /// Asks as [Asker.ask] does. What an earlier answer still had to bring is
  /// left.
  Future<Answered> ask(Standing standing, {int? from = 0, int? until}) async {
    await leave();
    final answered = await _stop.during(
      (stopped) => _asker.ask(
        _link,
        standing,
        from: from,
        until: until,
        cookies: _cookies,
        stopped: stopped,
      ),
    );
    if (isStopped) {
      await answered.body?.close();
    } else {
      _body = answered.body;
    }
    return answered;
  }

  /// What came next, a stretch at most, or null at the answer's end.
  ///
  /// When the line is cut, what has come is given first, and then a [CutLine]
  /// is thrown.
  Future<Uint8List?> next() async {
    final body = _body;
    if (body == null) throw const CutLine();
    final isLate = Completer<bool>();
    final timer = Timer(_handOver, () => isLate.complete(false));
    try {
      while (!_isCut && _waiting.length < _limits.stretchBytes) {
        // The line can be cut while nobody waits for the next piece. Whoever asks
        // for it then hears of it.
        final coming = _coming ??= body.next()..ignore();
        // While there is nothing to hand over, it waits however long it takes.
        final hasCome =
            _waiting.isEmpty ||
            !isLate.isCompleted &&
                await Future.any([coming.then((_) => true), isLate.future]);
        if (!hasCome) break;
        final piece = await coming;
        _coming = null;
        if (piece == null) break;
        _waiting.add(piece);
      }
    } on CutLine {
      _coming = null;
      _isCut = true;
    } finally {
      timer.cancel();
    }
    if (_waiting.isEmpty) return _isCut ? throw const CutLine() : null;
    final all = _waiting.takeBytes();
    if (all.length <= _limits.stretchBytes) return all;
    _waiting.add(Uint8List.sublistView(all, _limits.stretchBytes));
    return Uint8List.sublistView(all, 0, _limits.stretchBytes);
  }

  /// Waits so long, or until [stop].
  Future<void> rest(Duration time) => _stop.rest(time);

  /// Leaves the answer that is being read.
  Future<void> leave() async {
    final body = _body;
    _body = null;
    _coming = null;
    _isCut = false;
    _waiting.clear();
    await body?.close();
  }

  /// Hangs up, as if the line had been cut: [next] gives what has come, and then
  /// throws a [CutLine]. It can [ask] again.
  void hangUp() => _body?.close().ignore();

  /// Ends what it is doing, for good: an [ask] or a [next] that still waits
  /// comes to its end at once.
  void stop() {
    _stop.give();
    _body?.close().ignore();
  }

  /// After this long also less than a stretch is handed over, so that a slow
  /// download is seen to go on, and is synced in time, also when nothing more
  /// comes for a while.
  static const Duration _handOver = Duration(seconds: 1);
}
