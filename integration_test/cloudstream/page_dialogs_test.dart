/// A page's own questions in an extension's window (plan 6D, R10), on a
/// device: the fixture's game, `/game/appdialogs`, loads a page whose chrome
/// client leaves its `alert`, `confirm` and `prompt` to the app. Off Android
/// the app shows them itself; on Android the page's WebView does, as a window
/// of its own over the app, which no test can press. So whoever runs this
/// answers them: a person, or a script that sends the remote's keys.
///
/// It installs the fixture from its own server, opens the game
/// [_rounds] times, and waits each time until its window has gone. It says in
/// the log when a round begins and ends:
///
/// ```
/// PAGE_DIALOGS up 1
/// PAGE_DIALOGS gone 1
/// ```
///
/// What the page heard stands in the extension's preferences by then
/// (`game_report`: `alert`, `confirm` and `prompt`), which a debug build lets
/// `adb shell run-as` read. The game itself goes by Back twice, or by its EXIT
/// GAME button.
///
/// Running it, on a fresh install of the preview app: serve
/// `packages/cs3_engine/engine/test-fixtures` on a free port, and pass
/// `--dart-define=CS3_TEST_EXTENSION=<the fixture address>`.
// The printed lines are what the script that answers waits for.
// ignore_for_file: avoid_print
library;

import 'dart:async' show unawaited;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_core/sky_core.dart' show ProviderTitle;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/extensions/extensions.dart'
    show CloudStreamScreen;

import '../support/plain_app.dart' show expectPreviewApp;
import '../support/synthetic_extensions.dart';
import 'support.dart';

const String _plugin = String.fromEnvironment('CS3_TEST_EXTENSION');
const int _rounds = int.fromEnvironment('PAGE_DIALOGS_ROUNDS', defaultValue: 2);

/// How long the person, or the script, has for one round.
const Duration _forOne = Duration(minutes: 5);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a page asks an alert, a confirm and a prompt, and each is answered',
    (tester) async {
      await expectPreviewApp();
      final plain = <String>{Uri.parse(_plugin).authority};
      await withApp(tester, plain: plain, (container) async {
        final server = await TestHttpServer.start();
        addTearDown(server.close);
        plain.add(server.base.authority);
        final synthetic = SyntheticExtensions.start(
          server,
          media: server.base.resolve('/media/none.wav'),
          cloudStreamPlugin: _plugin,
        );
        final repository = synthetic.cloudStreamRepository;
        const name = 'SkyStreamTest';
        await ensureInstalled(
          tester,
          container,
          repository: repository,
          internalName: name,
        );
        final (:provider, entry: _) = await servedCloudStream(
          container,
          repository: repository,
          internalName: name,
        );
        final window = find.byWidgetPredicate(
          (widget) => widget is CloudStreamScreen && widget.fullScreen,
          skipOffstage: false,
        );
        for (var round = 1; round <= _rounds; round++) {
          unawaited(
            container
                .read(appNavigatorProvider)
                .openTitle(
                  ProviderTitle(
                    provider.plugin,
                    'https://skystream.invalid/game/appdialogs',
                    provider: provider.info.name,
                    name: 'Test Game',
                  ),
                  autoPlay: true,
                ),
          );
          await waitFor(tester, window);
          print('PAGE_DIALOGS up $round');
          await pumpUntil(
            tester,
            () => window.evaluate().isEmpty,
            what: 'the game to be left',
            timeout: _forOne,
          );
          print('PAGE_DIALOGS gone $round');
          await pumpFor(tester, const Duration(seconds: 8));
        }
      });
    },
    skip: _plugin.isEmpty,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
