import 'dart:convert';
import 'dart:isolate';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:test/test.dart';

import 'support/examples.dart';

/// What happens to a plain form on its way: another isolate that knows only
/// JSON's kinds, as one of another engine does.
Future<Object?> _there(Object? plain) =>
    Isolate.run(() => jsonDecode(jsonEncode(plain)) as Object?);

final _states = <ExecutorState>[
  ...const [
    StateQueued(),
    StateQueued(bytes: 5, total: 9),
    StateStarting(bytes: 5),
    StateRunning(bytes: 0),
    StateRunning(
      bytes: 5000000000,
      total: 9000000000,
      speed: 1200,
      timeLeft: Duration(seconds: 90),
    ),
    StateWaiting(WaitReason.noNetwork, bytes: 5),
    StateWaiting(WaitReason.busy, bytes: 5, total: 9),
    StatePaused(PausedBy.order, bytes: 5, total: 9),
    StatePaused(PausedBy.systemProgress),
    StatePaused(PausedBy.nobody),
    StatePaused(PausedBy.notification, bytes: 5),
    StateWaiting(WaitReason.app, bytes: 5, total: 9),
    StateCancelled(),
    StateDone('$films/A title/A title.mkv', size: 9),
  ],
  for (final reason in StopReason.values) StateStopped(reason, bytes: 5),
  // The size of a stream is a guess in whatever state it is.
  ...const [
    StateQueued(bytes: 5, total: 9, isSizeGuess: true),
    StateStarting(bytes: 5, total: 9, isSizeGuess: true),
    StateRunning(bytes: 5, total: 9, isSizeGuess: true),
    StateWaiting(WaitReason.busy, bytes: 5, total: 9, isSizeGuess: true),
    StatePaused(PausedBy.order, bytes: 5, total: 9, isSizeGuess: true),
    StateStopped(StopReason.busy, bytes: 5, total: 9, isSizeGuess: true),
  ],
];

void main() {
  test('every state and event comes back equal from another isolate', () async {
    final events = [
      for (final state in _states)
        for (final isTick in [true, false])
          ExecutorEvent('v3-a', state, isTick: isTick),
    ];
    final back = await _there([for (final event in events) event.toPlain()]);
    expect([
      for (final plain in back! as List<Object?>)
        ExecutorEvent.fromPlain(plain),
    ], events);
    // Equal says something: no two of them are.
    expect(events.toSet(), hasLength(events.length));
  });

  test('a state says how far it is, whatever it is', () async {
    final back = ExecutorState.fromPlain(await _there(_states[4].toPlain()));
    expect(back, isA<StateRunning>());
    back as StateRunning;
    expect((back.bytes, back.total), (5000000000, 9000000000));
    expect((back.speed, back.timeLeft), (1200, const Duration(seconds: 90)));
    const paused = StatePaused(PausedBy.order, bytes: 5, total: 9);
    expect((paused.bytes, paused.total), (5, 9));
    expect(paused.isSizeGuess, isFalse);
    for (final state in _states.where((it) => it.isSizeGuess)) {
      expect(ExecutorState.fromPlain(state.toPlain()).isSizeGuess, isTrue);
    }
    const done = StateDone('/a.mkv', size: 9);
    expect((done.bytes, done.total, done.path), (9, 9, '/a.mkv'));
  });

  test('an order comes back equal, with every field', () async {
    final order = DownloadOrder(
      recipeOf('v3-a', justChosen: true, size: 5000000000, title: 'नमस्ते 🎬'),
      words: const OrderWords(
        name: 'नमस्ते',
        running: 'running',
        finished: 'finished',
        stopped: 'stopped',
      ),
    );
    final back = DownloadOrder.fromPlain(await _there(order.toPlain()));
    expect(back, order);
    expect(back.id, 'v3-a');
    final recipe = back.recipe;
    expect(recipe.added, DateTime.utc(2026, 12, 22, 14, 5, 6, 789));
    expect(recipe.address, 'https://films.example/a?token=1');
    expect(recipe.site, 'films.example');
    expect(recipe.headers, {
      'Referer': 'https://films.example/',
      'Cookie': 'a=b',
    });
    expect(recipe.homeCookies, {'a'});
    expect(recipe.justChosen, isTrue);
    expect(recipe.target, '$films/नमस्ते 🎬/नमस्ते 🎬');
    expect(recipe.part, '$films/.parts/$installation/v3-a.part');
    expect(recipe.size, 5000000000);
    final words = back.words!;
    expect(
      (words.name, words.running, words.finished, words.stopped),
      ('नमस्ते', 'running', 'finished', 'stopped'),
    );
    // A stream's, with the list that an extension has written for it.
    final stream = DownloadOrder(
      Recipe(
        id: 'v3-c',
        added: DateTime.utc(2026),
        address: 'https://films.example/p0.ts',
        site: 'films.example',
        target: '$films/a',
        part: '$films/.parts/$installation/v3-c.part',
        isStream: true,
        wish: const StreamWish(
          named: 1080,
          atMost: 720,
          room: 5000000000,
          languages: ['kn', 'en'],
          showsAtMost: {'hvc1': 1080, 'av01': 0},
        ),
        rules: const SiteRules(
          mirrors: ['cdn.example'],
          cookies: {'hd'},
          hasOwnReferer: true,
        ),
      ),
      list: '#EXTM3U\n#EXTINF:4,\nhttps://films.example/p0.ts',
    );
    final there = DownloadOrder.fromPlain(await _there(stream.toPlain()));
    expect(there, stream);
    expect(there.list, stream.list);
    expect(there.recipe.isStream, isTrue);
    expect(there.recipe.wish.languages, ['kn', 'en']);
    expect(there.recipe.wish.showsAtMost, {'hvc1': 1080, 'av01': 0});
    // One of a build that knew nothing of it, and one that says nonsense.
    expect(
      StreamWish.fromPlain(const {'languages': <String>[]}).showsAtMost,
      isEmpty,
    );
    for (final Object nonsense in [
      const ['av01'],
      const {'av01': -1},
      const {'av01': 'never'},
      const {1: 1080},
    ]) {
      expect(
        () => StreamWish.fromPlain({
          'languages': const <String>[],
          'showsAtMost': nonsense,
        }),
        throwsA(isA<NotReadable>()),
      );
    }
    expect(there.recipe.rules?.cookies, {'hd'});
    // Without what need not be there.
    final bare = DownloadOrder(recipeOf('v3-b'));
    expect(DownloadOrder.fromPlain(await _there(bare.toPlain())), bare);
    expect(bare, isNot(order));
  });

  test(
    'the names of the browser\'s own cookies come back with a recipe, and so '
    'does it that there are none',
    () async {
      Recipe recipe(Set<String> names) => Recipe(
        id: 'v3-a',
        added: DateTime.utc(2026),
        address: 'https://films.example/a',
        site: 'films.example',
        headers: const {'Cookie': 'cf_clearance=1; sid=2; own=3'},
        homeCookies: names,
        target: '$films/a',
        part: '$films/.parts/$installation/v3-a.part',
      );
      for (final names in [
        {'sid', 'cf_clearance'},
        <String>{},
      ]) {
        final back = Recipe.fromPlain(await _there(recipe(names).toPlain()));
        expect(back.homeCookies, names);
        expect(back, recipe(names));
        expect(back, recipe({...names.toList().reversed}));
      }
      expect(recipe({'sid'}), isNot(recipe({})));
      // Without the field nobody knows which ones stay at home, so there is
      // nothing to go on with.
      final plain = recipe({'sid'}).toPlain();
      for (final wrong in <Object?>[
        null,
        true,
        'sid',
        ['sid', 7],
      ]) {
        expect(
          () => Recipe.fromPlain({...plain, 'homeCookies': wrong}),
          throwsA(isA<NotReadable>()),
          reason: '$wrong',
        );
      }
    },
  );

  test('settings come back equal, the name servers among them', () async {
    for (final provider in DohProvider.values) {
      final settings = ExecutorSettings(
        filmsAtOnce: 3,
        connections: 4,
        connectionsInAll: 16,
        aheadBytes: provider.index.isEven ? 1 << 24 : null,
        names: DohSettings(
          enabled: true,
          provider: provider,
          customUrl: 'https://names.example/dns-query',
        ),
      );
      final back = ExecutorSettings.fromPlain(settings.toPlain());
      expect(back, settings);
      expect(back.names, settings.names);
      expect(
        (back.filmsAtOnce, back.connections, back.connectionsInAll),
        (3, 4, 16),
      );
      expect(back.aheadBytes, settings.aheadBytes);
    }
  });

  test('what is not one of them is not read, and says nothing of itself', () {
    for (final wrong in <Object?>[
      null,
      'queued',
      <String, Object?>{},
      {'state': 'asleep'},
      {'state': 'running'},
      {'state': 'running', 'bytes': -1},
      {'state': 'waiting', 'reason': 'secret'},
      {'state': 'done', 'bytes': 9},
    ]) {
      expect(
        () => ExecutorState.fromPlain(wrong),
        throwsA(
          isA<NotReadable>().having((it) => '$it', 'text', 'NotReadable'),
        ),
        reason: '$wrong',
      );
    }
  });
}
