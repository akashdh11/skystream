// Trakt and Simkl for a sign-in by a code, in the network's place (plan 6E, task
// 6E-7): they give a code, and say to each question whether somebody has allowed
// it. The clients over them are the app's own.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:sky_data/sky_data.dart' show SimklClient, TraktClient;
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerSession;
import 'package:skystream/features/accounts/application/code_sign_in.dart';

/// What somebody types at the service: the first code, and the ones after it.
const String firstCode = 'STANDIN1';
const String secondCode = 'STANDIN2';

/// An answer: a status and a body, which is JSON unless it is a text.
typedef CodeReply = ({int status, Object body, Map<String, String> headers});

CodeReply reply(
  int status, [
  Object body = const <String, Object>{},
  Map<String, String> headers = const {},
]) => (status: status, body: body, headers: headers);

/// What [answer] sends.
String jsonOf(CodeReply answer) => switch (answer.body) {
  final String text => text,
  final body => jsonEncode(body),
};

/// A bot check, or a network's own page.
final CodeReply webPage = reply(200, '<html><body>Hello</body></html>');

/// No answer.
final CodeReply silence = reply(503);

/// [tracker]'s sign-in, which is Trakt's or Simkl's.
final class CodeService implements HttpClientAdapter {
  CodeService(this.tracker);

  final Tracker tracker;

  /// How long a code lives, in seconds.
  int lives = 600;

  /// Whether the service sends its page with the code filled in, as Simkl does.
  late bool fillsIn = tracker == Tracker.simkl;

  /// The answers to come, before the service's own: a code, and "not yet".
  final List<CodeReply> toCode = [];
  final List<CodeReply> toAnswer = [];

  /// When it was asked for a code, and when for an answer.
  final List<DateTime> codesAt = [];
  final List<DateTime> asksAt = [];

  int _codes = 0;
  Completer<void>? _held;

  /// Somebody says yes: the next question brings the sign-in.
  void allow() => toAnswer.add(allowed());

  /// The answer after somebody's yes.
  CodeReply allowed({String? scope}) => reply(200, {
    for (final name in ['access', 'refresh']) '${name}_token': 'a stand-in',
    'expires_in': 86400,
    'scope': ?scope,
  });

  /// No, too old, and the app isn't welcome, in the service's own way.
  CodeReply get declined => tracker == Tracker.trakt
      ? reply(418)
      : reply(400, {'error': 'access_denied'});
  CodeReply get expired => tracker == Tracker.trakt
      ? reply(410)
      : reply(400, {'error': 'invalid_grant'});
  CodeReply get wrongApp => tracker == Tracker.trakt
      ? reply(403)
      : reply(401, {'error': 'invalid_client'});
  CodeReply get notYet => tracker == Tracker.trakt
      ? reply(400)
      : reply(400, {'error': 'authorization_pending'});

  /// From now on an answer waits, until [letGo].
  void hold() => _held = Completer<void>();
  void letGo() {
    _held?.complete();
    _held = null;
  }

  /// What the answers wait for now, for a test that lets them go apart.
  Completer<void> get held => _held!;

  /// A sign-in over this service, with the app's own client.
  CodeSignIn signIn(TrackerSession session) {
    final dio = Dio()..httpClientAdapter = this;
    if (tracker == Tracker.trakt) {
      final client = TraktClient(
        dio: () => dio,
        clientId: () => 'app',
        clientSecret: () => 'stand-in',
      );
      return CodeSignIn(
        session: session,
        askForCode: (stop) => client.deviceCode(cancelToken: stop),
        askForAnswer: (code, interval) =>
            client.codeAnswer(code, interval: interval),
      );
    }
    final client = SimklClient(
      dio: () => dio,
      clientId: () => 'app',
      oldClientId: () => 'old app',
      appVersion: () async => '3.0.0',
    );
    return CodeSignIn(
      session: session,
      askForCode: (stop) => client.deviceCode(cancelToken: stop),
      askForAnswer: (code, interval) =>
          client.codeAnswer(code, interval: interval),
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    final isCode = path == '/oauth/device/code' || path == '/oauth2/device';
    (isCode ? codesAt : asksAt).add(clock.now());
    final waiting = isCode ? toCode : toAnswer;
    final answer = waiting.isNotEmpty
        ? waiting.removeAt(0)
        : isCode
        ? _code()
        : notYet;
    if (_held case final held?) await held.future;
    final body = answer.body;
    return ResponseBody.fromString(
      jsonOf(answer),
      answer.status,
      headers: {
        Headers.contentTypeHeader: [
          body is String ? 'text/html' : Headers.jsonContentType,
        ],
        for (final MapEntry(:key, :value) in answer.headers.entries)
          key: [value],
      },
    );
  }

  CodeReply _code() {
    final typed = ++_codes == 1 ? firstCode : secondCode;
    final isTrakt = tracker == Tracker.trakt;
    final page = isTrakt
        ? 'https://trakt.tv/activate'
        : 'https://simkl.com/pin';
    final named = isTrakt ? 'verification_url' : 'verification_uri';
    return reply(200, {
      'device_code': 'stand-in $typed',
      'user_code': typed,
      named: page,
      if (fillsIn) '${named}_complete': '$page?user_code=$typed',
      'expires_in': lives,
      'interval': 5,
    });
  }

  @override
  void close({bool force = false}) {}
}
