import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';
const other = 'https://other.example/another.mkv';
const list = 'https://other.example/next.m3u8';

/// The next film, which mpv opens beside the one that plays.
void main() {
  group('a slow mpv:', () => aheadTests(isQuick: false));
  group('a quick mpv:', () => aheadTests(isQuick: true));
}

void aheadTests({required bool isQuick}) {
  void withEngine(
    void Function(EngineUnderTest it) body, {
    void Function(FakeMpvClient fake)? setUp,
  }) => EngineUnderTest.run(body, isQuick: isQuick, setUp: setUp);

  RemoteSource sourceOf(
    String address, [
    Map<String, String> headers = const {},
  ]) {
    final uri = Uri.parse(address);
    return RemoteSource(
      uri: uri,
      mediaType: inferMediaType(uri: uri),
      headers: headers,
    );
  }

  const budget = BufferBudget(
    maxBytes: 512 << 20,
    minBuffer: Duration(seconds: 15),
    maxBuffer: Duration(seconds: 180),
    startBuffer: Duration(seconds: 1),
    afterRebuffer: Duration(seconds: 3),
    backBuffer: Duration(seconds: 30),
    diskCacheBytes: 0,
  );

  void getReady(
    EngineUnderTest it,
    String address, [
    Map<String, String> headers = const {},
  ]) => it.ask(
    (engine) => engine.preload(sourceOf(address, headers), budget: budget),
  );

  void open(
    EngineUnderTest it,
    String address, {
    Map<String, String> headers = const {},
    Duration? start = Duration.zero,
  }) => it.ask(
    (engine) =>
        engine.open(sourceOf(address, headers), start: start, budget: budget),
  );

  /// [film] plays, and mpv holds as much of it as it may.
  void playFull(EngineUnderTest it) =>
      it.play(film, facts: {'demuxer-cache-state': cacheOf(180, idle: true)});

  /// The arguments of each [command] that has names for them.
  List<Map<Object?, Object?>> argsOf(EngineUnderTest it, String command) => [
    for (final all in it.fake.commands)
      if (all case [final name, final Map<Object?, Object?> args]
          when name == command)
        args,
  ];

  /// The names of what mpv was told to open ahead, '' where it was to let go.
  List<Object?> ahead(EngineUnderTest it) => [
    for (final command in it.fake.commands)
      if (command case ['prefetch', {'name': final name}])
        name
      else if (command case ['prefetch', '', ''])
        '',
  ];

  /// What each film that mpv was told to play is to go on with.
  List<Object?> taken(EngineUnderTest it) => [
    for (final command in it.fake.commands)
      if (command case [
        'loadfile',
        {'options': final Map<Object?, Object?> all},
      ])
        all['open-ahead'],
  ];

  MpvLogMessage line(String prefix, String level, String text) =>
      MpvLogMessage(prefix: prefix, level: level, text: text);

  test('is read a little way, and the open of it goes on with that', () {
    withEngine((it) {
      playFull(it);
      final before = [...it.told];
      getReady(it, other, {'X-Next': '1'});
      final order = argsOf(it, 'prefetch').single;
      expect(order['url'], other);
      final options = order['options']! as Map<Object?, Object?>;
      expect(options['http-header-fields'], contains('X-Next: 1'));
      expect(options['cache-secs'], '10.000000');
      expect(options['demuxer-max-bytes'], '${32 << 20}');
      expect(options['demuxer-max-back-bytes'], '0');
      expect(it.told, before);

      open(it, other, headers: {'X-Next': '1'});
      expect(ahead(it), ['ahead1']);
      expect(taken(it), [null, 'ahead1']);
      final load = argsOf(it, 'loadfile').last;
      expect((load['options']! as Map)['cache-secs'], isNot('10.000000'));
    });
  });

  test('waits until the film that plays does not need the line', () {
    withEngine((it) {
      it.play(film);
      getReady(it, other);
      it.pass(const Duration(seconds: 5));
      expect(ahead(it), isEmpty);
      it.tell(
        (fake) => fake.change('demuxer-cache-state', cacheOf(180, idle: true)),
      );
      it.pass(const Duration(seconds: 1));
      expect(ahead(it), ['ahead1']);
    });
  });

  test('waits for all of a film that has the same server', () {
    // It may allow a viewer one connection, and a full buffer keeps that.
    const next = 'https://host.example/next.mkv';
    withEngine((it) {
      playFull(it);
      getReady(it, next);
      it.pass(const Duration(seconds: 5));
      expect(ahead(it), isEmpty);
      it.tell(
        (fake) => fake.change(
          'demuxer-cache-state',
          cacheOf(200, idle: true, eof: true),
        ),
      );
      it.pass(const Duration(seconds: 1));
      expect(ahead(it), ['ahead1']);
      open(it, next);
      expect(taken(it), [null, 'ahead1']);
    });
  });

  test('is not opened beside a manifest that is read again and again', () {
    // FFmpeg clears away behind each reading what all its readers share.
    for (final isRead in [true, false]) {
      withEngine((it) {
        it.play(
          'https://host.example/film.mpd',
          facts: {
            'file-format': 'dash',
            'seekable': !isRead,
            'demuxer-cache-state': cacheOf(180, idle: true),
          },
        );
        getReady(it, other);
        it.pass(const Duration(seconds: 5));
        expect(ahead(it), isRead ? isEmpty : ['ahead1']);
      });
    }
  });

  test('is forgotten while it waits, if something else is opened', () {
    withEngine((it) {
      it.play(film);
      getReady(it, other);
      open(it, list);
      it
        ..load({'demuxer-cache-state': cacheOf(180, idle: true)})
        ..show(0)
        ..pass(const Duration(seconds: 2));
      expect(ahead(it), isEmpty);
      expect(taken(it), [null, null]);
    });
  });

  test('is let go of by any other open, by a stop and by another one', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      // It is there already.
      getReady(it, other);
      expect(ahead(it), ['ahead1']);
      getReady(it, list);
      expect(ahead(it), ['ahead1', 'ahead2']);
      open(it, other);
      expect(ahead(it), ['ahead1', 'ahead2', '']);
      it
        ..load({'demuxer-cache-state': cacheOf(180, idle: true)})
        ..show(0);
      // On another server than what plays now.
      getReady(it, film);
      it.ask((engine) => engine.stop());
      expect(ahead(it), ['ahead1', 'ahead2', '', 'ahead3', '']);
      // Nothing plays that it could be beside.
      getReady(it, list);
      open(it, list);
      expect(ahead(it), hasLength(5));
      expect(taken(it), everyElement(isNull));
    });
  });

  test('is not taken by an open with other headers', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other, {'Referer': 'https://a.example/'});
      open(it, other, headers: {'Referer': 'https://b.example/'});
      expect(ahead(it), ['ahead1', '']);
      expect(taken(it), [null, null]);
    });
  });

  test('is taken by an open at another place, too', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      open(it, other, start: const Duration(minutes: 5));
      expect(taken(it), [null, 'ahead1']);
    });
  });

  test('stays while the film is only opened again', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      unawaited(it.engine.playback.reopen(const Duration(seconds: 9)));
      it.clock.settle();
      it
        ..load()
        ..show(9);
      expect(ahead(it), ['ahead1']);
      open(it, other);
      expect(taken(it), [null, null, 'ahead1']);
    });
  });

  test('waits on while the film is only opened again', () {
    withEngine((it) {
      it.play(film, facts: {'demuxer-cache-state': cacheOf(20)});
      getReady(it, other);
      expect(ahead(it), isEmpty);
      unawaited(it.engine.playback.reopen(const Duration(seconds: 9)));
      it.clock.settle();
      it
        ..load({'demuxer-cache-state': cacheOf(180, idle: true)})
        ..show(9)
        ..pass(const Duration(seconds: 1));
      expect(ahead(it), ['ahead1']);
    });
  });

  test('that waits is not opened beside another film', () {
    withEngine((it) {
      it.play(film, facts: {'demuxer-cache-state': cacheOf(20)});
      getReady(it, other);
      open(it, film, start: const Duration(minutes: 1));
      it
        ..load({'demuxer-cache-state': cacheOf(180, idle: true)})
        ..show(60)
        ..pass(const Duration(seconds: 1));
      expect(ahead(it), isEmpty);
    });
  });

  test('is let go of when mpv never comes to go on with it', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      open(it, other);
      expect(ahead(it), ['ahead1']);
      open(it, film);
      expect(taken(it), [null, 'ahead1', null]);
      expect(ahead(it), ['ahead1', '']);
      // And by a stop.
      it
        ..load({'demuxer-cache-state': cacheOf(180, idle: true)})
        ..show(0);
      getReady(it, other);
      open(it, other);
      it.ask((engine) => engine.stop());
      expect(ahead(it), ['ahead1', '', 'ahead2', '']);
    });
  });

  test('that plays is not let go of by the next open', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      open(it, other);
      it
        ..load()
        ..show(0);
      open(it, film);
      expect(ahead(it), ['ahead1']);
    });
  });

  test('that fails while it opens is no failure: mpv opens it anew', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      open(it, other);
      it
        ..start()
        ..told.clear()
        ..tell(
          (fake) => fake
            ..emit(line('ahead1/curl', 'error', 'HTTP error 403'))
            ..emit(line('ahead1/stream', 'error', 'Failed to open x')),
        )
        ..pass(const Duration(seconds: 1));
      expect(it.events, isEmpty);
      expect(it.state, PlaybackState.opening);
      it
        ..load()
        ..show(0);
      expect(it.state, PlaybackState.ready);
      expect(it.events, isEmpty);
    });
  });

  test('says nothing of the film that plays, whatever its server does', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      it.told.clear();
      it.tell(
        (fake) => fake
          ..emit(line('ahead1/curl', 'error', 'HTTP error 403'))
          ..emit(line('ahead1/stream', 'error', 'Failed to open x')),
      );
      it.pass(const Duration(seconds: 1));
      expect(it.events, isEmpty);
      expect(it.state, PlaybackState.ready);
      expect(ahead(it), ['ahead1']);
    });
  });

  test('once it plays its lines count, and no others', () {
    withEngine((it) {
      playFull(it);
      getReady(it, other);
      open(it, other);
      it
        ..load({'demuxer-cache-state': cacheOf(180, idle: true)})
        ..show(0);
      getReady(it, film);
      it.told.clear();
      final refusal = line(
        'ahead2/curl',
        'warn',
        'The server refuses everything (HTTP error 403), waiting for it',
      );
      it.tell((fake) => fake.emit(refusal));
      it.pass(const Duration(seconds: 1));
      expect(it.events, isEmpty);
      // A new connection alone is no trouble.
      const goesOn = 'Going on over a new connection';
      it.tell((fake) => fake.emit(line('ahead1/curl', 'warn', goesOn)));
      it.pass(const Duration(seconds: 1));
      expect(it.events, isEmpty);
      expect(ahead(it), ['ahead1', 'ahead2']);
      it.tell((fake) => fake.emit(line('ahead1/curl', 'warn', refusal.text)));
      it.pass(const Duration(seconds: 1));
      final failure = it.events.single as Failed;
      expect(failure.httpStatus, 403);
      expect(failure.recoverable, isTrue);
      // A server that refuses may count its viewers.
      expect(ahead(it), ['ahead1', 'ahead2', '']);
    });
  });

  test('gives way when the computer runs short of memory', () {
    withEngine((it) {
      it.memory = (total: 8 << 30, free: 4 << 30);
      playFull(it);
      getReady(it, other);
      it.memory = (total: 8 << 30, free: 100 << 20);
      it.pass(const Duration(seconds: 12));
      expect(ahead(it), ['ahead1', '']);
      getReady(it, other);
      expect(ahead(it), ['ahead1', '']);
    });
  });

  test('is a thing that another mpv than ours cannot do', () {
    withEngine(
      setUp: (fake) => fake.properties.remove('option-info/open-ahead/name'),
      (it) {
        expect(it.engine.capabilities.preload, isFalse);
        expect(it.events, [CapabilitiesChanged(it.engine.capabilities)]);
        playFull(it);
        getReady(it, other);
        open(it, other);
        expect(ahead(it), isEmpty);
        expect(taken(it), everyElement(isNull));
      },
    );
    withEngine((it) => expect(it.engine.capabilities.preload, isTrue));
  });
}
