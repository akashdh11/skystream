// Stremio's runtime provider (plan 2G-7): a keep-alive runtime over the app's
// scheduler and HTTP, built with the device's RAM class and built again (the
// old one closed) when the class changes, and closed from the start on a
// launch that leaves extensions out, which sends no request.
//
// The app's client is a Dio whose adapter answers every request 404 and
// counts it, so a request that went out is seen.
@Timeout(Duration(seconds: 30))
library;

import 'package:dio/dio.dart'
    show Dio, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/stremio_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

DeviceFacts _facts({required int totalRamMb, bool lowRam = false}) =>
    DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: lowRam,
      is32BitUserland: false,
      totalRamMb: totalRamMb,
    );

final _low = _facts(totalRamMb: 1024, lowRam: true);
final _high = _facts(totalRamMb: 8192);

/// Answers 404 to everything, and counts what it was asked.
final class _CountingAdapter implements HttpClientAdapter {
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}

/// [facts] as start-up gives them: a late value replaces the first.
Override _followed(ValueNotifier<DeviceFacts> facts) =>
    deviceFactsProvider.overrideWith((ref) {
      void adopt() => ref.invalidateSelf();
      facts.addListener(adopt);
      ref.onDispose(() => facts.removeListener(adopt));
      return facts.value;
    });

ProviderContainer _container(
  _CountingAdapter adapter, {
  ValueNotifier<DeviceFacts>? facts,
  SafeStartDecision decision = SafeStartDecision.normal,
}) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final container = ProviderContainer(
    overrides: [
      _followed(facts ?? ValueNotifier(_high)),
      safeStartDecisionProvider.overrideWithValue(decision),
      skyDioProvider.overrideWith((ref) {
        final dio = Dio()..httpClientAdapter = adapter;
        ref.onDispose(dio.close);
        return dio;
      }),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<Object> _failureOf(Future<Object?> work) async {
  try {
    await work;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('is one keep-alive runtime that asks over the app\'s client', () async {
    final adapter = _CountingAdapter();
    final container = _container(adapter);
    final runtime = container.read(stremioRuntimeProvider);
    expect(identical(container.read(stremioRuntimeProvider), runtime), isTrue);
    expect(
      await _failureOf(
        runtime.fetchManifest('addon.invalid', scope: CallScope()),
      ),
      isA<ExtensionFailed>(),
      reason: 'a 404 is no manifest',
    );
    expect(adapter.requests, 1);
  });

  test('is built again on a new RAM class, the old '
      'one closed', () async {
    final facts = ValueNotifier(_low);
    final adapter = _CountingAdapter();
    final container = _container(adapter, facts: facts);
    final first = container.read(stremioRuntimeProvider);
    facts.value = _high;
    final second = container.read(stremioRuntimeProvider);
    expect(identical(first, second), isFalse);
    expect(
      await _failureOf(
        first.fetchManifest('addon.invalid', scope: CallScope()),
      ),
      isA<ExtensionCancelled>(),
    );
    expect(adapter.requests, 0, reason: 'the closed one asks nothing');
    expect(
      await _failureOf(
        second.fetchManifest('addon.invalid', scope: CallScope()),
      ),
      isA<ExtensionFailed>(),
    );
    expect(adapter.requests, 1);
  });

  test('an unchanged class keeps the runtime', () async {
    final facts = ValueNotifier(_high);
    final container = _container(_CountingAdapter(), facts: facts);
    final first = container.read(stremioRuntimeProvider);
    facts.value = _facts(totalRamMb: 16384);
    expect(identical(container.read(stremioRuntimeProvider), first), isTrue);
  });

  test('is closed when the container is disposed', () async {
    final adapter = _CountingAdapter();
    final container = _container(adapter);
    final runtime = container.read(stremioRuntimeProvider);
    container.dispose();
    expect(
      await _failureOf(
        runtime.fetchManifest('addon.invalid', scope: CallScope()),
      ),
      isA<ExtensionCancelled>(),
    );
    expect(adapter.requests, 0);
  });

  test('a launch that leaves extensions out ends every call cancelled and '
      'sends no request', () async {
    final adapter = _CountingAdapter();
    final container = _container(
      adapter,
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 2),
    );
    final runtime = container.read(stremioRuntimeProvider);
    final scope = CallScope();
    expect(
      await _failureOf(runtime.fetchManifest('addon.invalid', scope: scope)),
      isA<ExtensionCancelled>(),
    );
    expect(
      await _failureOf(runtime.meta('movie', 'tt0111161', scope: scope)),
      isA<ExtensionCancelled>(),
    );
    expect(
      await _failureOf(
        runtime.subtitles(
          StremioBuiltIns.openSubtitles,
          'movie',
          'tt0111161',
          scope: scope,
        ),
      ),
      isA<ExtensionCancelled>(),
    );
    expect(adapter.requests, 0);
  });
}
