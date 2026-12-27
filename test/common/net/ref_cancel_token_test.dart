import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/net/ref_cancel_token.dart';

/// `.test` is reserved (RFC 6761): nothing here names a real site.
const _slow = 'http://cancel.test/slow';

/// A request waits no longer than this for anything these tests start, so a
/// request that is never cancelled fails the test instead of hanging it.
const _limit = Duration(seconds: 10);

/// Whether [e] is the error of a cancelled request.
Matcher get _isCancelled =>
    isA<DioException>().having((e) => e.type, 'type', DioExceptionType.cancel);

/// A cancel reason that counts how often it is turned into text.
///
/// dio turns the first reason into text only to warn that a token was
/// cancelled a second time, with another reason (`CancelToken.cancel`).
class _CountedReason {
  int texts = 0;

  @override
  String toString() {
    texts++;
    return 'superseded';
  }
}

void main() {
  late ScriptedAdapter adapter;
  late Dio dio;

  setUp(() {
    adapter = ScriptedAdapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  /// Queues a request that the adapter holds until it is cancelled, which is
  /// the only way out these tests give it.
  void holdNext() => adapter.enqueue(ScriptedAnswer.hold(Completer()));

  /// A container for the test, disposed when the test ends.
  ProviderContainer container() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  /// A provider that makes one slow request with a token of its own, and gives
  /// what it answers.
  final slowRequest = FutureProvider.autoDispose<Object?>((ref) async {
    final response = await dio.get<dynamic>(
      _slow,
      cancelToken: ref.cancelToken(),
    );
    return response.data;
  });

  test('disposing a provider cancels its request', () async {
    holdNext();
    final c = ProviderContainer();
    final sub = c.listen(slowRequest, (_, _) {});
    final pending = c.read(slowRequest.future);
    await pumpEventQueue();
    expect(adapter.calls, hasLength(1), reason: 'the request is in flight');
    expect(adapter.cancels, 0);

    sub.close();
    c.dispose();

    await expectLater(pending.timeout(_limit), throwsA(_isCancelled));
    expect(adapter.cancels, 1);
  });

  test('a provider nobody listens to any more cancels its request', () async {
    // The container lives on: it is the provider that goes, as when a screen
    // is left.
    holdNext();
    final c = container();
    final sub = c.listen(slowRequest, (_, _) {});
    await pumpEventQueue();
    expect(adapter.calls, hasLength(1), reason: 'the request is in flight');
    expect(adapter.calls.single.cancelToken?.isCancelled, isFalse);

    sub.close();
    await pumpEventQueue();

    expect(adapter.cancels, 1);
    expect(adapter.calls.single.cancelToken?.isCancelled, isTrue);
    expect(c.read(slowRequest.exists), isFalse, reason: 'the provider is gone');
  });

  test('a rebuild cancels the previous request', () async {
    var builds = 0;
    final dependency = Provider<int>((ref) => ++builds);
    final search = FutureProvider<Object?>((ref) async {
      final n = ref.watch(dependency);
      final response = await dio.get<dynamic>(
        'http://cancel.test/search/$n',
        cancelToken: ref.cancelToken(),
      );
      return response.data;
    });
    holdNext();
    adapter.enqueue(ScriptedAnswer.json({'answer': 2}));
    final c = container();
    c.listen(search, (_, _) {});
    await pumpEventQueue();
    expect(adapter.calls.map((call) => call.uri.path), ['/search/1']);
    expect(adapter.cancels, 0);

    c.invalidate(dependency);
    await pumpEventQueue();

    expect(adapter.cancels, 1, reason: 'the first request was cancelled');
    expect(adapter.calls.map((call) => call.uri.path), [
      '/search/1',
      '/search/2',
    ]);
    expect(adapter.calls.first.cancelToken?.isCancelled, isTrue);
    expect(adapter.calls.last.cancelToken?.isCancelled, isFalse);
    expect(await c.read(search.future).timeout(_limit), {'answer': 2});
  });

  test('each call gives a new token, cancelled with the provider and not '
      'before', () {
    final tokens = <CancelToken>[];
    final provider = Provider<int>((ref) {
      tokens
        ..add(ref.cancelToken())
        ..add(ref.cancelToken());
      return 0;
    });
    final c = ProviderContainer();
    c.read(provider);

    expect(tokens[0], isNot(same(tokens[1])));
    expect(tokens.map((t) => t.isCancelled), [false, false]);

    c.dispose();

    expect(tokens.map((t) => t.isCancelled), [true, true]);
  });

  test('a token its owner cancelled first is left as it is when the provider '
      'goes', () {
    // Disposing runs the cancel again. Dio ignores a second cancel; if it ever
    // threw, the error would reach the zone as an uncaught one, and fail this
    // test.
    late CancelToken token;
    final provider = Provider<int>((ref) {
      token = ref.cancelToken()..cancel('superseded');
      return 0;
    });
    final c = ProviderContainer();
    c.read(provider);

    c.dispose();

    expect(token.cancelError?.error, 'superseded');
  });

  test('a token its owner cancelled first is not cancelled again when the '
      'provider goes', () {
    // A second cancel, with no reason, has dio log a warning in debug builds
    // that names the first reason, and so turns it into text.
    final reason = _CountedReason();
    late CancelToken token;
    final provider = Provider<int>((ref) {
      token = ref.cancelToken()..cancel(reason);
      return 0;
    });
    final c = ProviderContainer();
    c.read(provider);

    c.dispose();

    expect(token.cancelError?.error, same(reason));
    expect(reason.texts, 0, reason: 'the token was cancelled a second time');
  });
}
