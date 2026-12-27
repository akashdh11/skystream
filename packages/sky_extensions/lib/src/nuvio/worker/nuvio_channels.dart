/// The channels a Nuvio run's slot answers in its worker (Rulings 2E-2 and
/// 2E-6): the `nuvio` kind's own, which no SkyStream slot has. Every one is
/// synchronous, as v2's were (`nuvio_engine.dart:186-276`): what a handler
/// returns is what the polyfill's `sendMessage` gets.
/// - **`nuvio_identity`**: the run's values (Ruling 2E-1), which the polyfill
///   reads once, at the top.
/// - **`nuvio_crypto`**: v2's `NuvioCrypto`, hex in and hex out, or
///   `__NUVIO_ERR__<reason>`, which the polyfill throws in JS.
/// - **The nine `nuvio_dom_*`**: v2's handlers over one [NuvioDom] per slot,
///   so one per run, under the run's HTML budget, which the slot's snapshot
///   holds (Ruling 2E-28).
/// - **`nuvio_log`**: the polyfill's console line, to the slot's console.
///
/// No DOM or crypto call runs past [kNuvioCallCap] of wall time (Ruling
/// 2E-27). No console line the channels write holds the run's secrets
/// (Ruling 2E-60): the console scrubs each ([NuvioSecrets]) before its own
/// redaction reads it (Ruling 2E-69).
library;

import 'dart:convert';

import 'package:flutter_js_ng/flutter_js.dart' show JSError;

import '../nuvio_limits.dart';
import '../nuvio_secrets.dart';
import 'nuvio_crypto.dart';
import 'nuvio_dom.dart';

/// What a `nuvio` slot gives its kind's channels: a way to register one, the
/// slot's snapshot, and its console. The slot answers each channel on its
/// worker, inside the entry of the script that called it.
abstract interface class NuvioChannelHost {
  /// Registers [handler] for [channel]. It answers at once: what it returns is
  /// what the scraper's `sendMessage` gets, and what it throws is thrown in
  /// the scraper's JS. It never returns a `Future` (plan 2D-6).
  void sync(String channel, Object? Function(Object? payload) handler);

  /// The slot's snapshot: the run's values, which it opened with
  /// (Ruling 2E-1). It never changes.
  Map<String, String> get snapshot;

  /// Writes [line] to the slot's console, which the pool's debug log takes,
  /// under the console's limits (Ruling 2D-51). A [warning]'s line says
  /// `WARN: `. [scrub] is the console's first step on the line's window,
  /// once its HTML check has read the whole line: it replaces in place,
  /// before the console's redaction reads the window and its cut (Ruling
  /// 2E-69).
  void console(
    String line, {
    bool warning = false,
    String Function(String text)? scrub,
  });
}

/// The channel that answers the run's values, as JSON:
/// `{scraperId, scraperName, settings, tmdbKey}`.
const String kNuvioIdentityChannel = 'nuvio_identity';

/// The channel the polyfill's crypto calls, synchronously.
const String kNuvioCryptoChannel = 'nuvio_crypto';

/// The channel the polyfill's console writes to.
const String kNuvioLogChannel = 'nuvio_log';

/// The channels the polyfill's cheerio calls, synchronously.
const List<String> kNuvioDomChannels = [
  'nuvio_dom_load',
  'nuvio_dom_query',
  'nuvio_dom_filter',
  'nuvio_dom_relation',
  'nuvio_dom_describe',
  'nuvio_dom_tag',
  'nuvio_dom_text',
  'nuvio_dom_html',
  'nuvio_dom_attr',
];

/// Registers the `nuvio` kind's worker channels on [slot].
///
/// The DOM channels share one [NuvioDom], which the slot's runtime keeps
/// until it is freed, under the HTML budget the snapshot holds at
/// [kNuvioHtmlBudgetKey], at most the high device's. Past one of its caps a
/// DOM channel throws:
/// flutter_js_ng raises what a handler throws in the calling script, so
/// `cheerio.load` or `$(…)` throws an `Error` whose message is the reason,
/// and whose stack is empty, rather than the worker's. Any other error a DOM
/// channel meets is written to the slot's console as a warning, by its type
/// alone (Ruling 2E-34): thrown, or, where v2 answered nothing, answered
/// so. A crypto failure is answered, as v2's was, in the text the polyfill
/// throws.
///
/// Every line the channels write to [slot]'s console, the scraper's own and
/// the warnings, goes with the run's scrub (Ruling 2E-60): it takes out the
/// TMDB key and the settings' texts, as the scraper sees them
/// (`_identityOf`). The console runs it on the whole window it redacts,
/// before its redaction and its cut (Ruling 2E-69), so a secret the
/// redaction would match only in part is taken out whole, and the quotes
/// around it stay for the redaction's own patterns.
void registerNuvioChannels(NuvioChannelHost slot) {
  final host = _Scrubbed(slot);
  final identity = jsonEncode(_identityOf(host.snapshot));
  host.sync(kNuvioIdentityChannel, (_) => identity);
  host.sync(
    kNuvioCryptoChannel,
    (payload) => NuvioCrypto.handle(_fields(payload)),
  );
  _registerDom(
    host,
    NuvioDom(
      htmlBudget: _htmlBudgetOf(host.snapshot[kNuvioHtmlBudgetKey]),
      onUnexpected: (line) => host.console(line, warning: true),
    ),
  );
  host.sync(kNuvioLogChannel, (payload) {
    host.console(payload is String ? payload : jsonEncode(payload));
    return null;
  });
}

/// The run's values, from the slot's [snapshot] (Ruling 2E-1): the scraper's
/// id and name, its settings as an object, and the TMDB key. A value the
/// snapshot lacks is empty, and settings that are absent, unreadable or no
/// object are `{}`, as v2's polyfill always had one. Nothing else of the
/// snapshot, such as the run's check flags, reaches the scraper.
Map<String, Object?> _identityOf(Map<String, String> snapshot) => {
  'scraperId': snapshot['scraperId'] ?? '',
  'scraperName': snapshot['scraperName'] ?? '',
  'settings': _settingsOf(snapshot['settings']),
  'tmdbKey': snapshot['tmdbKey'] ?? '',
};

/// The run's HTML budget from the snapshot's [text]: a whole number of code
/// units over 0, at most the high device's; absent or anything else, the
/// low device's.
int _htmlBudgetOf(String? text) {
  final budget = text != null && _wholeNumber.hasMatch(text)
      ? int.tryParse(text)
      : null;
  if (budget == null || budget <= 0) return kNuvioHtmlBudgetLow;
  return budget < kNuvioHtmlBudgetHigh ? budget : kNuvioHtmlBudgetHigh;
}

final _wholeNumber = RegExp(r'^[0-9]+$');

/// [_slot], whose console takes each line with the run's scrub as its step
/// (Rulings 2E-60 and 2E-69).
final class _Scrubbed implements NuvioChannelHost {
  _Scrubbed(this._slot);

  final NuvioChannelHost _slot;

  /// The TMDB key and the settings the scraper reads (`_identityOf`), built
  /// at the first line the console scrubs: a run that writes none, or only
  /// lines the console drops or leaves out as HTML, never builds them.
  ///
  /// Which of the settings are passwords the app says ([kNuvioPasswordsKey]):
  /// those go however short they are.
  late final _secrets = NuvioSecrets(
    _slot.snapshot['tmdbKey'] ?? '',
    _settingsOf(_slot.snapshot['settings']),
    passwords: _passwordsOf(_slot.snapshot[kNuvioPasswordsKey]),
  );

  /// The slot's scrub, of all of [text], the console's window: whole
  /// secrets replaced in place, and a start cut by the window's end, but
  /// nothing cut (Ruling 2E-69).
  String _scrubLine(String text) => _secrets.scrub(text, keep: text.length);

  @override
  void sync(String channel, Object? Function(Object? payload) handler) =>
      _slot.sync(channel, handler);

  @override
  Map<String, String> get snapshot => _slot.snapshot;

  /// [line] goes whole: the console's HTML check reads it first, then the
  /// slot's scrub its window, then the redaction, then the cut. The channels
  /// here pass no [scrub] of their own.
  @override
  void console(
    String line, {
    bool warning = false,
    String Function(String text)? scrub,
  }) {
    assert(scrub == null, 'the channels pass no scrub of their own');
    _slot.console(line, warning: warning, scrub: _scrubLine);
  }
}

/// The texts of [text], a JSON list that the runtime wrote.
List<String> _passwordsOf(String? text) => text == null
    ? const []
    : [...(jsonDecode(text) as List<Object?>).whereType<String>()];

Object _settingsOf(String? text) {
  if (text == null) return const <String, Object?>{};
  try {
    final settings = jsonDecode(text);
    return settings is Map ? settings : const <String, Object?>{};
  } on FormatException {
    return const <String, Object?>{};
  }
}

/// The nine DOM channels over [dom], each v2's handler. No answer holds more
/// code units than the run's HTML budget (Ruling 2E-42): [dom] counts each
/// list, text, html and description as it builds it, past which the channel
/// throws; an attribute is one value of a page, and a page is at most the
/// budget; a page's id is short.
void _registerDom(NuvioChannelHost host, NuvioDom dom) {
  void sync(String channel, Object? Function(Map<String, Object?> data) read) {
    host.sync(channel, (payload) {
      try {
        return read(_fields(payload));
      } on NuvioDomLimit catch (limit) {
        throw JSError(limit.message, '');
      } on Object catch (error) {
        // Its type only: the worker's own error, never the page's text.
        final line = '$channel failed (${error.runtimeType})';
        host.console(line, warning: true);
        throw JSError(line, '');
      }
    });
  }

  String doc(Map<String, Object?> data) => data['doc']?.toString() ?? '';

  sync('nuvio_dom_load', (data) => dom.load(data['html']?.toString() ?? ''));
  sync(
    'nuvio_dom_query',
    (data) => jsonEncode(
      dom.query(
        doc(data),
        data['context']?.toString(),
        data['selector']?.toString() ?? '',
      ),
    ),
  );
  sync(
    'nuvio_dom_filter',
    (data) => jsonEncode(
      dom.filter(
        doc(data),
        _ids(data['nodes']),
        data['selector']?.toString() ?? '',
      ),
    ),
  );
  sync(
    'nuvio_dom_relation',
    (data) => jsonEncode(
      dom.relation(
        doc(data),
        _ids(data['nodes']),
        data['kind']?.toString() ?? '',
        data['selector']?.toString(),
      ),
    ),
  );
  sync(
    'nuvio_dom_describe',
    (data) => dom.describeBatch(doc(data), _ids(data['nodes'])),
  );
  sync(
    'nuvio_dom_tag',
    (data) => jsonEncode(dom.tagsOf(doc(data), _ids(data['nodes']))),
  );
  sync('nuvio_dom_text', (data) => dom.textOf(doc(data), _ids(data['nodes'])));
  sync(
    'nuvio_dom_html',
    (data) => dom.html(doc(data), data['node']?.toString() ?? ''),
  );
  sync(
    'nuvio_dom_attr',
    (data) =>
        dom.attr(
          doc(data),
          data['node']?.toString() ?? '',
          data['name']?.toString() ?? '',
        ) ??
        '',
  );
}

/// [payload]'s fields, as flutter_js_ng decoded the script's JSON. A payload
/// that is no object has none.
Map<String, Object?> _fields(Object? payload) => switch (payload) {
  final Map<String, Object?> fields => fields,
  final Map<Object?, Object?> fields => {
    for (final MapEntry(:key, :value) in fields.entries) '$key': value,
  },
  _ => const {},
};

/// The node ids [raw] lists. An id is text: anything else names no node, as
/// its text named none in v2, and is never turned into text.
List<String> _ids(Object? raw) => [
  if (raw is List)
    for (final id in raw) id is String ? id : '',
];
