// What the sync's rows, toasts and questions call the devices and add-ons of
// others.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sync.dart' show SyncDeviceKind;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/features/sync/presentation/sync_words.dart';
import 'package:skystream/l10n/generated/app_localizations_ar.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

void main() {
  test('a name keeps its own direction on a page from right to left', () {
    final (ar, en) = (AppLocalizationsAr(), AppLocalizationsEn());
    expect(syncDeviceName(en, 'TV (2)', SyncDeviceKind.tv), 'TV (2)');
    expect(
      syncDeviceName(ar, 'TV (2)', SyncDeviceKind.tv),
      '\u2068TV (2)\u2069',
    );
    expect(syncNames(en, ['Nimbus+', 'Made-up']), 'Nimbus+, Made-up');
    expect(
      syncNames(ar, ['Nimbus+', 'Made-up']),
      '\u2068Nimbus+\u2069، \u2068Made-up\u2069',
    );
  });

  test('a server is called what somebody can type to get there', () {
    final l10n = AppLocalizationsEn();
    for (final (address, name) in [
      ('https://own.example', 'own.example'),
      ('https://own.example:8443', 'own.example:8443'),
      ('http://nas.local:8787', 'nas.local:8787'),
      ('https://nas.local:8787', 'https://nas.local:8787'),
    ]) {
      final server = ServerAddress.of(address)!;
      expect(serverName(l10n, server), name);
      expect(ServerAddress.of(name), server);
    }
  });

  test('a device without a name is called by its kind', () {
    final l10n = AppLocalizationsEn();
    expect(syncDeviceName(l10n, '', SyncDeviceKind.phone), l10n.syncPhone);
    expect(
      syncDeviceName(l10n, '', SyncDeviceKind.computer),
      l10n.syncComputer,
    );
  });
}
