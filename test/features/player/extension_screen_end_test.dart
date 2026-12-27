/// A Play an extension's own full-screen screen took (a game: Phase 7c's §4): the resolver says so, and the player leaves
/// without a word once it's on top again, never popping or removing the screen above it (Review Focus 1).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// A game's provider: its links come once its own screen has gone, and there are none.
class _Game extends SkyStreamProvider {
  final links = Completer<List<StreamResult>>();

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => links.future;

  @override
  String get packageName => 'cs3:ayu/Pokemon/Pokemon';
  @override
  String get name => 'Pokemon';
  @override
  String? get checkSource => null;
}

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  final game = MultimediaItem(
    title: 'Pokemon',
    url: 'https://ayu.test/pokemon',
    posterUrl: '',
  );

  testWidgets(
    'under the game the player waits, then leaves once the game has gone: no "No sources found"',
    variant: texturePlatform,
    (tester) async {
      final provider = _Game();
      await pumpPlayer(
        tester,
        pushed: true,
        item: game,
        videoUrl: 'cs3data:cG9rZW1vbg==',
        overrides: [activeProviderProvider.overrideWithValue(provider)],
      );
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Game')),
          ),
        ),
      );
      await settle(tester);
      provider.links.completeError(const ExtensionScreenEnded());
      await settle(tester);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text('Game'), findsOneWidget, reason: 'the game stays up');
      expect(
        find.byType(PlayerScreen, skipOffstage: false),
        findsOneWidget,
        reason: 'the player waits under it',
      );
      expect(
        find.text(l10n.playerNoStreamsFound, skipOffstage: false),
        findsNothing,
      );
      navigator.pop();
      await settle(tester);
      expect(
        find.byType(PlayerScreen, skipOffstage: false),
        findsNothing,
        reason: 'it left once on top',
      );
    },
  );

  testWidgets(
    'with nothing over it, the player leaves at once',
    variant: texturePlatform,
    (tester) async {
      final provider = _Game();
      await pumpPlayer(
        tester,
        pushed: true,
        item: game,
        videoUrl: 'cs3data:cG9rZW1vbg==',
        overrides: [activeProviderProvider.overrideWithValue(provider)],
      );
      provider.links.completeError(const ExtensionScreenEnded());
      await settle(tester);
      expect(find.byType(PlayerScreen, skipOffstage: false), findsNothing);
    },
  );
}
