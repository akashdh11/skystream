/// What the two sides of the forwarded channels share (plan 2D-7): the
/// channels' names, by kind (Ruling 2E-2), the token field and the installer
/// prefix of v2's wrapper, and v2's rules for a call's key and the text a
/// value is stored as. The worker's preference snapshot and the main side's
/// store follow the same rules, so the two hold the same text.
library;

import 'dart:convert';

/// The payload field that carries a namespace's token, v2's
/// `JsEngineService.kBridgeTokenField`. The lockdown pins it on
/// `Object.prototype` under this name.
const String kBridgeTokenField = '__ssTok';

/// The prefix of a namespace's one-shot installer on `globalThis`, v2's
/// `JsEngineService.kBridgeInstallerPrefix`.
const String kBridgeInstallerPrefix = '__ssInstall_';

/// The prefix of a Nuvio scraper's one-shot installer on `globalThis`: the
/// `nuvio` kind's install script calls `__nvInstall_<namespace>`, with no
/// token (Ruling 2E-1).
const String kNuvioInstallerPrefix = '__nvInstall_';

/// The channel a Nuvio run's `fetch` forwards: `{id, url, method, headers,
/// body, follow}`. Its answer's body crosses as bytes, which the worker
/// decodes into it, as `http_request`'s.
const String kNuvioFetchChannel = 'nuvio_fetch';

/// The channel a Nuvio run's `Cloudflare.solve` forwards: `{id, url}`.
const String kNuvioCfSolveChannel = 'nuvio_cf_solve';

/// The channels a `nuvio` slot forwards to its bridge slot (Ruling 2E-2). Each
/// is answered when its payload carries an `id`, through `_resolveDartAsync`.
const List<String> kNuvioForwardedChannels = [
  kNuvioFetchChannel,
  kNuvioCfSolveChannel,
];

/// The channels a `skyStream` slot forwards to the main isolate, under v2's
/// names (facts §3.5).
abstract final class ForwardedChannel {
  static const httpRequest = 'http_request';
  static const httpParallel = 'http_parallel';
  static const getStorage = 'get_storage';
  static const setStorage = 'set_storage';
  static const getPreference = 'get_preference';
  static const setPreference = 'set_preference';
  static const solveCaptcha = 'solve_captcha';

  static const all = {
    httpRequest,
    httpParallel,
    getStorage,
    setStorage,
    getPreference,
    setPreference,
    solveCaptcha,
  };

  /// The channels whose calls are answered when they carry an `id`. A write
  /// never is, as in v2.
  static const answered = {
    httpRequest,
    httpParallel,
    getStorage,
    getPreference,
    solveCaptcha,
  };
}

/// Whether [payload] carries a token: a string, not empty, in
/// [kBridgeTokenField]. Only the main side knows a slot's tokens, so this is
/// all the worker can check (Ruling 2D-22).
bool carriesToken(Map<Object?, Object?> payload) {
  final token = payload[kBridgeTokenField];
  return token is String && token.isNotEmpty;
}

/// The key a storage or preference call names: its text; the empty key when
/// it names none, as v2 read it (`as String? ?? ''`); or null when it is not
/// text, which refuses the call. v2 threw on such a key, and never answered.
String? bridgeKeyOf(Object? key) => switch (key) {
  null => '',
  final String text => text,
  _ => null,
};

/// The text v2 stored for a value a plugin set (`js_engine.dart:426-446`): a
/// string as it is, a number or a bool as Dart writes it (`42` is `"42"`), and
/// anything else as JSON, never Dart's `toString()`. Null, which deletes the
/// key, stays null.
String? storedValueOf(Object? value) => switch (value) {
  null => null,
  final String text => text,
  num() || bool() => '$value',
  _ => jsonEncode(value),
};
