import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfQrCode;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/features/sync/sync.dart';

void main() {
  test('the link holds the code, and nothing else', () {
    final link = SyncLink.of('K7QM4TXA92RD');
    expect(link, 'skystreamapp://open/settings/backup?code=K7QM4TXA92RD');
    expect(SyncLink.read(Uri.parse(link).queryParameters), (
      code: 'K7QM4TXA92RD',
      server: null,
    ));
    expect(NfQrCode.canHold(link), isTrue);
  });

  test("somebody's own server stands in it too", () {
    final server = ServerAddress.of(
      'https://sync-and-party.a-long-name-of-somebody.workers.dev',
    )!;
    final link = SyncLink.of('K7QM4TXA92RD', server: server);
    expect(SyncLink.read(Uri.parse(link).queryParameters), (
      code: 'K7QM4TXA92RD',
      server: server,
    ));
    expect(NfQrCode.canHold(link), isTrue);
  });

  test('what can’t be a code is none', () {
    for (final query in [
      <String, String>{},
      {'code': ''},
      {'code': 'K7QM4TXA92R'},
      {'code': 'K7QM4TXA92RD2'},
      // No code has a zero.
      {'code': 'K7QM4TXA920D'},
      {'id': 'K7QM4TXA92RD'},
    ]) {
      expect(SyncLink.read(query), isNull, reason: '$query');
    }
    expect(SyncLink.read({'code': 'k7qm-4txa 92rd'})?.code, 'K7QM4TXA92RD');
  });

  test('a code whose server can’t be read is none: it would be asked for at '
      'another', () {
    for (final server in [
      '',
      'ftp://own.example',
      // Only a server at home goes without a key.
      'http://own.example',
      'https://somebody@own.example',
    ]) {
      expect(
        SyncLink.read({'code': 'K7QM4TXA92RD', 'server': server}),
        isNull,
        reason: server,
      );
    }
  });
}
