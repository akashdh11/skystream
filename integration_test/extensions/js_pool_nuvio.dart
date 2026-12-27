part of 'js_pool_test.dart';

// -- Nuvio ----------------------------------------------------------------------

/// The short run budget of the Nuvio cases: 3 s of a 60 s production budget.
const _nuvioBudget = Duration(seconds: 3);

/// The held clock's run budget: its 5 s timer would not fit in 3 s, and 7 s
/// is under the 13 s that case takes, so only a stopped clock passes.
const _nuvioHeldBudget = Duration(seconds: 7);

/// The deep page's run budget (Ruling 2E-67): its 20,000 levels go through
/// the bridge's JSON, the parse, the query and the selection the polyfill
/// builds, which a slow device needs the room for. Each DOM call keeps its
/// own 3 s cap (`kNuvioCallCap`).
const _nuvioDeepBudget = Duration(seconds: 20);

/// The most of a run's time a check may hold its clock, in these cases.
const _nuvioMaxCheckWait = Duration(seconds: 12);

const _streamsScraper = 'streams';
const _realmScraper = 'realm';
const _runawayScraper = 'runaway';
const _heldScraper = 'held';
const _deepScraper = 'deep';
const _memoryScraper = 'memory';

/// How many MiB the memory case's scraper holds: about 80 MB, which v2's
/// 96 MB runs held and the low class's 64 MB start did not (Ruling 2E-81).
const _memoryHeldMb = 80;

/// How many slow scrapers the fan-out case runs.
const _slowCount = 8;

String _slowScraper(int index) => 'slow$index';

/// How deep the deep page nests its elements (Ruling 2E-34).
const _deepLevels = 20000;

NuvioStreamRequest _request(String id) =>
    NuvioStreamRequest(tmdbId: id, mediaType: 'movie');

/// How the run of [status]'s scraper ended, as the lines give it: `links`,
/// `empty`, or `failed:<kind>`, its failure's kind (`timeout`, `crashed`,
/// `network`, `outOfMemory`…), which holds no address, setting or key.
String _outcomeOf(NuvioScraperStatus status) {
  final failure = status.failure;
  return failure == null
      ? status.outcome.name
      : '${status.outcome.name}:${failure.kind}';
}

/// The deep page's scraper's report, [title], by step: it reads
/// `load:<ms>|query:<ms>|spans:<n>|text:<ok or failed>`, and a timed step
/// that threw reads `<step>:failed:<ms>` and is the last.
Map<String, String> _stepsOf(String title) => {
  for (final part in title.split('|'))
    if (part.indexOf(':') case final colon when colon > 0)
      part.substring(0, colon): part.substring(colon + 1),
};

/// How a timed step of the deep page's scraper ended, `ok` or `failed`, and
/// the scraper's wall reading of it in ms, from its [value] in the report;
/// both null when the step wasn't taken.
({String? ended, int? ms}) _timedStep(String? value) => switch (value) {
  null => (ended: null, ms: null),
  final failed when failed.startsWith('failed:') => (
    ended: 'failed',
    ms: int.tryParse(failed.substring('failed:'.length)),
  ),
  final answered => (ended: 'ok', ms: int.tryParse(answered)),
};

/// The synthetic scrapers' code, by id, for the site at [site]. Each is a
/// Dart string, as a repository serves one.
Map<String, String> _nuvioScrapers(String site) {
  String code(String body) => body.replaceAll('SITE', site);
  return {
    _streamsScraper: code(_streamsCode),
    _realmScraper: code(_realmCode),
    _runawayScraper: code(_runawayCode),
    _heldScraper: code(_heldCode),
    _deepScraper: code(_deepCode),
    _memoryScraper: code(_memoryCode),
    for (var i = 0; i < _slowCount; i++) _slowScraper(i): code(_slowCode),
  };
}

/// Fetches the streams' JSON with a browser's headers: the slot drops the
/// `Accept-Encoding` (the client asks for gzip itself) and sends the rest.
const _streamsCode = r'''
module.exports = {
  getStreams: async function (tmdbId) {
    var r = await fetch('SITE/nuvio/api/streams?id=' + tmdbId, {
      headers: { 'Accept-Encoding': 'gzip, deflate, br', 'X-Synthetic': 'yes' }
    });
    var json = await r.json();
    return json.streams.map(function (s) {
      return { url: 'SITE' + s.path, name: s.name };
    });
  }
};
''';

/// The first run (id 1) leaves a global, a `localStorage` item, a timer and a
/// prototype patch; the second reads each, past the time the timer was due.
const _realmCode = r'''
module.exports = {
  getStreams: function (tmdbId) {
    if (tmdbId === '1') {
      globalThis.leaked = 'first';
      localStorage.setItem('run', 'first');
      setTimeout(function () { globalThis.timerRan = true; }, 300);
      Array.prototype.leaked = function () { return 'patched'; };
      return [{ url: 'SITE/media/realm', name: 'first' }];
    }
    return new Promise(function (resolve) {
      setTimeout(function () {
        resolve([{ url: 'SITE/media/realm', name: [
          'second',
          'global:' + typeof globalThis.leaked,
          'storage:' + localStorage.getItem('run'),
          'timer:' + (globalThis.timerRan === true),
          'patch:' + typeof [].leaked
        ].join('|') }]);
      }, 600);
    });
  }
};
''';

const _runawayCode = '''
module.exports = { getStreams: function () { while (true) {} } };
''';

/// Fetches a 403, starts a 5 s timer, then asks `Cloudflare.solve` for the
/// host that refused it, which the fake clearance holds.
const _heldCode = r'''
module.exports = {
  getStreams: async function () {
    var r = await fetch('SITE/nuvio/blocked');
    var set = Date.now();
    var fired = -1;
    var timer = new Promise(function (resolve) {
      setTimeout(function () { fired = Date.now() - set; resolve(); }, 5000);
    });
    var h = await Cloudflare.solve('SITE/');
    await timer;
    return [{ url: 'SITE/media/held', name:
        'held|solved:' + h.Cookie + '|status:' + r.status + '|timer:' + fired }];
  }
};
''';

/// Parses the deep page and queries its spans, timing each step with its own
/// wall clock, then asks the first span's `text()`; it reports each step in
/// its stream's name (`_stepsOf`). A step that throws, as a DOM call past its
/// cap does, is told and logged, and ends the report.
const _deepCode = r'''
module.exports = {
  getStreams: async function () {
    var r = await fetch('SITE/nuvio/deep');
    var html = await r.text();
    var steps = [];
    var started = Date.now();
    var $ = null;
    try {
      $ = cheerio.load(html);
      steps.push('load:' + (Date.now() - started));
    } catch (e) {
      steps.push('load:failed:' + (Date.now() - started));
      console.log('cheerio.load failed: ' + e.message);
    }
    var spans = null;
    if ($) {
      started = Date.now();
      try {
        spans = $('span');
        steps.push('query:' + (Date.now() - started));
      } catch (e) {
        steps.push('query:failed:' + (Date.now() - started));
        console.log('the query failed: ' + e.message);
      }
    }
    if (spans) {
      steps.push('spans:' + spans.length);
      var t = 'ok';
      try { spans.first().text(); }
      catch (e) { t = 'failed'; console.log('text() failed: ' + e.message); }
      steps.push('text:' + t);
    }
    return [{ url: 'SITE/media/deep', name: steps.join('|') }];
  }
};
''';

/// Holds its run on a 1 s timer, which keeps the run's own clock: 1 s of run
/// time on any device, with no request. A slow fetch would wait for one of
/// the client's 6 connections to the host, which on a high device holds a
/// 7th run a second more.
const _slowCode = r'''
module.exports = {
  getStreams: async function () {
    await new Promise(function (r) { setTimeout(r, 1000); });
    return [{ url: 'SITE/media/slow', name: 'slow' }];
  }
};
''';

/// Holds [_memoryHeldMb] MiB in typed arrays across an await, then answers
/// one stream named by what it holds.
const _memoryCode =
    '''
module.exports = {
  getStreams: async function () {
    var keep = [];
    for (var i = 0; i < $_memoryHeldMb; i++) keep.push(new Uint8Array(1024 * 1024));
    await Promise.resolve();
    return [{ url: 'SITE/media/held.m3u8', name: 'held ' + keep.length }];
  }
};
''';

/// The test server's Nuvio side: each scraper's code at `/nuvio/<id>.js`, the
/// JSON the streams scraper reads, a refusal and a deep page.
void _serveNuvio(TestHttpServer server, Map<String, String> code) {
  for (final MapEntry(:key, :value) in code.entries) {
    server.route('/nuvio/$key.js', (request) async {
      request.response.headers.contentType = ContentType(
        'application',
        'javascript',
        charset: 'utf-8',
      );
      request.response.write(value);
      await request.response.close();
    });
  }
  server
    ..route('/nuvio/api/streams', (request) async {
      final id = request.uri.queryParameters['id'] ?? '';
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'streams': [
            {'path': '/media/$id/a.m3u8', 'name': 'A'},
            {'path': '/media/$id/b.m3u8', 'name': 'B'},
          ],
        }),
      );
      await request.response.close();
    })
    ..route('/nuvio/blocked', (request) async {
      request.response.statusCode = HttpStatus.forbidden;
      request.response.write('blocked');
      await request.response.close();
    })
    ..route('/nuvio/deep', (request) async {
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        '<html><body>${'<span>' * _deepLevels}x${'</span>' * _deepLevels}'
        '</body></html>',
      );
      await request.response.close();
    });
}
