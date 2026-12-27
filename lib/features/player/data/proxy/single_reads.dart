/// Asking a server for just what the player asks for, and one request at a time
/// where the server refuses more (plan NP-05).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';

import 'fresh_client.dart' show trustedRest;
import 'held_refusal.dart';
import 'in_parts.dart';
import 'other_agent.dart' show AskedSource, OtherAgents;
import 'server_habit.dart';
import 'several_reads.dart'
    show FilmHead, SeveralReads, SourceAnswer, SourceRequest, retryAfterOf;
import 'upstream.dart';

/// How a server is treated that refuses a request beside another.
final class RefusalRules {
  const RefusalRules({
    this.again = const [Duration(milliseconds: 500), Duration(seconds: 1)],
    this.lingers = const Duration(seconds: 3),
    this.oneFor = const Duration(minutes: 1),
    this.patience = const Duration(seconds: 5),
    this.turn = const Duration(seconds: 1),
    this.silence = const Duration(seconds: 5),
    this.parts = const [8 << 20, 1 << 20, 256 << 10],
    this.partWithin = const Duration(seconds: 30),
  });

  /// How long it is left alone before each time that it is asked again.
  final List<Duration> again;

  /// For how long a server may still count a connection that was cut.
  final Duration lingers;

  /// For how long it gets one request at a time, and for how long it isn't
  /// asked again for what it has refused each time.
  final Duration oneFor;

  /// How long all of that may take: the wait for others to end, and those
  /// before it is asked again. No engine gives up a silent address before 8 s.
  final Duration patience;

  /// How long each of two readers keeps its connection, where both want the
  /// same film and the server sends it to one at a time.
  final Duration turn;

  /// How long a connection may say nothing that has rested for a [trustedRest]:
  /// it may be a dead one.
  final Duration silence;

  /// How many bytes a request is for at a server that refuses longer ones. The
  /// first that it lets in is it from then on.
  final List<int> parts;

  /// How long each part after the first may take to be answered.
  final Duration partWithin;
}

/// What the player asks for, where nothing is known to be better than that: one
/// request of the proxy's for each of the player's.
///
/// Many servers allow one connection, or few. A jump in the film is a new
/// request, and players begin it before the old one is over, or the server has
/// not seen yet that it is. So a request that is refused while others count
/// goes out again, twice at the most, and only once fewer of them are under way
/// than when it was refused. The older one for the same film ends for it, and
/// so does any trial of the server's speed.
///
/// Where the server refused it beside just one, and lets it in alone, it gets
/// one at a time for [RefusalRules.oneFor], and no trial. One that has shown
/// that twice does so from then on ([ServerHabit.oneAtATime]). One that sends
/// two answers at once doesn't.
///
/// Where asking again didn't help, it isn't about the number: a part of a
/// channel that isn't there, say. That address is asked for once each time then,
/// and the others go on as if nothing had been.
///
/// What a server refuses with nothing else under way is an answer like any
/// other: the player hears it at once. So it does of a part of the film that it
/// wants beside the film itself, for a picture over the seek bar or a font:
/// that takes nothing from what plays.
///
/// Some servers refuse a request for all from a place on (`bytes=0-`), or hang
/// up on it, and send what has an end ([ServerHabit.wantsEnds]). Those get the
/// film's last byte as that. Others send no more than so many bytes at once
/// ([ServerHabit.wantsParts]), and get one request after the other. In both the
/// player hears just what it has asked for.
///
/// Which servers do so only a refusal tells, and that mostly means something
/// else. So another form is tried once for each source, and not again when it
/// was in vain, and only for a film in one file: a playlist, a key or a part of
/// a stream is small enough for all of them. Of those only a server that hangs
/// up, or is known to want an end, is told one. A 403 is of the name first
/// ([OtherAgents]): it counts only for a film whose name is settled.
///
/// Any server may refuse something once and send it a moment later. So a habit
/// is one from the second time on; and that a server wants parts, which costs a
/// film the most, is seen anew each time the app runs.
final class SingleReads {
  /// [_client] gives the client for the next request.
  SingleReads(this._client, {this.rules = const RefusalRules(), this.onHabit});

  final HttpClient Function() _client;
  final RefusalRules rules;

  /// Hears what a server's habits are, by [SeveralReads.serverOf].
  final HabitFound? onHabit;

  final ServerHabits _habits = {};
  final Map<String, _Server> _servers = {};
  static const int _most = 64;
  int _numbers = 0;

  /// Takes in what was known of servers before. What was seen here counts more.
  void knows(ServerHabits habits) {
    for (final MapEntry(:key, :value) in habits.entries) {
      _habits.putIfAbsent(key, () => value);
    }
    for (final MapEntry(key: name, value: server) in _servers.entries) {
      server.habits.addAll(_habits[serverKeyOf(name)] ?? const {});
    }
  }

  /// Whether [uri]'s server gets one request at a time now.
  bool takesOne(Uri uri) => _serverOf(SeveralReads.serverOf(uri)).isOne(rules);

  /// Whether [uri]'s server is known to send short parts only.
  bool wantsParts(Uri uri) =>
      _serverOf(SeveralReads.serverOf(uri)).habits
          .contains(ServerHabit.wantsParts);

  /// Sends [request] for [source]. [stream] is whom it is for: of one stream's
  /// requests for one address the newest counts. [isTry] is a trial's, and
  /// [isFile] is for a film in one file.
  Future<SourceAnswer> send(
    SourceRequest request, {
    required String stream,
    required AskedSource source,
    bool isTry = false,
    bool isFile = false,
  }) async {
    final watch = Stopwatch()..start();
    final name = SeveralReads.serverOf(request.uri);
    final server = _serverOf(name);
    final read = _Reading(
      '${request.uri}',
      stream: stream,
      from: _from(request),
      isPart: _hasEnd(request),
      isTry: isTry,
      number: _numbers++,
      wants: isTry ? null : _wantsOf(request, isFile: isFile),
    );
    server.sees(read);
    // Nobody wants the jump before this one any more, if that still waits.
    if (!server.hasTwoReaders(read)) _makeWay(server, read, server.waiting);
    void over({required bool wasCut, bool byServer = false}) {
      server.waiting.remove(read);
      final wasUnderWay = server.leaves(read);
      if (wasUnderWay && wasCut) server.wasCut(read, byServer: byServer);
    }

    try {
      if (!server.isOne(rules)) {
        server.enters(read);
      } else if (isTry) {
        throw const HttpException('The server takes no trial');
      } else if (server.isBesideItsFilm(read)) {
        throw const OneAtATime();
      } else {
        await _waits(
          server,
          read,
          within: rules.patience,
          below: 1,
          enters: true,
        );
      }
      final before = server.countsBeside(read, rules);
      var answer = await _ask(request, name, server, read, source, watch);
      if (answer.isRefusal &&
          before > 0 &&
          !isTry &&
          !server.isBesideItsFilm(read) &&
          !server.isVain(read.wish, rules)) {
        answer = await _askAgain(
          request,
          name,
          server,
          read,
          source,
          answer,
          before,
          watch,
        );
      }
      if (answer.isRefusal) {
        // The server is through with it, whether anybody reads that or not.
        server.leaves(read);
      } else if (answer.isThere) {
        server.vain.remove(read.wish);
        if (server.open.any((other) => other != read && other.hasMuchToCome)) {
          _disproves(name, server);
        }
      }
      final found = answer.found, head = answer.head;
      return (
        answer: (
          response: found.response,
          body: read.follow(
            found.body,
            length: head?.length ?? found.response.contentLength,
            silence: _canGoOn(found.response) ? rules.silence : null,
            over: over,
          ),
          finalUri: found.finalUri,
        ),
        head: head,
      );
    } on Object {
      over(wasCut: read.isEnded);
      rethrow;
    }
  }

  /// Ends all that is asked for [stream]: nobody wants it any more. dart:io's
  /// server tells of a reader who leaves only once the answer is there, and the
  /// source's server may count a request that waits.
  void leave(String stream) {
    for (final server in _servers.values) {
      for (final read in [...server.waiting, ...server.open]) {
        if (read.stream == stream) read.end();
      }
    }
  }

  /// Whether the player can have the rest of what [response] sends with another
  /// request.
  static bool _canGoOn(HttpClientResponse response) =>
      response.statusCode == HttpStatus.partialContent ||
      headerOf(response, HttpHeaders.acceptRangesHeader) == 'bytes';

  /// Sends [request] again, which was refused with [answer] while [before]
  /// others counted. The last answer, if it is refused each time. All of it is
  /// over when [watch] is at [RefusalRules.patience], but for the last answer
  /// itself.
  Future<_Answer> _askAgain(
    SourceRequest request,
    String name,
    _Server server,
    _Reading read,
    AskedSource source,
    _Answer answer,
    int before,
    Stopwatch watch,
  ) async {
    Duration left() => rules.patience - watch.elapsed;
    var last = answer;
    var counted = before;
    _Counted? only;
    var isAlone = false;
    var wasAsked = false;
    for (final wait in rules.again) {
      final after = last.after ?? Duration.zero;
      final rest = after > wait ? after : wait;
      if (left() < rest) break;
      last.leave();
      final count = server.countsBeside(read, rules);
      only = counted == 1 && count == 1 ? server.onlyBeside(read) : null;
      // Nothing of it is under way now, and nobody waits for it.
      server
        ..leaves(read)
        ..waiting.add(read);
      // A 403 may be about this address alone: then the others go on, and only
      // what this one takes the place of ends.
      final below = last.isForbidden ? null : count;
      await _waits(server, read, within: left() - rest, below: below);
      await Future.any([Future<void>.delayed(rest), read.ended]);
      await _waits(
        server,
        read,
        within: left(),
        below: below,
        enters: true,
        isAgain: true,
      );
      isAlone = !server.open.any((other) => other != read);
      counted = server.countsBeside(read, rules);
      try {
        last = await _ask(request, name, server, read, source, watch);
      } finally {
        server.wasAskedAgain(read);
      }
      wasAsked = true;
      if (!last.isRefusal) break;
    }
    if (last.isRefusal && isAlone) {
      // It isn't about the number then, and only looks so for a while.
      if (read.wants case final wants?) {
        last = await _inOtherForm(
          request,
          wants,
          name,
          server,
          read,
          source,
          last,
          watch,
        );
        if (last.isGood) return last;
      }
    }
    if (last.isRefusal) {
      if (wasAsked) {
        final isForAll = isAlone && !server.lingers(rules);
        server.wasVain(read.wish, isForAll: isForAll);
      }
    } else if (last.isThere && isAlone && only != null && !only.wasServers) {
      server.one = Stopwatch()..start();
      if (only.hadMuch && !only.isTry) _proves(name, server);
    }
    return last;
  }

  /// Ends whatever is under way, and forgets the servers.
  void clear() {
    final all = [
      for (final server in _servers.values) ...[
        ...server.open,
        ...server.waiting,
      ],
    ];
    _servers.clear();
    for (final read in all) {
      read.end();
    }
  }

  _Server _serverOf(String name) {
    if (_servers[name] case final known?) return known;
    if (_servers.length >= _most) {
      _servers.removeWhere(
        (_, server) => server.open.isEmpty && server.waiting.isEmpty,
      );
    }
    return _servers[name] = _Server({...?_habits[serverKeyOf(name)]});
  }

  /// The answer to [request], in the form that its server is known to want, or
  /// that it turns out to want now ([_inOtherForm]).
  Future<_Answer> _ask(
    SourceRequest request,
    String name,
    _Server server,
    _Reading read,
    AskedSource source,
    Stopwatch watch,
  ) async {
    final wants = read.wants;
    if (wants == null) return _send(request, read);
    // What says nothing of the form may be about the number of requests.
    bool isOfForm(_Answer answer) =>
        answer.isOfForm &&
        (!answer.isHungUp && !answer.isForbidden ||
            server.countsBeside(read, rules) == 0);
    Future<_Answer> inOtherForm(_Answer answer, {bool hadEnd = false}) =>
        _inOtherForm(
          request,
          wants,
          name,
          server,
          read,
          source,
          answer,
          watch,
          hadEnd: hadEnd,
        );
    // Without a range it may be for a small file too, which goes as it is.
    final known = !wants.isRange || wants.isFile && source.isFormInVain
        ? null
        : wants.isFile && server.hasShown(ServerHabit.wantsParts)
        ? ServerHabit.wantsParts
        : wants.last == null && server.habits.contains(ServerHabit.wantsEnds)
        ? ServerHabit.wantsEnds
        : null;
    if (known != null) {
      final answer = known == ServerHabit.wantsParts
          ? await _inParts(request, wants, server, read)
          : await _withEnd(request, wants, server, read);
      // One that wants an end may refuse much at once all the same.
      if (answer != null &&
          known == ServerHabit.wantsEnds &&
          wants.isFile &&
          isOfForm(answer)) {
        return inOtherForm(answer, hadEnd: true);
      }
      if (answer != null) return answer;
    }
    final answer = await _send(request, read);
    if (answer.isGood) _takesForm(name, server, wants, answer, known);
    // One part of a stream has had its other form by now.
    return !isOfForm(answer) || known != null && !wants.isFile
        ? answer
        : inOtherForm(answer);
  }

  /// The server has sent what [wants] says as it was asked for. So it isn't one
  /// that refuses that, whatever it is [known] for.
  void _takesForm(
    String name,
    _Server server,
    _Wants wants,
    _Answer answer,
    ServerHabit? known,
  ) {
    final isMuch = answer.found.response.contentLength > rules.parts.first;
    for (final habit in [
      ?known,
      if (wants.isRange && wants.last == null) ServerHabit.wantsEnds,
      if (isMuch) ServerHabit.wantsParts,
    ]) {
      server.shown.remove(habit);
      _finds(name, server, habit, isSo: false);
    }
  }

  /// What comes of [request] in another form, where [refusal] may mean this one:
  /// with the film's last byte named, or for a part that is short enough. Else
  /// it is [refusal].
  ///
  /// A look at one byte says first whether the server sends anything of it at
  /// all: that is all that a dead link costs, and only once. All of it is over
  /// when [watch] is at [RefusalRules.patience]. One that was refused though it
  /// [hadEnd] may only be too long.
  Future<_Answer> _inOtherForm(
    SourceRequest request,
    _Wants wants,
    String name,
    _Server server,
    _Reading read,
    AskedSource source,
    _Answer refusal,
    Stopwatch watch, {
    bool hadEnd = false,
  }) async {
    final hangsUpOnOpen =
        refusal.isHungUp && wants.isRange && wants.last == null && !hadEnd;
    final isKnown =
        !source.isFormInVain &&
        (server.habits.contains(ServerHabit.wantsEnds) ||
            server.habits.contains(ServerHabit.wantsParts));
    bool mayBeForm() =>
        wants.isFile &&
        refusal.isOfForm &&
        (isKnown ||
            source.mayChangeForm &&
                (!refusal.isForbidden ||
                    wants.isRange && source.isPastItsName));
    if (!hangsUpOnOpen && !mayBeForm()) return refusal;
    // Its connection may be the only one that the server gives.
    final held = await refusal.held();
    Duration left() => rules.patience - watch.elapsed;
    Future<_Answer?> tried() => _tryForms(
      request,
      wants,
      name,
      server,
      read,
      left,
      hangsUpOnOpen: hangsUpOnOpen,
      hadEnd: hadEnd,
    );
    // One part of a stream says nothing of the others.
    if (!wants.isFile) return await tried() ?? held;
    // Another request for the film may be about to find it out.
    while (true) {
      final found = source.formTried;
      if (found == null) break;
      if (left() <= Duration.zero || read.isEnded) return held;
      await Future.any([found, read.ended]).timeout(left(), onTimeout: () {});
    }
    if (!hangsUpOnOpen && !mayBeForm()) return held;

    source.triesForm();
    read.isUnsure = false;
    bool? helps;
    try {
      final answer = await tried();
      if (answer != null) {
        helps = true;
        return answer;
      }
      if (!read.isUnsure && !read.isEnded) helps = false;
      return held;
    } finally {
      source.foundForm(helps: helps);
    }
  }

  /// The film in the first form that brings it. Null where none does.
  Future<_Answer?> _tryForms(
    SourceRequest request,
    _Wants wants,
    String name,
    _Server server,
    _Reading read,
    Duration Function() left, {
    required bool hangsUpOnOpen,
    required bool hadEnd,
  }) async {
    final length = await _lengthOf(request, wants, server, read, left);
    if (length == null) return null;
    var habit = ServerHabit.wantsEnds;
    final wantsParts =
        wants.isFile && server.habits.contains(ServerHabit.wantsParts);
    var answer = wants.last == null && !hadEnd && !wantsParts
        ? await _withEnd(request, wants, server, read, left: left)
        : null;
    if (wants.isFile && (answer == null || !answer.isGood && answer.isOfForm)) {
      answer?.leave();
      habit = ServerHabit.wantsParts;
      answer = await _inParts(
        request,
        wants,
        server,
        read,
        left: left,
        wasRefused: true,
      );
    }
    if (answer == null || !answer.isGood) {
      answer?.leave();
      return null;
    }
    if (answer.isInParts) habit = ServerHabit.wantsParts;
    if (!wants.isFile && habit == ServerHabit.wantsParts) return answer;
    // A server may also let in a moment later what it has refused, whatever the
    // form. A second time that is no chance any more; and that one hangs up just
    // on what has no end says enough.
    final times = server.shown.update(habit, (n) => n + 1, ifAbsent: () => 1);
    if (times >= 2 || hangsUpOnOpen && habit == ServerHabit.wantsEnds) {
      _finds(name, server, habit, isSo: true);
    }
    return answer;
  }

  Future<_Answer> _send(SourceRequest request, _Reading read) async {
    try {
      return _Answer(await request.send(_client(), gone: read.ended));
    } on IOException catch (error, stack) {
      if (read.isEnded) rethrow;
      if (!_isServers(error)) read.isUnsure = true;
      return _Answer.none(error, stack);
    }
  }

  /// Sends [request] for [range], and waits no longer than there is [left]. Null
  /// when nothing came by then. Without [left] it waits as for any other.
  Future<_Answer?> _sendFor(
    String range,
    SourceRequest request,
    _Reading read,
    Duration Function()? left,
  ) async {
    final within = left?.call();
    _Answer? answer;
    try {
      if (within == null || within > Duration.zero) {
        answer = await _send(request.forRange(range, within: within), read);
      }
    } on TimeoutException {
      if (within == null) rethrow;
      // As if there had been no time left for it.
    }
    // One that is busy says nothing of the form.
    if (answer == null || answer.isRefusal && !answer.isOfForm) {
      read.isUnsure = true;
    }
    return answer;
  }

  /// How long the film is that [request] is for: the server says it with the
  /// byte where [wants] begins. Null when it doesn't, or sends no such part.
  Future<int?> _lengthOf(
    SourceRequest request,
    _Wants wants,
    _Server server,
    _Reading read,
    Duration Function()? left,
  ) async {
    if (server.lengths[read.address] case final known?) return known;
    final from = wants.from;
    final look = await _sendFor('bytes=$from-$from', request, read, left);
    look?.leave();
    final length = look?.length;
    // A playlist grows.
    if (length == null || !wants.isFile) return length;
    if (server.lengths.length >= _films) server.lengths.clear();
    return server.lengths[read.address] = length;
  }

  /// Asks for the film from where [wants] begins up to its last byte, by name.
  /// Null when the server doesn't say which one that is, or sends no such part.
  Future<_Answer?> _withEnd(
    SourceRequest request,
    _Wants wants,
    _Server server,
    _Reading read, {
    Duration Function()? left,
  }) async {
    final from = wants.from;
    final length = await _lengthOf(request, wants, server, read, left);
    if (length == null || from >= length) return null;
    final range = 'bytes=$from-${length - 1}';
    final answer = await _sendFor(range, request, read, left);
    if (answer == null || answer.isRefusal) return answer;
    final found = _whole(answer, wants, request, read, size: length - from);
    if (found != null) return found;
    if (!answer.isGood && !answer.isPastTheEnd) return answer;
    // The film is another one by now.
    answer.leave();
    server.lengths.remove(read.address);
    return null;
  }

  /// Asks for the film from where [wants] begins, in the longest parts that the
  /// server sends. Where it refuses them all that is the last refusal. Null when
  /// it doesn't say how long the film is, or there is nothing shorter to ask for
  /// than what [wasRefused].
  Future<_Answer?> _inParts(
    SourceRequest request,
    _Wants wants,
    _Server server,
    _Reading read, {
    Duration Function()? left,
    bool wasRefused = false,
  }) async {
    final from = wants.from;
    final length = await _lengthOf(request, wants, server, read, left);
    if (length == null || from >= length) return null;
    final last = min(wants.last ?? length - 1, length - 1);
    _Answer? refusal;
    for (final size in rules.parts) {
      if (size > (server.part ?? size) || wasRefused && size > last - from) {
        continue;
      }
      final range = 'bytes=$from-${min(from + size - 1, last)}';
      final answer = await _sendFor(range, request, read, left);
      if (answer == null) break;
      refusal?.leave();
      refusal = null;
      final found = _whole(answer, wants, request, read, size: size);
      if (found != null) {
        // The film's last bytes say nothing of how many it sends at once.
        if (from + size - 1 <= last) server.part = size;
        // It may have refused a longer part as if the film ended before that.
        server.lengths[read.address] = answer.length!;
        return found;
      }
      if (answer.isGood || answer.isPastTheEnd) {
        server.lengths.remove(read.address);
      }
      if (answer.isGood) {
        answer.leave();
        return null;
      }
      refusal = answer;
      if (!answer.isOfForm) break;
    }
    return refusal;
  }

  /// [answer] as the player gets it: all that it [wants]. When it is a part of
  /// that alone the others follow it, of the [size] that was asked for. Null when
  /// it doesn't begin there.
  _Answer? _whole(
    _Answer answer,
    _Wants wants,
    SourceRequest request,
    _Reading read, {
    required int size,
  }) {
    final part = answer.part;
    if (part == null || part.from != wants.from) return null;
    final last = min(wants.last ?? part.all - 1, part.all - 1);
    final isAll = part.last >= last;
    if (isAll && wants.isRange) return answer;
    final (:response, :body, :finalUri) = answer.found;
    final head = (
      status: wants.isRange ? HttpStatus.partialContent : HttpStatus.ok,
      length: last + 1 - part.from,
      range: wants.isRange ? 'bytes ${part.from}-$last/${part.all}' : null,
    );
    if (isAll) return _Answer(answer.found, head: head);
    final all = inParts(
      (response: response, body: body, finalUri: finalUri),
      part,
      last: last,
      size: size,
      ask: _partsOf(request, read, at: finalUri),
    );
    return _Answer(
      (response: response, body: all, finalUri: finalUri),
      head: head,
      isInParts: true,
    );
  }

  /// Asks for more parts of what [request] is for, [at] the address that the
  /// first one came from. That may have run out by then, or its server be gone:
  /// then the source's own is asked, which may lead to another.
  Future<UpstreamAnswer> Function(int from, int last) _partsOf(
    SourceRequest request,
    _Reading read, {
    required Uri at,
  }) {
    var address = at;
    // The first one may have had little time left.
    Future<UpstreamAnswer> ask(int from, int last, {Uri? at}) => request
        .forRange('bytes=$from-$last', within: rules.partWithin, at: at)
        .send(_client(), gone: read.ended);
    return (from, last) async {
      if (address != request.uri) {
        try {
          final answer = await ask(from, last, at: address);
          if (partOf(answer.response)?.from == from) return answer;
          unawaited(answer.body.listen(null).cancel());
        } on Exception {
          if (read.isEnded) rethrow;
        }
      }
      final answer = await ask(from, last);
      address = answer.finalUri;
      return answer;
    };
  }

  static const int _films = 16;
  static final RegExp _range = RegExp(r'^bytes=(\d{1,18})-(\d{0,18})$');
  static final RegExp _begins = RegExp(r'^bytes=(\d{1,18})-');
  static final RegExp _part = RegExp(r'^bytes=\d*-\d+$');

  /// What [request] wants, where its server may want it in another form: a film
  /// to its end, or more of it than the shortest part. Of what is no [isFile] only
  /// what has a place and no end.
  _Wants? _wantsOf(SourceRequest request, {required bool isFile}) {
    if (request.method != 'GET') return null;
    if (request.range == null) {
      return isFile
          ? (from: 0, last: null, isRange: false, isFile: true)
          : null;
    }
    final range = _range.firstMatch(_rangeOf(request));
    if (range == null) return null;
    final from = int.parse(range[1]!);
    final last = int.tryParse(range[2]!);
    if (last != null && (!isFile || last + 1 - from <= rules.parts.last)) {
      return null;
    }
    return (from: from, last: last, isRange: true, isFile: isFile);
  }

  /// Where [request] begins.
  static int _from(SourceRequest request) {
    final range = _begins.firstMatch(_rangeOf(request));
    return range == null ? 0 : int.parse(range[1]!);
  }

  /// Whether [request] is for a part with an end.
  static bool _hasEnd(SourceRequest request) =>
      _part.hasMatch(_rangeOf(request));

  static String _rangeOf(SourceRequest request) =>
      request.range?.trim().toLowerCase() ?? '';

  static const _replaced = 'Another request took its place';

  /// Waits until fewer than [below] others are under way at [server], and none
  /// that [read] takes the place of; and for no longer than [within]. Null for
  /// [below] is any number. Nobody waits for those that have much to come still:
  /// two films, or picture and sound, in files of their own.
  ///
  /// Then it [enters], in the same moment, or two that wait would both find the
  /// server free. Of those that are asked [isAgain] each waits for the answer to
  /// the one before it.
  ///
  /// What [read] takes the place of ends at once. Two readers of one address
  /// would do that to each other all the time, so there each has its turn.
  Future<void> _waits(
    _Server server,
    _Reading read, {
    required Duration within,
    required int? below,
    bool enters = false,
    bool isAgain = false,
  }) async {
    final watch = Stopwatch()..start();
    server.waiting.add(read);
    while (!read.isEnded) {
      final turn = server.hasTwoReaders(read) ? rules.turn : Duration.zero;
      if (watch.elapsed >= turn) {
        _makeWay(server, read, server.open);
        _makeWay(server, read, server.waiting);
      }
      final others = [
        for (final other in server.open)
          if (other != read) other,
      ];
      final isFree =
          !others.any(read.replaces) &&
          !(isAgain && server.isAskedAgain) &&
          (below == null ||
              others.length < below ||
              others.every((other) => other.hasMuchToCome));
      final until = watch.elapsed < turn && turn < within ? turn : within;
      final left = until - watch.elapsed;
      if (isFree || left <= Duration.zero && until == within) {
        if (enters) server.enters(read, isAgain: isAgain);
        return;
      }
      if (left <= Duration.zero) continue;
      await Future.any([server.nextChange, read.ended])
          .timeout(left, onTimeout: () {});
    }
    throw const Replaced(_replaced);
  }

  /// Ends those of [others] that [read] takes the place of.
  void _makeWay(_Server server, _Reading read, Iterable<_Reading> others) {
    for (final other in [...others]) {
      if (!read.replaces(other)) continue;
      server.wasEnded(other);
      other.end();
    }
  }

  void _proves(String name, _Server server) {
    if (++server.proofs < 2) return;
    _finds(name, server, ServerHabit.oneAtATime, isSo: true);
  }

  void _disproves(String name, _Server server) {
    server
      ..proofs = 0
      ..one = null;
    _finds(name, server, ServerHabit.oneAtATime, isSo: false);
  }

  void _finds(
    String name,
    _Server server,
    ServerHabit habit, {
    required bool isSo,
  }) {
    if (server.habits.contains(habit) == isSo) return;
    isSo ? server.habits.add(habit) : server.habits.remove(habit);
    _habits[serverKeyOf(name)] = {...server.habits};
    onHabit?.call(name, habit, isSo: isSo);
  }
}

/// What a request wants of a film: from a byte on up to the [last], or without
/// one to its end. [isRange] when it says so, and doesn't ask for the file; and
/// [isFile] when that is a film.
typedef _Wants = ({int from, int? last, bool isRange, bool isFile});

/// What a server answers when it takes no more requests than it has: 403 and
/// 503 mostly, 429 and 509 by the book.
bool _refuses(int status) => const {
  HttpStatus.forbidden,
  HttpStatus.tooManyRequests,
  HttpStatus.serviceUnavailable,
  509, // Bandwidth limit exceeded.
}.contains(status);

/// Whether [error] is a server's that takes no connection, or hangs up before
/// it answers. Not a line that is gone.
bool _isServers(IOException error) =>
    error is HttpException && error is! UselessAnswer ||
    // It hung up while the connection was made safe. What is wrong with its
    // certificate comes with a reason.
    error is TlsException && error.osError == null ||
    error is SocketException &&
        // Refused and reset: by macOS and iOS, Linux and Android, Windows.
        const {
          61,
          111,
          10061,
          54,
          104,
          10054,
        }.contains(error.osError?.errorCode);

/// A server's answer, or that there was none.
final class _Answer {
  _Answer(UpstreamAnswer this._found, {this.head, this.isInParts = false})
    : _error = null,
      _stack = null;
  _Answer.none(IOException this._error, StackTrace this._stack)
    : _found = null,
      head = null,
      isInParts = false;

  /// What the player hears of its length and range, where the server's own words
  /// are about something else than the player has asked for.
  final FilmHead? head;

  /// Whether it is asked for part by part.
  final bool isInParts;

  final UpstreamAnswer? _found;
  final IOException? _error;
  final StackTrace? _stack;

  bool get isThere => _found != null;

  bool get isRefusal => switch (_found) {
    final found? => _refuses(found.response.statusCode),
    null => _isServers(_error!),
  };

  bool get isForbidden => _found?.response.statusCode == HttpStatus.forbidden;

  /// Whether the film has no such part: it may be another one by now.
  bool get isPastTheEnd =>
      _found?.response.statusCode == HttpStatus.requestedRangeNotSatisfiable;

  /// Whether something of the film comes.
  bool get isGood => _found != null && _found.response.statusCode ~/ 100 == 2;

  /// Whether it may be the request's form that the server refuses.
  bool get isOfForm =>
      isHungUp ||
      const {
        HttpStatus.badRequest,
        HttpStatus.forbidden,
        HttpStatus.requestedRangeNotSatisfiable,
      }.contains(_found?.response.statusCode);

  /// The connection was taken, and ended without an answer.
  bool get isHungUp => _error is HttpException && _error is! UselessAnswer;

  /// The part of the film that this is.
  PartOfFile? get part => switch (_found) {
    final found? => partOf(found.response),
    null => null,
  };

  /// The film's length, where this is a part of it.
  int? get length => part?.all;

  /// The same with its connection free again.
  Future<_Answer> held() async => switch (_found) {
    final found? => _Answer(await holdRefusal(found)),
    null => this,
  };

  /// For how long the server wants to be left alone, if it says that.
  Duration? get after => switch (_found) {
    final found? => retryAfterOf(found.response),
    null => null,
  };

  /// The answer. Throws what has come in its place.
  UpstreamAnswer get found =>
      _found ?? (Error.throwWithStackTrace(_error!, _stack!));

  /// Nobody reads it.
  void leave() => unawaited(_found?.body.listen(null).cancel());
}

/// What a server may have counted beside a request: another one that is under
/// way, or was cut a moment ago. [hadMuch] says that much was still to come, and
/// [wasServers] that the server itself has cut it, or the line.
typedef _Counted = ({bool hadMuch, bool wasServers, bool isTry});

/// What is known of one server, and what is under way there.
final class _Server {
  _Server(this.habits);

  final Set<ServerHabit> habits;

  /// The requests that it is sending an answer to, or is about to.
  final List<_Reading> open = [];

  /// Those that go out later.
  final Set<_Reading> waiting = {};

  Completer<void>? _changes;

  /// Completes when one of [open] is no longer under way, or one that was asked
  /// again has its answer.
  Future<void> get nextChange => (_changes ??= Completer()).future;

  void _changed() {
    final told = _changes;
    _changes = null;
    told?.complete();
  }

  /// The one that is asked again right now.
  _Reading? _again;
  bool get isAskedAgain => _again != null;

  void enters(_Reading read, {bool isAgain = false}) {
    waiting.remove(read);
    open.add(read);
    if (isAgain) _again = read;
  }

  void wasAskedAgain(_Reading read) {
    if (_again != read) return;
    _again = null;
    _changed();
  }

  /// Whether [read] was under way.
  bool leaves(_Reading read) {
    if (!open.remove(read)) return false;
    _changed();
    return true;
  }

  /// Runs since it was seen to let a request in after another one's end.
  Stopwatch? one;

  /// What was cut lately, and since when.
  final List<({_Counted what, Stopwatch since})> _cuts = [];

  void wasCut(_Reading read, {required bool byServer}) =>
      _cuts.add((what: read.counted(byServer), since: Stopwatch()..start()));

  /// How long the films there are, by the address.
  final Map<String, int> lengths = {};

  /// How often it was seen to take one request at a time.
  int proofs = 0;

  /// How often it has shown each of its habits that are about the form of a
  /// request, since the app runs.
  final Map<ServerHabit, int> shown = {};

  /// Whether it has the [habit], and has shown it since the app runs.
  bool hasShown(ServerHabit habit) =>
      habits.contains(habit) && shown.containsKey(habit);

  /// The most bytes that it has sent for a request, where it doesn't send any
  /// number.
  int? part;

  /// What it has refused each time ([_Reading.wish]), and since when.
  final Map<String, Stopwatch> vain = {};

  /// Runs since it did that with nothing else under way: then it does so
  /// whatever is asked for.
  Stopwatch? _allVain;

  void wasVain(String wish, {required bool isForAll}) {
    if (vain.length >= 64) vain.remove(vain.keys.first);
    vain[wish] = Stopwatch()..start();
    if (isForAll) _allVain = Stopwatch()..start();
  }

  /// Whether it is of no use to ask again for [wish].
  bool isVain(String wish, RefusalRules rules) => [
    vain[wish],
    _allVain,
  ].any((since) => since != null && since.elapsed < rules.oneFor);

  bool isOne(RefusalRules rules) {
    if (one case final since? when since.elapsed >= rules.oneFor) one = null;
    return one != null || habits.contains(ServerHabit.oneAtATime);
  }

  /// Whether it may still count a connection that was cut.
  bool lingers(RefusalRules rules) {
    _cuts.removeWhere((cut) => cut.since.elapsed >= rules.lingers);
    return _cuts.isNotEmpty;
  }

  /// How many requests it may count beside [read].
  int countsBeside(_Reading read, RefusalRules rules) =>
      (lingers(rules) ? _cuts.length : 0) +
      open.where((other) => other != read).length;

  /// The one that it may count beside [read], where that is just one.
  _Counted onlyBeside(_Reading read) => [
    for (final other in open)
      if (other != read) other.counted(false),
    for (final cut in _cuts) cut.what,
  ].single;

  /// Whether [read] is for a part of a film that is under way itself.
  bool isBesideItsFilm(_Reading read) =>
      read.isPart &&
      open.any(
        (other) => !other.isPart && !other.isTry && other.what == read.what,
      );

  /// What was ended for others lately.
  final List<({_Reading read, Stopwatch since})> _ended = [];

  /// The times that somebody went on where one was ended.
  final List<({String what, Stopwatch since})> _returns = [];

  static const _lately = Duration(seconds: 10);

  void wasEnded(_Reading read) {
    if (read.isTry || read.isPart) return;
    _ended.add((read: read, since: Stopwatch()..start()));
  }

  /// Notes it when [read] goes on where another one was ended: that one's reader
  /// still wants the film. A jump begins somewhere else.
  void sees(_Reading read) {
    if (read.isTry || read.isPart) return;
    _ended.removeWhere((one) => one.since.elapsed >= _lately);
    final at = _ended.indexWhere((one) => read.goesOnAt(one.read));
    if (at < 0) return;
    _ended.removeAt(at);
    _returns.add((what: read.what, since: Stopwatch()..start()));
  }

  /// Whether [read]'s address has two readers that take the connection from
  /// each other.
  bool hasTwoReaders(_Reading read) {
    _returns.removeWhere((one) => one.since.elapsed >= _lately);
    return _returns.where((one) => one.what == read.what).length >= 2;
  }
}

/// How much may lie in the systems between two ends of a connection.
const int _onTheWay = 8 << 20;

/// One request, up to its answer's last byte.
final class _Reading {
  _Reading(
    this.address, {
    required this.stream,
    required this.from,
    required this.isPart,
    required this.isTry,
    required this.number,
    required this.wants,
  });

  final String address;
  final String stream;

  /// Its first byte.
  final int from;

  /// Whether it is for a part with an end, and not for all from there on.
  final bool isPart;
  final bool isTry;

  /// Which one it is: a later one's is higher.
  final int number;

  /// What it is for, where its server may want that asked for in another form.
  final _Wants? wants;

  /// Whether a try for it was given up before the server had answered.
  bool isUnsure = false;

  /// The stream and the address.
  String get what => '$stream $address';

  /// What the server is asked for. It may refuse a film's parts, and send the
  /// film.
  String get wish => isPart ? 'a part of $address' : address;

  /// Whether [other] ends for this one: the older one for the same film, and
  /// any trial. A part takes the place of nothing that plays.
  bool replaces(_Reading other) =>
      other.isTry || !isPart && other.number < number && other.what == what;

  /// How the server may count it.
  _Counted counted(bool wasServers) =>
      (hadMuch: hasMuchToCome, wasServers: wasServers, isTry: isTry);

  int _got = 0;

  /// Whether this one goes on where [other] ended. What lay between here and the
  /// player then may never have reached it.
  bool goesOnAt(_Reading other) {
    final end = other.from + other._got;
    return other.what == what &&
        from >= max(other.from, end - _onTheWay) &&
        from <= end;
  }

  /// Completes when another one takes its place.
  final Completer<void> _end = Completer();
  Future<void> get ended => _end.future;
  bool get isEnded => _end.isCompleted;

  StreamController<List<int>>? _body;
  StreamSubscription<List<int>>? _reading;
  void Function({required bool wasCut, bool byServer})? _tell;
  int _left = 0;

  /// Whether the server is still sending for sure: more than what may lie in
  /// the systems between here and there.
  bool get hasMuchToCome => _left > _onTheWay;

  /// Since when it rests, as the player has enough.
  DateTime? _rests;

  /// How much it still has to bring after a long rest to be trusted again: more
  /// than what may have lain in the systems all the time.
  int _unproven = 0;
  Timer? _silent;

  /// [body], of [length] bytes, or -1 where nobody knows. [over] hears of its
  /// end.
  ///
  /// It ends when it says nothing for [silence] after a [trustedRest]: the
  /// player asks anew sooner by that than after its own patience. With null it
  /// doesn't, as the player couldn't go on where it was.
  Stream<List<int>> follow(
    Stream<List<int>> body, {
    required int length,
    required Duration? silence,
    required void Function({required bool wasCut, bool byServer}) over,
  }) {
    _left = max(0, length);
    void ends({required bool wasCut, bool byServer = false}) {
      _silent?.cancel();
      over(wasCut: wasCut, byServer: byServer);
    }

    _tell = ends;
    void listens() {
      _silent?.cancel();
      if (silence != null && _unproven > 0) _silent = Timer(silence, end);
    }

    final told = _body = StreamController<List<int>>(sync: true);
    told.onListen = () {
      if (isEnded) return;
      final reading = _reading = body.listen(
        (bytes) {
          _left = max(0, _left - bytes.length);
          _got += bytes.length;
          if (_unproven > 0) {
            _unproven -= bytes.length;
            listens();
          }
          told.add(bytes);
        },
        onError: (Object error, StackTrace stack) {
          ends(wasCut: true, byServer: true);
          told.addError(error, stack);
        },
        onDone: () {
          ends(wasCut: false);
          unawaited(told.close());
        },
      );
      told
        ..onPause = () {
          _silent?.cancel();
          _rests ??= clock.now();
          reading.pause();
        }
        ..onResume = () {
          final since = _rests;
          _rests = null;
          if (since != null &&
              clock.now().difference(since).abs() >= trustedRest) {
            _unproven = _onTheWay;
          }
          reading.resume();
          listens();
        }
        ..onCancel = () {
          // What is just asked for is for nobody any more.
          if (!isEnded) _end.complete();
          final left = reading.cancel();
          ends(wasCut: true);
          // Nor does anybody hear how that ends.
          return left.catchError((Object _) {});
        };
    };
    if (isEnded) _breakOff(body);
    return told.stream;
  }

  /// Ends it where it is: another one takes its place. Its reader hears that it
  /// broke off.
  void end() {
    if (isEnded) return;
    // Without a body its answer is still to come, and ends with this.
    _end.complete();
    if (_body != null) _breakOff();
    _tell?.call(wasCut: true);
  }

  void _breakOff([Stream<List<int>>? unread]) {
    unread?.listen(null).cancel().ignore();
    _reading?.cancel().ignore();
    _body!.addError(const HttpException(SingleReads._replaced));
    unawaited(_body!.close());
  }
}
