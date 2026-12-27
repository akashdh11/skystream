// The link that leads into a party on somebody's own server.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfQrCode;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/features/party/party.dart' show PartyInvitation;

void main() {
  final server = ServerAddress.of('https://party.somebody.workers.dev')!;
  final invitation = PartyInvitation('M4K7PX2Q', server);

  void expectIt(PartyInvitation? found) {
    expect(found?.code, 'M4K7PX2Q');
    expect(found?.server, server);
  }

  test('it has the code and the server in it, and fits into a picture', () {
    final link = invitation.link;
    expect(link, startsWith('skystreamapp://open/settings/general?'));
    expectIt(PartyInvitation.inQuery(Uri.parse(link).queryParameters));
    expect(NfQrCode.canHold(link), isTrue);
    expect('$invitation', isNot(contains('M4K7')));
    expect('$invitation', isNot(contains('somebody')));
  });

  test('it is found in the message that it came in', () {
    final link = invitation.link;
    for (final text in [
      link,
      ' $link\n',
      'Watch Glass Harbor with me. Open this link: $link',
      '($link)',
      '“$link”.',
      '$link. See you!',
      'مرحبا $link،',
    ]) {
      expectIt(PartyInvitation.find(text));
    }
  });

  test('what isn’t whole is none', () {
    for (final text in [
      '',
      'M4K7 PX2Q',
      'https://party.somebody.workers.dev',
      'skystreamapp://open/settings/general',
      'skystreamapp://open/settings/general?party=M4K7PX2Q',
      'skystreamapp://open/settings/general?server=https%3A%2F%2Fown.example',
      'skystreamapp://open/settings/general?server=http%3A%2F%2Fown.example&party=M4K7PX2Q',
      'skystreamapp://open/settings/general?server=https%3A%2F%2Fown.example&party=M4K7',
      'skystreamapp://open/settings/general?server=%FF&party=M4K7PX2Q',
      'skystreamapp://open/settings/backup?server=https%3A%2F%2Fown.example&party=M4K7PX2Q',
    ]) {
      expect(PartyInvitation.find(text), isNull, reason: text);
    }
  });
}
