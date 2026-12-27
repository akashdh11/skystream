// The pairing's exchange: the values of RFC 9382, appendix B, and what a
// stranger may send.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/data/pairing_exchange.dart';

const _rfc = [
  (
    a: 'server',
    b: 'client',
    w: '2ee57912099d31560b3a44b1184b9b4866e904c49d12ac5042c97dca461b1a5f',
    x: '43dd0fd7215bdcb482879fca3220c6a968e66d70b1356cac18bb26c84a78d729',
    y: 'dcb60106f276b02606d8ef0a328c02e4b629f84f89786af5befb0bc75b6e66be',
    pointA:
        '04a56fa807caaa53a4d28dbb9853b9815c61a411118a6fe516a8798434751470'
        'f9010153ac33d0d5f2047ffdb1a3e42c9b4e6be662766e1eeb4116988ede5f91'
        '2c',
    pointB:
        '0406557e482bd03097ad0cbaa5df82115460d951e3451962f1eaf4367a420676'
        'd09857ccbc522686c83d1852abfa8ed6e4a1155cf8f1543ceca528afb591a1e0'
        'b7',
    key: '0e0672dc86f8e45565d338b0540abe69',
    proofA: '58ad4aa88e0b60d5061eb6b5dd93e80d9c4f00d127c65b3b35b1b5281fee38f0',
    proofB: 'd3e2e547f1ae04f2dbdbf0fc4b79f8ecff2dff314b5d32fe9fcef2fb26dc459b',
  ),
  (
    a: '',
    b: 'client',
    w: '0548d8729f730589e579b0475a582c1608138ddf7054b73b5381c7e883e2efae',
    x: '403abbe3b1b4b9ba17e3032849759d723939a27a27b9d921c500edde18ed654b',
    y: '903023b6598908936ea7c929bd761af6039577a9c3f9581064187c3049d87065',
    pointA:
        '04a897b769e681c62ac1c2357319a3d363f610839c4477720d24cbe32f5fd85f'
        '44fb92ba966578c1b712be6962498834078262caa5b441ecfa9d4a9485720e91'
        '8a',
    pointB:
        '04e0f816fd1c35e22065d5556215c097e799390d16661c386e0ecc84593974a6'
        '1b881a8c82327687d0501862970c64565560cb5671f696048050ca66ca5f8cc7'
        'fc',
    key: '642f05c473c2cd79909f9a841e2f30a7',
    proofA: '47d29e6666af1b7dd450d571233085d7a9866e4d49d2645e2df975489521232b',
    proofB: '3313c5cefc361d27fb16847a91c2a73b766ffa90a4839122a9b70a2f6bd1d6df',
  ),
  (
    a: 'server',
    b: '',
    w: '626e0cdc7b14c9db3e52a0b1b3a768c98e37852d5db30febe0497b14eae8c254',
    x: '07adb3db6bc623d3399726bfdbfd3d15a58ea776ab8a308b00392621291f9633',
    y: 'b6a4fc8dbb629d4ba51d6f91ed1532cf87adec98f25dd153a75accafafedec16',
    pointA:
        '04f88fb71c99bfffaea370966b7eb99cd4be0ff1a7d335caac4211c4afd855e2'
        'e15a873b298503ad8ba1d9cbb9a392d2ba309b48bfd7879aefd0f2cea6009763'
        'b0',
    pointB:
        '040c269d6be017dccb15182ac6bfcd9e2a14de019dd587eaf4bdfd353f031101'
        'e7cca177f8eb362a6e83e7d5e729c0732e1b528879c086f39ba0f31a9661bd34'
        'db',
    key: '005184ff460da2ce59062c87733c299c',
    proofA: 'bc9f9bbe99f26d0b2260e6456e05a86196a3307ec6663a18bf6ac825736533b2',
    proofB: 'c2370e1bf813b086dff0d834e74425a06e6390f48f5411900276dcccc5a297ec',
  ),
  (
    a: '',
    b: '',
    w: '7bf46c454b4c1b25799527d896508afd5fc62ef4ec59db1efb49113063d70cca',
    x: '8cef65df64bb2d0f83540c53632de911b5b24b3eab6cc74a97609fd659e95473',
    y: 'd7a66f64074a84652d8d623a92e20c9675c61cb5b4f6a0063e4648a2fdc02d53',
    pointA:
        '04a65b367a3f613cf9f0654b1b28a1e3a8a40387956c8ba6063e8658563890f4'
        '6ca1ef6a676598889fc28de2950ab8120b79a5ef1ea4c9f44bc98f585634b46d'
        '66',
    pointB:
        '04589f13218822710d98d8b2123a079041052d9941b9cf88c6617ddb2fcc0494'
        '662eea8ba6b64692dc318250030c6af045cb738bc81ba35b043c3dcb46adf6f5'
        '8d',
    key: 'fc6374762ba5cf11f4b2caa08b2cd1b9',
    proofA: 'dfb4db8d48ae5a675963ea5e6c19d98d4ea028d8e898dad96ea19a80ade95dca',
    proofB: 'd0f0609d1613138d354f7e95f19fb556bf52d751947241e8c7118df5ef0ae175',
  ),
];

Uint8List _bytes(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

BigInt _number(String hex) => BigInt.parse(hex, radix: 16);

(PairingExchange phone, PairingExchange host) _pair(
  String typed,
  String shown,
) {
  PairingExchange side(String code, {required bool isPhone}) => PairingExchange(
    secret: PairingSecret.of(code, hostId: 'tv'),
    isPhone: isPhone,
    phoneId: 'phone',
    hostId: 'tv',
  );
  return (side(typed, isPhone: true), side(shown, isPhone: false));
}

void main() {
  for (final (index, it) in _rfc.indexed) {
    test('the values of RFC 9382, set ${index + 1}', () {
      PairingExchange side({required bool isPhone}) => PairingExchange(
        secret: PairingSecret.ofNumber(_number(it.w)),
        isPhone: isPhone,
        phoneId: it.a,
        hostId: it.b,
        scalar: _number(isPhone ? it.x : it.y),
      );
      final phone = side(isPhone: true);
      final host = side(isPhone: false);
      expect(phone.point, _bytes(it.pointA));
      expect(host.point, _bytes(it.pointB));

      final atPhone = phone.agree(host.point)!;
      final atHost = host.agree(phone.point)!;
      for (final agreed in [atPhone, atHost]) {
        expect(agreed.key, _bytes(it.key));
      }
      expect(atPhone.own, _bytes(it.proofA));
      expect(atHost.own, _bytes(it.proofB));
      expect(atHost.isConfirmedBy(atPhone.own), isTrue);
      expect(atPhone.isConfirmedBy(atHost.own), isTrue);
    });
  }

  test('the same digits agree, and other digits do not', () {
    for (final (typed, isSame) in [('482916', true), ('482917', false)]) {
      final (phone, host) = _pair(typed, '482916');
      final atPhone = phone.agree(host.point)!;
      final atHost = host.agree(phone.point)!;
      expect(atHost.isConfirmedBy(atPhone.own), isSame, reason: typed);
      expect(atPhone.isConfirmedBy(atHost.own), isSame, reason: typed);
      expect(sameBytes(atPhone.key, atHost.key), isSame, reason: typed);
      // One side's own proof, sent back, proves nothing.
      expect(atHost.isConfirmedBy(atHost.own), isFalse);
    }
  });

  test('the digits of one device open no other', () {
    expect(
      PairingExchange(
        secret: PairingSecret.of('482916', hostId: 'tv'),
        isPhone: true,
        phoneId: '',
        hostId: '',
        scalar: BigInt.one,
      ).point,
      isNot(
        PairingExchange(
          secret: PairingSecret.of('482916', hostId: 'mac'),
          isPhone: true,
          phoneId: '',
          hostId: '',
          scalar: BigInt.one,
        ).point,
      ),
    );
  });

  test('what is no point of the curve is refused', () {
    final (phone, host) = _pair('482916', '482916');
    final good = host.point;
    final beside = Uint8List.fromList(good)..[64] ^= 1;
    for (final (what, bytes) in [
      ('nothing', Uint8List(0)),
      ('the point at infinity', Uint8List(1)),
      ('zeros', Uint8List(65)..[0] = 4),
      ('beside the curve', beside),
      ('too short', Uint8List.sublistView(good, 0, 64)),
      ('compressed', Uint8List.fromList([2, ...good.sublist(1, 33)])),
      (
        'numbers past the field',
        Uint8List.fromList([4, ...List.filled(64, 0xff)]),
      ),
    ]) {
      expect(phone.agree(bytes), isNull, reason: what);
    }
    expect(phone.agree(good), isNotNull);
  });

  test('a printed secret says nothing of the digits', () {
    final (phone, _) = _pair('482916', '482916');
    for (final it in [PairingSecret.of('482916', hostId: 'tv'), phone]) {
      expect('$it'.contains(RegExp('[0-9]')), isFalse);
    }
  });
}
