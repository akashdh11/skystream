// Which of Nuvio's scrapers have a gear (plan 6G, 6G-R6): what their manifest
// says, beside what is known of SkyStream's. No script runs for it, nothing is
// fetched, and the device's protected storage isn't asked.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, SafeStartDecision;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_passwords.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/features/extensions/application/extension_settings.dart';

import '../../../common/extensions/support/nuvio_form_app.dart';

const _script = 'module.exports = { getStreams: function () { return []; } };';

void main() {
  test('a scraper has one when its manifest says so, on or off', () async {
    final app = await NuvioFormApp.start();
    final [with_] = app.install({'a': _script});
    Map<ExtensionId, bool> known() =>
        app.container.read(extensionSettingsProvider);
    expect(known(), {with_: true});

    // What it says is taken at each change, and what is gone goes.
    app.runtime.setEnabled(false);
    await pumpEventQueue();
    expect(known(), {with_: true});
    final [without] = app.install({'b': _script}, hasSettings: false);
    await pumpEventQueue();
    expect(known(), {without: false});

    app.container.read(extensionSettingsProvider.notifier).look();
    expect(app.container.read(nuvioPasswordsMissingProvider), isEmpty);
    expect(app.web.asked, isEmpty, reason: 'no script was fetched');
    expect(app.keychain.asked, 0);
  });

  test('a start without extensions makes no runtime for it', () async {
    final app = await NuvioFormApp.start(
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 2),
    );
    expect(app.container.read(extensionSettingsProvider), isEmpty);
    app.container.read(extensionSettingsProvider.notifier).look();
    expect(app.container.read(nuvioPasswordsMissingProvider), isEmpty);
    expect(app.container.read(nuvioRuntimeProvider.exists), isFalse);
    expect(app.container.read(skyStreamRuntimeProvider.exists), isFalse);
    expect(app.keychain.asked, 0);
  });
}
