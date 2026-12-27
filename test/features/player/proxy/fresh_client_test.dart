// A client whose kept connections are never older than a minute by the time of
// day: a computer that slept has let go of them, and nobody says so.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/fresh_client.dart';

import 'raw_origin.dart';

void main() {
  late RawOrigin origin;
  late FreshClient client;
  late DateTime now;
  var made = 0;

  setUp(() async {
    made = 0;
    now = DateTime(2026);
    origin = await RawOrigin.start(
      (request) =>
          request.answer(['HTTP/1.1 200 OK', 'Content-Length: 2'], 'ok'),
    );
    client = FreshClient(() {
      made++;
      return HttpClient();
    });
    addTearDown(() async {
      client.close();
      await origin.close();
    });
  });

  Future<void> ask() async {
    final request = await withClock(
      Clock(() => now),
      () => client.now,
    ).getUrl(Uri.parse(origin.url('/')));
    await (await request.close()).drain<void>();
  }

  test('requests within a minute share a connection', () async {
    await ask();
    now = now.add(const Duration(seconds: 59));
    await ask();
    now = now.add(const Duration(seconds: 59));
    await ask();
    expect((made, origin.connections), (1, 1));
  });

  test('after a minute without one the next has its own', () async {
    await ask();
    now = now.add(const Duration(minutes: 1));
    await ask();
    expect((made, origin.connections), (2, 2));
  });

  test('also when the clock was set back meanwhile', () async {
    await ask();
    now = now.subtract(const Duration(hours: 1));
    await ask();
    expect(made, 2);
  });

  test('what is still on its way goes on, and ends with the client', () async {
    final slow = await RawOrigin.start((request) {
      request.send('HTTP/1.1 200 OK\r\nContent-Length: 100000\r\n\r\n');
      return request.drip('x');
    });
    addTearDown(slow.close);
    final former = await withClock(
      Clock(() => now),
      () => client.now,
    ).getUrl(Uri.parse(slow.url('/')));
    final body = await former.close();
    var came = 0;
    Object? broke;
    body.listen(
      (bytes) => came += bytes.length,
      onError: (Object e) => broke = e,
    );
    now = now.add(const Duration(hours: 1));
    await ask();
    final before = came;
    while (came == before) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(broke, isNull);
    client.close();
    while (broke == null) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(broke, isA<HttpException>());
  });
}
