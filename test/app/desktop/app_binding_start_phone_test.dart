/// The binding a start of the app makes on a phone. One test alone: a process
/// has one binding.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/app_binding.dart';

void main() {
  test("on a phone it is Flutter's own, and nobody is asked", () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    ensureAppBinding(source: () => fail('the engine says it all there'));
    final binding = WidgetsBinding.instance;
    expect(binding, isNot(isA<AppBehindFilmBinding>()));
    expect(binding, isNot(isA<SystemAccessBinding>()));
  });
}
