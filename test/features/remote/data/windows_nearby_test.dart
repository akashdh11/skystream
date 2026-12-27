import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/data/announcing_nearby.dart';
import 'package:skystream/features/remote/data/windows_nearby.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

/// Writes down what Windows is asked.
final class _Services implements WindowsServices {
  final List<String> asked = [];

  /// What the next announcement waits for.
  Future<void>? isBusy;
  bool refuses = false;

  @override
  Future<TakeBack> register({
    required String instance,
    required String host,
    required int port,
    required Map<String, String> text,
  }) async {
    asked.add('$instance at $host:$port $text');
    await isBusy;
    if (refuses) throw const WindowsServicesFailed(5);
    return () async => asked.add('no more $instance');
  }
}

void main() {
  late _Services services;
  late int opened;
  late WindowsNearby nearby;

  setUp(() {
    services = _Services();
    opened = 0;
    nearby = WindowsNearby(
      host: 'PC',
      open: () {
        opened++;
        return services;
      },
    );
  });

  Future<void> announce(String name) =>
      nearby.announce(name: name, id: 'ab', port: 4711);

  const type = '_skystream-rc._tcp.local';
  String said(String name) => '$name.$type at PC.local:4711 {id: ab}';

  test('says its name, its port and its id, and takes it back once', () async {
    await announce('Living room');
    expect(services.asked, [said('Living room')]);
    await nearby.withdraw();
    await nearby.withdraw();
    expect(services.asked.skip(1), ['no more Living room.$type']);
  });

  test('a dot does not end the name', () async {
    await announce(r'TV 2.0 a\b');
    expect(services.asked, [said(r'TV 2\.0 a\\b')]);
  });

  test('a second announcement takes the place of the first', () async {
    await announce('One');
    await announce('Two');
    expect(services.asked, [said('One'), 'no more One.$type', said('Two')]);
  });

  test('one that is taken back before Windows has it is gone too', () async {
    final busy = Completer<void>();
    services.isBusy = busy.future;
    final announced = announce('One');
    final gone = nearby.withdraw();
    await pumpEventQueue();
    expect(services.asked, [said('One')]);
    busy.complete();
    await (announced, gone).wait;
    expect(services.asked, [said('One'), 'no more One.$type']);
  });

  test('says so where Windows refuses, and can be asked again', () async {
    services.refuses = true;
    await expectLater(announce('One'), throwsA(NearbyFault.unavailable));
    await nearby.withdraw();
    services.refuses = false;
    await announce('One');
    expect(services.asked, [said('One'), said('One')]);
  });

  test('says so where there is no such call', () async {
    final old = WindowsNearby(
      host: 'PC',
      open: () => throw ArgumentError('Failed to lookup symbol'),
    );
    await expectLater(
      old.announce(name: 'One', id: 'ab', port: 4711),
      throwsA(NearbyFault.unavailable),
    );
  });

  test(
    'opens nothing before the first announcement, and finds nobody',
    () async {
      await nearby.withdraw();
      expect(await nearby.find().toList(), [isEmpty]);
      expect(opened, 0);
      await announce('One');
      expect(opened, 1);
    },
  );

  test('a name has 63 bytes at most, and no half signs', () {
    expect(serviceNameOf('  A\nB\u0007 '), 'A B');
    expect(serviceNameOf('é' * 40), 'é' * 31);
    expect(utf8.encode(serviceNameOf('बैठक ' * 20)).length, lessThan(64));
    expect(serviceNameOf('😀' * 20), '😀' * 15);
    expect(serviceNameOf(' \n'), 'SkyStream');
  });
}
