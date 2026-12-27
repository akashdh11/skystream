/// The pages a CloudStream plugin's screen shows on the JVM engines (plan
/// 2F-11, Ruling 2F-74), as one of the runtime's engine listeners (Ruling
/// 2F-50). Not exported: the runtime builds it.
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client, Cs3EngineException;

import '../../logging/extension_log.dart';
import '../cloudstream_engine_listener.dart';
import 'cloudstream_pages.dart';

/// Links the JVM engines' pages to the app's [CloudStreamPages]: v2's routing
/// of the page ops (`CloudStreamWeb.answer`'s), over the runtime.
/// - **The ops.** Each `webRequest` whose `op` is `page`, `navigate`,
///   `closePage` or `eval` goes to the pages, in the order the engine sent
///   them: a page opens with the plugin's agent, scripts and interfaces, loads
///   again, goes, or runs a script.
/// - **The answers** go to the engine that asked, and never to a newer one:
///   what a page does (`webPage{rid, type, …}`, whose answer an answering call
///   or a page dialog waits for), and an eval's result (`webReply{rid,
///   result}`). Nothing is sent once that engine has stopped, or the link has
///   closed.
/// - **With no pages** (a launch that leaves extensions out), a page request
///   is answered at once, as v2 answered when no browser could open: the page
///   is `closed`, and an eval's result is `null`. No plugin's thread waits.
/// - **An engine's stop** closes the pages it asked for ([engineStopped]), and
///   the link's [close] closes every page it opened: each page's browser is
///   disposed, after the ops asked of it before, and one held in a dialog or a
///   call's prompt is let go of at once.
/// - **An engine's start** forgets which pages couldn't open
///   ([engineStarted]): they were an older engine's, and the new one numbers
///   its screens anew (v2 forgot them at each engine start).
///
/// Its log lines carry labels and error types alone: a page's address, its
/// headers, its scripts, its cookies, its dialogs' text and its title are the
/// plugin's and the person's own.
final class CloudStreamPageLink implements CloudStreamEngineListener {
  /// A link to [_pages], or to none. [_log] takes its lines.
  CloudStreamPageLink(this._pages, {this._log});

  final CloudStreamPages? _pages;
  final ExtensionLog? _log;

  /// The pages each engine asked for and has not closed, by their rid: what
  /// its stop closes. An engine numbers its pages from 1, so each engine's
  /// are its own.
  final _opened = <Cs3Client, Set<int>>{};

  bool _closed = false;

  /// The `webRequest` ops that are pages'.
  static const _ops = {'page', 'navigate', 'closePage', 'eval'};

  /// Nothing to tell a new engine; the pages forget which of an older
  /// engine's couldn't open, so a new screen at the same session and node
  /// waits for its own page.
  @override
  Future<void> engineStarted(Cs3Client client) async {
    if (!_closed) _pages?.forgetFailures();
  }

  @override
  void onEvent(Cs3Client client, Map<String, dynamic> event) {
    if (_closed || event['event'] != 'webRequest') return;
    final op = event['op'];
    if (op is! String || !_ops.contains(op)) return;
    final rid = event['rid'];
    if (rid is! num) {
      _warn('the CloudStream engine sent a page request this app cannot read');
      return;
    }
    unawaited(_route(client, op, rid.toInt(), event));
  }

  /// [client] has stopped by itself: the pages it asked for close, and what
  /// they did meanwhile reaches no engine.
  @override
  void engineStopped(Cs3Client client) {
    if (_closed) return;
    final rids = _opened.remove(client);
    if (rids == null || rids.isEmpty) return;
    _info(
      'the CloudStream engine stopped: '
      '${_count(rids.length, 'page')} it showed closed',
    );
    unawaited(_closeAll(rids));
  }

  /// Every page it opened closes, standing in for the stop of the engine the
  /// runtime shuts; their browsers are disposed before this completes.
  /// Nothing more is heard or sent.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final rids = {for (final opened in _opened.values) ...opened};
    _opened.clear();
    await _closeAll(rids);
  }

  /// Closes the pages [rids], all at once: none waits for another's turn.
  Future<void> _closeAll(Set<int> rids) async {
    final pages = _pages;
    if (pages == null || rids.isEmpty) return;
    await Future.wait([
      for (final rid in rids)
        pages
            .close(rid)
            .then<void>(
              (_) {},
              onError: (Object error) =>
                  _warn('a page did not close (${error.runtimeType})'),
            ),
    ]);
  }

  /// [op] of page [rid], which [client] asked for: to the pages, or answered
  /// at once when there are none. A failure is logged by its type while
  /// [client] runs; once it has stopped, it went with it.
  Future<void> _route(
    Cs3Client client,
    String op,
    int rid,
    Map<String, dynamic> event,
  ) async {
    final pages = _pages;
    try {
      switch (op) {
        case 'page':
          if (pages == null) {
            // As v2 answered when no browser could open: closed at once.
            await _reportTo(client)(rid, 'closed', const {});
            return;
          }
          _opened.putIfAbsent(client, () => {}).add(rid);
          await pages.open(event, _reportTo(client));
        case 'navigate':
          final url = event['url'];
          await pages?.navigate(
            rid,
            url is String ? url : '',
            _texts(event['headers']),
            serve: event['serve'],
          );
        case 'closePage':
          _opened[client]?.remove(rid);
          await pages?.close(rid);
        case 'eval':
          final page = event['page'];
          final script = event['script'];
          final result = pages == null || page is! num
              ? 'null'
              : await pages.eval(page.toInt(), script is String ? script : '');
          await _send(client, 'webReply', {'rid': rid, 'result': result});
      }
    } on Object catch (error) {
      if (client.isRunning && !_closed) {
        _warn('a page request ($op) failed (${_kindOf(error)})');
      }
    }
  }

  /// What a page of [client]'s does, told to [client] alone (`webPage`), and
  /// the engine's answer. Fails, sending nothing, once [client] has stopped or
  /// the link has closed: the page's call then gets undefined, and its dialog
  /// cancel.
  CloudStreamPageReport _reportTo(Cs3Client client) =>
      (rid, type, fields) async {
        if (_closed || !client.isRunning) {
          throw StateError('the engine that asked for the page is gone');
        }
        final answer = await client.request('webPage', {
          ...fields,
          'rid': rid,
          'type': type,
        }).result;
        return answer is Map<String, dynamic> ? answer : const {};
      };

  /// Sends [method] to [client], unless it has stopped or the link has
  /// closed.
  Future<void> _send(
    Cs3Client client,
    String method,
    Map<String, Object?> params,
  ) async {
    if (_closed || !client.isRunning) return;
    await client.request(method, params).result;
  }

  static Map<String, String> _texts(Object? json) => {
    if (json is Map)
      for (final e in json.entries) '${e.key}': '${e.value}',
  };

  /// [error] by its type alone: an engine's error by the class it names.
  static String _kindOf(Object error) =>
      error is Cs3EngineException ? error.type : '${error.runtimeType}';

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  void _info(String line) {
    try {
      _log?.call(line);
    } on Object {
      // A log that throws must not stop the link.
    }
  }

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the link.
    }
  }
}
