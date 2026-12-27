import 'dart:convert' show jsonDecode, utf8;

import 'package:dio/dio.dart';
import 'package:sky_net/sky_net.dart' show ServerAddress, SkyNetExtra;

import '../metadata/metadata_support.dart' show skipClearanceExtra;

/// What is at an address that somebody wants the sync and the parties to go over.
enum ServerCheck {
  /// A server for SkyStream that can be used.
  ready,

  /// Nothing answers, or only that it can't right now.
  unreachable,

  /// Something else.
  other,

  /// A server for SkyStream that isn't set up to the end, is switched off or has no
  /// sync, or is too old to say what it is. One without parties will do: a device
  /// leaves its sync for this server, and nothing for a party.
  unready,
}

/// Asks the server at [address] what it is (`server/README.md`, "What a server
/// says of itself"). It tells the server nothing of this person or their sync, goes
/// to that address alone, and leaves no word of it in the log.
Future<ServerCheck> checkServer(
  Dio dio,
  ServerAddress address, {
  Duration patience = const Duration(seconds: 15),
}) async {
  final token = CancelToken();
  try {
    final (:status, :body) = await _ask(dio, address, token).timeout(patience);
    final said = _read(body);
    if (said case {'now': int _, 'server': 'sync-and-party'}
        when status == 200) {
      return said['sync'] == true ? ServerCheck.ready : ServerCheck.unready;
    }
    // `now` and a word of its own: a server of ours, without this answer.
    if (said case {'now': int _, 'error': 'closed' || 'path'}) {
      return ServerCheck.unready;
    }
    return status == 429 || status >= 500
        ? ServerCheck.unreachable
        : ServerCheck.other;
  } on Object {
    token.cancel();
    return ServerCheck.unreachable;
  }
}

/// More than any answer of ours to this has. What is there may be anything, and
/// send for as long as it likes.
const int _most = 4096;

Future<({int status, List<int> body})> _ask(
  Dio dio,
  ServerAddress address,
  CancelToken token,
) async {
  final response = await dio.getUri<ResponseBody>(
    address.at('/v1/server'),
    cancelToken: token,
    options: Options(
      responseType: ResponseType.stream,
      followRedirects: false,
      validateStatus: (_) => true,
      extra: const {
        ...skipClearanceExtra,
        SkyNetExtra.noRetry: true,
        SkyNetExtra.noCoalesce: true,
      },
    ),
  );
  final body = <int>[];
  await for (final piece in response.data!.stream) {
    body.addAll(piece);
    if (body.length > _most) break;
  }
  return (status: response.statusCode ?? 0, body: body);
}

/// The answer's words, or null where it is none of ours.
Map<String, Object?>? _read(List<int> body) {
  if (body.length > _most) return null;
  try {
    return switch (jsonDecode(utf8.decode(body))) {
      final Map<String, Object?> said => said,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}
