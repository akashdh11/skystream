import 'dart:convert' show jsonEncode;

import 'package:dio/dio.dart';
import 'package:meta/meta.dart';
import 'package:sky_net/sky_net.dart' show SkyNetExtra;

import '../metadata/metadata_support.dart' show skipClearanceExtra;
import 'sync_space.dart';

/// The most letters of one bundle, and of one part of a copy, and the most parts
/// (`server/src/sync.js`).
const int kSyncMostAdd = 48000;
const int kSyncMostPart = 250000;
const int kSyncMostParts = 3;

/// Why the server refused.
enum SyncRefusal {
  /// No such space, or not any more.
  gone,

  /// The code isn't there, or not any more.
  unknown,

  /// Somebody has that id already.
  taken,

  /// The log is full: a copy of everything has to take its place first. Or a
  /// first copy came too late, and what is there has to be known to it.
  pack,

  /// Used up, until the time that comes with it.
  limit,

  /// The space has only this device, and takes no copy of that size yet.
  alone,

  /// The server has no room for a new space.
  full,

  /// Switched off, or something this app doesn't know.
  closed,
}

/// What came of asking the server.
@immutable
sealed class SyncAnswer {
  const SyncAnswer();
}

/// A bundle of another device.
typedef SyncNews = ({int n, DateTime at, String body});

/// It has done as asked, and tells what is new.
final class SyncTold extends SyncAnswer {
  const SyncTold({
    required this.now,
    required this.n,
    this.news = const [],
    this.copy,
    this.isAlone = false,
    this.shallPack = false,
    this.isKept = false,
  });

  final DateTime now;

  /// The number of the last bundle.
  final int n;
  final List<SyncNews> news;

  /// Everything up to its number, for a device that knows less.
  final ({int upto, String body})? copy;

  final bool isAlone;

  /// Whether the log is getting long.
  final bool shallPack;

  /// Whether the copy that was sent stands there now. Else one as new did.
  final bool isKept;
}

/// It has refused.
final class SyncRefused extends SyncAnswer {
  const SyncRefused(this.why, {this.retry, this.told});

  final SyncRefusal why;

  /// How long until it is worth asking again, where it says so.
  final Duration? retry;

  /// What is new all the same.
  final SyncTold? told;
}

/// Nothing of the server came: no network, a day that is used up for everybody,
/// or an answer of somebody else's.
final class SyncUnreachable extends SyncAnswer {
  const SyncUnreachable();
}

/// The server, as the rounds know it.
abstract interface class SyncClient {
  /// Asks for what came after bundle [after]. [make] makes the space; [add] is a
  /// bundle to hang on, and [copy] everything, as known at its number.
  Future<SyncAnswer> ask(
    SyncSpace space, {
    required int after,
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  });

  /// Leaves [body] for whoever has the code of [id]. Null when it is done.
  Future<SyncAnswer?> leave(SyncSpace space, String id, String body);

  /// Takes what was left under [id]: once. The body, or why there is none.
  Future<(String?, SyncAnswer?)> take(String id);

  /// Deletes the space with all that is in it. Null when it is gone.
  Future<SyncAnswer?> forget(SyncSpace space);

  /// Gives up what is being asked.
  void giveUp();
}

/// The server over HTTPS. It says nothing in the log but a kind and a status.
final class HttpSyncClient implements SyncClient {
  HttpSyncClient(this._dio, this._server);

  final Dio _dio;

  /// The address of a path on the server.
  final Uri Function(String path) _server;

  static const Duration _patience = Duration(seconds: 25);
  CancelToken _token = CancelToken();

  @override
  void giveUp() {
    _token.cancel();
    _token = CancelToken();
  }

  @override
  Future<SyncAnswer> ask(
    SyncSpace space, {
    required int after,
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  }) async {
    // Put together here, and not by an encoder that looks at each letter: a copy
    // has up to 750,000 of them, all of which stand for themselves, and this
    // isn't an isolate of its own.
    final parts = [
      if (copy != null)
        for (var i = 0; i < copy.body.length; i += kSyncMostPart)
          '"${copy.body.substring(i, (i + kSyncMostPart).clamp(0, copy.body.length))}"',
    ];
    return _told(
      await _send(
        '/v1/sync/${space.id}',
        space: space,
        [
          '{"after":$after',
          if (make) ',"make":true',
          if (add != null) ',"add":"$add"',
          if (copy != null)
            ',"full":{"upto":${copy.upto},"parts":[${parts.join(',')}]}',
          '}',
        ].join(),
      ),
    );
  }

  @override
  Future<SyncAnswer?> leave(SyncSpace space, String id, String body) async {
    final answer = await _send(
      '/v1/pair/$id',
      space: space,
      jsonEncode({'space': space.id, 'body': body}),
    );
    return answer?.status == 200 ? null : _refused(answer);
  }

  @override
  Future<(String?, SyncAnswer?)> take(String id) async {
    final answer = await _send('/v1/pair/$id/take', '{}');
    if (answer case (status: 200, json: {'body': final String body})) {
      return (body, null);
    }
    return (null, _refused(answer));
  }

  @override
  Future<SyncAnswer?> forget(SyncSpace space) async {
    final answer = await _send(
      '/v1/sync/${space.id}',
      space: space,
      null,
      method: 'DELETE',
    );
    return answer?.status == 200 ? null : _refused(answer);
  }

  /// Sends it once. Null when no answer of ours came: each of those has the
  /// server's time.
  Future<({int status, Map<String, Object?> json})?> _send(
    String path,
    String? body, {
    SyncSpace? space,
    String method = 'POST',
  }) async {
    try {
      final response = await _dio
          .requestUri<Object?>(
            _server(path),
            data: body,
            cancelToken: _token,
            options: Options(
              method: method,
              headers: {
                if (space != null) 'authorization': 'Bearer ${space.token}',
              },
              contentType: Headers.jsonContentType,
              responseType: ResponseType.json,
              followRedirects: false,
              validateStatus: (_) => true,
              sendTimeout: _patience,
              receiveTimeout: _patience,
              extra: const {
                ...skipClearanceExtra,
                SkyNetExtra.noRetry: true,
                SkyNetExtra.noCoalesce: true,
              },
            ),
          )
          .timeout(_patience * 2);
      final (status, json) = (response.statusCode, response.data);
      if (status == null || json is! Map<String, Object?>) return null;
      return json['now'] is int ? (status: status, json: json) : null;
    } on Object {
      // An error of dio's holds the request with its token: nothing of it goes
      // any further.
      return null;
    }
  }

  static SyncAnswer _told(({int status, Map<String, Object?> json})? answer) {
    if (answer == null) return const SyncUnreachable();
    final told = _tellingOf(answer.json);
    if (answer.status != 200) return _refused(answer, told: told);
    return told ?? const SyncUnreachable();
  }

  static SyncTold? _tellingOf(Map<String, Object?> json) {
    final (now, n, news, full) = (
      json['now'],
      json['n'],
      json['new'],
      json['full'],
    );
    if (now is! int || n is! int || news is! List<Object?>) return null;
    return SyncTold(
      now: DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
      n: n,
      news: [
        for (final one in news)
          if (one case {
            'n': final int n,
            'at': final int at,
            'body': final String body,
          })
            (
              n: n,
              at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
              body: body,
            ),
      ],
      copy: switch (full) {
        {'upto': final int upto, 'parts': final List<Object?> parts} => (
          upto: upto,
          body: parts.whereType<String>().join(),
        ),
        _ => null,
      },
      isAlone: json['alone'] == true,
      shallPack: json['pack'] == true,
      isKept: json['kept'] == true,
    );
  }

  static SyncAnswer _refused(
    ({int status, Map<String, Object?> json})? answer, {
    SyncTold? told,
  }) {
    if (answer == null) return const SyncUnreachable();
    return SyncRefused(
      switch (answer.json['error']) {
            final String word => SyncRefusal.values.asNameMap()[word],
            _ => null,
          } ??
          SyncRefusal.closed,
      retry: switch (answer.json['retry']) {
        final int seconds => Duration(seconds: seconds),
        _ => null,
      },
      told: told,
    );
  }
}
