// Plan 5D (R13, R15): what rests while the app is out of sight, and what goes on
// for a download.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Pausable;
import 'package:skystream/common/downloads/out_of_sight.dart';

class _Told implements Pausable {
  final said = <String>[];
  @override
  void pause() => said.add('pause');
  @override
  void resume() => said.add('resume');
}

void main() {
  test('only on a computer something can go on out of sight', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(restsOutOfSightProvider),
        !const {
          TargetPlatform.macOS,
          TargetPlatform.windows,
          TargetPlatform.linux,
        }.contains(platform),
        reason: platform.name,
      );
    }
  });

  group('what rests without downloads', () {
    late ValueNotifier<bool> isAtWork;
    late _Told inner;
    late RestsWithoutDownloads rests;
    setUp(() {
      isAtWork = ValueNotifier(false);
      inner = _Told();
      rests = RestsWithoutDownloads(inner, isAtWork);
    });

    test('rests out of sight as the app does, with nothing to do', () {
      rests.pause();
      expect(inner.said, ['pause']);
      rests.resume();
      expect(inner.said, ['pause', 'resume']);
    });

    test('goes on for a download, and rests when the last one ends '
        'meanwhile', () {
      isAtWork.value = true;
      rests.pause();
      expect(inner.said, isEmpty);
      isAtWork.value = false;
      expect(inner.said, ['pause']);
      rests.resume();
      expect(inner.said, ['pause', 'resume']);
    });

    test(
      'comes back when a download begins to wait meanwhile, and is told once '
      'each time',
      () {
        rests.pause();
        isAtWork.value = true;
        expect(inner.said, ['pause', 'resume']);
        rests.resume();
        expect(inner.said, ['pause', 'resume']);
        isAtWork.value = false;
        expect(inner.said, ['pause', 'resume'], reason: 'the app is in front');
      },
    );

    test('closed, it hears of no download any more', () {
      rests.pause();
      rests.close();
      isAtWork.value = true;
      expect(inner.said, ['pause']);
    });
  });
}
