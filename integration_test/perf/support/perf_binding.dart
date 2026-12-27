/// The perf suites' binding: the integration test binding, drawing every frame
/// the framework asks for, with a count of what it asks for, and an image
/// cache that counts the loads that missed it.
library;

import 'package:flutter/painting.dart' show ImageCache;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'counting_image_cache.dart';
import 'frame_requests.dart';

/// The binding of every perf suite, installed by its `main`'s first statement.
///
/// flutter_test's live binding draws a frame on every vsync, asked for or not:
/// after each frame it did not pump, it asks the engine for the next one
/// (`flutter_test/lib/src/binding.dart:2807-2827`). A static tree drew 272
/// frames in 2.25 s (pre-flight probe L1), so frames drawn can't tell an idle
/// app from a busy one. [requests] counts what the framework itself asks for
/// instead, through [scheduleFrame] and [scheduleForcedFrame]. The live
/// binding's own requests go to the engine directly, so they are not counted:
/// a static tree reads 0, and a spinner about 117 a second (probe L2b).
///
/// It installs only as a `flutter drive` target's first statement. `flutter
/// test -d` sets up the plain integration binding before a test's `main` runs
/// (probe L2), and a process has one binding.
class PerfBinding extends IntegrationTestWidgetsFlutterBinding {
  PerfBinding._();

  static PerfBinding? _instance;

  /// Creates the binding the first time, sets [framePolicy] to
  /// [LiveTestWidgetsFlutterBindingFramePolicy.fullyLive], so every frame the
  /// framework asks for is drawn, and returns it.
  static PerfBinding ensureInitialized() =>
      (_instance ??= PerfBinding._())
        ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  /// The frames the framework has asked for since the binding was created.
  /// A suite reads the change over its window.
  final FrameRequestCounter requests = FrameRequestCounter();

  /// What a suite leaves out of [FrameRequestCounter.outside]: a request made
  /// while it returns true counts in [requests]' total alone. The kit idle
  /// suite sets it to whether the hero is changing slide
  /// (`HeroChanges.changing`, plan 3C Ruling 3C-25), and clears it in a
  /// tear-down. It is read at each request; null leaves nothing out.
  bool Function()? excluding;

  /// The binding's image cache, through which the framework loads every
  /// image: a [CountingImageCache], whose counts of the loads that missed it
  /// tell a re-decode from a cache hit, which the decode audit can't (plan
  /// 3B, Ruling 3B-27; F§5.5).
  CountingImageCache get imageLoads => imageCache as CountingImageCache;

  /// Makes the image cache a [CountingImageCache], read as [imageLoads].
  /// `PaintingBinding` calls it once, as the binding is made, and no test
  /// binding makes one of its own (F§3.4).
  @override
  ImageCache createImageCache() => CountingImageCache();

  @override
  void scheduleFrame() {
    requests.record(
      alreadyScheduled: hasScheduledFrame,
      excluded: excluding?.call() ?? false,
    );
    super.scheduleFrame();
  }

  @override
  void scheduleForcedFrame() {
    requests.record(
      alreadyScheduled: hasScheduledFrame,
      forced: true,
      excluded: excluding?.call() ?? false,
    );
    super.scheduleForcedFrame();
  }
}
