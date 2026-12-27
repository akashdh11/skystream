/// SkyStream's own template (`assets/plugins/`), served as a SkyStream
/// repository by a test's own server, so a device suite installs it as a
/// person does, with nothing leaving the device (plan 2J, Ruling 2J-21): the
/// core-loop test's, the perf harness's, the smoke's and the compatibility
/// suite's.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:flutter/services.dart' show rootBundle;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_test/sky_test.dart' show TestHttpServer;

import 'local_http.dart' show answerJson;

/// SkyStream's template as a repository on a [TestHttpServer] (Ruling 2J-21),
/// every part of it the server's:
/// - `/sky/repo.json`, the repository's manifest, whose one plugin list is
/// - `/sky/plugins.json`, which offers the template at its own version from
/// - `/sky/<package>.sky`, its archive, zipped at the first ask from the
///   bundle's `plugin.json` and `plugin.js`.
///
/// **Given media** ([start]'s `media`), the archive takes three substitutions,
/// for the suites that play the template (the core loop, the tour and the
/// smoke):
/// - its `loadStreams` address ([_streamAddress]) becomes the `media`: the
///   silent WAV that `PosterServer` serves;
/// - [_artworkHost], where its artwork is, becomes the server's address,
///   which answers 404, so the artwork falls back to the title;
/// - `plugin.json`'s `baseUrl` becomes the server's address, so its titles'
///   and episodes' addresses are the server's too.
///
/// The template's code is otherwise as the app bundles it. [start] reads it,
/// and fails when a text it substitutes is no longer there: a changed template
/// is never served half offline.
///
/// **Given none,** the archive holds `plugin.json` and `plugin.js` as the app
/// bundles them, byte for byte, with no base URL rewrite (Ruling 2K-28): the
/// compatibility suite's template row, which runs offline all the same, since
/// the template builds every answer with no request and a row plays nothing.
final class TemplateRepository {
  TemplateRepository._({
    required this.repositoryUrl,
    required this.plugin,
    required this.name,
  });

  /// The template's own address for its streams, which becomes the WAV's.
  static const String _streamAddress =
      'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';

  /// Where the template's artwork is, which becomes the server's address.
  static const String _artworkHost = 'https://placehold.co';

  /// What the repository calls itself.
  static const String repositoryName = 'SkyStream Template';

  /// Serves the template on [server] and gives the repository: with [media],
  /// its streams at [media] and its addresses the server's; with none, as the
  /// app bundles it. The bundle is read here; the archive is zipped at its
  /// first ask, and that one archive answers every ask after it.
  static Future<TemplateRepository> start(
    TestHttpServer server, {
    Uri? media,
  }) async {
    final site = 'http://${server.base.host}:${server.base.port}';
    final bundledManifest = await rootBundle.loadString(
      'assets/plugins/plugin.json',
    );
    final bundledScript = await rootBundle.loadString(
      'assets/plugins/plugin.js',
    );
    final manifest = jsonDecode(bundledManifest) as Map<String, Object?>;
    final package = manifest['packageName']! as String;
    final name = manifest['name']! as String;
    final version = manifest['version']! as int;
    final script = media == null
        ? bundledScript
        : _substituted(bundledScript, {
            _streamAddress: '$media',
            _artworkHost: site,
          });
    final served = media == null
        ? bundledManifest
        : jsonEncode({...manifest, 'baseUrl': site});
    Uint8List? archive;
    server
      ..route(
        '/sky/repo.json',
        (request) => answerJson(request, {
          'name': repositoryName,
          'packageName': 'dev.skystream.test.templaterepo',
          'pluginLists': ['$site/sky/plugins.json'],
        }),
      )
      ..route(
        '/sky/plugins.json',
        (request) => answerJson(request, [
          {
            'packageName': package,
            'name': name,
            'version': version,
            'url': '$site/sky/$package.sky',
          },
        ]),
      )
      ..route('/sky/$package.sky', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'zip',
        );
        request.response.add(
          archive ??= ZipEncoder().encodeBytes(
            Archive()
              ..add(ArchiveFile.string('plugin.json', served))
              ..add(ArchiveFile.string('plugin.js', script)),
          ),
        );
        await request.response.close();
      });
    return TemplateRepository._(
      repositoryUrl: '$site/sky/repo.json',
      plugin: ExtensionId(ExtensionSystem.skystream, package),
      name: name,
    );
  }

  /// The repository's address, as a person adds it.
  final String repositoryUrl;

  /// The template's plugin, by the package its `plugin.json` names.
  final ExtensionId plugin;

  /// What the template calls itself, in its listing and its `plugin.json`.
  final String name;

  /// [script] with each key of [substitutions] replaced by its value, every
  /// time it comes. A key the script doesn't hold is a [StateError].
  static String _substituted(String script, Map<String, String> substitutions) {
    var out = script;
    for (final MapEntry(:key, :value) in substitutions.entries) {
      if (!out.contains(key)) {
        throw StateError(
          "The template's plugin.js no longer holds $key, which the "
          'repository serves in its place.',
        );
      }
      out = out.replaceAll(key, value);
    }
    return out;
  }
}
