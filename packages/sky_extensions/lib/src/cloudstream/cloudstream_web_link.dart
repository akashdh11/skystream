/// The runtime's side of the CloudStream web port (plan 2F-7, Rulings 2F-41 to
/// 2F-45, 2F-47 and 2F-50), as one of the runtime's engine listeners.
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client, Cs3EngineException;

import '../logging/extension_log.dart';
import 'cloudstream_engine_listener.dart';
import 'cloudstream_web.dart';

/// Links the CloudStream engine to the app's [CloudStreamWeb]. The runtime
/// builds one, with the port when it has one, and tells it of every engine's
/// start, events and stop.
/// - Every engine start tells the engine, before any call, the port's
///   repositories, language and clearances, in that order, each waited for
///   10 s at most (Ruling 2F-41). A failed one is logged, and the next goes
///   on.
/// - It listens to the port's changes from its making to [close]: a running
///   engine is told the clearances again 300 ms after the last of a burst of
///   changes, and the language at once (Ruling 2F-42). The repositories are
///   told again when the runtime says they changed ([repositoriesChanged],
///   plan 2H-7).
/// - The engine's site moves, browser-only sites and web requests (a check to
///   solve, a request to send from a site's page, a page to resolve) go to
///   the port (Ruling 2F-43). Every such request is answered, with nothing
///   when the port fails or there is none: a plugin's thread waits up to
///   90 s for it. The pages' ops (`page`, `navigate`, `closePage`, `eval`)
///   are the pages' link's (plan 2F-11, Ruling 2F-74), and this one leaves
///   them alone, logging nothing.
///
/// Whether a person waits, and which plugin a bot check is filed under, are
/// the runtime's, read through [personWaiting] and [checkSourceFor] as each
/// request comes. [personWaiting] gives null when nobody waits, else what says
/// later whether they still do (plan 4A, Ruling 4A-R7).
///
/// Its log lines carry labels and error types alone: the port's values are
/// cookies, agents, headers, bodies and addresses (Ruling 2F-45).
final class CloudStreamWebLink implements CloudStreamEngineListener {
  CloudStreamWebLink(
    this._web, {
    required this._personWaiting,
    required this._checkSourceFor,
    this._log,
  }) {
    if (_web case final web?) _listen(web);
  }

  final CloudStreamWeb? _web;
  final bool Function()? Function() _personWaiting;
  final String Function(String url) _checkSourceFor;
  final ExtensionLog? _log;

  /// The engine running now, from its start to its stop.
  Cs3Client? _client;

  /// The port's changes, heard from the making to [close].
  StreamSubscription<void>? _clearanceChanges;
  StreamSubscription<String>? _languageChanges;

  /// Tells the engine the clearances again, once a burst of changes ends.
  Timer? _clearanceResend;

  bool _closed = false;

  /// How long each thing an engine is told is waited for (Ruling 2F-41).
  static const _tellWait = Duration(seconds: 10);

  /// How long after a change of the clearances the engine is told them, so a
  /// burst of changes tells it once (Ruling 2F-42).
  static const _clearanceDebounce = Duration(milliseconds: 300);

  /// The `webRequest` ops the port answers, and the pages' ops, which the
  /// pages' link answers.
  static const _webOps = {'solve', 'fetch', 'resolve'};
  static const _pageOps = {'page', 'navigate', 'closePage', 'eval'};

  /// Tells a new engine, [client], before any call, the repositories, the
  /// language and the clearances the port gives, in that order (Ruling
  /// 2F-41). With no port, nothing.
  @override
  Future<void> engineStarted(Cs3Client client) async {
    if (_closed) return;
    _client = client;
    final web = _web;
    if (web == null) return;
    await _tellRepositories(client, web);
    await _tell(
      client,
      'setLanguage',
      () => {'language': web.language},
      'its language',
    );
    await _tell(client, 'setClearances', web.clearances, 'the clearances');
  }

  @override
  void onEvent(Cs3Client client, Map<String, dynamic> event) {
    if (_closed) return;
    switch (event['event']) {
      case 'siteMoved' || 'siteMoveDropped' || 'siteBrowserOnly':
        _onSite(event);
      case 'webRequest':
        _onWebRequest(client, event);
    }
  }

  @override
  void engineStopped(Cs3Client client) {
    if (identical(_client, client)) _client = null;
  }

  /// Lets go of the port's changes and of the engine, standing in for that
  /// engine's [engineStopped], which the runtime's close never sends. Nothing
  /// more is heard or sent: not the change of a burst still waiting, nor the
  /// reply or the page reports of a request still under way.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _client = null;
    _clearanceResend?.cancel();
    _clearanceResend = null;
    // Not waited for: a stream still waiting to start may not end at once.
    unawaited(_clearanceChanges?.cancel());
    unawaited(_languageChanges?.cancel());
  }

  /// Listens to [web]'s changes, once, until [close] (Ruling 2F-42).
  void _listen(CloudStreamWeb web) {
    try {
      _clearanceChanges = web.clearancesChanged.listen(
        (_) => _clearancesChanged(),
        onError: (Object _) {},
      );
      _languageChanges = web.languageChanges.listen(
        _languageChanged,
        onError: (Object _) {},
      );
    } on Object catch (error) {
      _warn("the web port's changes can't be heard (${error.runtimeType})");
    }
  }

  /// The clearances changed: the running engine is told them 300 ms after the
  /// last change of a burst, as they are then. With no engine running, nobody
  /// is: the next one is told them as it starts.
  void _clearancesChanged() {
    if (_closed) return;
    _clearanceResend?.cancel();
    _clearanceResend = Timer(_clearanceDebounce, () {
      _clearanceResend = null;
      final client = _client;
      final web = _web;
      if (_closed || web == null || client == null || !client.isRunning) {
        return;
      }
      unawaited(
        _tell(client, 'setClearances', web.clearances, 'the clearances'),
      );
    });
  }

  /// The app's repositories changed (plan 2H-7, Ruling 2H-15): the running
  /// engine is told them again, as the port gives them then. With no engine
  /// running, nobody is, and none is started for it: the next one is told
  /// them as it starts. Once the link has closed, nothing is told.
  void repositoriesChanged() {
    final client = _client;
    final web = _web;
    if (_closed || web == null || client == null || !client.isRunning) return;
    unawaited(_tellRepositories(client, web));
  }

  /// Tells [client] the repositories [web] gives, as [_tell] does.
  Future<void> _tellRepositories(Cs3Client client, CloudStreamWeb web) => _tell(
    client,
    'setRepositories',
    () async => {'repositories': await web.repositories()},
    'its repositories',
  );

  /// The language changed: the running engine is told at once.
  void _languageChanged(String language) {
    final client = _client;
    if (_closed || client == null || !client.isRunning) return;
    unawaited(
      _tell(
        client,
        'setLanguage',
        () => {'language': language},
        'its language',
      ),
    );
  }

  /// Sends [method] to [client] with what [params] gives, waiting 10 s at
  /// most for both. A failure, the port's, the engine's or the wait's, is
  /// logged as [what] with its error's type alone: the values are cookies,
  /// agents, headers, bodies and addresses (Ruling 2F-45). Never fails. An
  /// engine that has stopped is told nothing, and the port isn't asked; once
  /// the link has closed, no engine is told anything.
  Future<void> _tell(
    Cs3Client client,
    String method,
    FutureOr<Map<String, Object?>> Function() params,
    String what,
  ) async {
    if (_closed || !client.isRunning) return;
    try {
      await (() async {
        final values = await params();
        await client.request(method, values).result;
      })().timeout(_tellWait);
    } on Object catch (error) {
      if (client.isRunning) {
        _warn('the CloudStream engine was not told $what (${_kindOf(error)})');
      }
    }
  }

  /// Hands the engine's `siteMoved`, `siteMoveDropped` and `siteBrowserOnly`
  /// to the port (Ruling 2F-43).
  void _onSite(Map<String, dynamic> event) {
    final web = _web;
    if (web == null) return;
    try {
      switch (event) {
        case {
          'event': 'siteMoved',
          'from': final String from,
          'to': final String to,
        }:
          web.siteMoved(from, to);
        case {'event': 'siteMoveDropped', 'from': final String from}:
          web.siteMoveDropped(from);
        case {'event': 'siteBrowserOnly', 'url': final String url}:
          web.siteBrowserOnly(url);
      }
    } on Object catch (error) {
      _warn(
        "the engine's ${event['event']} was not kept (${error.runtimeType})",
      );
    }
  }

  /// Routes a `webRequest` (Ruling 2F-43): a solve, a fetch or a resolve
  /// goes to the port, and is answered. The pages' ops are the pages' link's
  /// (Ruling 2F-74): left alone here.
  void _onWebRequest(Cs3Client client, Map<String, dynamic> event) {
    final op = event['op'];
    final rid = event['rid'];
    if (op is String && _webOps.contains(op) && rid is num) {
      unawaited(_answerWeb(client, event, rid.toInt(), op));
    } else if (op is String && _pageOps.contains(op)) {
      // The pages' link answers it.
    } else {
      _warn('the CloudStream engine sent a web request this app cannot read');
    }
  }

  /// Asks the port for [request]'s answer, and sends it to [client], the
  /// engine that asked, with [rid] (its `webReply`; its `webAnswer` for a
  /// resolve, which is the same method). The port's failure, or no port, is
  /// answered with nothing, as v2 answered a failure: the plugin's thread
  /// waits up to 90 s for it.
  ///
  /// The signals are read now, as the request comes: whether a person waits,
  /// and the plugin a check on its address is filed under. A resolve's page
  /// tells [client] that it is there (`webStarted`, which answers whether the
  /// engine still waits for it), each request it makes (`webCaptured`, which
  /// answers whether the engine is done with it) and each result of its script
  /// (`webScript`), while the resolve is live: from the port's answer on,
  /// the callbacks are void, so neither goes after the reply (review M2).
  Future<void> _answerWeb(
    Cs3Client client,
    Map<String, dynamic> request,
    int rid,
    String op,
  ) async {
    var answer = const <String, Object?>{};
    var live = true;
    final web = _web;
    if (web != null) {
      try {
        final address = request['url'];
        final resolve = op == 'resolve';
        final stillWaiting = _personWaiting();
        answer = await web.answer(
          request,
          personWaiting: stillWaiting != null,
          stillWaiting: stillWaiting,
          checkSource: _checkSourceFor(address is String ? address : ''),
          onOpened: resolve
              ? () async {
                  if (!live || _closed) return false;
                  final waits = await client.request('webStarted', {
                    'rid': rid,
                  }).result;
                  return waits is Map && waits['value'] == true;
                }
              : null,
          onRequest: resolve
              ? (url, method) async {
                  // The resolve has ended, or the link has closed: its page
                  // closes.
                  if (!live || _closed) return true;
                  final done = await client.request('webCaptured', {
                    'rid': rid,
                    'url': url,
                    'method': ?method,
                  }).result;
                  return done is Map && done['value'] == true;
                }
              : null,
          onScript: resolve
              ? (result) async {
                  if (!live || _closed) return;
                  await client.request('webScript', {
                    'rid': rid,
                    'result': result,
                  }).result;
                }
              : null,
        );
      } on Object catch (error) {
        answer = const {};
        _warn(
          "the CloudStream engine's $op request was answered with nothing: "
          'the app failed on it (${error.runtimeType})',
        );
      }
    }
    live = false;
    final reply = {...answer, 'rid': rid};
    await _tell(client, 'webReply', () => reply, 'the answer to its $op');
  }

  /// [error] by its type alone, for the web port's work, whose errors may
  /// quote its values: an engine's error by the class it names.
  static String _kindOf(Object error) =>
      error is Cs3EngineException ? error.type : '${error.runtimeType}';

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the link.
    }
  }
}
