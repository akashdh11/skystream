// The compatibility suite's live Nuvio row (plan 2K, Task 2K-7; Rulings 2K-6
// and 2K-8): the fetched Nuvio template, run on the offline rig's real Nuvio
// runtime, its catalog and its join, under the test's own manifest.
//
// The template's published manifest can't be installed (Ruling 2K-6), so
// the test serves one of its own, a Dart string, on the rig's loopback
// server, beside the fetched copy, which its scraper's filename names. The
// copy is the set tool/compat/fetch.dart wrote into build/compat/ (Ruling
// 2K-5), read with the tool's own reader.
//
// The template at its pin (cb4bf144) logs the request and answers no link,
// catching any error to none (Ruling 2K-6, from the first fetch). So its
// sources check passes on a run that ends without a failure, links or none:
// linksExpected false.
//
// Tagged compat-live, which the default run skips (dart_test.yaml); the
// compat workflow's host leg runs it after its fetch. With no usable
// template row in the set, the case says so, naming the fetch tool, and
// skips itself in its body: a `skip:` would not hold, since --run-skipped
// runs what a `skip:` skips (Ruling 2K-30, M4).
//
// Run with, after `dart run tool/compat/fetch.dart fetch`:
// LIBQUICKJSC_TEST_PATH=<the host library> flutter test --run-skipped --tags compat-live test/compat/nuvio_template_live_test.dart
@Tags(['compat-live'])
@Timeout(Duration(minutes: 5))
library;

// The row's COMPAT line is the case's record, printed as the device suite
// prints its rows.
// ignore_for_file: avoid_print

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_extensions/sky_extensions.dart' show NuvioStreamRequest;

import '../../integration_test/compat/compat_row.dart';
import '../../integration_test/compat/compat_rows.dart';
import '../../integration_test/support/local_http.dart' show answerJson;
import '../../tool/compat/src/compat_fetch.dart'
    show FetchState, FetchedSet, fetchedFileName, nuvioSystem;
import 'support/offline_rig.dart';

/// Where the fetch tool writes the set by default (Ruling 2K-5).
const _set = 'build/compat';

/// The template's scraper, as the test's manifest names it.
const _scraper = 'template';

/// The fetched template's copy in the set, or null when the set holds no
/// usable template row: no `fetched.json`, one that can't be read, a
/// template row neither pinned nor rebuilt, or its file gone.
File? _fetchedTemplate() {
  final fetched = File(p.join(_set, fetchedFileName));
  if (!fetched.existsSync()) return null;
  final FetchedSet set;
  try {
    set = FetchedSet.parse(fetched.readAsStringSync());
  } on FormatException {
    return null;
  }
  for (final row in set.rows) {
    if (row.system != nuvioSystem) continue;
    if (row.state != FetchState.pinned && row.state != FetchState.rebuilt) {
      continue;
    }
    final name = row.file;
    if (name == null) continue;
    final file = File(p.join(_set, name));
    if (file.existsSync()) return file;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("the fetched Nuvio template, under the test's own manifest, passes "
      'install, load and sources', () async {
    final template = _fetchedTemplate();
    if (template == null) {
      markTestSkipped(
        'no usable Nuvio template in $_set/$fetchedFileName: fetch the set '
        'first, with `dart run tool/compat/fetch.dart fetch`',
      );
      return;
    }

    final rig = await OfflineRig.open();
    final site = 'http://${rig.server.base.host}:${rig.server.base.port}';
    final code = await template.readAsBytes();
    final file = p.basename(template.path);
    final manifestUrl = '$site/compat/nuvio/manifest.json';
    rig.server
      ..route('/compat/nuvio/$file', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'javascript',
          charset: 'utf-8',
        );
        request.response.add(code);
        await request.response.close();
      })
      // The test's own manifest: one scraper, its filename the fetched
      // copy's address on the server (Ruling 2K-6).
      ..route(
        '/compat/nuvio/manifest.json',
        (request) => answerJson(request, {
          'name': 'Nuvio template',
          'version': '1.0.0',
          'scrapers': [
            {
              'id': _scraper,
              'name': 'Template',
              'version': '1.0.0',
              'filename': '$site/compat/nuvio/$file',
              'supportedTypes': ['movie', 'tv'],
            },
          ],
        }),
      );

    final row = await nuvioRow(
      rig.container,
      name: _scraper,
      manifestUrl: manifestUrl,
      scraper: _scraper,
      // The Matrix, by its TMDB id, as Ruling 2K-4 runs the template.
      request: const NuvioStreamRequest(tmdbId: '603', mediaType: 'movie'),
      linksExpected: false,
    );

    print(row.line);
    expect(row.outcome, CompatOutcome.passed, reason: row.line);
    expect(row.results[CompatCheck.search], isA<CompatNotApplicable>());
    expect(row.results[CompatCheck.open], isA<CompatNotApplicable>());
    expect(
      rig.refusedHosts,
      isEmpty,
      reason: 'the template asks no host: it builds its answer itself',
    );
  });
}
