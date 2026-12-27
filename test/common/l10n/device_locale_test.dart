/// The language the app speaks while it follows the device, which Settings
/// names under "System default". Which language that is for a list of the
/// device's is `resolveAppLocale`'s, and tested with it.
library;

import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/l10n/device_locale.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(binding.platformDispatcher.clearLocalesTestValue);

  test('is the first language of the device that the app ships', () {
    binding.platformDispatcher.localesTestValue = const [
      Locale('is', 'IS'), // not shipped
      Locale('de', 'AT'),
      Locale('en', 'US'),
    ];
    final container = ProviderContainer.test();

    expect(container.read(deviceLocaleProvider), const Locale('de'));
  });

  test('follows the device', () {
    binding.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
    final container = ProviderContainer.test();
    final heard = <Locale>[];
    container.listen(deviceLocaleProvider, (_, now) => heard.add(now));

    binding.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];

    expect(heard, const [Locale('ja')]);
    expect(container.read(deviceLocaleProvider), const Locale('ja'));
  });

  test('is told nothing more once nobody shows it', () async {
    binding.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
    final container = ProviderContainer.test();
    final shown = container.listen(deviceLocaleProvider, (_, _) {});

    shown.close();
    await container.pump();
    expect(container.read(deviceLocaleProvider.exists), isFalse);

    // An observer left on the binding would reach a provider that is gone. The
    // binding catches what an observer throws and reports it.
    final reported = <FlutterErrorDetails>[];
    final original = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = original);
    binding.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
    expect(reported, isEmpty);
  });
}
