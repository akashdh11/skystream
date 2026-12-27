/// The binding a start of the app makes on a Mac. One test alone: a process has
/// one binding.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/app_binding.dart';

import '../support/told_access.dart';

void main() {
  test('on a Mac it goes by what the computer says of the person, and the film '
      'has no window of its own', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    ensureAppBinding(
      source: () => ToldAccess((isReaderOn: false, wantsLessMotion: true)),
    );
    final binding = WidgetsBinding.instance;
    expect(binding, isNot(isA<AppBehindFilmBinding>()));
    await pumpEventQueue();
    expect(binding.disableAnimations, isTrue);
  });
}
