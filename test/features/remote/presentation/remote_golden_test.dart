// The remote's pictures: "Phone remote" on a TV, a computer and a phone, and the
// remote with its arrows and with an episode on the TV. The masters are drawn on
// ARM Linux alone (`tool/goldens.sh`); a Mac skips them.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, skipGoldens;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/remote/domain/remote_message.dart';

import '../../../support/app_golden.dart';
import '../../../support/pump_router_app.dart';
import '../support/remote_pages.dart';

void main() {
  setUpAll(loadAppTestFonts);

  for (final (preset, isTv) in [
    (FormFactorPreset.tv, true),
    (FormFactorPreset.desktop, false),
  ]) {
    testWidgets('golden: phone remote, ${preset.name}', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: preset,
        location: remotePage,
        overrides: hostOverrides(
          FakeHost(openHost),
          phones: [phoneAsha, phoneNameless],
          isTv: isTv,
        ),
      );
      await app.container
          .read(preferencesProvider)
          .set(PrefKeys.phoneRemote, true);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(WidgetsApp).first,
        matchesGoldenFile('goldens/remote_page_${preset.name}.png'),
      );
    }, skip: skipGoldens);
  }

  testWidgets('golden: phone remote, a phone', (tester) async {
    await pumpRouterApp(
      tester,
      location: remotePage,
      overrides: phoneOverrides(
        FakeSession(connected()),
        devices: [pairedTv],
        found: [foundMac],
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(WidgetsApp).first,
      matchesGoldenFile('goldens/remote_page_phone.png'),
    );
  }, skip: skipGoldens);

  for (final (name, state) in [
    ('arrows', connected()),
    ('film', playingRemote),
    (
      'film_voices',
      connected(
        film: playingRemote.film,
        pace: playingRemote.pace,
        tracks: const TracksNews(
          subtitles: [RemoteTrack(id: '0', name: 'English', isOn: true)],
          audio: [
            RemoteTrack(id: '0', name: 'English', isOn: true),
            RemoteTrack(id: '1', name: 'Kannada'),
          ],
        ),
      ),
    ),
  ]) {
    for (final (side, preset, direction) in [
      ('phone', FormFactorPreset.phonePortrait, TextDirection.ltr),
      ('phone_rtl', FormFactorPreset.phonePortrait, TextDirection.rtl),
      ('phone_sideways', FormFactorPreset.phoneLandscape, TextDirection.ltr),
      ('tablet', FormFactorPreset.tabletPortrait, TextDirection.ltr),
    ]) {
      if (name == 'film_voices' && side != 'phone') continue;
      testWidgets('golden: the remote, $name, $side', (tester) async {
        await pumpRemote(
          tester,
          state,
          preset: preset,
          textDirection: direction,
        );
        await expectLater(
          find.byType(WidgetsApp).first,
          matchesGoldenFile('goldens/remote_${name}_$side.png'),
        );
      }, skip: skipGoldens);
    }
  }
}
