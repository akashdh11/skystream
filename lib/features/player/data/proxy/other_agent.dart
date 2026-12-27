/// Asking a server once more under another name, when it refuses a source for
/// the one that the player gives itself (plan NP-05).
library;

import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:sky_net/sky_net.dart'
    show isWebPage, kProbeSniffBytes, mayBeWebPage;

import 'held_refusal.dart';
import 'manifest_sniff.dart' show couldBeManifest;
import 'peeked_body.dart';
import 'server_habit.dart';
import 'several_reads.dart';
import 'upstream.dart' show Replaced, StillRefused, UpstreamAnswer, headerOf;

/// What is known of one source.
final class AskedSource {
  /// One for which nothing is tried. It goes under the names that are known.
  AskedSource.untried() : _isOver = true, _isUntried = true;

  AskedSource._() : _isUntried = false;

  final bool _isUntried;

  /// By the server the name under which it has let the source in. That one
  /// stays, whatever another source hears there.
  final Map<String, String> _letIn = {};
  static const int _maxLetIn = 64;

  /// Whether no refusal is its name's any more: some of the film has come, or
  /// another name was tried, by the app too.
  bool _isOver = false;

  /// The same as a question: a 403 may be for another reason then.
  bool get isPastItsName => _isOver;

  /// Whether the engine was refused under the source's own name. It goes under the
  /// other one then, where nothing is known.
  bool _refusesOwn = false;

  /// Whether a server that refuses it may still be asked for it in another form
  /// (`SingleReads`). Once in vain is enough: most refusals mean the source.
  bool get mayChangeForm => !_isUntried && !_isFormInVain;

  /// Whether its server has refused it in another form as well, under the name
  /// that it goes by.
  bool get isFormInVain => _isFormInVain;
  bool _isFormInVain = false;

  /// Whether another form has brought it. What the engine was refused for says
  /// nothing of its name then.
  bool _wantsForm = false;

  Completer<void>? _form;

  /// Completes when it is known what comes of another form. Null while nobody
  /// tries one.
  Future<void>? get formTried => _form?.future;

  /// It is asked for in another form now, up to [foundForm].
  void triesForm() => _form = Completer();

  /// Another form [helps], or not. Null where nobody can tell: it was given up
  /// before the server had said so.
  void foundForm({required bool? helps}) {
    _form?.complete();
    _form = null;
    if (helps == null) return;
    _isFormInVain = !helps;
    if (helps) _wantsForm = true;
  }

  /// Something of the film has come. What its servers refuse from now on they
  /// refuse for another reason: a link that has run out, or too many requests.
  void shows() => _isOver = true;

  void _isLetIn(Map<String, String> said) {
    _letIn.addAll(said);
    while (_letIn.length > _maxLetIn) {
      _letIn.remove(_letIn.keys.first);
    }
  }
}

/// The names under which servers are asked.
///
/// Some servers refuse browsers, others all but browsers. So when one answers a
/// source that has shown nothing yet with a 403 or a 428, it is asked once more,
/// at once, under a name of the other kind. If that brings the film, and no web
/// page, the server is asked so at once from then on, for whatever source: that is
/// one of its habits ([ServerHabit.ofNames]), which the app keeps for a week.
///
/// One that refuses such a source under the name that it is known to let in is
/// forgotten, and asked once under the other: servers change. Where that is
/// refused too it was only a dead link, maybe: for a minute others there still go
/// under the name that was known, and if that lets one in it is known again.
///
/// No other name is tried for a source of which the app has found out by itself
/// what comes of its names ([opens]): the player hears the first refusal. Nor is
/// one at a server that is read in pieces. It has given films under the name that
/// is known, and gets two requests for each as it is: for the first piece, and for
/// what the player has asked for.
///
/// So no server gets more than one request beside those the player sends. It may
/// refuse everybody for a while, for having been asked too often: where the other
/// name was refused too, none is tried there for a minute, and for that source
/// never again. While one request asks under another name, those that the same
/// server has refused meanwhile wait for what comes of it.
///
/// What comes with a cookie that a site's check gave is not for this: it holds
/// only under the name that has earned it.
final class OtherAgents {
  OtherAgents({this.onHabit});

  /// Hears which names a server refuses, by [SeveralReads.serverOf].
  final HabitFound? onHabit;

  static const int _maxServers = 64;
  static const Duration _restTime = Duration(minutes: 1);

  /// How long the player waits for both answers. Its engines give a silent
  /// connection up after 15 seconds.
  static const Duration _patience = Duration(seconds: 11);

  /// The servers that refuse one kind of names and let the other in, by
  /// [serverKeyOf]. The one found last is the last.
  final Map<String, ServerHabit> _habits = {};

  /// As many as the app keeps.
  static const int _maxHabits = 200;

  /// The servers that have refused both, until when nothing is tried there, and
  /// what was known of them before.
  final Map<String, ({DateTime until, ServerHabit? was})> _resting = {};

  /// The servers that are being asked under another name.
  final Map<String, Future<void>> _trying = {};

  /// The one used last is the last.
  final Map<String, AskedSource> _sources = {};
  static const int _maxSources = 128;

  /// The source [key]. It is the same one when it is opened again, as recovery
  /// does.
  AskedSource sourceOf(String key) {
    final source = _sources[key] ?? AskedSource._();
    isNow(key, source);
    return source;
  }

  /// The source [key] at [server] is opened, and the app knows [names] of them:
  /// what was found out here, and what it has found out by itself since.
  void opens(String key, String server, KnownNames names) {
    if (names.habit case final habit?) {
      _habits.remove(serverKeyOf(server));
      _keep(serverKeyOf(server), habit);
    }
    final source = sourceOf(key);
    if (names.tried == NamesTried.none || source._isOver) return;
    source
      .._isOver = true
      .._refusesOwn = names.tried == NamesTried.own;
  }

  /// From now on [key] is [source].
  void isNow(String key, AskedSource source) {
    _sources.remove(key);
    if (_sources.length >= _maxSources) _sources.remove(_sources.keys.first);
    _sources[key] = source;
  }

  /// Takes in what was known of servers before. What was seen here counts more.
  void knows(ServerHabits habits) {
    for (final MapEntry(key: server, value: all) in habits.entries) {
      final habit = all.where(ServerHabit.ofNames.contains).firstOrNull;
      if (habit != null && !_habits.containsKey(server)) _keep(server, habit);
    }
  }

  /// Forgets the sources. What servers do stays known.
  void clear() {
    _resting.clear();
    _sources.clear();
  }

  /// Sends [request] for [source] with [by], under the names that are known, and
  /// once more under another when that may help and [mayTry] allows it. The player
  /// hears one answer: the film's, or else the first refusal. Where only the engine
  /// has heard that, and a page comes now, it is a [StillRefused].
  ///
  /// [hangUp] ends the connection that an answer has left open once it was read:
  /// a server may count them.
  Future<SourceAnswer> send(
    SourceRequest request,
    AskedSource source, {
    required Future<SourceAnswer> Function(SourceRequest request) by,
    required Future<void> Function(UpstreamAnswer answer) hangUp,
    bool mayTry = true,
  }) async {
    final own = _agentOf(request);
    if (own == null) return by(request);
    final begins = source._refusesOwn ? otherAgentThan(own) : own;
    final since = clock.stopwatch()..start();
    final first = SeveralReads.serverOf(request.uri);
    String? known(String server) =>
        source._letIn[server] ?? _knownAt(server, own);

    // What each server on the way was told. A server that sends the request on
    // to another one each time speaks for all of them.
    final said = <String, String>{};
    var answer = await by(
      _under(
        request,
        (server) => said[server] = known(server) ?? known(first) ?? begins,
      ),
    );
    final status = answer.answer.response.statusCode;
    if (_isGood(status)) {
      final isPage =
          !said.keys.every(source._letIn.containsKey) &&
          await _isPage(
            answer.answer,
            within: request.patience,
            goesOnAs: (looked) => answer = (answer: looked, head: answer.head),
          );
      if (isPage) {
        if (!source._refusesOwn) return answer;
        _leave(answer);
        throw const StillRefused();
      }
      source._isLetIn(said);
      for (final MapEntry(key: server, value: agent) in said.entries) {
        final habit = source._refusesOwn && !source._wantsForm && agent != own
            ? habitAgainst(own)
            : _restingAt(server)?.was;
        if (habit == null || _habits.containsKey(serverKeyOf(server))) continue;
        _resting.remove(server);
        _finds(server, habit);
      }
      return answer;
    }
    if (source._isOver ||
        !mayTry ||
        status != HttpStatus.forbidden &&
            status != HttpStatus.preconditionRequired) {
      return answer;
    }

    final refusal = (
      answer: await holdRefusal(answer.answer, hangUp: hangUp),
      head: answer.head,
    );
    final at = SeveralReads.serverOf(answer.answer.finalUri);
    while (_trying[at] != null) {
      await _trying[at];
    }
    final refused = said[at] ?? own;
    final now = known(at);
    // Found out by another request meanwhile.
    final isKnown = now != null && now != refused;
    // Shown something meanwhile, or let in here under this very name before.
    if (source._isOver || !isKnown && source._letIn.containsKey(at)) {
      return refusal;
    }
    // Whatever comes now: what is known for a week mustn't stand in the way for
    // so long.
    final was = _habits[serverKeyOf(at)];
    if (!isKnown) _finds(at, null);
    final within = _patience - since.elapsed;
    if (within < const Duration(seconds: 1) ||
        !isKnown && _restingAt(at) != null) {
      return refusal;
    }

    final other = isKnown
        ? now
        : refused == own
        ? otherAgentThan(own)
        : own;
    final tried = Completer<void>();
    if (!isKnown) _trying[at] = tried.future;
    // That was under the name that is refused.
    source._isFormInVain = false;
    try {
      final servers = {first, at};
      final asking = by(
        _under(request, (server) {
          servers.add(server);
          return other;
        }, within: within),
      );
      var isLate = false;
      Future<SourceAnswer?> film() async {
        var again = await asking;
        final isFilm =
            !isLate &&
            _isGood(again.answer.response.statusCode) &&
            !await _isPage(
              again.answer,
              within: within,
              goesOnAs: (looked) => again = (answer: looked, head: again.head),
            );
        if (isFilm && !isLate) return again;
        _leave(again);
        return null;
      }

      final again = await film().timeout(
        within,
        onTimeout: () {
          // It may have waited for its turn, and be on its way still.
          isLate = true;
          throw TimeoutException('Neither name was let in', _patience);
        },
      );
      if (again != null) {
        source._isLetIn({for (final server in servers) server: other});
        final habit = other == own ? null : habitAgainst(own);
        for (final server in servers) {
          _finds(server, habit);
        }
        return again;
      }
    } on Object catch (error) {
      // No answer is no better than a refusal. But when another request of the
      // player's took this one's place, that one has its try.
      if (error is Replaced ||
          error is! IOException && error is! TimeoutException) {
        return refusal;
      }
    } finally {
      if (!isKnown) unawaited(_trying.remove(at));
      tried.complete();
    }
    source._isOver = true;
    _rest(at, was);
    return refusal;
  }

  static bool _isGood(int status) => status >= 200 && status < 300;

  /// Whether [answer] is a web page: a server that wants somebody else may send
  /// that instead of a refusal. Playlists and keys often call themselves one, so
  /// it goes by how the answer starts. That [goesOnAs] another one then, whose body
  /// begins with what was looked at.
  static Future<bool> _isPage(
    UpstreamAnswer answer, {
    required Duration within,
    required void Function(UpstreamAnswer looked) goesOnAs,
  }) async {
    final (:response, :body, :finalUri) = answer;
    // Most say what they are, and a film's first piece ends the look at any other.
    final type = headerOf(response, HttpHeaders.contentTypeHeader);
    if (!mayBeWebPage(type)) return false;
    final look = PeekedBody(body);
    try {
      while (look.length < kProbeSniffBytes &&
          couldBeManifest(look.start) &&
          await look.readOn(within: within)) {}
    } on Object {
      unawaited(look.cancel());
      rethrow;
    }
    final start = look.start;
    goesOnAs((response: response, body: look.stream, finalUri: finalUri));
    return isWebPage(type, start);
  }

  /// The name for [server] of a source that calls itself [own]; null where
  /// nothing is known of it.
  String? _knownAt(String server, String own) => agentAt(
    _habits[serverKeyOf(server)] ?? _restingAt(server)?.was,
    own: own,
  );

  /// From now on [server] is known to have the [habit], and not the other one;
  /// without it neither.
  void _finds(String server, ServerHabit? habit) {
    final key = serverKeyOf(server);
    final before = _habits.remove(key);
    if (habit != null) _keep(key, habit);
    if (habit == before) return;
    if (before != null) onHabit?.call(server, before, isSo: false);
    if (habit != null) onHabit?.call(server, habit, isSo: true);
  }

  void _keep(String key, ServerHabit habit) {
    if (_habits.length >= _maxHabits) _habits.remove(_habits.keys.first);
    _habits[key] = habit;
  }

  /// Nobody reads it.
  static void _leave(SourceAnswer answer) =>
      unawaited(answer.answer.body.listen(null).cancel());

  ({DateTime until, ServerHabit? was})? _restingAt(String server) {
    final rest = _resting[server];
    return rest != null && rest.until.isAfter(clock.now()) ? rest : null;
  }

  void _rest(String server, ServerHabit? was) {
    _resting.remove(server);
    if (_resting.length >= _maxServers) _resting.remove(_resting.keys.first);
    _resting[server] = (until: clock.now().add(_restTime), was: was);
  }

  /// What [request] says of who asks.
  static String? _agentOf(SourceRequest request) => request
      .headersFor(request.uri)
      .where((header) => _isAgent(header.$1))
      .firstOrNull
      ?.$2;

  static bool _isAgent(String name) =>
      name.toLowerCase() == HttpHeaders.userAgentHeader;

  /// [request], which tells each server the name that [agentFor] gives.
  static SourceRequest _under(
    SourceRequest request,
    String Function(String server) agentFor, {
    Duration? within,
  }) => SourceRequest(
    method: request.method,
    uri: request.uri,
    headersFor: (hop) {
      final agent = agentFor(SeveralReads.serverOf(hop));
      return [
        for (final (name, value) in request.headersFor(hop))
          (name, _isAgent(name) ? agent : value),
      ];
    },
    onSetCookie: request.onSetCookie,
    keepSpelling: request.keepSpelling,
    patience: within ?? request.patience,
  );
}
