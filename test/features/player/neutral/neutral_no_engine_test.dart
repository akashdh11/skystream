/// A device whose build has no engine: nothing plays, and the viewer is told.
library;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../vlc_screen_harness.dart';

void main() {
  setUp(() {
    installEngineMocks();
    talker.cleanHistory();
  });
  tearDown(() {
    removeEngineMocks();
    talker.cleanHistory();
  });

  testWidgets(
    'every source is given up at once, with the reason and a way back, and no '
    'server is asked',
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
    (tester) async {
      expect(SkyPlayerPlatform.isRegistered, isFalse);
      var checks = 0;
      await pumpPlayer(
        tester,
        pushed: true,
        // On a TV the remote's own Back is the way.
        isTv: false,
        preloadedStreams: const [
          StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
          StreamResult(url: 'https://b.test/film.m3u8', source: 'B 720p'),
          StreamResult(url: 'https://c.test/film.mpd', source: 'C 480p'),
        ],
        overrides: [
          sourceCheckProvider.overrideWithValue((stream) {
            checks++;
            return goneCheck(stream);
          }),
        ],
      );
      await settle(tester);

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        find.text(
          l10n.playerNoSourcesPlayableWithReason(
            3,
            l10n.playerReasonUnsupported,
          ),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);
      expect(checks, 0);
      expect(
        [
          for (final line in talker.history)
            if ('${line.message}'.contains('No engine is registered'))
              line.message,
        ],
        hasLength(1),
        reason: 'one line for one player',
      );

      await tester.tap(find.byKey(PlayerKeys.startupBack));
      await settle(tester);
      expect(find.byType(PlayerScreen), findsNothing);
    },
  );
}
