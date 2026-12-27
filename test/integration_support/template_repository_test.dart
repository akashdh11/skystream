// TemplateRepository (integration_test/support/template_repository.dart) on
// the host, over a real loopback TestHttpServer and the bundled
// assets/plugins/ (plan 2K, Task 2K-7; Ruling 2K-28):
// - given no media, it serves the template as the app bundles it, byte for
//   byte: the device suite's template row, offline, since the template
//   builds every answer with no request;
// - given media, it substitutes as before, for the core loop, the tour and
//   the smoke: its streams at the media, its artwork and its titles'
//   addresses the server's.
//
// Each repository is read as SkyStream's catalog reads one: its manifest,
// its one plugin list, and the package's archive.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_test/sky_test.dart' show TestHttpServer;

import '../../integration_test/support/template_repository.dart';

/// The body of a GET of [url], which answers 200.
Future<Uint8List> _get(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    expect(response.statusCode, HttpStatus.ok, reason: url);
    return await consolidateHttpClientResponseBytes(response);
  } finally {
    client.close(force: true);
  }
}

/// The JSON a GET of [url] answers.
Future<Object?> _json(String url) async =>
    jsonDecode(utf8.decode(await _get(url)));

/// What [template]'s repository serves, read as a catalog reads it: the
/// repository's manifest, its one plugin list, and the files of the one
/// package's archive, by name.
Future<
  ({
    Map<String, Object?> repository,
    Map<String, Object?> package,
    Map<String, List<int>> files,
  })
>
_served(TemplateRepository template) async {
  final repository =
      await _json(template.repositoryUrl) as Map<String, Object?>;
  final lists = repository['pluginLists']! as List<Object?>;
  final plugins = await _json(lists.single! as String) as List<Object?>;
  final package = plugins.single! as Map<String, Object?>;
  final archive = ZipDecoder().decodeBytes(
    await _get(package['url']! as String),
  );
  return (
    repository: repository,
    package: package,
    files: {
      for (final file in archive.files)
        file.name: List<int>.of(file.content as List<int>),
    },
  );
}

/// A loopback server, closed after the test, and its address with no path.
Future<(TestHttpServer, String)> _server() async {
  final server = await TestHttpServer.start();
  addTearDown(server.close);
  return (server, 'http://${server.base.host}:${server.base.port}');
}

/// The bundle's `plugin.json`, decoded.
Map<String, Object?> _bundledManifest() =>
    jsonDecode(File('assets/plugins/plugin.json').readAsStringSync())
        as Map<String, Object?>;

void main() {
  // The template's bundle is read through rootBundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // flutter_test answers every HttpClient's request with a 400 and opens no
    // connection, once its binding is up.
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  test('given no media, the repository serves the template as the app '
      'bundles it, unchanged', () async {
    final (server, site) = await _server();
    final template = await TemplateRepository.start(server);
    final served = await _served(template);

    expect(served.files.keys.toSet(), {'plugin.json', 'plugin.js'});
    expect(
      served.files['plugin.js'],
      File('assets/plugins/plugin.js').readAsBytesSync(),
      reason: 'the script, byte for byte: no address substituted',
    );
    expect(
      served.files['plugin.json'],
      File('assets/plugins/plugin.json').readAsBytesSync(),
      reason: "the manifest, byte for byte: its own base URL, the bundle's",
    );

    // The repository around it is the server's, as before.
    final manifest = _bundledManifest();
    final package = manifest['packageName']! as String;
    expect(template.repositoryUrl, '$site/sky/repo.json');
    expect(template.plugin, ExtensionId(ExtensionSystem.skystream, package));
    expect(template.name, manifest['name']);
    expect(served.repository['name'], TemplateRepository.repositoryName);
    expect(served.package, {
      'packageName': package,
      'name': manifest['name'],
      'version': manifest['version'],
      'url': '$site/sky/$package.sky',
    });
  });

  test('given media, it substitutes as before', () async {
    final (server, site) = await _server();
    final media = Uri.parse('$site/media/silence.wav');
    final template = await TemplateRepository.start(server, media: media);
    final served = await _served(template);

    final bundled = File('assets/plugins/plugin.js').readAsStringSync();
    expect(
      utf8.decode(served.files['plugin.js']!),
      bundled
          .replaceAll(
            'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
            '$media',
          )
          .replaceAll('https://placehold.co', site),
      reason: "its streams at the media, its artwork at the server's address",
    );
    expect(jsonDecode(utf8.decode(served.files['plugin.json']!)), {
      ..._bundledManifest(),
      'baseUrl': site,
    }, reason: "its titles' addresses the server's");
    expect(template.repositoryUrl, '$site/sky/repo.json');
  });
}
