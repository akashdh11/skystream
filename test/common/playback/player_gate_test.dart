// The gate every play goes through (plan 4A, Task 4A-4; R6 and 4A-R9): at most
// one player opens, whatever pages ask. These are its own rules, asked by two
// pages of different features; what a title's page does with them is in
// title_play_guard_test.dart, and the developer page in
// dev_play_controller_test.dart.
import 'dart:async' show Completer, FutureOr, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem, PlayerLaunch;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/common/playback/player_gate.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../features/developer/support/fakes.dart' show FakeNavigator;
import '../../features/title/support/play_fakes.dart' show PlayerUp, quietly;

/// Two pages that play something, as the log names their plays.
const PlayName _title = (by: 'Title page', what: 'a pick');
const PlayName _library = (by: 'Library', what: 'a download');

/// A launch of [name], which stands for its title and its address.
PlayerLaunch _launch(String name) => PlayerLaunch(
  item: MultimediaItem(title: name, url: name, posterUrl: ''),
  videoUrl: name,
);

/// The refusals in the app's log, oldest first.
List<String> _refusals() => [
  for (final entry in talker.history)
    if (entry.message case final String message
        when message.contains(': ignored '))
      message,
];

void main() {
  late FakeNavigator navigator;
  late PlayerUp up;
  late ProviderContainer container;

  setUp(() {
    // A player that no pop closes: its openPlayer never completes, as with one
    // that a go removes.
    navigator = FakeNavigator()..gate = Completer<void>();
    up = PlayerUp();
    addTearDown(up.dispose);
    container = ProviderContainer.test(
      overrides: [
        appNavigatorProvider.overrideWithValue(navigator),
        playerUpProvider.overrideWithValue(up),
      ],
    );
  });

  /// The titles of what the player was opened on, in order.
  List<String> opened() => [
    for (final launch in navigator.launches) launch.item.title,
  ];

  /// Asks the gate to play [name] for the page that [play] names, whose scope
  /// is [page].
  Future<void> open(PlayName play, String name, {CallScope? page}) => container
      .read(playerGateProvider)
      .open(play, page: page ?? CallScope(), prepare: (_) => _launch(name));

  test("while one page's player opens, or is up, another page opens none, and "
      'the log says which page asked; once it has gone, that page plays', () {
    return quietly(() async {
      unawaited(open(_title, 'film'));
      expect(opened(), ['film'], reason: 'within the press');

      final gate = container.read(playerGateProvider);
      expect(gate.mayOpen(_library), isFalse);
      unawaited(open(_library, 'saved'));
      up.value = true;
      expect(gate.mayOpen(_library), isFalse);
      unawaited(open(_library, 'saved'));
      expect(opened(), ['film']);
      expect(_refusals(), [
        'Library: ignored a download while a player opens',
        'Library: ignored a download while a player opens',
        'Library: ignored a download while the player is up',
        'Library: ignored a download while the player is up',
      ]);

      up.value = false;
      expect(gate.mayOpen(_library), isTrue);
      unawaited(open(_library, 'saved'));
      expect(opened(), ['film', 'saved']);
    });
  });

  test('a launch that waits may go on until a player comes up, and is asked '
      'about once more after its last wait', () {
    return quietly(() async {
      final waits = [Completer<void>(), Completer<void>()];
      final mayGoOns = <bool>[];
      final playing = container
          .read(playerGateProvider)
          .open(
            _title,
            page: CallScope(),
            prepare: (mayGoOn) async {
              await waits[0].future;
              mayGoOns.add(mayGoOn());
              await waits[1].future;
              return _launch('film');
            },
          );
      waits[0].complete();
      await pumpEventQueue();
      expect(mayGoOns, [true]);
      expect(_refusals(), isEmpty);

      // One that did not come through the gate, as a device suite opens it.
      up.value = true;
      waits[1].complete();
      await playing;
      expect(opened(), isEmpty);
      expect(_refusals(), [
        'Title page: ignored a pick while the player is up',
      ]);
    });
  });

  test('a page that goes while its launch waits: the launch may not go on, and '
      'opens nothing, and another page plays at once', () {
    return quietly(() async {
      final page = CallScope();
      final wait = Completer<void>();
      bool? wentOn;
      final late = container
          .read(playerGateProvider)
          .open(
            _title,
            page: page,
            prepare: (mayGoOn) async {
              await wait.future;
              wentOn = mayGoOn();
              return _launch('film');
            },
          );
      page.cancel();
      unawaited(open(_library, 'saved'));
      expect(opened(), ['saved']);

      wait.complete();
      await late;
      expect(wentOn, isFalse);
      expect(opened(), ['saved']);
      expect(_refusals(), isEmpty, reason: 'nobody is there to refuse');
    });
  });

  for (final (what, prepare)
      in <(String, FutureOr<PlayerLaunch?> Function(bool Function()))>[
        ('that is none', (_) => null),
        ('that is none, after a wait', (_) async => null),
      ]) {
    test('a launch $what opens nothing, and holds nothing', () async {
      await container
          .read(playerGateProvider)
          .open(_title, page: CallScope(), prepare: prepare);
      expect(opened(), isEmpty);
      unawaited(open(_library, 'saved'));
      expect(opened(), ['saved']);
    });
  }

  test(
    "a launch that can't be made tells its page, and holds nothing",
    () async {
      await expectLater(
        container
            .read(playerGateProvider)
            .open(
              _title,
              page: CallScope(),
              prepare: (_) => throw StateError('no launch'),
            ),
        throwsStateError,
      );
      unawaited(open(_library, 'saved'));
      expect(opened(), ['saved']);
    },
  );

  // The signal lives as long as the app: a listener left on it would hold the
  // page that went, and its title.
  for (final (what, end) in <(String, void Function(CallScope page))>[
    ('its player is up', (_) => up.value = true),
    ('its page has gone', (page) => page.cancel()),
    ('its player has closed', (_) => navigator.gate!.complete()),
  ]) {
    test('the player-up signal is heard from the push only, and until '
        '$what', () async {
      final page = CallScope();
      final wait = Completer<void>();
      unawaited(
        container
            .read(playerGateProvider)
            .open(
              _title,
              page: page,
              prepare: (_) async {
                await wait.future;
                return _launch('film');
              },
            ),
      );
      await pumpEventQueue();
      expect(up.listeners, isEmpty, reason: 'it waits, and is not pushed');
      wait.complete();
      await pumpEventQueue();
      expect(opened(), ['film']);
      expect(up.listeners, hasLength(1));

      end(page);
      await pumpEventQueue();
      expect(up.listeners, isEmpty);
    });
  }

  test('there is one gate for the life of the app: one made again would have '
      'forgotten the launch that opens', () async {
    final gate = container.read(playerGateProvider);
    // A provider that is not kept alive goes in this turn of the event loop.
    await Future<void>.delayed(Duration.zero);
    expect(container.read(playerGateProvider), same(gate));
  });
}
