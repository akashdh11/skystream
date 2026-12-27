/// A Nuvio scraper's wrapper and namespace (Rulings 2E-1, 2E-9 and 2E-81).
///
/// For well-formed scraper code, the wrapper's top level only assigns an
/// installer, `globalThis['__nvInstall_<namespace>']`, as SkyStream's does,
/// so its text runs no scraper code when it is evaluated and may go through
/// the bytecode cache under the scraper's fixed namespace. The pool's `nuvio`
/// install script calls the installer once the text is loaded
/// (`NuvioBridgeSlot.installScript`).
///
/// The code is text the wrapper only frames: a scraper whose code closes the
/// installer's function early runs at the load instead, in its own slot, as
/// it did at the top of v2's shell.
///
/// **Out of memory** (Rulings 2E-81 and 2E-87). A scraper's out of memory
/// must reach the pool as a failure of its load or its call, which the pool
/// tells as one for memory, never as an answer. QuickJS-ng (`quickjs.c`:
/// `JS_ThrowOutOfMemory`, `JS_MakeError2` and its regexp engine's
/// `JS_ThrowInternalError`) throws it in one of five shapes, by where it ran
/// out and how much room is left for the error itself:
/// - `InternalError: out of memory`, the usual one;
/// - `InternalError: out of memory in regexp execution`, when a regexp's
///   backtracking stack cannot grow under the heap's limit (`quickjs.c:49788`
///   and `:50006`; the stack grows through `js_realloc_rt`);
/// - an `InternalError` with no message, when its message could not be made
///   (on real QuickJS, a `JSON.parse` of a large text at 64 MB);
/// - an `InternalError` whose message is `Invalid error message`, QuickJS's
///   fallback when that message could not be made;
/// - `null`, when the error object itself could not be made ("throw JS_NULL
///   to avoid recursing"). On real QuickJS one scraper throws this shape or
///   the first by the limit it runs under: one that fills its heap with
///   strings threw `null` at 64, 96 and 192 MB and the first at 128 and
///   256 MB.
///
/// By the time a catch, the worker or the pool sees the failure, the
/// scraper's frames have unwound and freed what they held, so the heap reads
/// near empty (0.1 to 0.5% of the limit on real QuickJS, unless the scraper
/// keeps what it allocated in a global): the pool's 90% rule cannot tell
/// these shapes apart from a script's own error. So the wrapper turns each of
/// them into QuickJS's own text, `InternalError: out of memory`, which the
/// worker reads as out of memory, wherever the scraper's code runs: at its
/// top level, under the install script, and in `run` and `settings`. The text
/// is a constant, so throwing it needs no room in a full heap. A scraper that
/// throws `null` itself is read the same way: QuickJS's `null` and its own
/// cannot be told apart once its frames are gone. And a scraper's own throw
/// whose text holds QuickJS's reads as memory at its top level, where the
/// throw reaches the worker as it is (2D's rule), but from `run` or
/// `settings` it is answered as its own failure (Ruling 2E-87, accepted).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha1;
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../js/bridge/forwarded_channels.dart' show kNuvioInstallerPrefix;

/// [code], a scraper's file, wrapped as namespace [namespace]'s installer.
///
/// The installer runs v2's wrapping of the code
/// (`NuvioEngine.wrapScraper`, `nuvio_engine.dart:376-379`): a CommonJS
/// shell whose `module` and `exports` the code sees, around the code in a
/// function of its own. They are the global object's `module` and `exports`
/// too, set before the code runs, as v2's top-level `var`s were
/// (Ruling 2E-34). It then publishes `globalThis[namespace]` with two
/// exports, which answer v2's envelopes (`nuvio_engine.dart:381-421`):
/// - **`run(tmdbId, mediaType, season, episode)`** calls
///   `module.exports.getStreams`, else `globalThis.getStreams`, with the ids
///   as given and the season and episode as numbers or `undefined`, as v2
///   called it. It answers `{streams: out || []}`, `{error: 'getStreams not
///   found'}` when there is none, or `{error}` with what it threw.
/// - **`settings()`** calls `module.exports.onSettings`, else
///   `globalThis.onSettings`, and answers `{layout: layout || []}`,
///   `{layout: []}` when there is none, or `{error}`.
///
/// A syntax error in [code] fails the load, and a throw at its top level the
/// install script: both fail the run as `ExtensionFailed`, where v2 read
/// them as "getStreams not found" (Ruling 2E-9). An out of memory, in any of
/// QuickJS's shapes (the library's doc), is thrown on as QuickJS's own text
/// from the top level, `run` and `settings` alike, never answered as
/// `{error}`.
///
/// [namespace] is a scraper's ([nuvioNamespaceOf]); it goes into the text as
/// JSON.
String buildNuvioWrapper(String code, {required String namespace}) {
  final installer = jsonEncode('$kNuvioInstallerPrefix$namespace');
  final exports = jsonEncode(namespace);
  return 'globalThis[$installer] = function () {\n'
      '$_outOfMemory'
      'var module = { exports: {} };\n'
      'var exports = module.exports;\n'
      'globalThis.module = module;\n'
      'globalThis.exports = exports;\n'
      'try {\n'
      '(function() {\n'
      '$code\n'
      '})();\n'
      '} catch (e) {\n'
      '__nvThrowIfOutOfMemory(e);\n'
      'throw e;\n'
      '}\n'
      'var api = module.exports;\n'
      'globalThis[$exports] = {\n'
      '$_exports'
      '};\n'
      '};\n';
}

/// QuickJS's own text for an out of memory, which the worker reads as one
/// (`JsSlot`'s `InternalError: out of memory`).
const String _outOfMemoryText = 'InternalError: out of memory';

/// The installer's rule for out of memory, set before the scraper's code
/// runs: QuickJS's `InternalError` as it is then, and a function that throws
/// [_outOfMemoryText] for any of QuickJS's five shapes (the library's doc).
/// An `InternalError` whose message starts with `out of memory` is read as
/// memory, which takes the usual text and the regexp engine's.
final String _outOfMemory =
    'var __nvInternalError = globalThis.InternalError;\n'
    'function __nvThrowIfOutOfMemory(e) {\n'
    '  if (e === null || (typeof __nvInternalError === "function" &&\n'
    '      e instanceof __nvInternalError &&\n'
    '      (String(e.message).indexOf("out of memory") === 0 ||\n'
    '       e.message === "" || e.message === "Invalid error message"))) {\n'
    '    throw ${jsonEncode(_outOfMemoryText)};\n'
    '  }\n'
    '}\n';

/// The exports a scraper's installer publishes: v2's calls of the scraper,
/// as functions of the namespace.
const String _exports = r'''
  run: async function (tmdbId, mediaType, season, episode) {
    try {
      var getStreams = (api && api.getStreams) || globalThis.getStreams;
      if (!getStreams) {
        return { error: 'getStreams not found' };
      }
      var out = await getStreams(tmdbId, mediaType,
          typeof season === 'number' ? season : undefined,
          typeof episode === 'number' ? episode : undefined);
      return { streams: out || [] };
    } catch (e) {
      __nvThrowIfOutOfMemory(e);
      return { error: (e && e.message) ? e.message : String(e) };
    }
  },
  settings: async function () {
    try {
      var onSettings = (api && api.onSettings) || globalThis.onSettings;
      if (typeof onSettings !== 'function') {
        return { layout: [] };
      }
      var layout = await onSettings();
      return { layout: layout || [] };
    } catch (e) {
      __nvThrowIfOutOfMemory(e);
      return { error: (e && e.message) ? e.message : String(e) };
    }
  }
''';

/// The namespace of [scraper]'s exports, and of its installer: `nv_` and the
/// first 12 hex digits of the SHA-1 of its key. It is fixed for a scraper, so
/// its runs share one cached wrapper and take turns (Ruling 2E-1), and it is
/// a plain identifier, whatever the scraper's id holds.
String nuvioNamespaceOf(ExtensionId scraper) =>
    'nv_${sha1.convert(utf8.encode(scraper.key)).toString().substring(0, 12)}';
