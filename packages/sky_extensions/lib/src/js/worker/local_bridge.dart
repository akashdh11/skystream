import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart' as crypto_lib;
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;
import 'package:pointycastle/export.dart';
import 'package:sky_core/sky_core.dart' show redactAndCut;

import 'aes_decrypt.dart';
import 'js_unpacker.dart';

/// Registers a channel's handler on a runtime, as `JavascriptRuntime.onMessage`
/// does.
typedef RegisterChannel = void Function(
  String channel,
  Object? Function(Object? args) handler,
);

/// The channels a JS worker answers itself, with no trip to the main isolate:
/// base64, the DOM, regex, JSON paths, hashes, AES, PBKDF2, the unpacker,
/// timers and console output. They are v2's, ported from
/// `lib/core/extensions/engine/js_engine_worker.dart` (`_initBridges`,
/// `:389-736`, with its helpers) under v2's names, payloads and answers.
///
/// The rules a slot holds them to (plan 2D-6):
/// - **No handler returns a `Future`.** flutter_js_ng would settle one from a
///   Dart callback, outside every entry, and after the slot closed that would
///   throw out of the worker. A synchronous channel answers by returning. An
///   asynchronous one returns null, does its work in a timer of this bridge,
///   and answers by evaluating `_resolveDartAsync` through [evaluate].
/// - **Nothing evaluates outside an entry.** [evaluate] is the slot's: it
///   checks that the slot is open and arms its deadline. [close] cancels every
///   timer, so none is left to fire after the runtime is freed.
/// - **Nothing prints plugin text.** Console output leaves through [log],
///   cut, and redacted. Errors that v2 logged with their text are dropped.
/// - **The console is limited** (Ruling 2D-51), here in the worker, before a
///   line crosses the port: each line is cut to 1,000 characters, and a slot
///   sends a burst of up to 100 lines, then at most 20 a second. The lines
///   over that are dropped and counted, and one line a second says how many.
///   `console.error`'s lines say `ERROR: `, as `console.warn`'s say `WARN: `.
final class LocalBridge {
  /// [log] takes one console line for the pool, which logs it at debug level.
  /// [evaluate] runs a script in the slot's runtime, in an entry of its own,
  /// and does nothing once the slot is closed.
  ///
  /// [around], when given, runs each timer's work: the slot publishes it as
  /// an entry of its own, since a parse runs Dart for it there (Ruling 2D-32).
  ///
  /// [scrub], when given, takes what only the slot knows to be secret out of
  /// every console line that brings no step of its own (6D-R5): a `skyStream`
  /// slot's, the passwords among its plugin's preferences.
  LocalBridge({
    required this.log,
    required this.evaluate,
    this.around,
    this.scrub,
  });

  final void Function(String line) log;
  final void Function(String script) evaluate;
  final void Function(void Function() work)? around;
  final String Function(String text)? scrub;

  /// The DOM registry: documents and elements by id (`doc_N`, `node_N`).
  final _dom = <String, Object>{};
  int _domCnt = 0;

  /// The timers still pending: `js_set_timeout`'s, and the zero-delay ones that
  /// carry asynchronous answers.
  final _timers = <Timer>{};
  bool _closed = false;

  /// The console lines the slot may send now: up to [_consoleBurst], filled
  /// again at [_consoleRate] a second, read from [_consoleClock].
  double _consoleTokens = _consoleBurst.toDouble();
  final Stopwatch _consoleClock = clock.stopwatch()..start();
  Duration _consoleFilledAt = Duration.zero;

  /// The console lines dropped since the last count, and the timer that
  /// sends the count.
  int _consoleDropped = 0;
  Timer? _consoleCount;

  /// Entries in the DOM registry, for tests.
  int get domEntries => _dom.length;

  /// Registers every channel through [register].
  void register(RegisterChannel register) {
    register('js_set_timeout', _setTimeout);
    register('console_log', (args) => _console(args, error: false));
    register('console_error', (args) => _console(args, error: true));

    register('base64_decode', (args) {
      try {
        return utf8.decode(base64.decode(args.toString()));
      } catch (_) {
        return null;
      }
    });
    register('base64_encode', (args) {
      try {
        return base64.encode(utf8.encode(args.toString()));
      } catch (_) {
        return null;
      }
    });

    register('dom_parse', _domParse);
    register('dom_query', _domQuery);
    register('dom_dispose', (args) {
      _dom.remove(args.toString());
      return 'OK';
    });
    register('dom_query_batch', _domQueryBatch);
    register('dom_parse_and_extract', _domParseAndExtract);

    register('regex_match_all', _regexMatchAll);
    register('json_extract', _jsonExtract);

    register('crypto_md5', (args) {
      try {
        return crypto_lib.md5.convert(utf8.encode(args.toString())).toString();
      } catch (_) {
        return null;
      }
    });
    register('crypto_sha256', (args) {
      try {
        return crypto_lib.sha256
            .convert(utf8.encode(args.toString()))
            .toString();
      } catch (_) {
        return null;
      }
    });
    register('crypto_decrypt_aes', _decryptAes);
    register('crypto_pbkdf2', _pbkdf2);
    register('js_unpack', (args) {
      try {
        final jsStr = args.toString();
        return DartJsUnpacker(jsStr).unpack() ?? jsStr;
      } catch (_) {
        return args.toString();
      }
    });
    register('parse_html', _parseHtml);
  }

  /// Cancels every pending timer and empties the DOM registry. Nothing the
  /// bridge holds runs after this. The count of console lines dropped since
  /// the last one is sent now, not lost.
  void close() {
    if (_closed) return;
    _closed = true;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    _dom.clear();
    _consoleCount?.cancel();
    _sendConsoleCount();
  }

  // -- Timers and answers -----------------------------------------------------

  /// Runs [work] after [delay], unless the bridge closes first.
  void _later(Duration delay, void Function() work) {
    if (_closed) return;
    late final Timer timer;
    timer = Timer(delay, () {
      _timers.remove(timer);
      if (_closed) return;
      try {
        final around = this.around;
        if (around == null) {
          work();
        } else {
          around(work);
        }
      } catch (_) {
        // A handler's failure is not the worker's: v2 logged its text, which
        // can be a plugin's.
      }
    });
    _timers.add(timer);
  }

  /// Answers the asynchronous call [id] with [value], or with [value] as its
  /// failure.
  void _resolve(String? id, Object? value, {bool isError = false}) {
    if (id == null) return;
    evaluate(
      '_resolveDartAsync(${jsonEncode(id)}, ${jsonEncode(value)}, $isError)',
    );
  }

  Object? _setTimeout(Object? args) {
    try {
      final data = _toMap(args);
      final id = data['id'];
      if (id is! String) return null;
      final delay = ((data['delay'] as num?)?.toInt() ?? 0).clamp(0, _maxDelay);
      final key = jsonEncode(id);
      _later(Duration(milliseconds: delay), () {
        evaluate(
          'if (globalThis.timeout_registry[$key]) '
          '{ globalThis.timeout_registry[$key](); }',
        );
      });
    } catch (_) {
      // A malformed timer is dropped.
    }
    return null;
  }

  // -- Console ----------------------------------------------------------------

  /// One console line from a kind's own channel (Ruling 2E-2), under the same
  /// limits as `console.log`'s (Ruling 2D-51). A [warning]'s line says
  /// `WARN: `, as `console.warn`'s does. [scrub] is the kind's own step,
  /// which the redaction runs first, before its patterns and its cut (Ruling
  /// 2E-69): a `nuvio` slot's takes out its run's secrets. Without one the
  /// line goes through the bridge's own, a `skyStream` slot's.
  void console(
    String line, {
    bool warning = false,
    String Function(String text)? scrub,
  }) => _console(warning ? 'WARN: $line' : line, error: false, scrub: scrub);

  /// One console line of the plugin's, unless the slot is over its limit
  /// (Ruling 2D-51): a line over it is only counted, and costs no more work,
  /// its [scrub] included.
  Object? _console(
    Object? args, {
    required bool error,
    String Function(String text)? scrub,
  }) {
    if (_closed) return null;
    if (!_takeConsoleLine()) {
      _consoleDropped++;
      _consoleCount ??= Timer(const Duration(seconds: 1), () {
        _consoleCount = null;
        _sendConsoleCount();
      });
      return null;
    }
    final line = _consoleLine(args, scrub: scrub ?? this.scrub);
    log(error ? 'ERROR: $line' : line);
    return null;
  }

  /// Takes one line from the slot's console budget, filled first for the time
  /// since it was last filled. Whether there was one.
  ///
  /// The stopwatch reads the wall clock, which can step back. A step back
  /// fills nothing, and the budget fills again from there, rather than
  /// draining by the step and keeping the console silent for as long.
  bool _takeConsoleLine() {
    final now = _consoleClock.elapsed;
    final since = now - _consoleFilledAt;
    final filled = since.isNegative
        ? 0
        : since.inMicroseconds * _consoleRate / Duration.microsecondsPerSecond;
    _consoleFilledAt = now;
    _consoleTokens = math.min(
      _consoleBurst.toDouble(),
      _consoleTokens + filled,
    );
    if (_consoleTokens < 1) return false;
    _consoleTokens -= 1;
    return true;
  }

  /// Sends how many console lines were dropped since the last count, if any.
  void _sendConsoleCount() {
    final dropped = _consoleDropped;
    if (dropped == 0) return;
    _consoleDropped = 0;
    log(
      '$dropped console line${dropped == 1 ? '' : 's'} dropped: over '
      '$_consoleRate a second',
    );
  }

  /// v2's `_sanitize`: HTML over 500 characters is left out, and any other text
  /// is cut, here to 1,000 characters (Ruling 2D-51), and redacted. The
  /// redaction reads no more than [_consoleWindow] characters, so a huge line
  /// costs the worker no more than a long one. The HTML check reads the whole
  /// line; then [scrub] reads the window, replacing in place without a cut,
  /// the redaction's patterns read what it gives back, and the cut comes last
  /// (Ruling 2E-69).
  static String _consoleLine(
    Object? args, {
    String Function(String text)? scrub,
  }) {
    final msg = args.toString();
    if (msg.length > 500 &&
        (msg.toLowerCase().contains('<!doctype html>') ||
            msg.toLowerCase().contains('<html') ||
            msg.contains('</div>'))) {
      return '[HTML Content Omitted - Length: ${msg.length}]';
    }
    final window = msg.length > _consoleWindow
        ? msg.substring(0, _consoleWindow)
        : msg;
    final cut = redactAndCut(window, max: _maxConsole, scrub: scrub);
    return msg.length > _maxConsole ? '$cut... [Truncated]' : cut;
  }

  // -- DOM --------------------------------------------------------------------

  Object? _domParse(Object? args) {
    try {
      final data = _toMap(args);
      final callbackId = data['id'] as String?;
      final html = (data['html'] as String?) ?? '';
      if (html.length > kMaxJsonInputBytes) {
        _refuseOversized(callbackId, 'html');
        return null;
      }
      _later(Duration.zero, () {
        final id = 'doc_${_domCnt++}';
        // v2's trim, loop and all: it re-reads the registry's length as it
        // removes, so it drops fewer than a plain cut to 50 would.
        if (_dom.length > 100) {
          final keys = _dom.keys.toList();
          for (int i = 0; i < _dom.length - 50 && i < keys.length; i++) {
            _dom.remove(keys[i]);
          }
        }
        _dom[id] = html_parser.parse(html);
        _resolve(callbackId, id);
      });
    } catch (_) {
      // Dropped, as an unanswerable call.
    }
    return null;
  }

  Object? _domQuery(Object? args) {
    try {
      final data = _toMap(args);
      final nodeId = data['nodeId'] as String?;
      final query = data['query'] as String?;
      final multi = data['multi'] as bool? ?? false;
      if (nodeId == null || query == null) return null;
      final node = _dom[nodeId];
      if (node == null) return null;
      if (multi) {
        return _querySelectorAll(node, query).map(_serializeElement).toList();
      }
      final results = _querySelectorAll(node, query);
      return results.isNotEmpty ? _serializeElement(results.first) : null;
    } catch (_) {
      return null;
    }
  }

  Object? _domQueryBatch(Object? args) {
    try {
      final data = _toMap(args);
      final nodeId = data['nodeId'] as String?;
      final queries = (data['queries'] as List?) ?? [];
      if (nodeId == null) return null;
      final node = _dom[nodeId];
      if (node == null) return null;
      return queries.map((q) {
        final qm = q is Map ? Map<String, dynamic>.from(q) : _toMap(q);
        final selector = qm['query'] as String? ?? '*';
        final attr = qm['attr'] as String? ?? 'textContent';
        final first = qm['first'] as bool? ?? false;
        final elems = _querySelectorAll(node, selector);
        if (first) {
          return elems.isEmpty ? null : _extractAttr(elems.first, attr);
        }
        return elems.map((e) => _extractAttr(e, attr)).toList();
      }).toList();
    } catch (_) {
      return null;
    }
  }

  Object? _domParseAndExtract(Object? args) {
    try {
      final data = _toMap(args);
      final callbackId = data['id'] as String?;
      final html = (data['html'] as String?) ?? '';
      if (html.length > kMaxJsonInputBytes) {
        _refuseOversized(callbackId, 'html');
        return null;
      }
      final extractionMap = Map<String, dynamic>.from(
        (data['extract'] as Map?) ?? {},
      );
      _later(Duration.zero, () {
        try {
          _resolve(callbackId, _parseAndExtract(html, extractionMap));
        } catch (e) {
          _resolve(callbackId, e.toString(), isError: true);
        }
      });
    } catch (_) {
      // Dropped, as an unanswerable call.
    }
    return null;
  }

  Object? _parseHtml(Object? args) {
    try {
      final data = _toMap(args);
      final callbackId = data['id'] as String?;
      final htmlStr = data['html'] as String? ?? '';
      if (htmlStr.length > kMaxJsonInputBytes) {
        _refuseOversized(callbackId, 'html');
        return null;
      }
      final selector = data['selector'] as String? ?? '*';
      final attr = data['attr'] as String?;
      _later(Duration.zero, () {
        try {
          final doc = html_parser.parse(htmlStr);
          final result = doc
              .querySelectorAll(selector)
              .map(
                (el) => {
                  'text': el.text,
                  'html': el.innerHtml,
                  'attr': attr != null ? (_extractAttr(el, attr) ?? '') : '',
                },
              )
              .toList();
          _resolve(callbackId, result);
        } catch (e) {
          _resolve(callbackId, e.toString(), isError: true);
        }
      });
    } catch (_) {
      // Dropped, as an unanswerable call.
    }
    return null;
  }

  // -- Regex and JSON ---------------------------------------------------------

  Object? _regexMatchAll(Object? args) {
    try {
      final data = _toMap(args);
      final text = (data['text'] as String?) ?? '';
      final pattern = (data['pattern'] as String?) ?? '';
      // Bound input, as json_extract's: the match runs on this isolate.
      // Over it, v2's answer to a bad input: no match (backlog b2d-3).
      // Dart's RegExp has no timeout, so a catastrophic pattern still runs.
      if (text.length > kMaxJsonInputBytes ||
          pattern.length > kMaxJsonInputBytes) {
        return <String>[];
      }
      final group = (data['group'] as int?) ?? 0;
      final cs = data['caseSensitive'] as bool? ?? true;
      final regex = RegExp(pattern, caseSensitive: cs);
      return regex
          .allMatches(text)
          .map<String?>((m) => m.group(group))
          .whereType<String>()
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  Object? _jsonExtract(Object? args) {
    try {
      final data = _toMap(args);
      final jsonStr = (data['json'] as String?) ?? '{}';
      final paths = (data['paths'] as List?) ?? [];
      // Bound input: jsonDecode is synchronous on this isolate.
      if (jsonStr.length > kMaxJsonInputBytes) return null;
      final parsed = jsonDecode(jsonStr);
      final result = <String, dynamic>{};
      for (final path in paths) {
        final key = path.toString();
        result[key] = _extractJsonPath(parsed, key);
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  // -- Crypto -----------------------------------------------------------------

  Object? _decryptAes(Object? args) {
    try {
      final data = _toMap(args);
      final callbackId = data['id'] as String?;
      // The work is done here, as v2 did, and the answer leaves in a timer.
      String? decrypted;
      String? failure;
      try {
        final key = data['key'] as String;
        final iv = data['iv'] as String;
        final text = data['data'] as String;
        // Bound input, as json_extract's: the work runs on this isolate. Over
        // it, the call is rejected as v2 rejected a bad input (backlog b2d-3).
        for (final (field, value) in [
          ('key', key),
          ('iv', iv),
          ('data', text),
        ]) {
          if (value.length > kMaxJsonInputBytes) throw _oversized(field);
        }
        decrypted = aesDecryptBase64(
          key: key,
          iv: iv,
          data: text,
          mode: data['mode'] as String? ?? 'cbc',
        );
      } catch (e) {
        failure = e is FormatException ? 'Invalid base64 format' : e.toString();
      }
      _later(Duration.zero, () {
        _resolve(callbackId, failure ?? decrypted, isError: failure != null);
      });
    } catch (_) {
      // Dropped, as an unanswerable call.
    }
    return null;
  }

  Object? _pbkdf2(Object? args) {
    try {
      final data = _toMap(args);
      final callbackId = data['id'] as String?;
      String? derived;
      String? failure;
      try {
        final password = data['password'] as String;
        final salt = base64Decode(data['salt'] as String);
        final iterations = (data['iterations'] as int?) ?? 10000;
        // The derivation runs on this isolate, iteration by iteration. Over
        // the cap, the call is rejected as v2 rejected a bad input
        // (backlog b2d-3).
        if (iterations > kMaxPbkdf2Iterations) {
          throw ArgumentError('iterations is over $kMaxPbkdf2Iterations');
        }
        final keyLen = (data['keyLength'] as int?) ?? 32;
        if (keyLen > kMaxPbkdf2KeyLength) {
          throw ArgumentError('keyLength is over $kMaxPbkdf2KeyLength');
        }
        final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
          ..init(Pbkdf2Parameters(salt, iterations, keyLen));
        derived = base64Encode(
          derivator.process(Uint8List.fromList(utf8.encode(password))),
        );
      } catch (e) {
        failure = e.toString();
      }
      _later(Duration.zero, () {
        _resolve(callbackId, failure ?? derived, isError: failure != null);
      });
    } catch (_) {
      // Dropped, as an unanswerable call.
    }
    return null;
  }

  // -- Inputs over their caps (backlog b2d-3) ---------------------------------

  /// The error of an input whose [field] is over [kMaxJsonInputBytes].
  static ArgumentError _oversized(String field) =>
      ArgumentError('$field is over $kMaxJsonInputBytes characters');

  /// Rejects the asynchronous call [id], whose [field] is over
  /// [kMaxJsonInputBytes], as v2 rejected a bad input: with the error's text.
  void _refuseOversized(String? id, String field) {
    final failure = _oversized(field).toString();
    _later(Duration.zero, () => _resolve(id, failure, isError: true));
  }

  // -- DOM helpers ------------------------------------------------------------

  List<html_dom.Element> _querySelectorAll(Object node, String query) {
    if (!query.contains(':contains(')) {
      return node is html_dom.Document
          ? node.querySelectorAll(query)
          : (node as html_dom.Element).querySelectorAll(query);
    }
    final rx = RegExp(r'(.*):contains\((.*)\)(.*)');
    final m = rx.firstMatch(query);
    if (m == null) {
      return node is html_dom.Document
          ? node.querySelectorAll(query)
          : (node as html_dom.Element).querySelectorAll(query);
    }
    final base = m.group(1) ?? '';
    final text = m.group(2) ?? '';
    final rest = m.group(3) ?? '';
    List<html_dom.Element> elems;
    if (base.trim().isEmpty) {
      elems = node is html_dom.Document
          ? node.querySelectorAll('*')
          : (node as html_dom.Element).querySelectorAll('*');
    } else {
      elems = node is html_dom.Document
          ? node.querySelectorAll(base)
          : (node as html_dom.Element).querySelectorAll(base);
    }
    final filtered = elems.where((e) => e.text.contains(text)).toList();
    if (rest.isNotEmpty) {
      return filtered.expand((e) => _querySelectorAll(e, rest)).toList();
    }
    return filtered;
  }

  Map<String, dynamic>? _serializeElement(html_dom.Element? el) {
    if (el == null) return null;
    final nodeId = 'node_${_domCnt++}';
    _dom[nodeId] = el;
    return {
      'nodeId': nodeId,
      'tagName': el.localName,
      'attributes': el.attributes.map((k, v) => MapEntry(k.toString(), v)),
      'textContent': el.text,
      'innerHTML': el.innerHtml,
      'outerHTML': el.outerHtml,
    };
  }

  static String? _extractAttr(html_dom.Element el, String attr) {
    switch (attr) {
      case 'textContent':
        return el.text;
      case 'innerHTML':
        return el.innerHtml;
      case 'outerHTML':
        return el.outerHtml;
      case 'tagName':
        return el.localName;
      case 'className':
        return el.className;
      default:
        return el.attributes[attr];
    }
  }

  static Map<String, dynamic> _parseAndExtract(
    String html,
    Map<String, dynamic> extractionMap,
  ) {
    final doc = html_parser.parse(html);
    final result = <String, dynamic>{};
    for (final entry in extractionMap.entries) {
      final spec = entry.value is Map
          ? Map<String, dynamic>.from(entry.value as Map)
          : <String, dynamic>{};
      final selector = (spec['query'] as String?) ?? '*';
      final attr = (spec['attr'] as String?) ?? 'textContent';
      final first = (spec['first'] as bool?) ?? false;
      final elems = doc.querySelectorAll(selector);
      result[entry.key] = first
          ? (elems.isEmpty ? null : _extractAttr(elems.first, attr))
          : elems.map((e) => _extractAttr(e, attr)).toList();
    }
    return result;
  }

  static dynamic _extractJsonPath(dynamic obj, String path) {
    final parts = path.split('.');
    dynamic cur = obj;
    for (final part in parts) {
      if (cur == null) return null;
      if (part.endsWith('[*]')) {
        final key = part.substring(0, part.length - 3);
        if (key.isNotEmpty && cur is Map) cur = cur[key];
        if (cur is List) {
          final rem = parts.sublist(parts.indexOf(part) + 1).join('.');
          if (rem.isEmpty) return cur;
          return cur.map((i) => _extractJsonPath(i, rem)).toList();
        }
        return null;
      }
      final idx = RegExp(r'^(.+)\[(\d+)\]$').firstMatch(part);
      if (idx != null) {
        final key = idx.group(1)!;
        final i = int.parse(idx.group(2)!);
        if (cur is Map) cur = cur[key];
        if (cur is List && i < cur.length) {
          cur = cur[i];
        } else {
          return null;
        }
        continue;
      }
      if (cur is Map) {
        cur = cur[part];
      } else {
        return null;
      }
    }
    return cur;
  }

  /// v2's `_toMap`: a map as it is, or text decoded as one. Text over
  /// [kMaxJsonInputBytes] gives an empty map, so the handler falls back on its
  /// missing-key path rather than freezing the isolate on `jsonDecode`.
  static Map<String, dynamic> _toMap(Object? args) {
    if (args is Map) return Map<String, dynamic>.from(args);
    final s = args.toString();
    if (s.length > kMaxJsonInputBytes) return const <String, dynamic>{};
    return Map<String, dynamic>.from(jsonDecode(s) as Map);
  }

  /// The longest timer delay: JavaScript's own, 2^31 - 1 ms.
  static const _maxDelay = 0x7fffffff;

  /// A console line is cut to this many characters (Ruling 2D-51).
  static const _maxConsole = 1000;

  /// How much of a console line the redaction reads, 64 KiB: a secret or an
  /// address that starts inside the line's first [_maxConsole] characters is
  /// whole in it, which a JWT needs to be matched at all, unless it runs past
  /// 64 KiB. Redacting that much costs about a millisecond.
  static const _consoleWindow = 64 * 1024;

  /// A slot's console budget: a burst of this many lines (Ruling 2D-51)...
  static const _consoleBurst = 100;

  /// ...then this many a second.
  static const _consoleRate = 20;
}

/// The most a JSON payload may hold for the worker to decode it synchronously
/// (v2's `_kMaxJsonInputBytes`). `jsonDecode` blocks the isolate, and a 10 MB
/// blob from a misbehaving plugin freezes it for about a second.
///
/// The regex, DOM-parse and AES inputs are bound by it too (backlog b2d-3),
/// counted as `json_extract` counts, in UTF-16 code units.
const int kMaxJsonInputBytes = 10 * 1024 * 1024;

/// The most iterations a plugin's PBKDF2 may ask for (backlog b2d-3): the
/// derivation runs on the worker, and no deadline stops Dart work.
const int kMaxPbkdf2Iterations = 100000;

/// The longest key, in bytes, a plugin's PBKDF2 may ask for: two of SHA-256's
/// 32-byte blocks, as an AES-256 key and its IV (48) or a key and a MAC key
/// (64) need. Each block costs the iterations again, about 0.3 s at the cap on
/// an M1, so without this the iteration cap bounds nothing.
const int kMaxPbkdf2KeyLength = 64;
