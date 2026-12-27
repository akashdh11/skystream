/// An extension's settings page that is drawn with Compose, on a device: the
/// engine's second test extension (`packages/cs3_engine/test_extension/compose`)
/// is installed from a server of this test's own, its settings open as the hub
/// opens them, and its controls are pressed in the app's own sheet.
///
/// The page is long: what is looked for is scrolled to. A picture of the sheet
/// as it opened is left in the app's temporary folder (`COMPOSE_PAGE picture`
/// in the log says where).
///
/// Running it, on a fresh install of the preview app: serve
/// `packages/cs3_engine/engine/test-fixtures` on a free port, and pass
/// `--dart-define=COMPOSE_EXTENSION=<the address of SkyStreamTestCompose.cs3>`.
// The printed lines are what whoever runs it reads.
// ignore_for_file: avoid_print
library;

import 'dart:async' show unawaited;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart' show NfIconButton, NfIcons;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show cloudStreamCatalogProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_windows.dart'
    show ExtensionWindowFailed, extensionWindowsProvider;
import 'package:skystream/features/extensions/extensions.dart'
    show CloudStreamScreen;

import '../support/local_http.dart' show answerJson;
import '../support/plain_app.dart' show expectPreviewApp;
import 'support.dart';

const String _extension = String.fromEnvironment('COMPOSE_EXTENSION');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a settings page drawn with Compose opens, is used, and closes',
    (tester) async {
      await expectPreviewApp();
      final plain = <String>{Uri.parse(_extension).authority};
      await withApp(tester, plain: plain, (container) async {
        final server = await TestHttpServer.start();
        addTearDown(server.close);
        plain.add(server.base.authority);
        final site = 'http://${server.base.authority}';
        server
          ..route(
            '/cs/repo.json',
            (request) => answerJson(request, {
              'name': 'Compose',
              'pluginLists': ['$site/cs/plugins.json'],
            }),
          )
          ..route(
            '/cs/plugins.json',
            (request) => answerJson(request, [
              {
                'internalName': 'SkyStreamTestCompose',
                'name': 'Compose Test',
                'url': _extension,
                'version': 1,
              },
            ]),
          );
        final changes = await CloudStreamChanges.note(tester, container);
        final id = await runAsyncOrThrow(tester, () async {
          final catalog = container.read(cloudStreamCatalogProvider);
          final view = await catalog.addRepository(
            '$site/cs/repo.json',
            scope: CallScope(),
          );
          final package = view.packages.single;
          await catalog.install(
            package.id,
            repositoryUrl: view.url,
            scope: CallScope(),
          );
          return package.id;
        });

        final sheet = find.byType(CloudStreamScreen);
        Finder text(String words) =>
            find.descendant(of: sheet, matching: find.textContaining(words));
        // As the hub shows its button: once the install has loaded it.
        await pumpUntil(
          tester,
          () =>
              container.read(cloudStreamRuntimeProvider).hasSettings(id) ??
              false,
          what: 'the extension to have settings',
        );
        final clock = Stopwatch()..start();
        unawaited(container.read(extensionWindowsProvider.notifier).open(id));
        await pumpUntil(
          tester,
          () =>
              text('Compose settings').evaluate().isNotEmpty ||
              container.read(extensionWindowsProvider)[id]
                  is ExtensionWindowFailed,
          what: 'the page',
        );
        // The words are our own extension's.
        if (container.read(extensionWindowsProvider)[id]
            case ExtensionWindowFailed(
              :final problem,
              :final fault,
              :final words,
            )) {
          fail(
            'its window failed after ${clock.elapsedMilliseconds} ms: '
            '${problem.name}, ${fault?.code?.name}, $words',
          );
        }
        print('COMPOSE_PAGE open after ${clock.elapsedMilliseconds} ms');
        await pumpFor(tester, const Duration(seconds: 1));
        print(
          'COMPOSE_PAGE picture '
          '${await screenshot(tester, 'compose_page', of: sheet)}',
        );

        Future<void> press(Finder what) async {
          await tester.ensureVisible(what.first);
          await pumpFor(tester, const Duration(milliseconds: 300));
          await tester.tap(what.first);
          await pumpFor(tester, const Duration(milliseconds: 300));
        }

        expect(text('Posters are darker now.'), findsNothing);
        await press(text('Dark posters'));
        await waitFor(tester, text('Posters are darker now.'));
        await press(text('SD'));
        await waitFor(tester, text('Quality: SD'));
        await press(text('Look'));
        await waitFor(tester, text('3 found'));
        // The page inside goes by Back, and by its own arrow, a "‹" that the app
        // draws as its own.
        for (final leave in [
          tester.binding.handlePopRoute,
          () => press(
            find.descendant(
              of: sheet,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is NfIconButton && widget.icon == NfIcons.back,
              ),
            ),
          ),
        ]) {
          await press(text('Opens a page inside this one'));
          await waitFor(tester, text('Nothing to choose here.'));
          await leave();
          await waitFor(tester, text('Compose settings'));
        }
        await press(text('Reset'));
        await waitFor(tester, find.textContaining('Reset everything?'));
        await press(find.textContaining('Keep'));
        await pumpUntil(
          tester,
          () => find.textContaining('Reset everything?').evaluate().isEmpty,
          what: 'the question to go',
          timeout: const Duration(seconds: 30),
        );
        await tester.binding.handlePopRoute();
        await pumpUntil(
          tester,
          () => sheet.evaluate().isEmpty,
          what: 'the sheet to go',
          timeout: const Duration(seconds: 30),
        );
        print('COMPOSE_PAGE closed');
        await changes.undo(tester, container);
      });
    },
    skip: _extension.isEmpty,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
