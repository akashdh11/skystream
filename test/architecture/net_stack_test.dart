// New code reaches the network only through package:sky_net (plan 1H, task
// 1H-14), and sky_net's library imports neither Flutter nor the app.
//
// A rule is a pattern over a file's code. The pattern reads the code and not
// the comments and strings around it: before matching, every comment and every
// string literal is blanked out of the text, so a doc comment that says
// `HttpClient()` is no offender, and nor is a message that says `Dio(`. The
// blanking uses the analyzer's own token stream, which knows a `//` inside a
// string, a nested block comment and an interpolation, and it keeps every
// offset and line, so a finding points at the line an editor opens.

import 'dart:io';

import 'package:analyzer/dart/ast/token.dart' show Token, TokenType;
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The folder that holds sky_net's library: the one place a raw client is built.
const _skyNetLib = 'packages/sky_net/lib/';

/// The one file of the app that may import package:http, and the one import it
/// may have. flutter_cache_manager's `HttpGetResponse`, which the artwork cache
/// answers a download with, takes an `http.StreamedResponse`; without it the
/// cache would copy the library's table of file extensions, which it does not
/// export (1F Ruling 5). The file sends nothing of its own: every request goes
/// through the `Dio` it is given.
const _skyImageCache = 'lib/common/artwork/sky_image_cache_manager.dart';
const _streamedResponse =
    "import 'package:http/http.dart' as http show StreamedResponse;";

/// The torrents' own server, which the app starts itself and talks to on
/// loopback. That must not pass through sky_net's DoH and bot-check
/// interceptors, and its tests answer it through `runWithClient`.
const _torrentServer = 'lib/core/services/torrent_service.dart';

/// The player's own requests: a source's check, a licence's fetch and what the
/// answers to them are read by. They keep package:http (spec §5.10): their tests
/// answer them through its `runWithClient`, and each goes out with the source's
/// headers and with nothing that sky_net's interceptors would add.
const _playerHttp = <String, Set<String>>{
  'lib/features/player/domain/clear_key.dart': {_plainHttp},
  'lib/features/player/domain/source_check.dart': {
    "import 'package:http/http.dart' show ClientException;",
  },
  'lib/features/player/domain/source_client.dart': {
    _plainHttp,
    "import 'package:http/io_client.dart';",
  },
  'lib/features/player/domain/stream_resolver.dart': {_plainHttp},
};
const _plainHttp = "import 'package:http/http.dart' as http;";

/// The player's four files that build a client: the local proxy and the reader
/// of a source, which hand a film's bytes on as they come, each with its own
/// pool, and the client of the requests above. Each finds hosts through sky_net's
/// DNS over HTTPS. The fourth measures how fast a film comes, and asks nobody but
/// the local proxy.
const _playerClients = [
  'lib/features/player/data/proxy/proxy_server.dart',
  'lib/features/player/data/proxy/speed_trial.dart',
  'lib/features/player/data/source_reader.dart',
  'lib/features/player/domain/source_client.dart',
];

/// The rules, by name. A name is the `rule` of a finding.
///
/// The three import rules read the URIs of `import` and `export` directives,
/// and the URIs a conditional import picks with `if (...)`. A plain import is
/// found at its `import` keyword, a conditional URI at its `if`. `Flutter in
/// sky_net` also reads `dart:ui`, which is Flutter's engine. `raw Dio` and `raw
/// HttpClient` also read the `.new` form of the constructor, `Dio.new(...)`,
/// which is the same call, and `raw Dio` reads `DioForNative`, the class a
/// `Dio()` is on dart:io. `\b` keeps `createSkyDio(` out.
final _patterns = <String, RegExp>{
  'package:http import': RegExp(
    r'''(?:\bimport|\bexport|\bif\s*\([^)]*\))\s*['"]package:http/''',
  ),
  'raw HttpClient': RegExp(r'\bHttpClient\s*(?:\(|\.\s*new\b)'),
  'raw Dio': RegExp(r'\bDio(?:ForNative)?\s*(?:\(|\.\s*new\b)'),
  'Flutter in sky_net': RegExp(
    r'''(?:\bimport|\bexport|\bif\s*\([^)]*\))\s*['"](?:package:flutter/|dart:ui['"])''',
  ),
  'app in sky_net': RegExp(
    r'''(?:\bimport|\bexport|\bif\s*\([^)]*\))\s*['"]package:skystream/''',
  ),
};

/// The folders a rule is confined to. A rule that is not here applies to every
/// file the scan reads.
const _only = <String, List<String>>{
  'Flutter in sky_net': [_skyNetLib],
  'app in sky_net': [_skyNetLib],
};

/// The folders and files a rule lets through: sky_net's library, where
/// `createSkyDio` builds the one pooled `HttpClient` and the `Dio` it serves, and
/// the DoH resolver builds the client of its own lookups. The app builds no
/// client of its own, `lib/common/net/` included, but for the player's four
/// ([_playerClients]).
const _allow = <String, List<String>>{
  'raw HttpClient': [_skyNetLib, ..._playerClients],
  'raw Dio': [_skyNetLib],
};

/// The directives that a file keeps although a rule finds them: for each rule,
/// the whole path of a file and the directives of it that are let through. A
/// directive is written with single spaces, and is read as written but for its
/// white space and its comments. Whatever else the rule finds in that file is an
/// offender, and so is the directive in any other file.
const _allowedDirectives = <String, Map<String, Set<String>>>{
  'package:http import': {
    _skyImageCache: {_streamedResponse},
    _torrentServer: {_plainHttp},
    ..._playerHttp,
  },
};

const _throughSkyNet =
    'new code reaches the network through package:sky_net: take skyDioProvider, '
    'or build a client with createSkyDio';

/// What to do instead, per rule. The sentence ends a finding's detail.
const _advice = <String, String>{
  'package:http import': _throughSkyNet,
  'raw HttpClient': _throughSkyNet,
  'raw Dio': _throughSkyNet,
  'Flutter in sky_net':
      'package:sky_net is Dart only; its pubspec lists flutter for its tests and '
      'for challenge_browser, not for its library',
  'app in sky_net':
      'package:sky_net imports no app code; the app wires it up in '
      'lib/common/net/',
};

const _lineFeed = 0x0A;
const _carriageReturn = 0x0D;
const _space = 0x20;

/// [file]'s text with every comment and every string literal replaced by
/// spaces, line breaks kept: the code, at the offsets of the text.
///
/// The strings of the directives stay, because the import rules read the URIs.
/// A string with an interpolation is several tokens, and the code inside
/// `${...}` is not one of them, so `'${Dio()}'` is still a call.
String _codeOf(SourceFile file) {
  final units = file.text.codeUnits.toList();
  void blank(int start, int end) {
    for (var i = start; i < end; i++) {
      if (units[i] != _lineFeed && units[i] != _carriageReturn) {
        units[i] = _space;
      }
    }
  }

  // Directives come before everything else, so what lies before the end of the
  // last one holds no string but their URIs.
  final directives = file.unit.directives;
  final directivesEnd = directives.isEmpty ? 0 : directives.last.end;
  for (Token token = file.unit.beginToken; ; token = token.next!) {
    // A comment is no token. It hangs on the token that follows it, and the
    // end of the file is the last of those.
    for (Token? c = token.precedingComments; c != null; c = c.next) {
      blank(c.offset, c.end);
    }
    if (token.type == TokenType.EOF) break;
    if (token.type == TokenType.STRING && token.offset >= directivesEnd) {
      blank(token.offset, token.end);
    }
  }
  return String.fromCharCodes(units);
}

/// The text of the 1-based [line] of [file], as written and without the
/// indent.
String _lineText(SourceFile file, int line) {
  final info = file.unit.lineInfo;
  final end = line < info.lineCount
      ? info.getOffsetOfLine(line)
      : file.text.length;
  return file.text.substring(info.getOffsetOfLine(line - 1), end).trim();
}

/// Whether a path is in one of the folders of [folders]. Each folder ends in a
/// `/`, so `lib/common/net/` is not `lib/common/network/`.
bool _inAny(String path, List<String>? folders) =>
    folders != null && folders.any(path.startsWith);

/// The directive that starts at [start] in [code], through its semicolon, with
/// each run of white space as a single space. [code] has its comments blanked
/// already, so they are white space here.
String _directiveAt(String code, int start) {
  final end = code.indexOf(';', start);
  return code
      .substring(start, end < 0 ? code.length : end + 1)
      .replaceAll(RegExp(r'\s+'), ' ');
}

/// The findings of the rules in [file], in source order.
List<Violation> _scan(
  SourceFile file,
  Map<String, RegExp> patterns,
  Map<String, List<String>> only,
  Map<String, List<String>> allow,
  Map<String, Map<String, Set<String>>> allowedDirectives,
) {
  final code = _codeOf(file);
  final found = <Violation>[];
  for (final MapEntry(key: rule, value: pattern) in patterns.entries) {
    final confined = only[rule];
    if (confined != null && !_inAny(file.path, confined)) continue;
    if (_inAny(file.path, allow[rule])) continue;
    final advice = _advice[rule];
    final kept = allowedDirectives[rule]?[file.path];
    for (final match in pattern.allMatches(code)) {
      if (kept != null && kept.contains(_directiveAt(code, match.start))) {
        continue;
      }
      final line = file.lineOf(match.start);
      found.add(
        Violation(
          rule: rule,
          path: file.path,
          line: line,
          detail:
              'has `${_lineText(file, line)}`'
              '${advice == null ? '' : '; $advice'}',
        ),
      );
    }
  }
  return found..sort(
    (a, b) =>
        a.line != b.line ? a.line.compareTo(b.line) : a.rule.compareTo(b.rule),
  );
}

/// The findings of [patterns] in the source text [source] of the file at the
/// repo path [path], in source order.
///
/// [patterns], [only], [allow] and [allowedDirectives] are the rules above
/// unless given.
List<Violation> scanSource(
  String path,
  String source, {
  Map<String, RegExp>? patterns,
  Map<String, List<String>>? only,
  Map<String, List<String>>? allow,
  Map<String, Map<String, Set<String>>>? allowedDirectives,
}) => _scan(
  parseSource(path, source),
  patterns ?? _patterns,
  only ?? _only,
  allow ?? _allow,
  allowedDirectives ?? _allowedDirectives,
);

/// The files of new code the scan reads: the Dart files under `lib/` and under
/// the `lib/` of the runtime packages, minus the v2 files of
/// `legacy_paths.txt`. Generated files and every test folder are not in it.
List<String> newCodePaths() =>
    CodeScope(Directory.current).newAppCodeFiles().toList();

/// The findings of the rules in every file of [newCodePaths].
List<Violation> scanNewCode({
  Map<String, RegExp>? patterns,
  Map<String, List<String>>? only,
  Map<String, List<String>>? allow,
  Map<String, Map<String, Set<String>>>? allowedDirectives,
}) => [
  for (final file in loadSources(newCodePaths()))
    ..._scan(
      file,
      patterns ?? _patterns,
      only ?? _only,
      allow ?? _allow,
      allowedDirectives ?? _allowedDirectives,
    ),
];

// Paths for the cases below. A rule that is confined to a folder or lets one
// through is tried inside it, outside it, and in a folder whose name only
// starts the same.
const _app = 'lib/common/x.dart';
const _data = 'packages/sky_data/lib/src/a.dart';
const _net = 'packages/sky_net/lib/src/a.dart';
const _appNet = 'lib/common/net/a.dart';

const _http = "import 'package:http/http.dart';";
const _flutter = "import 'package:flutter/foundation.dart';";
const _skystream = "import 'package:skystream/core/x.dart';";

// The tables are data, one case to a line. `dart format` would break every case
// into six lines.
// dart format off

/// The cases of the rules: a rule, the path of a file, the code in it, how many
/// findings of that rule the scan gives, and the form, which names the test.
final _cases = <(String rule, String path, String code, int hits, String form)>[
  // package:http import
  ('package:http import', _app, _http, 1, 'a plain import'),
  ('package:http import', _app, 'import "package:http/http.dart" as http;', 1, 'double quotes and a prefix'),
  ('package:http import', _app, "import 'package:http/http.dart' show ClientException;", 1, 'a show list'),
  ('package:http import', _app, "import\n    'package:http/http.dart'\n    as http;", 1, 'broken over lines'),
  ('package:http import', _app, "import /* the client */ 'package:http/http.dart';", 1, 'a comment inside the directive'),
  ('package:http import', _app, "export 'package:http/http.dart' show Client;", 1, 'an export'),
  ('package:http import', _app, "import 'src/stub.dart' if (dart.library.io) 'package:http/io_client.dart';", 1, 'a conditional import on one line'),
  ('package:http import', _app, "import 'src/stub.dart'\n    if (dart.library.io) 'src/io.dart'\n    if (dart.library.js_interop) 'package:http/browser_client.dart';", 1, 'a conditional import over lines'),
  ('package:http import', _app, "import 'src/stub.dart'\n    if (dart.library.io) 'src/io.dart';", 0, 'a conditional import of nothing banned'),
  ('package:http import', _data, _http, 1, 'a package under the scan'),
  ('package:http import', _net, _http, 1, 'sky_net is no exception'),
  ('package:http import', _appNet, _http, 1, 'lib/common/net/ is no exception'),
  ('package:http import', _app, "import 'package:http_parser/http_parser.dart';", 0, 'a package whose name starts the same'),
  ('package:http import', _app, "import 'package:dio/dio.dart';", 0, 'dio'),
  ('package:http import', _app, "import 'package:sky_net/sky_net.dart';", 0, 'sky_net'),
  ('package:http import', _app, "// $_http\n/// $_http\n/* $_http */\nfinal s = \"$_http\";", 0, 'in comments and a string'),

  // package:http import, in the one file that may have one: StreamedResponse alone
  ('package:http import', _skyImageCache, _streamedResponse, 0, 'the artwork cache file may import StreamedResponse as http'),
  ('package:http import', _skyImageCache, "import\n    'package:http/http.dart'\n    as http\n    show StreamedResponse;", 0, 'the same import, broken over lines'),
  ('package:http import', _skyImageCache, "import /* the type */ 'package:http/http.dart' as http show StreamedResponse; // alone", 0, 'the same import, with comments'),
  ('package:http import', _skyImageCache, _http, 1, 'in the artwork cache file, a plain import'),
  ('package:http import', _skyImageCache, "import 'package:http/http.dart' as http;", 1, 'in the artwork cache file, no show list'),
  ('package:http import', _skyImageCache, "import 'package:http/http.dart' as http show Client;", 1, 'in the artwork cache file, another name'),
  ('package:http import', _skyImageCache, "import 'package:http/http.dart' as http show Client, StreamedResponse;", 1, 'in the artwork cache file, another name beside it'),
  ('package:http import', _skyImageCache, "import 'package:http/http.dart' show StreamedResponse;", 1, 'in the artwork cache file, no prefix'),
  ('package:http import', _skyImageCache, "import 'package:http/http.dart' as h show StreamedResponse;", 1, 'in the artwork cache file, another prefix'),
  ('package:http import', _skyImageCache, "import 'package:http/http.dart' as http hide Client;", 1, 'in the artwork cache file, a hide list'),
  ('package:http import', _skyImageCache, "import 'package:http/io_client.dart' as http show StreamedResponse;", 1, 'in the artwork cache file, another library of the package'),
  ('package:http import', _skyImageCache, "export 'package:http/http.dart' show StreamedResponse;", 1, 'in the artwork cache file, an export'),
  ('package:http import', _skyImageCache, "import 'src/stub.dart' if (dart.library.io) 'package:http/http.dart';", 1, 'in the artwork cache file, a conditional import'),
  ('package:http import', _skyImageCache, '$_streamedResponse\n$_http', 1, 'in the artwork cache file, beside the allowed import: the plain one'),
  ('package:http import', 'lib/common/artwork/sky_image_cache_manager_x.dart', _streamedResponse, 1, 'a file whose name starts like the artwork cache file'),
  ('package:http import', 'lib/common/artwork/sky_image_cache_manager.dart/x.dart', _streamedResponse, 1, 'a file in a folder named like the artwork cache file'),
  ('package:http import', 'lib/common/artwork/tmdb_artwork_url_resolver.dart', _streamedResponse, 1, 'another file of its folder'),
  ('package:http import', 'packages/nightfall/lib/src/artwork/sky_image_cache_manager.dart', _streamedResponse, 1, 'a file of its name in a package'),
  ('package:http import', _appNet, _streamedResponse, 1, 'lib/common/net/ is no exception to the one file'),
  ('raw Dio', _skyImageCache, 'final d = Dio();', 1, 'the artwork cache file builds no client'),
  ('raw HttpClient', _skyImageCache, 'final c = HttpClient();', 1, 'the artwork cache file builds no raw client either'),

  // raw HttpClient
  ('raw HttpClient', _app, 'final c = HttpClient();', 1, 'a call'),
  ('raw HttpClient', _app, 'final c = new HttpClient();', 1, 'with new'),
  ('raw HttpClient', _app, 'final c = io.HttpClient();', 1, 'behind an import prefix'),
  ('raw HttpClient', _app, 'final c = HttpClient(context: ctx);', 1, 'with an argument'),
  ('raw HttpClient', _app, 'final c = HttpClient ();', 1, 'a space before the parenthesis'),
  ('raw HttpClient', _app, 'final c = HttpClient.new();', 1, 'the .new form'),
  ('raw HttpClient', _app, 'final make = HttpClient.new;', 1, '.new torn off'),
  ('raw HttpClient', _data, 'final c = HttpClient();', 1, 'a package under the scan'),
  ('raw HttpClient', _appNet, 'final c = HttpClient();', 1, 'lib/common/net/ is no exception'),
  ('raw HttpClient', _net, 'final c = HttpClient();', 0, 'in sky_net'),
  ('raw HttpClient', 'lib/features/player/data/source_reader.dart', 'final c = HttpClient();', 0, "the player's reader of a source"),
  ('raw HttpClient', 'lib/features/player/data/source_facts_reader.dart', 'final c = HttpClient();', 1, 'its neighbour in the folder'),
  ('raw HttpClient', 'packages/sky_net_old/lib/a.dart', 'final c = HttpClient();', 1, 'a folder whose name only starts like sky_net'),
  ('raw HttpClient', _app, 'void f(HttpClientRequest r, HttpClientResponse s, HttpClient c) { c.connectionFactory = null; }', 0, 'other types, the type alone and its members'),
  ('raw HttpClient', _app, 'final c = MyHttpClient();', 0, 'a longer name'),
  ('raw HttpClient', _app, "// HttpClient()\n/// Wraps an HttpClient().\n/* HttpClient.new */\nconst s = 'HttpClient()';", 0, 'in comments and a string'),

  // raw Dio
  ('raw Dio', _app, 'final d = Dio();', 1, 'a call'),
  ('raw Dio', _app, 'final d = Dio(BaseOptions(baseUrl: u));', 1, 'with options'),
  ('raw Dio', _app, 'final d = new Dio();', 1, 'with new'),
  ('raw Dio', _app, 'final d = dio.Dio();', 1, 'behind an import prefix'),
  ('raw Dio', _app, 'final d = Dio (BaseOptions());', 1, 'a space before the parenthesis'),
  ('raw Dio', _app, 'final d = Dio.new();', 1, 'the .new form'),
  ('raw Dio', _app, 'final make = Dio.new;', 1, '.new torn off'),
  ('raw Dio', _app, 'final d = DioForNative();', 1, 'DioForNative'),
  ('raw Dio', _app, 'final d = DioForNative.new(BaseOptions());', 1, 'DioForNative, the .new form'),
  ('raw Dio', _data, 'final d = Dio();', 1, 'a package under the scan'),
  ('raw Dio', _net, 'final d = Dio();', 0, 'in sky_net'),
  ('raw Dio', _appNet, 'final d = Dio();', 1, 'lib/common/net/ is no exception'),
  ('raw Dio', 'packages/sky_net_old/lib/a.dart', 'final d = Dio();', 1, 'a folder whose name only starts like sky_net'),
  ('raw Dio', _app, 'final d = createSkyDio(SkyHttpConfig());', 0, 'createSkyDio: the word boundary'),
  ('raw Dio', _app, 'final d = createDio();', 0, 'another name that ends in Dio'),
  ('raw Dio', _app, 'Dio skyDio(Ref ref) => ref.watch(skyDioProvider);', 0, 'a function that returns a Dio'),
  ('raw Dio', _app, 'final e = DioException(requestOptions: r);', 0, 'DioException'),
  ('raw Dio', _app, 'void f(Dio dio) { dio.fetch(r); }', 0, 'a Dio taken, not built'),
  ('raw Dio', _app, "// Dio()\n/// A plain Dio(), as the resolver's own default.\n/* Dio.new */\nconst s = 'Dio(';", 0, 'in comments and a string'),

  // Flutter in sky_net
  ('Flutter in sky_net', _net, _flutter, 1, 'foundation'),
  ('Flutter in sky_net', _net, "import 'package:flutter/widgets.dart' show Widget;", 1, 'a show list'),
  ('Flutter in sky_net', 'packages/sky_net/lib/sky_net.dart', "import 'package:flutter/material.dart';", 1, 'the barrel'),
  ('Flutter in sky_net', _net, "import 'dart:ui' show Color;", 1, 'dart:ui'),
  ('Flutter in sky_net', _net, "export 'package:flutter/foundation.dart' show kDebugMode;", 1, 'an export'),
  ('Flutter in sky_net', _net, "import 'src/io.dart' if (dart.library.ui) 'package:flutter/foundation.dart';", 1, 'a conditional import'),
  ('Flutter in sky_net', _app, _flutter, 0, 'the app may import Flutter'),
  ('Flutter in sky_net', _appNet, _flutter, 0, 'lib/common/net/ may import Flutter'),
  ('Flutter in sky_net', _data, _flutter, 0, 'another package'),
  ('Flutter in sky_net', 'packages/nightfall/lib/src/a.dart', _flutter, 0, 'nightfall'),
  ('Flutter in sky_net', 'packages/sky_net/test/a_test.dart', _flutter, 0, 'sky_net tests: only the library is confined'),
  ('Flutter in sky_net', 'packages/sky_net_old/lib/a.dart', _flutter, 0, 'a folder whose name only starts like sky_net'),
  ('Flutter in sky_net', _net, "import 'package:flutter_test/flutter_test.dart';", 0, 'flutter_test is another package'),
  ('Flutter in sky_net', _net, "// $_flutter\n/// $_flutter\nfinal s = \"$_flutter\";", 0, 'in comments and a string'),

  // app in sky_net
  ('app in sky_net', _net, _skystream, 1, 'an app library'),
  ('app in sky_net', _net, 'import "package:skystream/common/net/net_providers.dart" as app;', 1, 'double quotes and a prefix'),
  ('app in sky_net', _net, "export 'package:skystream/core/x.dart';", 1, 'an export'),
  ('app in sky_net', _net, "import 'src/a.dart'\n    if (dart.library.io) 'package:skystream/core/x.dart';", 1, 'a conditional import over lines'),
  ('app in sky_net', _appNet, _skystream, 0, 'the app imports itself'),
  ('app in sky_net', _data, _skystream, 0, 'another package'),
  ('app in sky_net', 'packages/sky_net/test/a_test.dart', _skystream, 0, 'sky_net tests: only the library is confined'),
  ('app in sky_net', _net, "import 'package:skystream_ui/x.dart';", 0, 'a package whose name starts the same'),
  ('app in sky_net', _net, "import 'package:sky_core/sky_core.dart';", 0, 'sky_core'),
  ('app in sky_net', _net, "// $_skystream\n/// $_skystream\nfinal s = \"$_skystream\";", 0, 'in comments and a string'),
];

/// Code next to comments and strings, which is read, and text inside them, which
/// is not. Each case is scanned in the app for `raw HttpClient`.
final _beside = <(String code, int hits, String form)>[
  ("final u = 'http://x'; final c = HttpClient();", 1, 'a // inside a string hides no code after it'),
  ("final s = '/*'; final c = HttpClient(); final t = '*/';", 1, 'a /* inside a string starts no comment'),
  ('final c = HttpClient(); // fine', 1, 'a trailing comment'),
  ('/* note */ final c = HttpClient();', 1, 'a leading comment'),
  ('final c = HttpClient(); /* a */ final d = HttpClient(); // b', 2, 'two calls and two comments'),
  (r"final s = '${HttpClient()}';", 1, 'a call in an interpolation'),
  (r"final s = 'a ${f(HttpClient())} b';", 1, 'a call in an interpolation, among text'),
  (r"final s = 'it\'s'; final c = HttpClient();", 1, 'an escaped quote ends no string'),
  (r"final s = 'a \' HttpClient() \' b';", 0, 'an escaped quote keeps the string going'),
  ('/* a /* HttpClient() */ HttpClient() */', 0, 'block comments nest'),
  ("final s = '''\nHttpClient()\n''';", 0, 'a multi-line string'),
  ("final s = r'HttpClient()';", 0, 'a raw string'),
  ("final s = 'a' 'HttpClient()';", 0, 'adjacent strings'),
  (r"final s = 'a ' '${b}' ' HttpClient()';", 0, 'adjacent strings, one of them interpolated'),
];

// dart format on

void main() {
  test('new code reaches the network only through sky_net', () {
    final offenders = scanNewCode();
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('the scan reads the app, the packages, createSkyDio and the app\'s '
      'net providers', () {
    final scanned = newCodePaths();
    for (final package in [
      'nightfall',
      'sky_core',
      'sky_net',
      'sky_data',
      'sky_extensions',
      'sky_downloads',
      'sky_player_platform_interface',
    ]) {
      expect(
        scanned.any((path) => path.startsWith('packages/$package/lib/')),
        isTrue,
        reason: 'no file of $package is scanned',
      );
    }
    expect(
      scanned,
      containsAll([
        'packages/sky_net/lib/src/create_sky_dio.dart',
        'lib/common/net/net_providers.dart',
      ]),
    );
    // Only the libraries: no test folder and no sky_test.
    final libraries = RegExp(
      r'^(lib|packages/(nightfall|sky_core|sky_net|sky_data|sky_extensions|'
      r'sky_downloads|sky_player_platform_interface)/lib)/',
    );
    expect(scanned.where((path) => !libraries.hasMatch(path)), isEmpty);
    // A file of v2's that is still listed is out.
    expect(
      scanned,
      isNot(
        contains(
          'lib/features/settings/presentation/player_settings_provider.dart',
        ),
      ),
    );
  });

  test('every allowance is used: without it, its folder or file holds the '
      'offender', () {
    final without = scanNewCode(allow: const {});
    for (final MapEntry(key: rule, value: folders) in _allow.entries) {
      for (final folder in folders) {
        expect(
          without.where((v) => v.rule == rule && v.path.startsWith(folder)),
          isNotEmpty,
          reason: 'no $rule in $folder: drop it from the allowances',
        );
      }
    }
  });

  test('every allowed directive is used: without it, its file holds the '
      'offender', () {
    final without = scanNewCode(allowedDirectives: const {});
    for (final MapEntry(key: rule, value: files)
        in _allowedDirectives.entries) {
      for (final MapEntry(key: path, value: directives) in files.entries) {
        expect(
          without.where((v) => v.rule == rule && v.path == path),
          hasLength(directives.length),
          reason: '$path has other directives than are allowed: drop one',
        );
      }
    }
  });

  test('the imports of package:http that are let through: StreamedResponse '
      "alone in the artwork cache's file, the torrents' server, whose control "
      "API is on loopback (plan 2A), and the player's own requests "
      '(plan NP-09)', () {
    // Written out, and not through the constants: a wider allowance changes
    // this test with it, on purpose (1F Ruling 5).
    expect(_allowedDirectives, {
      'package:http import': {
        'lib/common/artwork/sky_image_cache_manager.dart': {
          "import 'package:http/http.dart' as http show StreamedResponse;",
        },
        'lib/core/services/torrent_service.dart': {
          "import 'package:http/http.dart' as http;",
        },
        'lib/features/player/domain/clear_key.dart': {
          "import 'package:http/http.dart' as http;",
        },
        'lib/features/player/domain/source_check.dart': {
          "import 'package:http/http.dart' show ClientException;",
        },
        'lib/features/player/domain/source_client.dart': {
          "import 'package:http/http.dart' as http;",
          "import 'package:http/io_client.dart';",
        },
        'lib/features/player/domain/stream_resolver.dart': {
          "import 'package:http/http.dart' as http;",
        },
      },
    });
    expect(_allow.containsKey('package:http import'), isFalse);
  });

  test('package:http is still declared for the player and torrent_service', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains(RegExp(r'^\s+http:', multiLine: true)),
    );
  });

  test('the scanner catches a planted offender', () {
    expect(scanSource('lib/common/x.dart', _http), isNotEmpty);
  });

  test('the scanner catches a planted offender of every rule', () {
    const planted = <String, (String path, String code)>{
      'package:http import': (_app, _http),
      'raw HttpClient': (_app, 'final c = HttpClient();'),
      'raw Dio': (_app, 'final d = Dio();'),
      'Flutter in sky_net': (_net, _flutter),
      'app in sky_net': (_net, _skystream),
    };
    // A rule added to the table has to be planted here too.
    expect(planted.keys.toSet(), _patterns.keys.toSet());
    for (final MapEntry(key: rule, value: (path, code)) in planted.entries) {
      expect(scanSource(path, code).map((v) => v.rule), [rule], reason: rule);
    }
  });

  test('a package:flutter/ import outside sky_net is no offender', () {
    for (final path in [
      _app,
      _appNet,
      _data,
      'lib/features/home/presentation/a.dart',
      'packages/nightfall/lib/src/kit/a.dart',
      'packages/sky_core/lib/src/a.dart',
      'packages/sky_extensions/lib/src/a.dart',
    ]) {
      expect(scanSource(path, _flutter), isEmpty, reason: path);
    }
  });

  group('the rules', () {
    for (final (rule, path, code, hits, form) in _cases) {
      test(
        '$rule: $hits, $form',
        () => expect(
          scanSource(path, code).where((v) => v.rule == rule),
          hasLength(hits),
          reason: path,
        ),
      );
    }
  });

  group('the code beside comments and strings', () {
    for (final (code, hits, form) in _beside) {
      test(
        '$hits, $form',
        () => expect(
          scanSource(_app, code).where((v) => v.rule == 'raw HttpClient'),
          hasLength(hits),
        ),
      );
    }
    test('comments and strings that name every banned construct hide it all', () {
      // Every rule applies everywhere here, so the lack of findings is not the
      // work of a folder.
      const names =
          '$_http $_flutter $_skystream HttpClient() HttpClient.new Dio() Dio.new';
      const source =
          '// $names\n/* $names */\n/// $names\n'
          'final a = """$names""";\nfinal b = r"""$names""";\n';
      expect(
        scanSource(_app, source, only: const {}, allow: const {}),
        isEmpty,
      );
    });
  });

  group('a finding', () {
    test('names its rule, file and line, and what to do', () {
      final source = [
        '// header',
        '/*',
        '  two lines',
        '*/',
        "import 'dart:io';",
        "final s = '''",
        'lines',
        "''';",
        '  final c = HttpClient();',
      ].join('\n');
      final found = scanSource(_app, source).single;
      expect(found.rule, 'raw HttpClient');
      expect(found.path, _app);
      expect(found.line, 9, reason: 'the line of the call');
      expect(
        found.detail,
        allOf(
          contains('`final c = HttpClient();`'),
          contains('skyDioProvider'),
          contains('createSkyDio'),
        ),
      );
      expect(found.toString(), startsWith('raw HttpClient $_app:9  '));
    });

    test('is at the import keyword, for an import broken over lines', () {
      final found = scanSource(
        _app,
        "import 'dart:io';\n\nimport\n    'package:http/http.dart';\n",
      ).single;
      expect([found.rule, found.line], ['package:http import', 3]);
    });

    test('comes in source order, then by rule name', () {
      final found = scanSource(
        _app,
        [
          _http,
          'final a = Dio();',
          'final b = HttpClient(); final c = Dio();',
        ].join('\n'),
      );
      expect(
        [for (final v in found) '${v.line} ${v.rule}'],
        ['1 package:http import', '2 raw Dio', '3 raw Dio', '3 raw HttpClient'],
      );
    });

    test('is found with a Unix or a Windows line ending', () {
      for (final ending in ['\n', '\r\n']) {
        final found = scanSource(
          _app,
          ['// a', '/* b', 'c */', 'final d = Dio();'].join(ending),
        ).single;
        expect(found.line, 4, reason: ending.codeUnits.toString());
        expect(found.detail, contains('`final d = Dio();`'));
      }
    });
  });

  test('rules, confinement, allowances and allowed directives can be given in '
      'place of the table', () {
    final todo = RegExp(r'\bTODO\b');
    expect(
      scanSource(
        _app,
        '// TODO\nfinal a = TODO;',
        patterns: {'todo': todo},
        only: const {},
        allow: const {},
      ).map((v) => '${v.rule} ${v.line}'),
      ['todo 2'],
    );
    expect(
      scanSource(
        _net,
        'final a = TODO;',
        patterns: {'todo': todo},
        only: const {},
        allow: const {
          'todo': [_skyNetLib],
        },
      ),
      isEmpty,
    );
    expect(
      scanSource(
        _app,
        'final a = TODO;',
        patterns: {'todo': todo},
        only: const {
          'todo': [_skyNetLib],
        },
        allow: const {},
      ),
      isEmpty,
    );
    // One directive of one file, and not the same one in another, nor
    // another in the same.
    const allowed = {
      'todo': {
        _app: {'final a = TODO;'},
      },
    };
    List<String> findings(String path, String code) => [
      for (final v in scanSource(
        path,
        code,
        patterns: {'todo': RegExp(r'\bfinal\b[^;]*;')},
        only: const {},
        allow: const {},
        allowedDirectives: allowed,
      ))
        '${v.rule} ${v.line}',
    ];
    expect(findings(_app, 'final a = TODO;'), isEmpty);
    expect(findings(_app, 'final a  =\n  TODO;'), isEmpty);
    expect(findings(_app, 'final a = TODO;\nfinal b = TODO;'), ['todo 2']);
    expect(findings(_data, 'final a = TODO;'), ['todo 1']);
  });
}
