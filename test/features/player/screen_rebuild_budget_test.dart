/// How often the player's screen builds.
///
/// A build of the screen goes over everything around the picture, and on a
/// weak television the picture pays for it. So the screen builds when what it
/// shows changes, and never for what the bars and the seek bar follow by
/// themselves. The work that moves its state out into a session moves its
/// `setState` calls about: these are the numbers it must not add to.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';

import '../../support/fake_watch_tracker.dart';
import 'support/neutral_player_harness.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// The most builds the screen may take from its route's first frame to the
/// first picture of a film with three links. It may only fall.
///
/// Each of them is one thing that changes on the screen:
///  1. the route's first frame, with the start-up view;
///  2. the three links in its list, being checked;
///  3. to 5. what each check found, on its row, and with the last one the row of
///     the link that opens: nobody waits for where other devices stopped;
///  6. the video, brought in under the start-up view once the engine has it;
///  7. the first picture, which takes the start-up view away.
///
/// It is the player's own number and not the test's. Every answer the player
/// gets comes by itself, with four frames after it: no two of these can share a
/// frame, and a build for every frame would show at once. No time goes by in
/// those frames, so no wait runs out before its answer is there. With all the
/// answers there from the start the same way takes three.
const int _kFirstFrameBuilds = 7;

/// What the player gets on its way to a picture, in the order in which this test
/// lets it have it.
enum _Answer {
  links,

  /// Which connection this is: the quality filter asks before the list shows.
  network,

  /// The worst link first. It is the best one's check that ends the wait.
  thirdCheck,
  secondCheck,
  firstCheck,

  /// Where other devices stopped. The film has opened without it by then, and
  /// nothing on the screen changes with it.
  resumePoint,
  memory,

  /// The engine has taken the source.
  engine,
}

const _links = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mkv', source: 'A', providerName: 'A'),
  StreamResult(url: 'https://b.test/film.mkv', source: 'B', providerName: 'B'),
  StreamResult(url: 'https://c.test/film.mkv', source: 'C', providerName: 'C'),
];

class _Plugin extends SkyStreamProvider {
  _Plugin(this.links);

  final Future<List<StreamResult>> Function() links;

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => links();
}

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    engine = FakePlayerEngine();
    installEngineMocks();
  });
  tearDown(removeEngineMocks);

  testWidgets(
    'the way to the first picture costs a bounded number of screen builds',
    variant: texturePlatform,
    (tester) async {
      final answers = {
        for (final answer in _Answer.values) answer: Completer<void>(),
      };
      engine.onOpen = () => answers[_Answer.engine]!.future;
      Future<T> once<T>(_Answer answer, T value) =>
          answers[answer]!.future.then((_) => value);

      tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(
          connectivityChannel,
          (call) => once(_Answer.network, <String>['wifi']),
        )
        ..setMockMethodCallHandler(
          deviceMemoryChannel,
          (call) => once(_Answer.memory, harnessMemory),
        );

      await http.runWithClient(
        () => pumpPlayerOn(
          tester,
          engine,
          pushed: true,
          item: MultimediaItem(
            title: 'Film',
            url: 'https://site.test/film',
            posterUrl: '',
          ),
          videoUrl: 'https://site.test/film',
          overrides: [
            activeProviderProvider.overrideWithValue(
              _Plugin(() => once(_Answer.links, _links)),
            ),
            watchTrackerProvider.overrideWithValue(
              FakeWatchTracker()
                ..places = () => once(_Answer.resumePoint, const []),
            ),
          ],
        ),
        () => MockClient(
          (request) => once(switch (request.url.host) {
            'a.test' => _Answer.firstCheck,
            'b.test' => _Answer.secondCheck,
            _ => _Answer.thirdCheck,
          }, http.Response('', 206, headers: {'content-type': 'video/mp4'})),
        ),
      );
      for (final answer in answers.values) {
        answer.complete();
        for (var frame = 0; frame < 4; frame++) {
          await tester.pump();
        }
      }
      // What an engine reports while it opens.
      for (final state in [PlaybackState.opening, PlaybackState.buffering]) {
        await report(tester, engine, state: state, position: Duration.zero);
      }
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
      await firstFrame(tester, engine);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);

      // At least two: the screen has changed since its first frame, so a count
      // of one is a counter that no longer counts.
      expect(
        playerHooks(tester).debugBuildCount,
        inInclusiveRange(2, _kFirstFrameBuilds),
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ten seconds of playback build the screen not once, and nothing under '
    'hidden bars',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayerOn(tester, engine, preloadedStreams: [_links.first]);
      await firstFrame(tester, engine);

      final before = playerHooks(tester).debugBuildCount;
      // Everything that is built once the bars are down, by its type.
      final built = <String, int>{};
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      // Four reports a second for eleven seconds: past the clocks of one second
      // and of ten.
      for (var i = 1; i <= 44; i++) {
        if (i == 20) {
          expect(chromeShown(tester), isFalse);
          debugOnRebuildDirtyWidget = (element, _) => built.update(
            '${element.widget.runtimeType}',
            (times) => times + 1,
            ifAbsent: () => 1,
          );
        }
        final at = Duration(milliseconds: 1500 + 250 * i);
        debugMonotonicMicros = 250000 * i;
        await report(
          tester,
          engine,
          position: at,
          buffered: at + const Duration(minutes: 9),
        );
        await tester.pump(const Duration(milliseconds: 250));
      }

      debugOnRebuildDirtyWidget = null;
      // Nothing shows. A change that adds to this list costs a weak television
      // something for the whole film.
      expect(built, isEmpty);

      // All of it arrived, where the viewer will see it.
      final bar = filmControls(tester).seekBar;
      expect(bar.value.position, const Duration(milliseconds: 12500));
      expect(bar.bufferedFraction!.value, closeTo(0.10, 0.01));

      expect(playerHooks(tester).debugBuildCount, before);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "a drag of a desktop's window builds the screen not once",
    variant: texturePlatform,
    (tester) async {
      await pumpPlayerOn(
        tester,
        engine,
        profile: const DeviceProfile(isDesktopOS: true),
      );
      await firstFrame(tester, engine);
      final before = playerHooks(tester).debugBuildCount;
      for (final width in [940.0, 900.0, 860.0]) {
        tester.view.physicalSize = Size(width, 540);
        await tester.pump();
      }
      expect(playerHooks(tester).debugBuildCount, before);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
