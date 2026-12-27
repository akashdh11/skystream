/// Reading a film in one file over several connections at once, from a server
/// that gives each of them less than the film needs (plan NP-05).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clock/clock.dart';

import 'fresh_client.dart';
import 'read_pace.dart';
import 'upstream.dart';

/// How a film is read in pieces.
final class PieceRules {
  const PieceRules({
    this.size = 2 << 20,
    this.atOnce = 4,
    this.held = 6,
    this.longer = 2,
    this.steps = 4,
    this.silence = const Duration(seconds: 10),
    this.fewerFor = const Duration(minutes: 1),
    this.again = const Duration(seconds: 5),
    this.patience = const Duration(seconds: 11),
    this.look = const Duration(milliseconds: 500),
    this.trial = const Duration(seconds: 20),
    this.draws = 2,
    this.vain = 16,
    this.drawsFor = const Duration(seconds: 10),
    this.drawsRest = const Duration(minutes: 5),
  });

  /// A piece's bytes, unless it is a [longer] one.
  final int size;

  /// How many requests one stream has under way at one server.
  final int atOnce;

  /// How many pieces one stream holds of one server's, finished or under way.
  /// Of [longer] ones it is [atOnce].
  final int held;

  /// How much longer a piece gets where a server takes long to start each
  /// request.
  final int longer;

  /// How many steps a film's first pieces take to their whole length: with 4
  /// they are a quarter, a half and three quarters of it. With 1 there are none.
  ///
  /// Pieces of one length that are asked for together also end together. Until
  /// then only the first of them is of use to the player, and the film comes in
  /// lumps: one that has just begun can run dry before the next one is there. In
  /// steps they end one after another, and so do those that follow.
  ///
  /// Only for a film's own file, and where a request is known to get going before
  /// the first step is over: else the player would wait between that one and the
  /// next. And only when a film is opened: a far jump needs much at once, which
  /// whole pieces bring as soon.
  final int steps;

  /// How long a piece's connection may say nothing.
  final Duration silence;

  /// How long a server that has refused a request gets fewer at once. It may
  /// only have been a bad moment, of the server's or of the line's.
  final Duration fewerFor;

  /// After how long a server is asked again that has refused the only request
  /// there was.
  final Duration again;

  /// How long the player may wait for that, before it hears that there is no
  /// more. Its engines give a silent connection up after 15 seconds.
  final Duration patience;

  /// How often it is looked at how much comes.
  final Duration look;

  /// How long several connections have to bring more than one did.
  final Duration trial;

  /// How many new connections are tried at once, beside those that bring too
  /// little. With 0 there are none.
  final int draws;

  /// After how many that were no better none is tried for [drawsRest].
  final int vain;

  /// How long one may take to show that it is better.
  final Duration drawsFor;
  final Duration drawsRest;

  /// How many bytes one stream holds of one server's, in pieces of [size].
  int get room => size * held;
}

/// How a server that is known to be slow is read, by what was measured there.
final class SlowWay {
  const SlowWay({
    required this.inPieces,
    required this.one,
    this.need,
    this.start,
  });

  /// Over several connections at once, in pieces. Else over one request, as the
  /// player has asked: a new connection is all that the film needs.
  final bool inPieces;

  /// What one connection brings, in bytes a second.
  final double one;

  /// What the film needs of these; null where nobody knows.
  final double? need;

  /// How long a new connection takes there to get going: what it loses to one
  /// that brings [one] from the first moment on. Null where nobody knows.
  final Duration? start;

  /// How many times what a film needs has to come over one connection to be
  /// enough: it has heavier parts, and has to catch up.
  static const double enough = 1.5;

  /// Whether a film that needs [much] is read over several. Another film than
  /// the one that was measured may be heavier.
  bool inPiecesFor(double? much) =>
      much == null || much == need ? inPieces : one < enough * much;

  @override
  bool operator ==(Object other) =>
      other is SlowWay &&
      other.inPieces == inPieces &&
      other.one == one &&
      other.need == need &&
      other.start == start;

  @override
  int get hashCode => Object.hash(inPieces, one, need, start);

  @override
  String toString() =>
      'SlowWay(inPieces: $inPieces, one: $one, need: $need, start: $start)';
}

/// How many bytes a second a film of [length] bytes needs that [lasts] so long.
/// Null when nobody knows how long that is.
double? needOf(int length, Duration? lasts) =>
    lasts == null || lasts <= Duration.zero
    ? null
    : length * Duration.microsecondsPerSecond / lasts.inMicroseconds;

/// One request for a source: whom it goes to, and what it says there.
final class SourceRequest {
  const SourceRequest({
    required this.uri,
    required this.headersFor,
    required this.onSetCookie,
    required this.patience,
    this.method = 'GET',
    this.keepSpelling = false,
  });

  final String method;
  final Uri uri;
  final List<(String, String)> Function(Uri hop) headersFor;
  final void Function(Uri hop, List<String> setCookies) onSetCookie;
  final bool keepSpelling;

  /// How long it waits for the answer.
  final Duration patience;

  /// The range that it is for; null when it is for the whole file.
  String? get range {
    for (final (name, value) in headersFor(uri)) {
      if (name.toLowerCase() == HttpHeaders.rangeHeader) return value;
    }
    return null;
  }

  /// The same for [range], which waits no longer than [within]. With [at] it goes
  /// there, where a redirect has led to: what is for the asked origin alone stays
  /// behind then, if that is another one.
  SourceRequest forRange(String range, {Duration? within, Uri? at}) {
    final isElsewhere = at != null && !sameOrigin(at, uri);
    return SourceRequest(
      method: method,
      uri: at ?? uri,
      headersFor: (hop) => [
        for (final header in headersFor(hop))
          if (header.$1.toLowerCase() case final name
              when name != HttpHeaders.rangeHeader &&
                  !(isElsewhere && forOneOrigin.contains(name)))
            header,
        ('Range', range),
      ],
      onSetCookie: onSetCookie,
      keepSpelling: keepSpelling,
      patience: within ?? patience,
    );
  }

  /// Sends it with [client], as [fetchUpstream] says.
  Future<UpstreamAnswer> send(HttpClient client, {Future<void>? gone}) =>
      fetchUpstream(
        client,
        method: method,
        uri: uri,
        headersFor: headersFor,
        onSetCookie: onSetCookie,
        keepSpelling: keepSpelling,
        within: patience,
        gone: gone,
      );
}

/// What the player hears of a film that is read in pieces: a 206 with its
/// `Content-Range`, or a 200 when the player has asked for no range.
typedef FilmHead = ({int status, int length, String? range});

/// An answer for the player. With a [FilmHead] its body is the film, and its
/// response the one of the first piece.
typedef SourceAnswer = ({UpstreamAnswer answer, FilmHead? head});

/// The servers that give several connections more than one, and what is read
/// from them.
///
/// [send] takes every request for such a server, so that all of a stream's are
/// counted together. A piece is only asked for while fewer than
/// [PieceRules.atOnce] requests are under way, and at most [PieceRules.held]
/// pieces are held:
///
/// - Among the pieces that are wanted, the one its player needs the soonest goes
///   first.
/// - The first request of the player's for a place in the film goes at once, in
///   any case. The piece under way that is needed the latest stops for it, and
///   goes on later at the byte it has come to. So there are more at once only
///   when the player itself asks for more places than that.
/// - Where six are held, a piece that is needed later than the wanted one is
///   thrown away for it. So a player who reads here isn't held up by one who
///   has stopped there.
///
/// A server may refuse one request more. Then that stream's others go on, and
/// for [PieceRules.fewerFor] no stream has more at once than these were. One that
/// answers 403, or says for how long it wants to be left alone, means the
/// requests and not their number: for that time it gets one.
///
/// Where a server gets one request at a time, that is one for the rest of the
/// film: each new one may start slowly, and may be one too many. It is held up
/// while as much lies unread as six pieces have. When the time is over and the
/// player waits for more, it is read in pieces again.
///
/// And where several have brought less than half as much again as one alone did,
/// over [PieceRules.trial] in which the player mostly waited, the server is no
/// slow one any more: the film goes on over one request, without a gap.
///
/// Some servers give each connection its speed for life, by lot: most of them a
/// tenth of what the film needs, a few of them ten times that. So while the
/// player waits, and what comes is less than the film needs and doesn't grow,
/// up to [PieceRules.draws] new connections are tried beside the others, from
/// the first byte that is missing. One that brings more than all the others
/// together gets the rest of the film, and the others end. None is tried where
/// the server has refused something, for as long as that holds.
final class SeveralReads {
  /// [_newClient] makes the client for one stream and server. It is closed with
  /// the last request, and leaves no connection behind.
  SeveralReads(this._newClient, {this.rules = const PieceRules()});

  final HttpClient Function() _newClient;
  final PieceRules rules;

  /// The slow servers.
  final Map<String, _Slow> _slow = {};

  /// What is under way, by the stream and the server.
  final Map<(String, String), _Share> _shares = {};

  /// How many pieces of its film each stream has begun, up to
  /// [PieceRules.steps].
  final Map<String, int> _begun = {};

  /// [uri]'s server, as it is counted.
  static String serverOf(Uri uri) => '${uri.host}:${uri.port}';

  bool knows(Uri uri) => _slow.containsKey(serverOf(uri));

  /// How [uri]'s server is read; null when it isn't known to be slow.
  SlowWay? wayOf(Uri uri) => _slow[serverOf(uri)]?.way;

  /// How many requests a stream may have at [uri]'s server at once.
  int atOnce(Uri uri) => _atOnceAt(serverOf(uri));

  int _atOnceAt(String server, {double? need}) {
    final slow = _slow[server];
    if (slow == null || !slow.way.inPiecesFor(need)) return 1;
    return slow.fewer?.most ?? rules.atOnce;
  }

  /// [film] lasts so long: what it needs is counted by that from now on, and
  /// not by the film that its server was measured with.
  void tell(Uri film, Duration lasts) {
    final films = _slow[serverOf(film)]?.films;
    if (films == null) return;
    if (films.length >= _films) films.clear();
    films['$film'] = lasts;
  }

  static const int _films = 16;

  /// From now on [uri]'s server is read as [way] says. What it has refused, and
  /// what was tried there in vain, still holds.
  void add(Uri uri, SlowWay way) => _slow.update(
    serverOf(uri),
    (slow) => slow..way = way,
    ifAbsent: () => _Slow(way),
  );

  /// How many pieces are held.
  int get held => _shares.values.fold(0, (sum, share) => sum + share.held);

  /// How many bytes are held that no player has taken.
  int get unread => _shares.values.fold(0, (sum, share) => sum + share.unread);

  /// Sends [request], which is for a server that this [knows]. [stream] is what
  /// it is counted with.
  ///
  /// With [inPieces] it is read so, or over one request at a time where that is
  /// the server's [SlowWay], when it wants the film to its end, or
  /// more than two pieces of it, and the server sends the first piece as asked.
  /// Else it goes out as it is. [isFile] says that it is for a film in one file,
  /// and not for a playlist's part, which is often no longer than one piece.
  Future<SourceAnswer> send(
    SourceRequest request, {
    required String stream,
    required bool inPieces,
    required bool isFile,
  }) async {
    final wanted = inPieces ? _wantedBy(request) : null;
    var wasRefused = false;
    if (wanted != null) {
      final read = _Read(
        _shareOf(stream, request.uri),
        request,
        wanted,
        isFile: isFile,
      );
      final answer = await read.begin();
      if (answer != null) return answer;
      wasRefused = read.wasRefused;
    }
    final answer = await _shareOf(
      stream,
      request.uri,
    ).sendWhole(request, wasRefused: wasRefused);
    return (answer: answer, head: null);
  }

  /// Ends all that is under way for [stream]: nobody wants it any more.
  void leave(String stream) {
    _begun.remove(stream);
    for (final share in [..._shares.values]) {
      if (share.stream == stream) share.breakOff();
    }
  }

  /// Ends whatever is under way, and forgets the servers.
  void clear() {
    _slow.clear();
    _begun.clear();
    for (final share in [..._shares.values]) {
      share.breakOff();
    }
  }

  _Share _shareOf(String stream, Uri uri) {
    final key = (stream, serverOf(uri));
    return _shares[key] ??= _Share(this, key);
  }

  static final RegExp _oneRange = RegExp(r'^bytes=(\d{1,18})-(\d{0,18})$');

  /// What [request] wants of the film; null when it isn't read in pieces.
  _Wanted? _wantedBy(SourceRequest request) {
    final said = request.range;
    if (said == null) return (from: 0, end: null, isRange: false);
    final range = _oneRange.firstMatch(said.trim().toLowerCase());
    if (range == null) return null;
    final from = int.parse(range[1]!);
    final last = int.tryParse(range[2]!);
    if (last != null && last + 1 - from <= 2 * rules.size) return null;
    return (from: from, end: last == null ? null : last + 1, isRange: true);
  }
}

/// A server that is known to be slow, with what it has refused last, if
/// anything.
final class _Slow {
  _Slow(this.way);

  SlowWay way;

  /// How long each film lasts that was told of ([SeveralReads.tell]).
  final Map<String, Duration> films = {};

  _Fewer? _fewer;

  /// What holds since a refusal. Null when that is long enough ago.
  _Fewer? get fewer {
    if (_fewer case (:final time, :final since, most: _, wasSaid: _)
        when since.elapsed >= time) {
      _fewer = null;
    }
    return _fewer;
  }

  set fewer(_Fewer? value) => _fewer = value;

  /// How many pieces in a row took more than a quarter of their time to get
  /// going.
  int _slowStarts = 0;

  /// Whether that was so of enough of them. It is how the server starts each
  /// request, and holds for the next jump and the next film too.
  bool startsSlowly = false;

  void pieceEnded({required bool isSlowStart, required int enough}) {
    _slowStarts = isSlowStart ? _slowStarts + 1 : 0;
    if (_slowStarts >= enough) startsSlowly = true;
  }

  /// How many new connections in a row were no better than the others.
  int vain = 0;

  /// For how long no new one is tried, and since when. Null for none.
  ({Duration time, Stopwatch since})? _rest;

  bool get mayDraw {
    if (_rest case (:final time, :final since) when since.elapsed >= time) {
      _rest = null;
    }
    return _rest == null && fewer == null;
  }

  /// A longer rest that holds already stays.
  void drawsNoMore(Duration time) {
    if (_rest case (time: final whole, :final since)
        when whole - since.elapsed > time) {
      return;
    }
    _rest = (time: time, since: Stopwatch()..start());
  }
}

/// How many requests a server gets at once for a [time], [since] it refused one.
/// It [wasSaid] with an answer, or else a connection broke.
typedef _Fewer = ({int most, Duration time, Stopwatch since, bool wasSaid});

/// What a server has answered instead of a piece, and for how long it wants to
/// be left alone. Null for a connection that broke.
typedef _Refusal = ({int status, Duration? after});

/// A part of a film, from a byte on up to the one before [end], which is null
/// for the film's own end. [isRange] when the player has asked for a range.
typedef _Wanted = ({int from, int? end, bool isRange});

/// What one stream has under way at one server.
final class _Share {
  _Share(this._all, this._key)
    : _client = FreshClient(_all._newClient),
      _forDraws = FreshClient(_all._newClient);

  final SeveralReads _all;
  final (String, String) _key;
  String get stream => _key.$1;
  final FreshClient _client;
  HttpClient get client => _client.now;

  /// The one for new connections that are tried: it keeps none, while [client]
  /// may have one that is known to be slow.
  final FreshClient _forDraws;

  final List<_Read> _reads = [];

  /// The requests that aren't read in pieces.
  int _whole = 0;

  /// What has come for all reads, and how fast.
  int came = 0;
  final ReadPace _pace = ReadPace();

  /// What the new connections have brought that are tried, and how fast all of
  /// it has come.
  int drawn = 0;
  final ReadPace _line = ReadPace();
  final Stopwatch _watch = Stopwatch()..start();
  Timer? _looks;

  /// What the best connection brought that has ended a piece, in bytes a second.
  /// It is kept for the next one.
  double _best = 0;

  /// What came before the first of the new connections that are tried now.
  double? _before;

  /// How many looks in a row those seemed to take from the one that the film
  /// comes over.
  int _taken = 0;

  /// What had come at the last look, how many looks in a row brought nothing
  /// while the player waited, and when that was last so for a second.
  int _seen = 0;
  int _still = 0;
  Duration? _silentAt;

  /// The line is gone: one request asks whether it is back, until something
  /// comes.
  bool _isGone = false;

  /// The pieces that broke off since something came last.
  final Set<_Piece> _brokeOff = {};

  PieceRules get rules => _all.rules;
  _Slow? get slow => _all._slow[_key.$2];
  int get _limit => _all._atOnceAt(_key.$2, need: _need);

  /// What the film needs that is read, in bytes a second, by how long it lasts.
  /// Null where nobody has told that.
  double? get _need => _reads.fold(null, (most, read) {
    final need = read.need;
    return need == null || (most != null && most > need) ? most : need;
  });

  int get _underWay => _reads.fold(_whole, (sum, read) => sum + read.underWay);

  /// Whether the server is sending something, or was a moment ago.
  bool get _isServed =>
      _whole > 0 ||
      _reads.any((read) => read.pieces.any((piece) => piece.isServed));

  int get _drawsUnderWay =>
      _reads.fold(0, (sum, read) => sum + read.draws.length);

  int get held => _reads.fold(0, (sum, read) => sum + read.pieces.length);
  int get unread => _reads.fold(0, (sum, read) => sum + read.unread);

  /// The time by which it is looked at what comes.
  Duration get now => _watch.elapsed;

  /// Whether each read gets one request for all that it still wants.
  bool get inOne => _limit == 1;

  /// How much a read over one request may hold unread.
  int get room => rules.room ~/ max(1, _reads.length);

  /// Sends [request] as the player has made it. One whose first piece
  /// [wasRefused] beside others goes out after a moment: the server has to see
  /// first that one of those is over.
  Future<UpstreamAnswer> sendWhole(
    SourceRequest request, {
    bool wasRefused = false,
  }) async {
    final tried = _endTries();
    _makeWay();
    _whole++;
    var ended = false;
    void end() {
      if (ended) return;
      ended = true;
      _whole--;
      freed();
    }

    try {
      if (wasRefused) await Future<void>.delayed(rules.again ~/ 10);
      var answer = await request.send(client);
      if ((tried || wasRefused) && mayPass(answer.response.statusCode)) {
        // As for the first piece of a read ([_Read.begin]).
        unawaited(answer.body.listen(null).cancel());
        if (tried) drawRefused(retryAfterOf(answer.response));
        await Future<void>.delayed(rules.again ~/ 5);
        answer = await request.send(client);
      }
      isBack();
      return (
        response: answer.response,
        body: _telling(answer.body, end),
        finalUri: answer.finalUri,
      );
    } on Object {
      end();
      rethrow;
    }
  }

  /// Takes in [read], whose first piece goes out now. Whether new connections
  /// were tried by then: they end for it.
  bool enter(_Read read) {
    final tried = _endTries();
    _makeWay();
    _hasRoomFor(0);
    _reads.add(read);
    _looks ??= Timer.periodic(rules.look, (_) => _look());
    return tried;
  }

  /// Ends the new connections that are tried, as something goes out that the
  /// player has asked for. Whether there were any.
  bool _endTries() {
    final tried = _drawsUnderWay > 0;
    for (final read in _reads) {
      read.endDraws();
    }
    return tried;
  }

  /// Looks at what comes, and whether several connections are worth it.
  void _look() {
    final now = _watch.elapsed;
    final waits = _reads.any((read) => read.waits);
    final all = came + drawn;
    _pace.look(now, bytes: came, waits: waits);
    _line.look(now, bytes: all, waits: waits);
    _still = waits && all == _seen ? _still + 1 : 0;
    _seen = all;
    if (_still >= 2) _silentAt = now;
    final tried = _drawsUnderWay > 0;
    final much = _reads.fold(0.0, (sum, read) => sum + read.drawsBring(now));
    if (much > 0 && _drawsTake(much)) {
      endsDraws();
    } else {
      for (final read in [..._reads]) {
        read.endDrawsInVain(now);
      }
    }
    final slow = this.slow;
    if (slow == null || !waits) return;
    _draw(slow, now, tried: tried);
    if (inOne) {
      if (slow.fewer != null || !_staysTooLittle(slow, rules.trial)) return;
      // A new connection has turned out to be too little after all.
      slow.way = SlowWay(
        inPieces: true,
        one: _pace.over(rules.trial)!,
        need: _need ?? slow.way.need,
        start: slow.way.start,
      );
    }
    if (_reads.any((read) => read.isInOne)) {
      // It has had one since a refusal, whose time is over, or one of its own
      // that was good. Several have to be a third better.
      final time = rules.trial ~/ 4;
      if (_staysTooLittle(slow, time) &&
          _pace.over(time)! * 4 / 3 < rules.atOnce * slow.way.one) {
        for (final read in _reads) {
          read.endOne();
        }
        _startsOver();
        go();
      }
    } else if (_staysTooLittle(slow, rules.trial) &&
        _line.over(rules.trial)! < 1.5 * slow.way.one) {
      _all._slow.remove(_key.$2);
      go();
    }
  }

  void _startsOver() {
    _pace.startOver();
    _line.startOver();
  }

  /// Tries new connections where the ones that are there bring too little, and
  /// won't bring more by themselves. Whether some were [tried] until now: then
  /// what comes at the moment says nothing of what came without any.
  void _draw(_Slow slow, Duration now, {required bool tried}) {
    final second = rules.look * 2;
    // What the player has just asked for goes first.
    if (rules.draws == 0 ||
        _isGone ||
        !slow.mayDraw ||
        _reads.any((read) => !read.isAnswered)) {
      return;
    }
    final read = _reads.firstWhere((read) => read.waits);
    final none = _drawsUnderWay == 0;
    if (none) _taken = 0;
    if (none && _waited(second) && _isEnough(slow, _best)) {
      // The player waits for a slow connection, while one that is there has
      // brought enough for the film by itself. That costs no new one, and needs
      // no longer look.
      if (!tried) _before = _pace.over(second * 2);
      if (read.draw(now, client)) _best = 0;
      return;
    }
    if (!_isTooLittle(slow, second * 2) || _pace.growsOver(second)) return;
    if (none && !tried) _before = _pace.over(second * 2);
    if (none && _best > 1.5 * _pace.over(second * 2)!) {
      // One of those that are there could do it all, and mostly has nothing to
      // do: the pieces before its own are still on their way.
      _best = 0;
      if (!read.draw(now, client)) return;
    }
    while (_drawsUnderWay < rules.draws) {
      if (!read.draw(now, _forDraws.now)) return;
    }
  }

  /// How long a piece is by now, in bytes.
  int get size => _areLonger ? rules.size * rules.longer : rules.size;
  bool get _areLonger => slow?.startsSlowly ?? false;

  /// How long the film's piece is that begins now: see [PieceRules.steps].
  int nextOfFilm() {
    final step = (_all._begun[stream] ?? 0) + 1;
    if (step >= rules.steps) return size;
    _all._begun[stream] = step;
    return _startsSoon ? size * step ~/ rules.steps : size;
  }

  /// Whether a new connection gets going before another has brought the first
  /// step.
  bool get _startsSoon => switch (slow?.way) {
    SlowWay(:final start?, :final one) =>
      start.inMicroseconds * one * rules.steps <
          size * Duration.microsecondsPerSecond,
    _ => false,
  };

  /// A piece of [bytes] has come over one connection within [time]. [asked] is
  /// how long ago it was asked for, and its second half took [half].
  ///
  /// Longer pieces need fewer requests, and each one's start counts for less.
  void ended(
    int bytes,
    Duration time, {
    required Duration asked,
    required Duration half,
  }) {
    if (bytes < rules.size) return;
    slow?.pieceEnded(isSlowStart: asked * 3 > half * 8, enough: rules.atOnce);
    final each = bytes * Duration.microsecondsPerSecond;
    _best = max(_best, each / max(1, time.inMicroseconds));
  }

  /// A new connection was no better than what is there.
  void drewInVain() {
    final slow = this.slow;
    if (slow == null || ++slow.vain < rules.vain) return;
    slow
      ..vain = 0
      ..drawsNoMore(rules.drawsRest);
  }

  /// Whether the new connections, which bring [much] bytes a second, take that
  /// from the one that the film comes over: then they share a line, and none of
  /// them can be better. Pieces come too unevenly to tell, and lose less.
  ///
  /// Together they bring then what that one did alone. Where the line stands
  /// still for a moment there is less of everything, and on the way there and
  /// back it can look the same, but seldom for three looks in a row.
  bool _drawsTake(double much) {
    final before = _before, now = _pace.over(rules.look * 2);
    final take =
        before != null &&
        now != null &&
        _reads.any((read) => read.isInOne) &&
        now < before * 3 / 4 &&
        now + much > before * 3 / 4 &&
        now + much < before * 5 / 4;
    _taken = take ? _taken + 1 : 0;
    return _taken > 2;
  }

  /// The server has refused a new connection, and wants to be left alone for
  /// [after] if it has said that. It hears nothing of how many it gets
  /// otherwise: those that are there go on.
  void drawRefused(Duration? after) => endsDraws(wantedRest(after));

  /// A new connection broke. None is tried for a moment: a server that breaks
  /// each one off would get many.
  void drawBroke() => slow?.drawsNoMore(rules.again);

  /// For how long a server is left alone that has said [after]: not for longer
  /// than one that says nothing, and never for no time at all.
  Duration wantedRest(Duration? after) => switch (after) {
    null => rules.fewerFor,
    _ when after > rules.fewerFor => rules.fewerFor,
    _ when after < rules.again => rules.again,
    _ => after,
  };

  /// Ends the new connections that are tried. For [time] there is none.
  void endsDraws([Duration? time]) {
    slow?.drawsNoMore(time ?? rules.drawsRest);
    for (final read in _reads) {
      read.endDraws();
    }
  }

  /// A new connection was better. When it has the rest of the film, what came
  /// before says nothing of it.
  void drew({required bool all}) {
    slow?.vain = 0;
    if (all) _startsOver();
  }

  /// Whether the player mostly waited in the last [time].
  bool _waited(Duration time) => (_pace.waitedOver(time) ?? 0) > 0.5;

  /// Whether the player waited in the last [time], and less came than the film
  /// needs.
  bool _isTooLittle(_Slow slow, Duration time) =>
      _waited(time) &&
      _pace.over(time)! < (_need ?? slow.way.need ?? double.infinity);

  /// [_isTooLittle], in a time without an outage: a line or a server that was
  /// gone for some seconds says nothing of how much there is otherwise.
  bool _staysTooLittle(_Slow slow, Duration time) =>
      _isTooLittle(slow, time) &&
      (_silentAt == null || _watch.elapsed - _silentAt! >= time);

  /// Whether a new connection that brings [rate] is better than all that there
  /// is: it is enough for the film, or more than several would bring.
  bool doesItAll(double rate) {
    final slow = this.slow;
    return slow == null ||
        _isEnough(slow, rate) ||
        rate >= rules.atOnce * slow.way.one * 4 / 3;
  }

  /// Whether a new connection that has grown to [rate], and does still, is
  /// better than all that there is by now.
  ///
  /// The others count by all they have brought in the last seconds. Pieces that
  /// began together end together too, where each starts slowly: just then they
  /// bring a multiple of what they do on the whole.
  bool willDoItAll(double rate) =>
      rate > (_pace.over(rules.look * 8) ?? _before ?? 0) * 5 / 4 &&
      doesItAll(rate * SlowWay.enough);

  /// Whether one connection that brings [rate] is enough for the film. Not
  /// known where nobody has told what that needs.
  bool _isEnough(_Slow slow, double rate) => switch (_need ?? slow.way.need) {
    final need? => rate >= SlowWay.enough * need,
    null => false,
  };

  void leave(_Read read) {
    _reads.remove(read);
    freed();
  }

  /// Something has come, or was answered, so the line is there.
  ///
  /// No new connection is tried for a moment: the others start anew as well, and
  /// until they have brought something any one would look better.
  void isBack() {
    _brokeOff.clear();
    if (!_isGone) return;
    _isGone = false;
    slow?.drawsNoMore(rules.again);
    go();
  }

  /// A request has ended. Who waited for its place may go.
  void freed() {
    for (final read in _reads) {
      read.restIsOver();
    }
    go();
  }

  /// Lets a request go out that goes in any case: the piece under way that is
  /// needed the latest stops. One that its player waits for doesn't.
  void _makeWay() {
    while (_underWay >= _limit) {
      _Piece? latest;
      var index = 0;
      for (final read in _reads) {
        for (final (at, piece) in read.pieces.indexed) {
          if (piece.isUnderWay && at > index) (latest, index) = (piece, at);
        }
      }
      if (latest == null) return;
      latest.stop();
    }
  }

  /// Whether one piece more can be held, which is the [index]th that its player
  /// needs. One that is needed later is thrown away for it.
  bool _hasRoomFor(int index) {
    if (held < (_areLonger ? rules.atOnce : rules.held)) return true;
    final longest = _reads.reduce(
      (a, b) => a.pieces.length >= b.pieces.length ? a : b,
    );
    if (longest.pieces.length - 1 <= index) return false;
    longest.dropLast();
    return true;
  }

  /// Starts the pieces that are wanted, as many as may be. Nobody is left when
  /// there is nothing more: then the client goes too.
  void go() {
    if (_reads.isEmpty && _whole == 0) {
      if (identical(_all._shares[_key], this)) _all._shares.remove(_key);
      _close();
      return;
    }
    if (inOne) {
      // One for each place that the player reads at. Where the server hasn't
      // refused anything that goes out while the last piece still comes.
      final beside = slow?.fewer == null ? 1 : 0;
      for (final read in [..._reads]) {
        // Something before the one request for the rest is missing: that is
        // needed first.
        if (beside == 0 && read.wanted != null) read.endOne();
        final wanted = read.wanted;
        if (wanted != null && read.underWay <= beside) read.start(wanted);
      }
      return;
    }
    while (_underWay < (_isGone ? 1 : _limit)) {
      _Read? soonest;
      var index = 0;
      for (final read in _reads) {
        final wanted = read.wanted;
        if (wanted == null || (soonest != null && wanted >= index)) continue;
        (soonest, index) = (read, wanted);
      }
      if (soonest == null) return;
      final isNew = index == soonest.pieces.length;
      if (isNew && !_hasRoomFor(index)) return;
      soonest.start(index);
    }
  }

  /// The server has refused a [piece] of [read] with [refusal], or broken it off
  /// twice.
  ///
  /// A new connection that is tried may have had its place: then those end, and
  /// it is asked again in a moment.
  ///
  /// With others under way it gets no more than these at once for a while, or
  /// one where that is what it means. With others of the same read the piece
  /// waits until one of them has ended. With none it is asked again for as long
  /// as the player can wait: it may be a server that wants a rest, or the link
  /// has run out. After that the player hears of it, and what was thought of the
  /// number is forgotten.
  ///
  /// Where they all broke off, one after another, it was the line. Nobody has
  /// refused anything then, and it may be back in a moment: one asks for that. So
  /// it was where nothing came between two of them, and the others have no answer
  /// yet: those may still wait for their connection.
  void refused(_Read read, _Piece piece, _Refusal? refusal) {
    final broke = refusal == null, others = _underWay, after = refusal?.after;
    if (broke) _brokeOff.add(piece);
    _isGone = broke && (others == 0 || _brokeOff.length > 1 && !_isServed);
    if (_drawsUnderWay > 0) {
      endsDraws(broke ? rules.again : rules.fewerFor);
      if (read.underWay > 0) {
        read.rests(rules.again ~/ 5);
      } else if (!read.asksAgain(rules.again ~/ 5, broke: broke)) {
        read.fail();
      }
      return go();
    }
    if (_isGone) {
      _forgetsBreaks();
    } else if (others > 0) {
      final wantsRest =
          refusal != null &&
          (const {HttpStatus.forbidden, 509}.contains(refusal.status) ||
              after != null);
      lower(wantsRest ? 1 : others, after: after, broke: broke);
    }
    if (read.underWay > 0) {
      read.rests(rules.again);
    } else if ((broke || mayPass(refusal.status)) &&
        read.asksAgain(after, broke: broke)) {
      if (others == 0 && !broke) lower(1, after: after);
    } else {
      if (others == 0) broke ? _forgetsBreaks() : slow?.fewer = null;
      read.fail();
    }
    go();
  }

  /// The line was gone, so a connection that broke says nothing of how many the
  /// server gives. What it has answered before still holds.
  void _forgetsBreaks() {
    if (slow case final slow? when !(slow.fewer?.wasSaid ?? true)) {
      slow.fewer = null;
    }
  }

  /// Whether a server that answers [status] may send the film a moment later.
  static bool mayPass(int status) =>
      const {
        HttpStatus.forbidden,
        HttpStatus.requestTimeout,
        425, // Too early.
        HttpStatus.tooManyRequests,
      }.contains(status) ||
      status >= 500;

  /// For a while no stream has more than [most] under way at this server: for
  /// [after], where it has said that itself.
  void lower(int most, {Duration? after, bool broke = false}) => slow?.fewer = (
    most: min(_limit, max(1, most)),
    time: wantedRest(after),
    since: Stopwatch()..start(),
    wasSaid: !broke || (slow?.fewer?.wasSaid ?? false),
  );

  void breakOff() {
    for (final read in [..._reads]) {
      read.breakOff();
    }
    _all._shares.remove(_key);
    _close();
  }

  void _close() {
    _looks?.cancel();
    _client.close();
    _forDraws.close();
  }
}

/// [body], which calls [onEnd] when it has ended, or its listener has left.
Stream<List<int>> _telling(Stream<List<int>> body, void Function() onEnd) {
  final told = StreamController<List<int>>(sync: true);
  told.onListen = () {
    final reading = body.listen(
      told.add,
      onError: told.addError,
      onDone: () {
        onEnd();
        unawaited(told.close());
      },
    );
    told
      ..onPause = reading.pause
      ..onResume = reading.resume
      ..onCancel = () {
        final left = reading.cancel();
        onEnd();
        return left;
      };
  };
  return told.stream;
}

/// One request of the player's, read in pieces.
final class _Read {
  _Read(this._share, this._request, this._wanted, {required this.isFile})
    : _end = _wanted.end,
      _next = _wanted.from {
    _out
      ..onListen = _giveSoon
      ..onResume = _giveSoon
      ..onCancel = _leave;
  }

  final _Share _share;
  final SourceRequest _request;
  final _Wanted _wanted;

  /// Whether it is of a film in one file.
  final bool isFile;

  /// Its listener's pause has to be heard before the next bytes go.
  final StreamController<List<int>> _out = StreamController(sync: true);

  /// The pieces that are held, without a gap. The player reads the first.
  final List<_Piece> pieces = [];

  /// New connections that are tried beside these. What they bring counts for
  /// nothing until one of them is better.
  final List<_Draw> draws = [];

  /// Where the first piece begins that isn't held.
  int _next;

  /// Where the player's part ends. Null for the film's own end, until the first
  /// answer has said it.
  int? _end;

  /// The film's length; null until the first answer has said it.
  int? _length;

  /// Where the later pieces are asked for, and whether every redirect that led
  /// there stayed at the source's origin.
  late (Uri, {bool atOrigin}) _address = (_request.uri, atOrigin: true);

  /// The server doesn't send any more. The player gets what is there.
  bool _failed = false;
  bool _left = false;
  bool _giving = false;

  /// Runs while the player waits, since it has got the last byte that was there.
  final Stopwatch _dry = Stopwatch();

  /// Runs while nothing is asked for, after a refusal.
  Timer? _rest;

  /// How often the server was asked again since something has come. When that is
  /// often, and the player has enough, it [_sleeps] until the player waits.
  int _asks = 0;
  bool _sleeps = false;

  /// What has come since all broke off, until that is a whole piece, and for
  /// how long the player has waited in that time: a few bytes before each break
  /// don't make a line. Null when nothing has broken off since.
  ({int bytes, Duration dry})? _broken;

  /// Whether its rest ends as soon as the player waits.
  bool _wakes = false;

  /// What the film needs, in bytes a second. Null where nobody has told how
  /// long it lasts.
  double? get need => switch (_length) {
    final length? => needOf(length, _share.slow?.films['${_request.uri}']),
    null => null,
  };

  /// Whether the player waits for bytes.
  bool get waits => _dry.isRunning;

  /// Whether the first answer is there.
  bool get isAnswered => _length != null;

  /// Whether the server has refused the first piece while others were under way.
  bool wasRefused = false;

  int get underWay => pieces.where((piece) => piece.isUnderWay).length;

  /// Whether the rest of the film is on its way over one request.
  bool get isInOne => pieces.any((piece) => piece.isLong && piece.isUnderWay);
  int get unread => pieces.fold(0, (sum, piece) => sum + piece.unread);

  /// Which piece it wants next, counted from the player's; null for none.
  int? get wanted {
    final end = _end;
    if (_length == null || end == null || _failed) return null;
    if (_rest != null || _sleeps) return null;
    final waiting = pieces.indexWhere(
      (piece) => !piece.isWhole && !piece.isUnderWay,
    );
    if (waiting >= 0) return waiting;
    return _next < end ? pieces.length : null;
  }

  /// Asks for the first piece. Null when the server sends something else: then
  /// the request is to go out as the player has made it.
  Future<SourceAnswer?> begin() async {
    final tried = _share.enter(this);
    final piece = _add();
    final way = piece.way = _Way();
    _Part part;
    try {
      part = await _askAt(_address, piece, way, within: _request.patience);
      if (tried && !part.isPiece && _Share.mayPass(part.status)) {
        // One that was tried had its place, and the server needs a moment to see
        // that this is over.
        _share.drawRefused(part.retryAfter);
        await Future.any([
          Future<void>.delayed(_share.rules.again ~/ 5),
          way.over,
        ]);
        if (!way.isOver) {
          part = await _askAt(_address, piece, way, within: _request.patience);
        }
      }
    } on Object {
      _leave();
      rethrow;
    }
    if (way.isOver) throw const Replaced('Nobody waits for the source');
    if (!part.isPiece) {
      piece.stop();
      // Any other answer is about this address, and not about the number: a
      // subtitle that is gone, say, with a 403 or a 404.
      final others = _share._underWay;
      if (_tooMany.contains(part.status) && others > 0) _share.lower(others);
      wasRefused = others > 0 && _Share.mayPass(part.status);
      _leave();
      return null;
    }

    final length = _length = part.length;
    final end = _end = min(_end ?? length, length);
    piece.end = min(piece.end, end);
    _next = piece.end;
    _address = part.address;
    unawaited(_fetch(piece, way, part));
    _share.go();
    return (
      answer: (
        response: part.response,
        body: _out.stream,
        finalUri: part.address.$1,
      ),
      head: (
        status: _wanted.isRange ? HttpStatus.partialContent : HttpStatus.ok,
        length: end - _wanted.from,
        range: _wanted.isRange
            ? 'bytes ${_wanted.from}-${end - 1}/$length'
            : null,
      ),
    );
  }

  static const Set<int> _tooMany = {
    HttpStatus.tooManyRequests,
    HttpStatus.serviceUnavailable,
    509,
  };

  _Piece _add() {
    final past = _share.inOne
        ? _Piece.open
        : _next + (isFile ? _share.nextOfFilm() : _share.size);
    final piece = _Piece(_next, min(past, _end ?? past))..isLong = _share.inOne;
    pieces.add(piece);
    _next = piece.end;
    return piece;
  }

  /// Starts the [index]th piece, or goes on with it. Where one request is all
  /// that there may be it is for the rest of the film, unless later pieces have
  /// something already.
  void start(int index) {
    if (_share.inOne) {
      while (pieces.length - 1 > index && pieces.last.isEmpty) {
        dropLast();
      }
    }
    final piece = index == pieces.length ? _add() : pieces[index];
    if (_share.inOne && identical(piece, pieces.last)) {
      piece
        ..end = _end!
        ..isLong = true;
      _next = piece.end;
    }
    unawaited(_fetch(piece, piece.way = _Way()));
  }

  /// Ends the one request for the rest of the film where it is. What follows is
  /// read in pieces.
  void endOne() {
    final piece = pieces.lastOrNull;
    // Without the first answer nobody knows yet what there is.
    if (piece == null || !piece.isLong || _length == null) return;
    piece
      ..stop()
      ..end = piece.next
      ..isLong = false;
    _next = piece.end;
  }

  /// The first byte that is missing.
  int get _missing {
    for (final piece in pieces) {
      if (!piece.isWhole) return piece.next;
    }
    return _next;
  }

  /// Tries another connection, one of [client]'s, from the first byte that is
  /// missing. False where nothing is.
  bool draw(Duration now, HttpClient client) {
    final from = _missing, end = _end;
    if (_length == null || end == null || from >= end || _failed) return false;
    final draw = _Draw(from, end, client, since: now, before: _share.came);
    draws.add(draw);
    unawaited(_try(draw));
    return true;
  }

  Future<void> _try(_Draw draw) async {
    final way = draw.way = _Way();
    try {
      final part = await _ask(draw, way);
      if (way.isOver) return;
      if (part.isPiece) return await _fetch(draw, way, part);
      return _share.drawRefused(part.retryAfter);
    } on Object {
      if (way.isOver) return;
    }
    _broke(draw);
  }

  /// Looks at the new connections, and says what they bring by now, in bytes a
  /// second.
  double drawsBring(Duration now) {
    var much = 0.0;
    for (final draw in draws) {
      draw.pace.look(now, bytes: draw.next, waits: false);
      much += draw.pace.over(_share.rules.look * 2) ?? 0;
    }
    return much;
  }

  /// Ends the new connections that have had their time, or are past their start
  /// and not better.
  void endDrawsInVain(Duration now) {
    final rules = _share.rules, second = rules.look * 2, from = _missing;
    for (final draw in [...draws]) {
      // One that gets ahead of what the player waits for may bring that sooner.
      final leads = (draw.next - from) * 4 > draw.brought;
      if (leads) continue;
      if (now - draw.since >= rules.drawsFor ||
          (draw.brought > 0 && !draw.pace.growsOver(second))) {
        _endInVain(draw);
      }
    }
  }

  void _endInVain(_Draw draw) {
    if (!draws.remove(draw)) return;
    draw.stop();
    _share.drewInVain();
  }

  void _broke(_Draw draw) {
    _endInVain(draw);
    _share.drawBroke();
  }

  void endDraws() {
    for (final draw in draws) {
      draw.stop();
    }
    draws.clear();
  }

  /// More of [draw] has come. It gets the rest of the film when that is more
  /// than all the others have brought since it began, by half a piece, and it can
  /// do it alone. One that still grows gets it when it brings more by now than
  /// they do, and enough: a server that starts slowly does so with each new
  /// connection. Where it can't, the player may wait for one bad connection
  /// while the others have done their pieces: then it brings what that one owes,
  /// and all goes on as before. The better it is, the sooner that is done: one
  /// that is too young to be judged goes on.
  void _drew(_Draw draw) {
    final from = _missing, rules = _share.rules, now = _share.now;
    // Nobody needs what the others have brought too.
    if (draw.start < from) draw.skipTo(min(from, draw.next));
    draw.begins(now);
    final hole = pieces.indexWhere((piece) => !piece.isWhole);
    final isOnly = hole < 0 || pieces[hole].isLong;
    final others = _share.came - draw.before, room = _share.room;
    final grown = draw.grownTo(rules.look * 2);
    final isFull = draw.unread >= (grown == null ? room ~/ 2 : room * 3 ~/ 4);
    // What comes in the first moment may only have been held up on its way, but
    // not as much as that.
    final rate = isFull
        ? draw.rate(now, over: rules.look ~/ 5, of: draw.brought)
        : draw.rate(now, over: rules.look);
    if (draw.next <= from) {
      // Behind the others.
    } else if (grown != null && _share.willDoItAll(grown)) {
      return _givesAllTo(draw, from);
    } else if ((draw.isWhole || draw.brought >= others + rules.size ~/ 2) &&
        (isOnly || _share.doesItAll(rate))) {
      return _givesAllTo(draw, from);
    } else if (!isOnly && draw.next >= pieces[hole].end) {
      final isYoung = now - draw.first < rules.look;
      final goesOn = !isFull && !draw.isWhole && (grown != null || isYoung);
      return _fills(hole, from, draw, goesOn: goesOn);
    }
    if (isFull) _endInVain(draw);
  }

  void _givesAllTo(_Draw draw, int from) {
    draws.remove(draw);
    endDraws();
    // What is there up to the first byte that is missing stays.
    while (pieces.isNotEmpty && pieces.last.start >= from) {
      pieces.removeLast().stop();
    }
    if (pieces.lastOrNull case final last? when !last.isWhole) {
      last
        ..stop()
        ..end = last.next
        ..isLong = false;
    }
    draw.skipTo(from);
    pieces.add(draw);
    _next = draw.end;
    _share.drew(all: true);
    _give();
    _share.freed();
  }

  /// What is missing of the [hole]th piece, from the byte [from] on, has come
  /// with [draw]. It [goesOn] where it may do all of it in a moment.
  void _fills(int hole, int from, _Draw draw, {required bool goesOn}) {
    final piece = pieces[hole], end = piece.end;
    piece
      ..stop()
      ..end = from;
    pieces.insert(hole + 1, draw.cut(from, end));
    if (goesOn) {
      draw.skipTo(end);
    } else {
      draws.remove(draw);
      draw.stop();
      endDraws();
    }
    _share.drew(all: false);
    _give();
    _share.freed();
  }

  /// Whether the server is asked again, although it has refused the only
  /// request: twice soon, or [after] so long, if it has said that. Not where the player would
  /// give up before that. While the player has enough the server is left alone
  /// for as long as after any other refusal, or until the player waits.
  ///
  /// Where the connection [broke] it is asked sooner, and for a few seconds only:
  /// the player knows best what to do without a line.
  bool asksAgain(Duration? after, {bool broke = false}) {
    final rules = _share.rules, soon = rules.again ~/ 5;
    if (broke) _broken ??= (bytes: 0, dry: Duration.zero);
    // It may only not have seen yet that the connection before this one is over.
    final quick = broke || after != null || _asks > 1
        ? null
        : rules.again ~/ (_asks == 0 ? 10 : 5);
    if (!waits) {
      if (_asks++ >= _often) return _sleeps = true;
      rests(quick ?? (broke ? soon : _share.wantedRest(after)));
      return _wakes = true;
    }
    final wait = broke
        ? soon
        : after == null
        ? quick ?? rules.again
        : after < soon
        ? soon
        : after;
    final waited = _dry.elapsed + (broke ? _broken!.dry : Duration.zero);
    if (waited + wait > (broke ? rules.again : rules.patience)) return false;
    _asks++;
    rests(wait);
    return true;
  }

  /// After so many times it is asked no more until the player waits.
  static const int _often = 12;

  /// Asks for nothing for [time], or until [restIsOver].
  void rests(Duration time) {
    restIsOver();
    _rest = Timer(time, () {
      _rest = null;
      if (!_left) _share.go();
    });
  }

  void restIsOver() {
    _rest?.cancel();
    _rest = null;
    _wakes = false;
  }

  void dropLast() {
    final piece = pieces.removeLast()..stop();
    _next = piece.start;
  }

  /// Fetches what is missing of [piece], the first time from [part] if that is
  /// there. A connection that breaks or falls silent is replaced once, at the
  /// byte it has come to: once for each [PieceRules.size] that has come. Not
  /// where it only asks whether the line is back.
  Future<void> _fetch(_Piece piece, _Way way, [_Part? part]) async {
    var again = !_share._isGone;
    _Refusal? refusal;
    while (!piece.isWhole) {
      final from = piece.next;
      try {
        part ??= await _ask(piece, way);
        if (way.isOver) return;
        if (!part.isPiece) {
          refusal = (status: part.status, after: part.retryAfter);
          break;
        }
        await _take(piece, way, part);
      } on Object {
        if (way.isOver) return;
        if (draws.contains(piece)) return _broke(piece as _Draw);
        if (!again && piece.next - from < _share.rules.size) break;
        again = false;
      }
      if (way.isOver) return;
      part = null;
      way.reading = null;
    }
    piece.way = null;
    if (!piece.isWhole) return _share.refused(this, piece, refusal);
    _give();
    _share.freed();
  }

  /// Asks for [piece] where the first one came from. That address may have run
  /// out, or its server be gone: then the source's own is asked, which may lead
  /// to another.
  Future<_Part> _ask(_Piece piece, _Way way) async {
    final known = _address;
    final own = (_request.uri, atOrigin: true);
    if (known.$1 != own.$1) {
      try {
        final part = await _askAt(known, piece, way);
        if (part.isPiece || way.isOver) return part;
      } on Exception {
        if (way.isOver) rethrow;
      }
    }
    final part = await _askAt(own, piece, way);
    if (part.isPiece) _address = part.address;
    return part;
  }

  /// Asks for what is missing of [piece] at [address]. An answer that isn't
  /// just that is ended.
  Future<_Part> _askAt(
    (Uri, {bool atOrigin}) address,
    _Piece piece,
    _Way way, {
    Duration? within,
  }) async {
    final (uri, :atOrigin) = address;
    final since = Stopwatch()..start();
    var stays = atOrigin;
    final toItsEnd =
        piece.isLong && (piece.end == _length || piece.end == _Piece.open);
    final range = 'bytes=${piece.next}-${toItsEnd ? '' : piece.end - 1}';
    final answer = await fetchUpstream(
      piece is _Draw && draws.contains(piece) ? piece.client : _share.client,
      method: 'GET',
      uri: uri,
      headersFor: (hop) {
        stays = stays && sameOrigin(hop, uri);
        return [
          for (final (name, value) in _request.headersFor(hop))
            if (name.toLowerCase() case final key
                when key != HttpHeaders.rangeHeader &&
                    (stays || !forOneOrigin.contains(key)))
              (name, value),
          ('Range', range),
        ];
      },
      onSetCookie: _request.onSetCookie,
      keepSpelling: _request.keepSpelling,
      within: within ?? _share.rules.silence,
      gone: way.over,
    );
    final part = _Part(
      answer,
      piece,
      since: since,
      atOrigin: stays,
      film: _length,
    );
    if (way.isOver || !part.isPiece) {
      unawaited(answer.body.listen(null).cancel());
    }
    return part;
  }

  /// Takes the bytes of [part] into [piece]. It ends with them, or with [way],
  /// and throws when they are more or fewer than the server has said.
  Future<void> _take(_Piece piece, _Way way, _Part part) {
    final all = Completer<void>();
    const wrong = HttpException('The source sent another length than it said');
    final from = piece.next, middle = from + (part.end - from) ~/ 2;
    final watch = Stopwatch()..start();
    var half = Duration.zero;
    way.reading = part.body
        .timeout(_share.rules.silence)
        .listen(
          (bytes) {
            if (all.isCompleted) return;
            if (bytes.length > part.end - piece.next) {
              unawaited(way.reading?.cancel());
              return all.completeError(wrong);
            }
            piece
              ..next += bytes.length
              ..bytes.add(bytes);
            if (piece.next <= middle) half = watch.elapsed;
            _hasCome(bytes.length);
            if (piece is _Draw && draws.contains(piece)) {
              _share.drawn += bytes.length;
              return _drew(piece);
            }
            _share.came += bytes.length;
            _share.isBack();
            _give();
            if (piece.isLong && piece.unread >= _share.room) way.pauses();
          },
          onError: all.completeError,
          onDone: () {
            if (piece.next != part.end) return all.completeError(wrong);
            _share.ended(
              piece.next - from,
              watch.elapsed,
              asked: part.since.elapsed,
              half: watch.elapsed - half,
            );
            all.complete();
          },
          cancelOnError: true,
        );
    return Future.any([all.future, way.over]);
  }

  void _hasCome(int more) {
    if (_broken case (:final bytes, :final dry)
        when bytes + more < _share.rules.size) {
      _broken = (bytes: bytes + more, dry: dry);
    } else {
      _broken = null;
      _asks = 0;
    }
  }

  /// [_give], when the listener is ready to say that it has enough.
  void _giveSoon() => scheduleMicrotask(_give);

  /// Gives the player what is there, in order, until it has enough.
  void _give() {
    if (_giving) return;
    _giving = true;
    while (!_left && !_out.isPaused && pieces.isNotEmpty) {
      final piece = pieces.first;
      if (piece.bytes.isNotEmpty) {
        if (_broken case (:final bytes, :final dry)) {
          _broken = (bytes: bytes, dry: dry + _dry.elapsed);
        }
        _dry
          ..stop()
          ..reset();
        final bytes = piece.bytes.removeFirst();
        piece.given += bytes.length;
        final reading = piece.way?.reading;
        if (piece.way?.hasRestedLong ?? false) {
          // The viewer is back from a pause. The film goes on with what is here,
          // and nobody waits to see whether that connection is still there.
          piece.stop();
          unawaited(_fetch(piece, piece.way = _Way()));
        } else if (reading != null &&
            reading.isPaused &&
            piece.unread <= _share.room ~/ 2) {
          reading.resume();
        }
        _out.add(bytes);
      } else if (piece.isWhole && !piece.isUnderWay) {
        // Not before its connection is free again: the next request would make
        // one more.
        pieces.removeAt(0);
        _share.go();
      } else {
        break;
      }
    }
    _giving = false;
    if (_left || _out.isPaused) return;
    if (_out.hasListener) _dry.start();
    if ((_sleeps || _wakes) && waits) {
      _sleeps = false;
      _asks = 0;
      restIsOver();
      _share.go();
    }
    if (pieces.isEmpty && _next == _end) {
      unawaited(_out.close());
      _leave();
    } else if (_failed && (pieces.isEmpty || !pieces.first.isWhole)) {
      breakOff();
    }
  }

  /// The player gets what is there, and then hears that there is no more.
  void fail() {
    _failed = true;
    _give();
  }

  /// Ends it in an error.
  void breakOff() {
    if (_left) return;
    _out.addError(const HttpException('The source broke off'));
    unawaited(_out.close());
    _leave();
  }

  /// Ends every piece, at once.
  void _leave() {
    if (_left) return;
    _left = true;
    _dry.stop();
    _rest?.cancel();
    endDraws();
    for (final piece in pieces) {
      piece.stop();
    }
    pieces.clear();
    _share.leave(this);
  }
}

/// The bytes of a film from [start] up to the one before [end].
final class _Piece {
  _Piece(this.start, this.end) : next = start, given = start;

  /// Where the film ends as long as nobody knows that.
  static const int open = 1 << 62;

  int start;
  int end;

  /// It is the rest of the film, over one request.
  bool isLong = false;

  /// The first byte that hasn't come yet.
  int next;

  /// The first byte that the player hasn't got.
  int given;

  /// What has come, and the player hasn't got.
  final Queue<List<int>> bytes = Queue();

  /// Its connection, while it has one.
  _Way? way;

  bool get isWhole => next == end;
  bool get isEmpty => next == start && !isUnderWay;
  int get unread => next - given;
  bool get isUnderWay => way != null;

  /// Whether its connection has brought an answer, and hasn't broken since.
  bool get isServed => way?.reading != null;

  /// Ends its connection. What has come of it stays.
  void stop() {
    way?.end();
    way = null;
  }
}

/// Another connection that is tried, for the rest of the film.
final class _Draw extends _Piece {
  _Draw(
    super.start,
    super.end,
    this.client, {
    required this.since,
    required this.before,
  }) : _asked = start {
    isLong = true;
  }

  final HttpClient client;

  /// When it was asked for.
  final Duration since;

  /// How much the others had brought by then.
  final int before;
  final ReadPace pace = ReadPace();

  /// The first byte it was asked for.
  final int _asked;

  /// When its first bytes came, and the one after them.
  Duration? _first;
  Duration get first => _first!;
  late final int _after;

  /// How much it has brought.
  int get brought => next - _asked;

  /// More of it has come, for the first time or not.
  void begins(Duration now) {
    if (_first != null) return;
    _first = now;
    _after = next;
  }

  /// What it has brought since its first bytes, in bytes a second, as if it had
  /// taken [over] at the least. Nobody knows how long those had been on their
  /// way, so they don't count, unless it is asked for the rate [of] all.
  double rate(Duration now, {required Duration over, int? of}) {
    final took = max(
      1,
      max((now - _first!).inMicroseconds, over.inMicroseconds),
    );
    return (of ?? next - _after) * Duration.microsecondsPerSecond / took;
  }

  /// What it has brought in the last [time], in bytes a second, where that is
  /// clearly more than in the one before. Null for one that doesn't grow, and
  /// for the first bytes after a silence: they may only be a lump.
  double? grownTo(Duration time) {
    final before = pace.over(time, ago: time) ?? 0;
    return before > 0 && pace.growsOver(time) ? pace.over(time) : null;
  }

  /// Leaves out what lies before the byte [at].
  void skipTo(int at) {
    while (given < at) {
      final first = bytes.removeFirst();
      final more = at - given;
      if (first.length > more) {
        bytes.addFirst(Uint8List.fromList(first).sublist(more));
        given = at;
      } else {
        given += first.length;
      }
    }
    start = at;
  }

  /// What it has brought from the byte [from] up to the one before [to], as a
  /// piece that is whole.
  _Piece cut(int from, int to) {
    final piece = _Piece(from, to)..next = to;
    var at = given;
    for (final some in bytes) {
      final first = max(from - at, 0), last = min(to - at, some.length);
      if (first < last) {
        piece.bytes.add(
          first == 0 && last == some.length
              ? some
              : Uint8List.fromList(some).sublist(first, last),
        );
      }
      at += some.length;
    }
    return piece;
  }
}

/// A piece's time on a connection. It can be ended at any moment.
final class _Way {
  final Completer<void> _over = Completer();
  StreamSubscription<List<int>>? reading;

  bool get isOver => _over.isCompleted;
  Future<void> get over => _over.future;

  /// Since when it has rested, while it does.
  DateTime? _rests;

  /// It rests until [reading] goes on.
  void pauses() {
    if (reading?.isPaused ?? true) return;
    reading!.pause();
    _rests = clock.now();
  }

  /// Whether it rests for so long that it isn't trusted any more.
  bool get hasRestedLong => switch (_rests) {
    final since? when reading?.isPaused ?? false =>
      clock.now().difference(since).abs() >= trustedRest,
    _ => false,
  };

  void end() {
    if (isOver) return;
    _over.complete();
    unawaited(reading?.cancel());
  }
}

/// For how long the server wants to be left alone, if [response] says that in
/// seconds.
Duration? retryAfterOf(HttpClientResponse response) {
  final said = headerOf(response, HttpHeaders.retryAfterHeader).trim();
  final seconds = int.tryParse(said);
  return seconds == null || seconds < 0
      ? null
      : Duration(seconds: min(seconds, 86400));
}

/// What a server has answered to the question for a piece.
final class _Part {
  /// [asked] is the piece, and [film] the film's length, if that is known.
  _Part(
    this._answer,
    _Piece asked, {
    required this.since,
    required this.atOrigin,
    int? film,
  }) {
    final range = _range.firstMatch(
      headerOf(response, HttpHeaders.contentRangeHeader),
    );
    if (status != HttpStatus.partialContent || range == null) return;
    end = int.parse(range[2]!) + 1;
    length = int.parse(range[3]!);
    isPiece =
        int.parse(range[1]!) == asked.next &&
        end > asked.next &&
        end <= asked.end &&
        end <= length &&
        length == (film ?? length) &&
        // Without a length nobody can tell whether the server means it.
        response.contentLength == end - asked.next &&
        const {
          '',
          'identity',
        }.contains(headerOf(response, HttpHeaders.contentEncodingHeader));
  }

  static final RegExp _range = RegExp(
    r'^bytes (\d{1,18})-(\d{1,18})/(\d{1,18})$',
  );

  final UpstreamAnswer _answer;

  /// Runs since it was asked for.
  final Stopwatch since;

  /// Whether every redirect on the way stayed at the source's origin.
  final bool atOrigin;

  /// Whether it is what was asked for, or the beginning of that: a server may
  /// send less at a time.
  bool isPiece = false;

  /// The byte behind its last one.
  int end = 0;

  /// How long the film is.
  int length = 0;

  Duration? get retryAfter => retryAfterOf(response);

  HttpClientResponse get response => _answer.response;
  Stream<List<int>> get body => _answer.body;
  int get status => response.statusCode;
  (Uri, {bool atOrigin}) get address => (_answer.finalUri, atOrigin: atOrigin);
}
