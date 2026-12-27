/// The binding a start of the app makes. One test alone: a process has one
/// binding.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/app_binding.dart';

import '../support/told_access.dart';

void main() {
  test('on Linux it can count as in front while it is hidden, it goes by what '
      'the computer says of the person, and a second start keeps it', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final computer = ToldAccess((isReaderOn: true, wantsLessMotion: false));
    ensureAppBinding(source: () => computer);
    final binding = WidgetsBinding.instance;
    expect(binding, isA<AppBehindFilmBinding>());
    await pumpEventQueue();
    expect(binding.accessibilityFeatures.accessibleNavigation, isTrue);
    ensureAppBinding(source: () => computer);
    expect(WidgetsBinding.instance, same(binding));
    expect(computer.asked, 1);
  });
}
