/// After Retry the start-up view lists the links that Retry found, and a tap
/// opens the one its row names.
///
/// The last ones used to stay up while the new ones were checked, and a tap
/// counted in the new list: on A it opened C.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart'
    show StartupModel;

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

const _a = StreamResult(url: 'https://a.test/film.mkv', source: 'A');
const _b = StreamResult(url: 'https://b.test/film.mkv', source: 'B');
const _c = StreamResult(url: 'https://c.test/film.mkv', source: 'C');

/// Finds A and B first, and C before them the second time, which takes until
/// [second] is complete.
class _Plugin extends SkyStreamProvider {
  final second = Completer<List<StreamResult>>();
  var _asked = 0;

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => _asked++ == 0 ? const [_a, _b] : second.future;
}

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets(
    'after Retry a tap on a row opens the link the row names',
    variant: texturePlatform,
    (tester) async {
      Finder inRow(int row, String text) => find.descendant(
        of: find.byKey(PlayerKeys.startupRow(row)),
        matching: find.text(text),
      );
      List<String> opened() => [for (final open in engineOpens()) open.url];

      final plugin = _Plugin();
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Film',
          url: 'https://site.test/film',
          posterUrl: '',
        ),
        videoUrl: 'https://site.test/film',
        overrides: [
          activeProviderProvider.overrideWithValue(plugin),
          sourceCheckProvider.overrideWithValue(goneCheck),
        ],
      );
      expect(inRow(0, 'A'), findsOneWidget);
      // Both sources die, and the failed screen is up.
      for (var i = 0; i < 2; i++) {
        await sendEvent(tester, snapshot(state: 'error', position: 0));
        await settle(tester);
      }
      expect(opened(), [_a.url, _b.url]);

      // The client goes with the tap: the new resolve runs in its zone, and
      // its checks have to stay out.
      final checks = Completer<http.Response>();
      await http.runWithClient(
        () => tester.tap(find.text('Try again')),
        () => MockClient((request) => checks.future),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(PlayerKeys.startupRow(0)),
        findsNothing,
        reason:
            'the links that failed are not on offer while new ones are '
            'looked for',
      );

      plugin.second.complete(const [_c, _a, _b]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(inRow(0, 'C'), findsOneWidget);
      expect(inRow(1, 'A'), findsOneWidget);
      expect(opened(), [_a.url, _b.url], reason: 'they are being checked');

      // The focus came to the rows by itself: a press counts from then on.
      await tester.pump(StartupModel.settles);
      await tester.tap(find.byKey(PlayerKeys.startupRow(1)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(opened(), [_a.url, _b.url, _a.url]);

      checks.complete(http.Response('', 404));
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
