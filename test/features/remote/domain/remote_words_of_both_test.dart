// What a phone and a device say to each other, keep, and put into a link: each
// comes over as it was sent, and what another device sends is never taken as it
// stands.
import 'dart:convert';
import 'dart:io' show InternetAddress;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/features/remote/domain/home_address.dart';
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';

Map<String, Object?> _over(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

Uint8List _key(int fill) => Uint8List(32)..fillRange(0, 32, fill);

void main() {
  test('each order comes over as it was sent', () {
    for (final order in const <RemoteOrder>[
      HelloOrder(name: 'My phone'),
      PingOrder(),
      KeyOrder(RemoteKey.left, isDown: true),
      KeyOrder(RemoteKey.ok, isDown: false),
      ButtonOrder(RemoteButton.search),
      FilmActOrder(FilmOrder.pause),
      JumpByOrder(Duration(seconds: -10)),
      JumpToOrder(Duration(milliseconds: 90500)),
      SubtitleOrder('2'),
      SubtitleOrder(null),
      AudioOrder('1'),
      VolumeOrder(40),
      TextOrder('ವಿಸ್ತರಣೆ', isDone: true),
      TextOrder('a password', only: 4),
      PlayOrder(3, SharedTitle(name: 'Glass Harbor', isFilm: true, tmdbId: 7)),
      PlayOrder(
        4,
        SharedTitle(name: 'Glass Harbor', isFilm: true),
        left: PlaceLeft(Duration(milliseconds: 90500), ago: Duration(hours: 2)),
      ),
    ]) {
      final json = _over(order.toJson());
      final back = RemoteOrder.fromJson(json);
      expect(back.runtimeType, order.runtimeType);
      expect(back!.toJson(), order.toJson());
    }
  });

  test(
    'where a film was left goes as an age, and what is no such place is left '
    'out while the title plays',
    () {
      const title = SharedTitle(name: 'Glass Harbor', isFilm: true);
      const place = Duration(minutes: 31);
      Object? left(Duration ago) => PlayOrder(
        1,
        title,
        left: PlaceLeft(place, ago: ago),
      ).toJson()['left'];
      expect(left(const Duration(hours: 1)), {'at': 1860000, 'ago': 3600});
      // The phone's clock was put back since.
      expect(left(const Duration(hours: -1)), {'at': 1860000, 'ago': 0});

      for (final wrong in [
        null,
        'here',
        <String, Object?>{},
        {'at': 5},
        {'at': -5, 'ago': 5},
        {'at': 5, 'ago': -5},
        {'at': 5.5, 'ago': 5},
        {'at': 1 << 60, 'ago': 5},
        {'at': 5, 'ago': 1 << 60},
      ]) {
        final json = {...const PlayOrder(1, title).toJson(), 'left': wrong};
        final back = RemoteOrder.fromJson(json);
        expect(back, isA<PlayOrder>(), reason: '$wrong');
        expect((back! as PlayOrder).left, isNull, reason: '$wrong');
      }
    },
  );

  test('each piece of news comes over as it was sent', () {
    for (final news in <RemoteNews>[
      const HelloNews(name: 'Living room TV', isTv: true),
      const PongNews(),
      const FilmNews(null),
      const FilmNews(
        RemoteFilm(
          name: 'Glass Harbor',
          line: 'S2 E4',
          length: Duration(minutes: 40),
          hasNext: true,
          picture: 3,
        ),
      ),
      const PaceNews(
        stage: RemoteStage.ready,
        plays: false,
        rate: 1.5,
        place: Duration(milliseconds: 4200),
        loadedTo: Duration(minutes: 2),
      ),
      const TracksNews(
        subtitles: [RemoteTrack(id: '0', name: 'English', isOn: true)],
        audio: [RemoteTrack(id: '0', name: 'Hindi')],
      ),
      const VolumeNews(level: 30, most: 130),
      const VolumeNews.none(),
      const FieldNews(isOpen: true, text: 'har'),
      const FieldNews(isOpen: true, isHidden: true, number: 4),
      const FieldNews(isOpen: false),
      PictureNews(3, at: 0, of: 4, bytes: _key(1).sublist(0, 4)),
      const PlayNews(3, isTaken: true),
    ]) {
      final json = _over(news.toJson());
      final back = RemoteNews.fromJson(json);
      expect(back.runtimeType, news.runtimeType);
      expect(back!.toJson(), news.toJson());
    }
  });

  test('what is no word of ours is none', () {
    // Each beside one that is right but for that.
    for (final (right, wrong) in <(Map<String, Object?>, Map<String, Object?>)>[
      ({'t': 'ping'}, {'t': 'format the disk'}),
      ({'t': 'ping'}, {'t': 7}),
      ({'t': 'ping'}, {}),
      (
        {'t': 'key', 'key': 'ok', 'down': true},
        {'t': 'key', 'key': 'power', 'down': true},
      ),
      ({'t': 'volume', 'level': 30}, {'t': 'volume', 'level': 'loud'}),
      ({'t': 'volume', 'level': 30}, {'t': 'volume', 'level': -1}),
      ({'t': 'jump', 'by': -10}, {'t': 'jump', 'by': -(1 << 62)}),
      ({'t': 'jump', 'by': 10}, {'t': 'jump', 'by': 1 << 62}),
      ({'t': 'jump', 'to': 60000}, {'t': 'jump', 'to': 1 << 62}),
      ({'t': 'jump', 'to': 0}, {'t': 'jump', 'to': -1}),
      (
        {'t': 'text', 'text': 'a' * kMostTyped, 'done': false},
        {'t': 'text', 'text': 'a' * (kMostTyped + 1), 'done': false},
      ),
      (
        {'t': 'text', 'text': 'a', 'done': false, 'only': 4},
        {'t': 'text', 'text': 'a', 'done': false, 'only': 'any'},
      ),
      (
        {
          't': 'play',
          'no': 1,
          'title': const SharedTitle(
            name: 'Glass Harbor',
            isFilm: true,
          ).toJson(),
        },
        {'t': 'play', 'no': 1, 'title': 'Glass Harbor'},
      ),
    ]) {
      expect(RemoteOrder.fromJson(right), isNotNull, reason: '$right');
      expect(RemoteOrder.fromJson(wrong), isNull, reason: '$wrong');
    }
    const piece = {'t': 'picture', 'no': 1, 'at': 0, 'of': 3, 'data': 'AAAA'};
    expect(RemoteNews.fromJson(piece), isNotNull);
    expect(RemoteNews.fromJson({...piece, 'data': '%'}), isNull);
  });

  test('a name from the other side fits on one line', () {
    expect(nameOf('  Living\nroom\u202e TV '), 'Living room TV');
    expect(nameOf('a' * 500)!.length, kMostNamed);
    expect(nameOf('\n'), isNull);
    expect(nameOf(7), isNull);
    // What nobody sees goes, but for what joins two letters into one sign.
    expect(nameOf('Living\u200b\u2060 room\u3164 TV'), 'Living room TV');
    expect(nameOf('ರ್\u200dಯ'), 'ರ್\u200dಯ');
  });

  test('two names that look alike are taken for one', () {
    for (final other in [
      'living room tv',
      'Living  room TV',
      'Living\u200c room TV',
      'Living\u2800room\ufe0f TV',
    ]) {
      expect(looksLikeName('Living room TV', other), isTrue);
    }
    expect(looksLikeName('Living room TV', 'Living room TV 2'), isFalse);
  });

  test('the pairings are kept whole, the newest first, and not without '
      'end', () {
    var pairings = RemotePairings.fresh();
    for (var i = 0; i < RemotePairings.most + 3; i++) {
      pairings = pairings
          .withPhone(PairedPhone(id: 'p$i', name: 'Phone $i', key: _key(i)))
          .withDevice(
            PairedDevice(
              id: 'd$i',
              name: 'TV $i',
              isTv: i.isEven,
              address: '192.168.1.$i',
              port: 40000 + i,
              key: _key(i),
            ),
          );
    }
    final kept = RemotePairings.decode(pairings.encode())!;
    expect(kept.id, pairings.id);
    expect(kept.phones, hasLength(RemotePairings.most));
    expect(kept.devices.first.id, 'd14');
    expect(kept.devices.first.isTv, isTrue);
    expect(kept.devices.first.port, 40014);
    expect(kept.devices.first.key.every((byte) => byte == 14), isTrue);
    expect(kept.withoutDevice('d14').devices.first.id, 'd13');
    expect(kept.withoutPhone('p14').phones.first.id, 'p13');
    expect(RemotePairings.fresh().id, isNot(pairings.id));
    for (final broken in [null, '', '{', '[]', '{"id": 7}']) {
      expect(RemotePairings.decode(broken), isNull);
    }
    // Nothing of a pairing gets into a log.
    expect('$kept ${kept.phones} ${kept.devices}', isNot(contains('192.168')));
  });

  group('an invitation', () {
    const invitation = RemoteInvitation(
      id: 'c0ffee',
      name: 'Living room TV',
      addresses: ['192.168.1.20', '10.0.0.4'],
      port: 40123,
      digits: '048291',
    );

    test('comes back out of its link', () {
      final link = Uri.parse(invitation.link());
      expect(link.scheme, 'skystreamapp');
      expect(link.path, RemoteInvitation.path);
      final back = RemoteInvitation.of(link.queryParameters)!;
      expect(back.id, invitation.id);
      expect(back.name, invitation.name);
      expect(back.addresses, invitation.addresses);
      expect(back.port, invitation.port);
      expect(back.digits == invitation.digits, isTrue);
      expect('$invitation', isNot(contains('048')));
    });

    test('goes without the name where that would be too long', () {
      final link = invitation.link(fits: (link) => !link.contains('name'));
      final back = RemoteInvitation.of(Uri.parse(link).queryParameters)!;
      expect(back.name, isNull);
      expect(back.id, invitation.id);
    });

    test('is none where it leads out of the home or lacks a part', () {
      Map<String, String> query([Map<String, String> other = const {}]) => {
        ...Uri.parse(invitation.link()).queryParameters,
        ...other,
      };
      expect(RemoteInvitation.of(query()), isNotNull);
      for (final other in const [
        {'at': '8.8.8.8'},
        {'at': 'example.com'},
        // The phone itself, where another app may wait.
        {'at': '127.0.0.1'},
        {'at': ''},
        {'port': '0'},
        {'port': '99999'},
        {'code': '12345'},
        {'code': '12345a'},
        {'id': ''},
      ]) {
        expect(RemoteInvitation.of(query(other)), isNull, reason: '$other');
      }
    });

    test('digits are read in the letters of any keyboard', () {
      expect(RemoteInvitation.digitsIn('48 29-16'), '482916');
      expect(RemoteInvitation.digitsIn('४८२९१६'), '482916');
      expect(RemoteInvitation.digitsIn('೪೮೨೯೧೬'), '482916');
      expect(RemoteInvitation.digitsIn('٤٨٢٩١٦'), '482916');
      expect(RemoteInvitation.digitsIn('4829167'), '482916');
      expect(RemoteInvitation.digitsIn('abc'), '');
    });
  });

  test('of its addresses a device names the one a phone can reach first', () {
    List<String> of(List<(String, String)> networks) => homeAddressesOf([
      for (final (network, address) in networks)
        (network: network, address: InternetAddress(address)),
    ]);
    expect(
      of([
        ('lo0', '127.0.0.1'),
        ('bridge100', '10.211.55.2'),
        ('utun4', '10.8.0.2'),
        ('en5', '169.254.3.4'),
        ('en0', '192.168.1.20'),
        ('pdp_ip0', '100.64.0.7'),
      ]),
      ['192.168.1.20', '169.254.3.4', '10.211.55.2', '10.8.0.2'],
    );
    expect(
      of([
        ('vEthernet (WSL)', '172.20.0.1'),
        ('VMware Network Adapter VMnet8', '192.168.80.1'),
        ('Wi-Fi', '192.168.1.21'),
        ('Ethernet', '192.168.1.22'),
      ]),
      ['192.168.1.21', '192.168.1.22', '172.20.0.1', '192.168.80.1'],
    );
    expect(of([('wlan0', '8.8.8.8')]), isEmpty);
  });

  test('a typed address is one of a home network with its port', () {
    expect(homePlaceOf(' 192.168.1.20:40123 '), (
      address: '192.168.1.20',
      port: 40123,
    ));
    for (final text in const [
      '192.168.1.20',
      '192.168.1.20:',
      '192.168.1.20:70000',
      '93.184.216.34:443',
      '127.0.0.1:40123',
      'tv.local:40123',
      '',
    ]) {
      expect(homePlaceOf(text), isNull, reason: text);
    }
  });
}
