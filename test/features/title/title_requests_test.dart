// What a title page asks TMDB, AniList and ani.zip for, and how much of it one
// after another (plan 4D, 4D-R3; Task 4D-2b): the page's own state over the
// app's own service and both stand-ins. Every request waits until the test lets
// it go, so those that wait together were asked at once: a row.
//
// Every key is made up.
import 'dart:async';

import 'package:dio/dio.dart'
    show DioException, InterceptorsWrapper, RequestOptions, Response;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AniListTitle, TitleTarget, TmdbConfig, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show episodeWatchStoreProvider, historyStoreProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';
import 'support/page_support.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _key = 'made-up';
const _series = TmdbTitle(TmdbKind.tv, 1001);

/// The requests that wait, by path and language, `tv/1001 hi-IN`, and what lets
/// each go: with a status, it fails.
final class _Asked {
  final all = <String>[];
  final _waiting = <String, Completer<int?>>{};

  Future<int?> hold(String request) {
    all.add(request);
    return (_waiting[request] = Completer()).future;
  }

  /// The [count] requests that wait together: it waits for them to be asked.
  Future<List<String>> row(int count) async {
    await _until(() => _waiting.length >= count, 'a row of $count: $_waiting');
    return _waiting.keys.toList()..sort();
  }

  void let(String request, {int? fail}) =>
      _waiting.remove(request)!.complete(fail);

  void letAll() => _waiting.keys.toList().forEach(let);
}

/// Waits for [isSo], twenty seconds at most.
Future<void> _until(bool Function() isSo, String what) async {
  for (var turn = 0; !isSo(); turn++) {
    if (turn > 4000) fail('It never came: $what');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

String _nameOf(RequestOptions options) {
  final path = options.uri.path.split('/').where((it) => it.isNotEmpty);
  return [
    path.isEmpty ? 'anilist' : path.skip(path.first == '3' ? 1 : 0).join('/'),
    ?options.uri.queryParameters['language'],
  ].join(' ');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TmdbStandIn tmdb;
  late AniListStandIn aniList;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
    addTearDown(() {
      TmdbConfig.setUserApiKey('');
      TmdbConfig.setNuvioApiKey('');
    });
    tmdb = await TmdbStandIn.start(key: _key, titlePages: true);
    addTearDown(tmdb.close);
    aniList = await AniListStandIn.start(
      titlePages: true,
      tmdbIdOf: (id) => id == 1 ? 1001 : null,
      imdbIdOf: (id) => id == 1 ? 'tt910001001' : null,
    );
    addTearDown(aniList.close);
    TmdbConfig.setUserApiKey(_key);
  });

  Future<(HeldPage, _Asked)> open(
    TitleTarget target, {
    String language = 'en',
    FakeHistory? history,
    FakeMarks? marks,
  }) async {
    final asked = _Asked();
    final container = metadataContainer(
      tmdb: tmdb,
      aniList: aniList,
      hook: RecordingClearanceHook(),
      preferences: await testPreferences({PrefKeys.language.name: language}),
      overrides: [
        historyStoreProvider.overrideWithValue(history ?? FakeHistory()),
        episodeWatchStoreProvider.overrideWithValue(marks ?? FakeMarks()),
        searchableProvidersProvider.overrideWith(
          (ref) => Stream.value(viewOf(const [])),
        ),
      ],
    );
    container
        .read(skyDioProvider)
        .interceptors
        .insert(
          0,
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              if (options.extra[SkyNetExtra.internal] == true) {
                return handler.next(options);
              }
              final status = await asked.hold(_nameOf(options));
              if (status == null) return handler.next(options);
              handler.reject(
                DioException.badResponse(
                  statusCode: status,
                  requestOptions: options,
                  response: Response(
                    requestOptions: options,
                    statusCode: status,
                  ),
                ),
              );
            },
          ),
        );
    return (HeldPage(container, TitlePageKey(target, 'the route')), asked);
  }

  group("a TMDB series' page asks for its first season with its title", () {
    test('in an English app two requests, and one row', () async {
      final (page, asked) = await open(_series);
      const both = ['tv/1001 en-US', 'tv/1001/season/1 en-US'];
      expect(await asked.row(2), both);
      asked.letAll();
      await _until(() => page.plan is PlayThis, 'the episodes');
      expect(asked.all, unorderedEquals(both));
      expect(page.shelf!.episodes, hasLength(3));
    });

    test('in another language four, and one row', () async {
      final (page, asked) = await open(_series, language: 'hi');
      const all = [
        'tv/1001 en-US',
        'tv/1001 hi-IN',
        'tv/1001/season/1 en-US',
        'tv/1001/season/1 hi-IN',
      ];
      expect(await asked.row(4), all);
      asked.letAll();
      await _until(() => page.plan is PlayThis, 'the episodes');
      expect(asked.all, unorderedEquals(all));
    });

    test('and shows the title while that is on its way', () async {
      final (page, asked) = await open(_series);
      await asked.row(2);
      asked.let('tv/1001 en-US');
      await _until(() => page.shelf != null, 'the title');
      expect(page.load, isA<TitleLoaded>());
      expect(page.shelf!.loading, isTrue);
      asked.letAll();
      await _until(() => !page.shelf!.loading, 'the season');
      expect(asked.all, hasLength(2));
    });

    test('a page that goes ends both', () async {
      final (page, asked) = await open(_series, language: 'hi');
      await asked.row(4);
      page.close();
      await pumpEventQueue();
      asked.letAll();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(tmdb.requests, isEmpty);
    });

    test('a title TMDB lacks ends the season too', () async {
      final (page, asked) = await open(_series);
      await asked.row(2);
      asked.let('tv/1001 en-US', fail: 404);
      await _until(() => page.load is TitleNotDescribed, 'the failure');
      asked.letAll();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(tmdb.requests, isEmpty);
    });
  });

  // It waited for a third row, its season's, before plan 4D.
  test("a linked anime's page shows after two rows, and asks for its own "
      'season then', () async {
    final (page, asked) = await open(const AniListTitle(1));
    expect(await asked.row(2), ['anilist', 'mappings']);
    asked.letAll();
    expect(await asked.row(1), ['tv/1001 en-US']);
    asked.letAll();
    await _until(() => page.shelf != null, 'the title');
    final title = (page.load as TitleLoaded).title;
    final season = title.facts!.opensAt ?? 1;
    expect(page.shelf!.season, season);
    expect(page.shelf!.loading, isTrue);
    expect(await asked.row(1), ['tv/1001/season/$season en-US']);
    asked.letAll();
    await _until(() => page.plan is PlayThis, 'the season');
    expect(asked.all, hasLength(4));
  });
}
