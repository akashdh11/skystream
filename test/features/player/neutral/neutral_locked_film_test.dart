/// What the person reads of a protected film that the engine can't unlock.
library;

import 'package:flutter/widgets.dart' show Locale, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

/// Its licence server refuses it.
const _refused = StreamResult(
  url: 'https://a.test/film.mpd',
  source: 'A',
  licenseUrl: 'https://l.test/get',
  drmKind: DrmKind.widevine,
);

/// Its key comes from a server.
final _asked = StreamResult(
  url: 'https://c.test/film.mpd',
  source: 'C',
  licenseUrl: 'https://l.test/get',
  drmKind: DrmKind.clearKey,
  drmKid: '1' * 32,
);

/// The keys it brings are not the film's.
final _wrongKeys = StreamResult(
  url: 'https://b.test/film.mpd',
  source: 'B',
  drmKid: '1' * 32,
  drmKey: '2' * 32,
);

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// The screen after the engine couldn't unlock any of [links].
  Future<void> failAll(WidgetTester tester, List<StreamResult> links) async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
    engine = FakePlayerEngine();
    await http.runWithClient(
      () => pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: links,
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      ),
      () => MockClient(
        (request) async => request.url.host == 'l.test'
            ? http.Response('${'1' * 32}:${'3' * 32}', 200)
            : http.Response('', 404),
      ),
    );
    for (final link in links) {
      expect(opens(engine).last, startsWith('open:${link.url}'));
      engine.fail(FailureKind.drm);
      await settle(tester);
    }
    expect(opens(engine), hasLength(links.length), reason: 'none is retried');
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets(
    'the page that comes when its licence server refuses it says so',
    variant: texturePlatform,
    (tester) async {
      await failAll(tester, const [_refused]);
      expect(
        find.text(
          l10n.playerNoSourcesPlayableWithReason(
            1,
            l10n.playerDrmLicenceServer,
          ),
        ),
        findsOneWidget,
      );
      await leave(tester);
    },
  );

  testWidgets(
    'and when the key that a server gave does not fit',
    variant: texturePlatform,
    (tester) async {
      await failAll(tester, [_asked]);
      expect((engine.lastSource! as RemoteSource).clearKeys, isNotEmpty);
      expect(
        find.text(
          l10n.playerNoSourcesPlayableWithReason(
            1,
            l10n.playerDrmLicenceServer,
          ),
        ),
        findsOneWidget,
      );
      await leave(tester);
    },
  );

  testWidgets(
    'each row says its own reason: no server is blamed for keys that came with '
    'the link',
    variant: texturePlatform,
    (tester) async {
      await failAll(tester, [_refused, _wrongKeys]);
      expect(
        find.text(
          l10n.playerNoSourcesPlayableWithReason(2, l10n.playerDrmUnknown),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.playerDrmLicenceServer), findsOneWidget);
      expect(find.text(l10n.playerDrmUnknown), findsOneWidget);
      expect(find.textContaining(l10n.playerReasonPlaybackError), findsNothing);
      await leave(tester);
    },
  );
}
