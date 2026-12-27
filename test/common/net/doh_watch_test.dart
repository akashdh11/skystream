/// What a page hears of a DNS over HTTPS service that doesn't answer, and when
/// the service is asked again meanwhile (plan 6B, Ruling 6B-R12).
library;

import 'dart:convert' show utf8;
import 'dart:io' show InternetAddress, SocketException;
import 'dart:typed_data' show Uint8List;

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings, DohStatus;
import 'package:skystream/common/net/doh_watch.dart';
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider;

/// A service that knows every name, or can't be reached.
class _Service implements HttpClientAdapter {
  bool answers = false;

  /// How many requests came.
  int asked = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked++;
    if (!answers) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'nobody there',
      );
    }
    return ResponseBody.fromBytes(
      utf8.encode('{"Status":0,"Answer":[{"type":1,"data":"192.0.2.7"}]}'),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/dns-json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Service service;
  late DohResolver resolver;

  /// Whether the device has a network.
  late bool online;

  /// Runs [body] with a resolver whose service has just failed.
  void silent(
    void Function(FakeAsync time, ProviderContainer container) body,
  ) => fakeAsync((time) {
    online = true;
    service = _Service();
    resolver = DohResolver(
      transport: Dio()..httpClientAdapter = service,
      systemLookup: (_) async => online
          ? [InternetAddress('192.0.2.1')]
          : throw const SocketException('no network'),
    )..apply(const DohSettings(enabled: true));
    resolver.check();
    time.elapse(Duration.zero);
    expect(resolver.status, DohStatus.degraded);
    expect(service.asked, 1);
    final container = ProviderContainer(
      overrides: [dohResolverProvider.overrideWithValue(resolver)],
    );
    body(time, container);
    container.dispose();
    resolver.close();
    time.flushMicrotasks();
    expect(time.pendingTimers, isEmpty);
  });

  test('while it is watched, a silent service is asked at once and as each '
      'pause ends', () {
    silent((time, container) {
      final watch = container.listen(dohSilentProvider, (_, _) {});
      expect(watch.read(), isTrue);
      expect(service.asked, 1, reason: 'not while a page is built');
      time.elapse(Duration.zero);
      expect(service.asked, 2);

      // The pauses are 30 seconds, a minute, and so on.
      time.elapse(const Duration(seconds: 29));
      expect(service.asked, 2);
      time.elapse(const Duration(seconds: 2));
      expect(service.asked, 3);
      time.elapse(const Duration(seconds: 58));
      expect(service.asked, 3);
      time.elapse(const Duration(seconds: 3));
      expect(service.asked, 4);
      expect(watch.read(), isTrue);
    });
  });

  test('a service that is back is said to be, and left alone', () {
    silent((time, container) {
      final told = <bool>[];
      container.listen(dohSilentProvider, (_, silent) => told.add(silent));
      time.elapse(Duration.zero);
      service.answers = true;
      time.elapse(const Duration(seconds: 31));
      expect(told, [false]);
      expect(resolver.status, DohStatus.active);
      final asked = service.asked;
      time.elapse(const Duration(minutes: 30));
      expect(service.asked, asked);
    });
  });

  test('nobody asks once the page has closed', () {
    silent((time, container) {
      final watch = container.listen(dohSilentProvider, (_, _) {});
      time.elapse(Duration.zero);
      watch.close();
      time.elapse(const Duration(minutes: 30));
      expect(service.asked, 2);
    });
  });

  test('without a network it blames nobody, and goes on asking now and '
      'then', () {
    silent((time, container) {
      final watch = container.listen(dohSilentProvider, (_, _) {});
      online = false;
      time.elapse(const Duration(seconds: 31));
      expect(service.asked, 3);
      expect(watch.read(), isFalse);
      // The pause is over, and nobody can say that the service is at fault.
      time.elapse(const Duration(seconds: 28));
      expect(service.asked, 3);
      time.elapse(const Duration(seconds: 3));
      expect(service.asked, 4);

      online = true;
      time.elapse(const Duration(seconds: 31));
      expect(watch.read(), isTrue);
    });
  });

  test("the app's own lookups that failed without a network blame nobody "
      'either', () {
    silent((time, container) {
      online = false;
      resolver.startOver();
      for (var i = 0; i < DohResolver.kFailureThreshold; i++) {
        resolver.resolve('h$i.example.test');
        time.flushMicrotasks();
      }
      time.elapse(Duration.zero);
      expect(resolver.status, DohStatus.degraded);

      final told = <bool>[];
      final watch = container.listen(
        dohSilentProvider,
        (_, silent) => told.add(silent),
      );
      expect(watch.read(), isFalse);
      time.elapse(const Duration(minutes: 10));
      expect(told, isEmpty);

      // The network is back, and the service is still silent.
      online = true;
      time.elapse(const Duration(minutes: 5));
      expect(told, [true]);
    });
  });

  test('switched off, nothing is silent and nothing is asked', () {
    silent((time, container) {
      final watch = container.listen(dohSilentProvider, (_, _) {});
      time.elapse(Duration.zero);
      resolver.apply(const DohSettings());
      time.elapse(const Duration(minutes: 30));
      expect(watch.read(), isFalse);
      expect(service.asked, 2);
    });
  });
}
