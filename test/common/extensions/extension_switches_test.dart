// Each system's switch, as the marks on Settings' rows read it. CloudStream's
// and Nuvio's are the preferences their runtimes follow; SkyStream and Stremio
// have none, and are always on.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/extensions/extension_switches.dart';

import '../../app/support/test_preferences.dart';

void main() {
  test('CloudStream\'s and Nuvio\'s switches are their preferences, as they '
      'stand and then on each change', () async {
    final cloudStream = extensionSystemSwitch(ExtensionSystem.cloudstream)!;
    final nuvio = extensionSystemSwitch(ExtensionSystem.nuvio)!;
    final prefs = await testPreferences({'cloudstream_enabled': false});
    final seen = <String>[];
    final subscriptions = [
      prefs.watch(cloudStream).listen((on) => seen.add('cloudstream $on')),
      prefs.watch(nuvio).listen((on) => seen.add('nuvio $on')),
    ];
    await pumpEventQueue();
    expect(seen, unorderedEquals(['cloudstream false', 'nuvio true']));

    seen.clear();
    await prefs.set(PrefKeys.cloudStreamEnabled, true);
    await prefs.set(PrefKeys.nuvioEnabled, false);
    await pumpEventQueue();
    expect(seen, ['cloudstream true', 'nuvio false']);
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
  });

  test('SkyStream and Stremio have no switch, so they are always on', () {
    expect(extensionSystemSwitch(ExtensionSystem.skystream), isNull);
    expect(extensionSystemSwitch(ExtensionSystem.stremio), isNull);
  });
}
