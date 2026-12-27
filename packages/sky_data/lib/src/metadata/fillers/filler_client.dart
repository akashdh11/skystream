import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data' show Uint8List;

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart';
import 'package:meta/meta.dart';
import 'package:sky_net/sky_net.dart'
    show CachedResponse, HttpCacheStore, SkyNetExtra;

import '../metadata_support.dart';
import 'filler_list.dart';

/// Where [FillerClient] asks. A test gives a stand-in's.
@immutable
final class FillerEndpoints {
  const FillerEndpoints({
    this.jikan = 'https://api.jikan.moe/v4',
    this.fillerList = 'https://www.animefillerlist.com',
  });

  /// Jikan, which reads MyAnimeList.
  final String jikan;

  /// animefillerlist.com.
  final String fillerList;
}

/// Which episodes of an anime are filler or a recap, by the two lists there are on
/// the web (batch 2, part D).
///
/// **Neither is sure to answer:** Jikan was silent for minutes on the day this was
/// written. So each request has [limit] to answer in, is sent once, and nothing
/// waits for it. An answer is kept for [keptFor], one of a show that still runs for
/// [keptWhileItRuns], and that there was none for [keptWithout], but for a device
/// that wasn't online. Where an older answer is there it goes on serving instead.
///
/// What is kept is the list alone, a few KB, in the store of the app's web answers,
/// which "Clear cache" empties. The client itself keeps nothing.
///
/// A failure is told to the log by its kind alone, as the other metadata clients
/// tell theirs, and is null to the caller: the app looks as it does without.
class FillerClient {
  /// It asks with what [dio] gives and keeps in what [store] gives, each read at
  /// each call. [store] may give null: then nothing is kept.
  FillerClient({
    required this._dio,
    required this._store,
    this.endpoints = const FillerEndpoints(),
    this._log,
  });

  final Dio Function() _dio;
  final HttpCacheStore? Function() _store;
  final FillerEndpoints endpoints;
  final MetadataLog? _log;

  static const Duration limit = Duration(seconds: 6);
  static const Duration keptFor = Duration(days: 30);
  static const Duration keptWhileItRuns = Duration(days: 7);
  static const Duration keptWithout = Duration(days: 1);

  /// Between two of Jikan's pages: it answers three requests a second at most.
  static const Duration _between = Duration(milliseconds: 450);

  /// The most pages of a hundred that are asked for: no anime has more episodes.
  static const int _mostPages = 30;

  /// The most bytes of an answer that are taken.
  static const int _mostBytes = 4 * 1024 * 1024;

  /// What MyAnimeList says of its anime [malId], or null when it says nothing.
  Future<FillerList?> ofMyAnimeList(int malId, {CancelToken? cancelToken}) =>
      _keptOr('mal:$malId', 'jikan', cancelToken, (token) async {
        final episodes = <int, ({EpisodeKind? kind, int? airDay})>{};
        for (var page = 1; ; page++) {
          final bytes = await _get(
            '${endpoints.jikan}/anime/$malId/episodes?page=$page',
            token,
          );
          final read = readJikanEpisodes(json.decode(utf8.decode(bytes)));
          episodes.addAll(read.episodes);
          if (!read.hasMore) break;
          if (page == _mostPages) {
            throw const FormatException('There are more pages than any has.');
          }
          await Future<void>.delayed(_between);
        }
        if (!episodes.containsKey(episodes.length)) {
          throw const FormatException('The episodes are not numbered through.');
        }
        return FillerList(
          count: episodes.length,
          kinds: {
            for (final MapEntry(:key, value: (:kind, airDay: _))
                in episodes.entries)
              key: ?kind,
          },
          airDays: {
            for (final MapEntry(:key, value: (kind: _, :airDay))
                in episodes.entries)
              key: ?airDay,
          },
        );
      });

  /// What animefillerlist.com says of the show it has under [slug], the words of its
  /// name with a hyphen between each two, or null when it has none there. Whether that
  /// is the show one means is the caller's to find out.
  Future<FillerList?> ofShow(String slug, {CancelToken? cancelToken}) =>
      _keptOr('show:$slug', 'fillerlist', cancelToken, (token) async {
        final bytes = await _get(
          '${endpoints.fillerList}/shows/${Uri.encodeComponent(slug)}',
          token,
        );
        return _readPage(bytes);
      });

  /// Off the UI's thread: a long show's page is 200 KB. It takes along what stands
  /// round it, which has to be nothing but [bytes].
  static Future<FillerList> _readPage(Uint8List bytes) => Isolate.run(
    () => readFillerPage(utf8.decode(bytes, allowMalformed: true)),
  );

  Future<FillerList?> _keptOr(
    String name,
    String source,
    CancelToken? caller,
    Future<FillerList> Function(CancelToken token) ask,
  ) async {
    final store = _store();
    final key = 'fillers:$name';
    final kept = await _quietly(() async => store?.read(key));
    final old = await _quietly(
      () async =>
          kept == null || kept.body.isEmpty ? null : FillerList.read(kept.body),
    );
    if (kept != null && kept.isFresh(clock.now())) return old;
    if (caller?.isCancelled ?? false) return old;

    Future<void> keep(List<int> body, Duration time) => _quietly(() async {
      final now = clock.now();
      await store?.write(
        key,
        CachedResponse(
          statusCode: 200,
          headers: const {},
          body: Uint8List.fromList(body),
          storedAt: now,
          expiresAt: now.add(time),
        ),
      );
    });

    final own = CancelToken();
    final unlink = linkCancel(caller, own);
    try {
      final list = await ask(own);
      await keep(
        list.toBytes(),
        list.runsAt(clock.now()) ? keptWhileItRuns : keptFor,
      );
      return list;
    } on Object catch (error) {
      final outcome = error is TimeoutException
          ? const MetadataOutcome(MetadataOutcomeKind.offline)
          : metadataOutcomeOf(error);
      final isOurs =
          outcome.kind == MetadataOutcomeKind.cancelled ||
          error is DioException &&
              error.type == DioExceptionType.connectionError;
      logFailure(_log, source, 'episodes', outcome);
      if (!isOurs) await keep(old?.toBytes() ?? const [], keptWithout);
      return old;
    } finally {
      unlink();
    }
  }

  Future<Uint8List> _get(String address, CancelToken token) async {
    final request = CancelToken();
    final unlink = linkCancel(token, request);
    var isTooLong = false;
    try {
      final answer = await _dio()
          .get<List<int>>(
            address,
            cancelToken: request,
            onReceiveProgress: (got, _) {
              if (got <= _mostBytes) return;
              isTooLong = true;
              request.cancel();
            },
            options: Options(
              responseType: ResponseType.bytes,
              extra: {...skipClearanceExtra, SkyNetExtra.noRetry: true},
            ),
          )
          .timeout(limit);
      return switch (answer.data) {
        final Uint8List bytes => bytes,
        final bytes => Uint8List.fromList(bytes ?? const []),
      };
    } on TimeoutException {
      request.cancel();
      rethrow;
    } on DioException {
      if (isTooLong) throw const FormatException('The answer is too long.');
      rethrow;
    } finally {
      unlink();
    }
  }

  /// What [work] gives, or null where the store fails: it is there to spare
  /// requests, and nothing hangs on it.
  static Future<T?> _quietly<T>(Future<T?> Function() work) async {
    try {
      return await work();
    } on Object {
      return null;
    }
  }
}
