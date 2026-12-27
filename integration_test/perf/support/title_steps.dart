/// How the perf suites come by title pages worth measuring (plan 4B, §6): a
/// made-up SkyStream plugin of a few long series, on the suite's own servers.
///
/// The PERF_TITLES lines are its report in the device log.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle;
import 'package:sky_data/sky_data.dart' show EpisodeProgressEntry, HistoryEntry;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionCatalog;
import 'package:sky_test/sky_test.dart' show TestHttpServer, press;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState, searchableProvidersProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;

import '../../support/local_http.dart' show answerJson;
import '../../support/test_undo.dart' show takeBack;
import 'perf_report.dart';
import 'poster_server.dart';

/// A plugin of [titles] made-up series, each of [episodes] episodes in one
/// season, with what a real site gives: a poster and a backdrop, a JPEG, a story,
/// tags, and a name, a text and a day for every episode. An episode has no
/// picture of its own, as in most long series.
///
/// The plugin asks the suite's server for each title and builds its answer
/// from the JSON it gets, so the way from the site to the page is the app's
/// own: the script's isolate, the answer decoded, the page filled.
final class TitleSteps {
  TitleSteps._(this._server, this._art, this.titles, this.episodes);

  static Future<TitleSteps> serve({int titles = 5, int episodes = 1200}) async {
    final server = await TestHttpServer.start();
    PosterServer? art;
    try {
      art = await PosterServer.start(
        count: titles,
        backdrops: titles,
        jpegs: true,
      );
      return TitleSteps._(server, art, titles, episodes).._route();
    } on Object {
      await art?.close();
      await server.close();
      rethrow;
    }
  }

  /// How many titles it has, 1 and on.
  final int titles;

  /// How many episodes each has.
  final int episodes;

  final TestHttpServer _server;
  final PosterServer _art;

  static const _package = 'dev.skystream.test.titles';
  static const _plugin = ExtensionId(ExtensionSystem.skystream, _package);

  static final Finder _pages = find.byType(TitleScreen, skipOffstage: false);

  String get _site => 'http://${_server.base.host}:${_server.base.port}';

  ProviderContainer? _container;

  ProviderContainer get _app =>
      _container ?? (throw StateError('TitleSteps.install was never called'));

  void _route() {
    _server
      ..route(
        '/titles/repo.json',
        (request) => answerJson(request, {
          'name': 'Made-up titles',
          'packageName': 'dev.skystream.test.titlesrepo',
          'pluginLists': ['$_site/titles/plugins.json'],
        }),
      )
      ..route(
        '/titles/plugins.json',
        (request) => answerJson(request, [
          {
            'packageName': _package,
            'name': 'Made-up titles',
            'version': 1,
            'url': '$_site/titles/$_package.sky',
          },
        ]),
      )
      ..route('/titles/$_package.sky', (request) async {
        request.response.headers.contentType = ContentType(
          'application',
          'zip',
        );
        request.response.add(
          ZipEncoder().encodeBytes(
            Archive()
              ..add(
                ArchiveFile.string(
                  'plugin.json',
                  jsonEncode({
                    'packageName': _package,
                    'name': 'Made-up titles',
                    'version': 1,
                    'baseUrl': _site,
                    'authors': ['Tests'],
                    'languages': ['en'],
                    'categories': ['Anime'],
                  }),
                ),
              )
              ..add(ArchiveFile.string('plugin.js', _script)),
          ),
        );
        await request.response.close();
      });
    for (var n = 1; n <= titles; n++) {
      _server.route(
        '/title/$n',
        (request) => answerJson(request, {
          'title': nameOf(n),
          'poster': '${_art.baseUrl}/poster/${n - 1}.png',
          'banner': '${_art.baseUrl}/backdrop/${n - 1}.jpg',
          'text': '${_story * 4}Series $n.',
          'episodes': [
            for (var e = 1; e <= episodes; e++)
              {
                'name': 'The made-up part number $e',
                'path': '/watch/$n/$e',
                'episode': e,
                'text': 'What happens in part $e: $_story',
                'date': DateTime.utc(2001)
                    .add(Duration(days: 7 * e))
                    .toIso8601String()
                    .substring(0, 10),
              },
          ],
        }),
      );
    }
  }

  /// What title [n] is called.
  static String nameOf(int n) => 'Made-up Series $n';

  /// Title [n], as a card opens it.
  ProviderTitle target(int n) =>
      ProviderTitle(_plugin, '$_site/title/$n', name: nameOf(n));

  ExtensionCatalog get _catalog => _app
      .read(extensionCatalogsProvider)
      .firstWhere((catalog) => catalog.system == ExtensionSystem.skystream);

  /// Installs the plugin as the extension page does, and waits up to 30 s for
  /// its provider to be ready.
  Future<void> install(ProviderContainer container) async {
    _container = container;
    expect(
      container.read(safeStartDecisionProvider).skipExtensions,
      isFalse,
      reason:
          'two earlier launches ended before first idle, so this one leaves '
          'extensions out, and the plugin would never be ready',
    );
    final scope = CallScope();
    await _catalog
        .addRepository('$_site/titles/repo.json', scope: scope)
        .timeout(const Duration(seconds: 15));
    await _catalog
        .install(
          _plugin,
          repositoryUrl: '$_site/titles/repo.json',
          scope: scope,
        )
        .timeout(const Duration(seconds: 15));
    // Listened to while it waits: nothing moves in a provider without a
    // listener.
    final view = container.listen(searchableProvidersProvider, (_, _) {});
    try {
      await pollUntil(
        () =>
            view.read().value?.entryFor(_plugin)?.state ==
            SearchableState.ready,
        within: const Duration(seconds: 30),
        what: "the made-up titles' provider to be ready",
      );
    } finally {
      view.close();
    }
  }

  /// Opens title [n] over what shows, as a card does. [untilShown] waits for
  /// its page.
  void open(int n) =>
      unawaited(_app.read(appNavigatorProvider).openTitle(target(n)));

  /// Waits up to 30 s until the page of title [n] shows it loaded, and gives
  /// the page.
  Future<TitlePageKey> untilLoaded(int n) async {
    final wanted = target(n);
    TitlePageKey? page;
    await pollUntil(
      () {
        for (final screen in _pages.evaluate()) {
          final its = titlePageOf(screen);
          if (its.target == wanted) page = its;
        }
        return switch (page) {
          final page? => _app.read(page.load) is TitleLoaded,
          null => false,
        };
      },
      within: const Duration(seconds: 30),
      what: 'the page of ${nameOf(n)} to load',
    );
    return page!;
  }

  /// How many title pages lie on top of each other now.
  int get pages => _pages.evaluate().length;

  /// Presses Back once, and waits up to 10 s for the page on top to go.
  Future<void> leave(WidgetTester tester) async {
    final before = pages;
    await press(tester, 'B');
    await pollUntil(
      () => pages < before,
      within: const Duration(seconds: 10),
      what: 'the title page to close on Back',
    );
  }

  /// Writes into the history that every episode of title [n] was watched for a
  /// third, the last one last.
  Future<void> watchAll(int n) async {
    for (var e = 1; e <= episodes; e++) {
      await watch(n, episode: e);
    }
  }

  /// Writes into the history that [episode] of title [n] was watched for a
  /// third, now last.
  Future<void> watch(int n, {required int episode}) {
    final address = target(n).address;
    final at = _from + _written++ * 60000;
    return _app
        .read(historyStoreProvider)
        .saveProgress(
          HistoryEntry(
            titleUrl: address,
            title: nameOf(n),
            posterUrl: '${_art.baseUrl}/poster/${n - 1}.png',
            contentType: 'series',
            provider: _plugin.id,
            positionMs: 480000,
            durationMs: 1440000,
            lastEpisodeUrl: '$_site/watch/$n/$episode',
            season: 1,
            episode: episode,
            updatedAtMs: at,
          ),
          episode: EpisodeProgressEntry(
            episodeUrl: '$_site/watch/$n/$episode',
            titleUrl: address,
            season: 1,
            episode: episode,
            positionMs: 480000,
            durationMs: 1440000,
            updatedAtMs: at,
          ),
        );
  }

  static final int _from = DateTime.utc(2026).millisecondsSinceEpoch;

  /// How many places it has written: each a minute after the one before.
  int _written = 0;

  /// Takes the plugin and what [watchAll] wrote off the app. It never throws:
  /// what could not be taken back is printed.
  Future<void> remove() async {
    final container = _container;
    if (container == null) return;
    try {
      for (var n = 1; n <= titles; n++) {
        await container
            .read(historyStoreProvider)
            .remove(target(n).address)
            .timeout(const Duration(seconds: 10));
      }
      await takeBack(
        container,
        _catalog,
        plugins: [_plugin],
        repositories: ['$_site/titles/repo.json'],
      );
    } on Object catch (error) {
      print('PERF_TITLES could not take its plugin back: $error');
    }
  }

  /// Stops both servers.
  Future<void> close() async {
    await _art.close();
    await _server.close();
  }

  static const _story =
      'Two friends set out to find the lighthouse nobody has seen for years, '
      'and what they bring home is not what they went for. ';

  static const _script = r'''
function failed(code, error) {
  return { success: false, errorCode: code, message: String(error) };
}
async function getHome(cb) { cb({ success: true, data: {} }); }
async function search(query, cb) { cb({ success: true, data: [] }); }
async function load(url, cb) {
  try {
    var res = await http_get(url, { 'X-Made-Up': 'yes' });
    var json = JSON.parse(res.body);
    cb({ success: true, data: new MultimediaItem({
      title: json.title,
      url: url,
      posterUrl: json.poster,
      bannerUrl: json.banner,
      description: json.text,
      type: 'anime',
      year: 2001,
      score: 8.4,
      status: 'ongoing',
      tags: ['Action', 'Adventure', 'Comedy', 'Fantasy'],
      episodes: json.episodes.map(function (e) {
        return new Episode({
          name: e.name,
          url: manifest.baseUrl + e.path,
          season: 1,
          episode: e.episode,
          description: e.text,
          airDate: e.date
        });
      })
    }) });
  } catch (e) {
    cb(failed('LOAD_ERROR', e));
  }
}
async function loadStreams(url, cb) { cb({ success: true, data: [] }); }
''';
}

/// Says on one PERF_TITLES line where the gaps [figures] names were found, in
/// milliseconds: a figure for the reader alone, which nothing judges.
void printGaps(String what, Map<String, double> figures) => print(
  'PERF_TITLES $what: '
  '${[for (final MapEntry(:key, :value) in figures.entries) '$key ${value.toStringAsFixed(1)}'].join(', ')}',
);
