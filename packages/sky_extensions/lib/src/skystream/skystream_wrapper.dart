/// SkyStream's plugin wrapper (plan 2D-12): v2's `JsBasedProvider._buildIife`,
/// version 4 (`lib/core/extensions/providers/js_based_provider.dart:231-313`),
/// ported byte for byte.
///
/// The wrapper publishes a one-shot installer, `__ssInstall_<namespace>`,
/// whose closure holds the plugin's `manifest`, its preference and HTTP calls
/// bound to the namespace's token, and the plugin's body (facts §3.3). The
/// bridge's install script hands it the token (`BridgeSlot.installScript`), so
/// the token is never in this text, and the text compiles to bytecode that
/// stays good across launches (Ruling 2D-10).
///
/// **The differences** are two documented blocks of lines:
/// [kSkyStreamSearchArityLines] (Ruling 2D-12c) and
/// [kSkyStreamOptionalExportLines] (Ruling 2D-48). The rest of the copied text
/// is v2's, fixed: change it only on purpose, since what a plugin sees must not
/// change. Nothing compares it with v2's any more.
/// The other plugin-visible fixes of Ruling 2D-12 need no line here:
/// - (a) `getPreference` is answered at once from the runtime's snapshot by
///   the worker's channel (`ForwardedBridge`), for this same call;
/// - (b) and (d) are in the polyfill (`polyfill_js.dart`).
library;

import 'dart:convert';

import '../js/bridge/forwarded_channels.dart';

/// The lines Ruling 2D-12c adds to v2's wrapper, between gathering the exports
/// and publishing them. The pool calls `search` with the query and `cb`, as
/// v2 did. A plugin whose `search` declares three parameters or more, as
/// `search(query, page, cb)` does, is called as `(query, 1, cb)` instead, so
/// its `cb` is the callback and not `undefined`.
const String kSkyStreamSearchArityLines = '''              // Ruling 2D-12c: search(query, page, cb) is called with page 1.
              if (typeof exports.search === 'function' && exports.search.length >= 3) {
                  const __ssSearch = exports.search;
                  exports.search = function(query, cb) { return __ssSearch.call(null, query, 1, cb); };
              }''';

/// The lines Ruling 2D-48 adds to v2's wrapper, after those of 2D-12c: an
/// optional export the plugin does not define (`search`, `getSettings`,
/// `getProviders`) answers `[]`, so a plugin without settings or search, as
/// the template has no `getSettings`, does not fail. A missing `getHome`,
/// `load` or `loadStreams` gets no stand-in: such a plugin is broken, and its
/// call fails, as in v2.
const String kSkyStreamOptionalExportLines = '''              // Ruling 2D-48: an optional export the plugin does not define answers [].
              if (typeof exports.search === 'undefined') exports.search = function(query, cb) { cb([]); };
              if (typeof exports.getSettings === 'undefined') exports.getSettings = function(cb) { cb([]); };
              if (typeof exports.getProviders === 'undefined') exports.getProviders = function(cb) { cb([]); };''';

/// [script] wrapped as namespace [namespace]'s installer, as v2's
/// `_buildIife` wrapped it, with [kSkyStreamSearchArityLines] and
/// [kSkyStreamOptionalExportLines] added.
///
/// The installer's `manifest` is [manifest], with its `baseUrl` replaced by
/// [customBaseUrl] when that is not empty. An empty manifest stays empty, as
/// in v2. A sub-provider with no base URL of its own passes its id as
/// [providerId], which sets `manifest.providerId` (v2's `ExtensionManager`
/// passes the sub-provider's base URL as [customBaseUrl] otherwise).
///
/// [namespace] is a plugin namespace (`[A-Za-z0-9_]`), which v2 put in the
/// text as it is.
String buildSkyStreamWrapper(
  String script, {
  required String namespace,
  required Map<String, Object?> manifest,
  String? customBaseUrl,
  String? providerId,
}) {
  final effective = <String, Object?>{};
  if (manifest.isNotEmpty) {
    effective.addAll(manifest);
    if (customBaseUrl != null && customBaseUrl.isNotEmpty) {
      effective['baseUrl'] = customBaseUrl;
    }
  }
  final manifestJson = jsonEncode(effective);
  final providerIdLine = providerId != null
      ? "manifest.providerId = ${jsonEncode(providerId)};"
      : "";
  final installerKey = jsonEncode('$kBridgeInstallerPrefix$namespace');
  const tokenField = kBridgeTokenField;
  return """
          globalThis[$installerKey] = function(__ssTok) {
              // __ssTok is this plugin's bridge capability token, passed in by
              // Dart. Every bridge call below carries it; Dart attributes the
              // call from the token and nothing else.

              const __ssSend = function(channel, params) {
                  params.$tokenField = __ssTok;
                  return sendMessage(channel, JSON.stringify(params));
              };
              const __ssAsync = function(channel, params) {
                  params.$tokenField = __ssTok;
                  return _dartAsyncCall(channel, params);
              };

              const manifest = $manifestJson;
              $providerIdLine

              const getPreference = (key) => {
                  return __ssSend('get_preference', { key: key });
              };

              const setPreference = (key, value) => {
                  return __ssSend('set_preference', { key: key, value: value });
              };

              // Same shape as the runtime's globals, but attributed. Declared
              // in this closure so the plugin body below binds to these and
              // not to the shared globalThis ones.
              const __ssHttp = function(method, url, headers, body) {
                  if (method === 'POST' && typeof headers === 'object' && headers !== null && !body && (headers.body || headers.headers)) {
                      body = headers.body; headers = headers.headers;
                  }
                  return __ssAsync('http_request', { method: method, url: url, headers: headers || {}, body: body });
              };
              const http_get = function(url, headers, cb) {
                  return __ssHttp('GET', url, headers, null).then(function(res) {
                      if (cb && typeof cb === 'function') cb(res);
                      return res;
                  });
              };
              const http_post = function(url, headers, body, cb) {
                  return __ssHttp('POST', url, headers, body).then(function(res) {
                      if (cb && typeof cb === 'function') cb(res);
                      return res;
                  });
              };
              const http_parallel = function(requests) {
                  return __ssAsync('http_parallel', { requests: requests });
              };
              const _fetch = async function(url) { return await http_get(url, {}); };

              var exports = (function() {
                  $script

                  return {
                      getHome: (typeof getHome !== 'undefined') ? getHome : (typeof globalThis.getHome !== 'undefined' ? globalThis.getHome : undefined),
                      search: (typeof search !== 'undefined') ? search : (typeof globalThis.search !== 'undefined' ? globalThis.search : undefined),
                      load: (typeof load !== 'undefined') ? load : (typeof globalThis.load !== 'undefined' ? globalThis.load : undefined),
                      loadStreams: (typeof loadStreams !== 'undefined') ? loadStreams : (typeof globalThis.loadStreams !== 'undefined' ? globalThis.loadStreams : undefined),
                      getProviders: (typeof getProviders !== 'undefined') ? getProviders : (typeof globalThis.getProviders !== 'undefined' ? globalThis.getProviders : undefined),
                      getSettings: (typeof getSettings !== 'undefined') ? getSettings : (typeof globalThis.getSettings !== 'undefined' ? globalThis.getSettings : undefined),
                  };
              })();
$kSkyStreamSearchArityLines
$kSkyStreamOptionalExportLines
              globalThis['$namespace'] = exports;

              if (globalThis.getHome) delete globalThis.getHome;
              if (globalThis.search) delete globalThis.search;
              if (globalThis.load) delete globalThis.load;
              if (globalThis.loadStreams) delete globalThis.loadStreams;
              if (globalThis.getProviders) delete globalThis.getProviders;
              if (globalThis.getSettings) delete globalThis.getSettings;
          };
          """;
}
