// The JS pool the tests of the app's wiring use (plan 2D-13): a real pool that
// brings no database of its own, so a test's one app database stays the only
// one, and drift's warning of a second is left on to catch a real one.
//
// Its own file: drift counts the databases alive in the isolate, and other
// files leave some open, so only here does the count start at none.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionCancelled, JsSlotKind;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider;

import 'test_js_pool.dart';

/// A phone with 4 GB: the middle class, with four JS workers.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      jsPoolProvider.overrideWith(testJsPool),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test("it brings no database of its own: beside the app's, drift sees no "
      'second', () {
    final warnings = <String>[];
    final printing = driftRuntimeOptions.debugPrint;
    driftRuntimeOptions.debugPrint = warnings.add;
    addTearDown(() => driftRuntimeOptions.debugPrint = printing);
    // The app's own database, as a test's data layer opens it.
    final app = AppDatabase.memory();
    addTearDown(app.close);
    final pool = _container().read(jsPoolProvider);
    expect(pool.stats.positions, hasLength(4));
    expect(warnings.where((line) => line.contains('multiple times')), isEmpty);
  });

  test('it is closed with its provider: a slot asked of it then is '
      'refused', () async {
    final container = _container();
    final pool = container.read(jsPoolProvider);
    container.dispose();
    await expectLater(
      pool.openSlot(
        const ExtensionId(ExtensionSystem.skystream, 'com.test.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      ),
      throwsA(isA<ExtensionCancelled>()),
    );
  });
}
