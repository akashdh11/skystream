// The open port of a device that a phone steers: who is let in, by what, and how
// often a stranger may guess. Over real sockets on this machine.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/data/pairing_exchange.dart';
import 'package:skystream/features/remote/data/remote_host.dart';
import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/domain/home_address.dart';

final class _Phones implements PairedPhones {
  final Map<String, Uint8List> keys = {};

  @override
  Uint8List? keyOf(String phoneId) => keys[phoneId];

  /// What writing one down waits for.
  Future<void>? writes;

  @override
  Future<void> keep(String phoneId, Uint8List key) async {
    await writes;
    keys[phoneId] = key;
  }
}

final class _Rig {
  _Rig._(this.wait) {
    host = RemoteHost(
      id: 'tv',
      phones: phones,
      onLine: (phoneId, line) => lines.add((phoneId, line)),
      wait: wait,
      from: (socket) {
        // As the app asks it, which fails for one that is gone again.
        socket.remoteAddress;
        _taken++;
        return InternetAddress(from);
      },
    );
  }

  static Future<_Rig> start({
    Duration wait = const Duration(seconds: 5),
    bool isPairing = true,
  }) async {
    final rig = _Rig._(wait);
    rig.port = await rig.host.open(port: 0);
    addTearDown(rig.host.close);
    if (isPairing) rig.host.startPairing();
    return rig;
  }

  final Duration wait;
  final phones = _Phones();
  final List<(String, SealedLine)> lines = [];
  late final RemoteHost host;
  late final int port;

  /// Where the next connections come from, as the host sees it.
  String from = '192.168.0.20';
  int _taken = 0;

  /// The host's end of the [count]th line.
  Future<SealedLine> line(int count) async {
    while (lines.length < count) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return lines[count - 1].$2;
  }

  Future<RemoteWire> connect() async {
    final before = _taken;
    final wire = RemoteWire(
      await Socket.connect(InternetAddress.loopbackIPv4, port),
    );
    addTearDown(wire.close);
    // [from] counts as the host takes the connection.
    while (_taken == before) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return wire;
  }

  /// So many tries of [address] that come to nothing; what the last was told.
  Future<Map<String, Object?>?> waste(
    int tries, {
    required String address,
  }) async {
    final own = from;
    from = address;
    Map<String, Object?>? told;
    for (var i = 0; i < tries; i++) {
      final wire = await connect();
      wire.sendOpen({'v': 1, 'want': 'pair', 'id': 'stranger', 'point': ''});
      told = await wire.nextOpen(within: wait);
    }
    from = own;
    return told;
  }

  /// A phone at [address] has begun with the digits shown, or with [digits]: what
  /// it is told once it goes on.
  Future<Future<Map<String, Object?>?> Function()> begin(
    String address, {
    String? digits,
    String phoneId = 'phone',
  }) async {
    final own = from;
    from = address;
    final exchange = pairingWith(
      'tv',
      phoneId: phoneId,
      digits: digits ?? host.digits!,
    );
    final wire = await connect();
    from = own;
    wire.sendOpen({
      'v': 1,
      'want': 'pair',
      'id': phoneId,
      'point': base64Encode(exchange.point),
    });
    final point = bytesOf((await wire.nextOpen(within: wait))!['point']);
    return () {
      wire.sendOpen({'proof': base64Encode(exchange.agree(point!)!.own)});
      return wire.nextOpen(within: wait);
    };
  }

  Future<(Uint8List?, RemoteRefusal?)> pair(
    RemoteWire wire, {
    String? digits,
    String phoneId = 'phone',
  }) => pairAsPhone(
    wire,
    pairingWith('tv', phoneId: phoneId, digits: digits ?? host.digits!),
    phoneId: phoneId,
  );

  /// A phone that is on the list already.
  Uint8List knows(String phoneId) => phones.keys[phoneId] = randomBytes(32);

  /// Digits that are not the ones shown.
  String get wrong => host.digits == '000000' ? '000001' : '000000';

  Future<(SealedLine?, RemoteRefusal?)> open(
    RemoteWire wire,
    Uint8List key, {
    String phoneId = 'phone',
  }) => openAsPhone(wire, phoneId: phoneId, hostId: 'tv', key: key);
}

void main() {
  test('a phone pairs by the digits and has a line at once, and later by its '
      'key', () async {
    final rig = await _Rig.start();
    final digits = rig.host.digits!;
    expect(digits, matches(RegExp(r'^[0-9]{6}$')));

    final wire = await rig.connect();
    final (key, refusal) = await rig.pair(wire);
    expect(refusal, isNull);
    expect(sameBytes(key!, rig.phones.keys['phone']!), isTrue);
    expect(rig.host.digits, isNot(digits), reason: 'they pair one phone');

    final (first, _) = await rig.open(wire, key);
    first!.send({'t': 'key', 'k': 'ok'});
    final onHost = await rig.line(1);
    expect(await onHost.next(), {'t': 'key', 'k': 'ok'});
    onHost.send({'t': 'state', 'name': 'ವಿಸ್ತರಣೆ'});
    expect(await first.next(), {'t': 'state', 'name': 'ವಿಸ್ತರಣೆ'});

    // Later, with no digits on the screen.
    rig.host.stopPairing();
    final (second, _) = await rig.open(await rig.connect(), key);
    second!.send({'t': 'ping'});
    expect(await (await rig.line(2)).next(), {'t': 'ping'});
    // The phone's older line has made place.
    expect(await first.next(), isNull);
  });

  test('five wrong tries of an address bring other digits; after three times '
      'five it is turned away, and the digits stay for the others', () async {
    final rig = await _Rig.start();
    // A guess is one of a million: these are what keeps it so.
    expect(
      (RemoteHost.triesPerDigits, RemoteHost.triesOfOne, RemoteHost.triesOfAll),
      (5, 15, 45),
    );
    for (var i = 1; i <= RemoteHost.triesOfOne; i++) {
      final digits = rig.host.digits;
      expect(rig.host.isSpent, isFalse);
      expect(digits, isNotNull);
      final (key, refusal) = await rig.pair(
        await rig.connect(),
        digits: rig.wrong,
      );
      expect(key, isNull);
      expect(refusal, RemoteRefusal.digits);
      final isOther = rig.host.digits != digits;
      expect(
        isOther,
        i % RemoteHost.triesPerDigits == 0 && i < RemoteHost.triesOfOne,
        reason: 'after $i tries',
      );
    }
    final digits = rig.host.digits;
    expect(rig.host.isSpent, isTrue, reason: 'others can be asked for');
    // The right digits don't help it any more.
    expect(await rig.pair(await rig.connect()), (null, RemoteRefusal.closed));
    expect(rig.phones.keys, isEmpty);
    expect(rig.host.digits == digits, isTrue, reason: 'they stay');

    // Another address has all of its own, and its pairing gives none back.
    rig.from = '192.168.0.21';
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
    rig.from = '192.168.0.20';
    expect(await rig.pair(await rig.connect()), (null, RemoteRefusal.closed));

    // The page is opened again.
    rig.host
      ..stopPairing()
      ..startPairing();
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
  });

  test('a stranger with many addresses has as many tries as all have together, '
      'and then there are no digits', () async {
    final rig = await _Rig.start();
    for (var i = 0; i < RemoteHost.triesOfAll; i++) {
      expect(rig.host.isSpent, isFalse, reason: 'after $i tries');
      expect(rig.host.digits, isNotNull);
      // Never five of one, so that the digits stay as long as they can.
      await rig.waste(1, address: '192.168.0.${100 + i ~/ 4}');
    }
    expect(rig.host.isSpent, isTrue);
    expect(rig.host.digits, isNull);
    expect(await rig.pair(await rig.connect(), digits: '482916'), (
      null,
      RemoteRefusal.closed,
    ));
    rig.host.startPairing();
    expect(rig.host.isSpent, isFalse);
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
  });

  test(
    'tries that are begun at once are no more than there are, of one address '
    'and of all together',
    () async {
      final rig = await _Rig.start();
      const closed = {'no': 'closed'};
      await rig.waste(RemoteHost.triesOfOne - 1, address: '192.168.0.20');
      await rig.begin('192.168.0.20', digits: rig.wrong);
      // While that one is still open.
      expect(await rig.waste(1, address: '192.168.0.20'), closed);

      rig.host.startPairing();
      for (var i = 0; i < RemoteHost.triesOfAll - 1; i++) {
        await rig.waste(1, address: '192.168.0.${100 + i ~/ 4}');
      }
      await rig.begin('192.168.0.21', digits: rig.wrong);
      expect(rig.host.digits, isNotNull);
      expect(await rig.waste(1, address: '192.168.0.22'), closed);
    },
  );

  test('a pairing gives its own address all of its tries back', () async {
    final rig = await _Rig.start();
    for (var i = 0; i < 2; i++) {
      await rig.waste(RemoteHost.triesOfOne - 1, address: rig.from);
      expect((await rig.pair(await rig.connect())).$1, isNotNull);
    }
  });

  test('digits pair one phone, also when two had them right at once', () async {
    final rig = await _Rig.start();
    final written = Completer<void>();
    rig.phones.writes = written.future;
    final digits = rig.host.digits;
    final one = await rig.begin('192.168.0.20', phoneId: 'one');
    final other = await rig.begin('192.168.0.21', phoneId: 'other');
    final first = one();
    while (rig.host.digits == digits) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    // The first is still being written down.
    expect(await other(), {'no': 'digits'});
    written.complete();
    expect((await first)!.keys, ['proof']);
    expect(rig.phones.keys.keys, ['one']);
  });

  test(
    'digits that others have changed already are not changed once more by one '
    'that was on its way',
    () async {
      final rig = await _Rig.start();
      await rig.waste(RemoteHost.triesPerDigits - 1, address: '192.168.0.20');
      final fifth = await rig.begin('192.168.0.20', digits: rig.wrong);
      await rig.waste(RemoteHost.triesPerDigits, address: '192.168.0.99');
      final digits = rig.host.digits;
      expect(await fifth(), {'no': 'digits'});
      // Its end is behind it once it may begin again.
      await rig.begin('192.168.0.20', digits: rig.wrong);
      expect(rig.host.digits == digits, isTrue);
    },
  );

  test(
    'one that is on its way as all tries are used up hears that there are no '
    'digits',
    () async {
      final rig = await _Rig.start();
      final last = await rig.begin('192.168.0.20');
      for (var i = 0; i < RemoteHost.triesOfAll - 1; i++) {
        await rig.waste(1, address: '192.168.0.${100 + i ~/ 4}');
      }
      expect(rig.host.digits, isNull);
      expect(await last(), {'no': 'closed'});
      expect(rig.phones.keys, isEmpty);
    },
  );

  test("somebody else's wrong tries bring other digits while a phone is on its "
      'way: it is told that they are others', () async {
    final rig = await _Rig.start();
    final goOn = await rig.begin('192.168.0.20');
    await rig.waste(RemoteHost.triesPerDigits, address: '192.168.0.99');
    expect(await goOn(), {'no': 'digits'});
    expect(rig.phones.keys, isEmpty);
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
  });

  test('who begins a pairing and goes away has had a try', () async {
    final rig = await _Rig.start();
    final digits = rig.host.digits;
    final point = PairingExchange(
      secret: PairingSecret.of('000000', hostId: 'tv'),
      isPhone: true,
      phoneId: 'phone',
      hostId: 'tv',
    ).point;
    for (var i = 0; i < RemoteHost.triesPerDigits; i++) {
      final wire = await rig.connect();
      wire.sendOpen({
        'v': 1,
        'want': 'pair',
        'id': 'phone',
        'point': base64Encode(point),
      });
      // The host has shown its half, and nothing that says what was wrong.
      expect((await wire.nextOpen(within: rig.wait))!.keys, ['point']);
      wire.close();
      // The next one isn't turned away for this one.
      while (rig.host.digits == digits && i == RemoteHost.triesPerDigits - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(rig.host.digits, isNot(digits));
  });

  test('two at once from one address: the second is told to wait, at no cost, '
      'and nobody else has to', () async {
    final rig = await _Rig.start();
    final slow = await rig.begin(rig.from, digits: rig.wrong);
    for (var i = 0; i < RemoteHost.triesOfOne; i++) {
      expect(await rig.pair(await rig.connect()), (null, RemoteRefusal.busy));
    }
    rig.from = '192.168.0.21';
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
    rig.from = '192.168.0.20';
    expect(await slow(), {'no': 'digits'});
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
  });

  test('no digits, no pairing', () async {
    final rig = await _Rig.start(isPairing: false);
    expect(rig.host.digits, isNull);
    expect(await rig.pair(await rig.connect(), digits: '482916'), (
      null,
      RemoteRefusal.closed,
    ));
  });

  test(
    'a key that is none, or was taken off the list, opens nothing',
    () async {
      final rig = await _Rig.start();
      final wire = await rig.connect();
      final (key, _) = await rig.pair(wire);
      final (line, _) = await rig.open(wire, key!);

      // A stranger who knows the phone's id.
      expect(await rig.open(await rig.connect(), randomBytes(32)), (
        null,
        RemoteRefusal.unknown,
      ));
      expect(rig.lines, hasLength(1));

      rig.phones.keys.clear();
      rig.host.drop('phone');
      expect(await line!.next(), isNull);
      expect(await rig.open(await rig.connect(), key), (
        null,
        RemoteRefusal.unknown,
      ));
      expect(rig.lines, hasLength(1));
    },
  );

  test(
    'a stranger who stands in the place of the device gets nothing',
    () async {
      // It takes the phone's proof, and answers with one of its own making.
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((socket) async {
        final wire = RemoteWire(socket);
        final asked = await wire.nextOpen(within: const Duration(seconds: 5));
        if (asked?['want'] == 'line') {
          return wire.sendOpen({
            'nonce': base64Encode(randomBytes(kNonceLength)),
            'proof': base64Encode(randomBytes(32)),
          });
        }
        final exchange = PairingExchange(
          secret: PairingSecret.of('000000', hostId: 'tv'),
          isPhone: false,
          phoneId: 'phone',
          hostId: 'tv',
        );
        wire.sendOpen({'point': base64Encode(exchange.point)});
        await wire.nextOpen(within: const Duration(seconds: 5));
        final agreed = exchange.agree(bytesOf(asked!['point'])!)!;
        wire.sendOpen({'proof': base64Encode(agreed.own)});
      });
      Future<RemoteWire> connect() async => RemoteWire(
        await Socket.connect(InternetAddress.loopbackIPv4, server.port),
      );
      expect(
        await pairAsPhone(
          await connect(),
          pairingWith('tv', phoneId: 'phone', digits: '482916'),
          phoneId: 'phone',
        ),
        (null, RemoteRefusal.digits),
      );
      expect(
        await openAsPhone(
          await connect(),
          phoneId: 'phone',
          hostId: 'tv',
          key: randomBytes(32),
        ),
        (null, RemoteRefusal.unknown),
      );
    },
  );

  test('what is no word of ours ends the connection', () async {
    final rig = await _Rig.start(wait: const Duration(milliseconds: 300));
    for (final (what, bytes) in <(String, List<int>)>[
      ('a web page', utf8.encode('GET / HTTP/1.1\r\nHost: tv\r\n\r\n')),
      ('a frame that is too long', [0, 1, 0, 0]),
      ('an empty frame', [0, 0, 0, 0]),
      ('no JSON', [0, 0, 0, 2, 0xff, 0xfe]),
      ('a list', [0, 0, 0, 2, 0x5b, 0x5d]),
      ('nothing at all', const []),
    ]) {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        rig.port,
      );
      socket.add(bytes);
      expect(await socket.toList(), isEmpty, reason: what);
      socket.destroy();
    }
    final old = await rig.connect();
    old.sendOpen({'v': 2, 'want': 'line', 'id': 'phone'});
    expect(await old.nextOpen(within: rig.wait), {'no': 'version'});
  });

  test('two on their way in at once from one address, and no more', () async {
    final rig = await _Rig.start();
    final first = await rig.connect();
    await rig.connect();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final third = await rig.connect();
    expect(await third.next(within: rig.wait), isNull);
    expect((await askWho(first))?.id, 'tv');
  });

  test(
    'sixteen on their way in at once from everywhere, and no more',
    () async {
      final rig = await _Rig.start();
      final waiting = [
        for (var i = 0; i < 16; i++)
          await (rig..from = '192.168.0.${20 + i ~/ 2}').connect(),
      ];
      final more = await (rig..from = '192.168.0.99').connect();
      expect(await more.next(within: rig.wait), isNull);
      expect((await askWho(waiting.last))?.id, 'tv');
    },
  );

  test('a connection that is gone again at once does no harm', () async {
    final rig = await _Rig.start();
    // Closed so that the other side gets a reset, as a scan of the ports does.
    final hardClose = Platform.isMacOS
        ? RawSocketOption(
            0xffff,
            0x80,
            Uint8List.fromList([1, ...Uint8List(7)]),
          )
        : RawSocketOption(1, 13, Uint8List.fromList([1, ...Uint8List(7)]));
    for (var i = 0; i < 50; i++) {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        rig.port,
      );
      socket
        ..setRawOption(hardClose)
        ..destroy();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect((await rig.pair(await rig.connect())).$1, isNotNull);
  }, skip: Platform.isWindows ? 'another option there' : null);

  test('a pairing ends with the page that showed its digits', () async {
    final rig = await _Rig.start();
    for (final (what, act) in [
      ('closed', rig.host.stopPairing),
      ('opened anew', rig.host.startPairing),
    ]) {
      if (rig.host.digits == null) rig.host.startPairing();
      final exchange = pairingWith(
        'tv',
        phoneId: 'phone',
        digits: rig.host.digits!,
      );
      final wire = await rig.connect();
      wire.sendOpen({
        'v': 1,
        'want': 'pair',
        'id': 'phone',
        'point': base64Encode(exchange.point),
      });
      final point = (await wire.nextOpen(within: rig.wait))!['point'];
      act();
      wire.sendOpen({
        'proof': base64Encode(exchange.agree(bytesOf(point)!)!.own),
      });
      expect(await wire.nextOpen(within: rig.wait), {
        'no': 'closed',
      }, reason: what);
      expect(rig.phones.keys.isEmpty, isTrue, reason: what);
    }
  });

  /// Opens a line by hand, with [between] before the phone's proof.
  Future<(Map<String, Object?>, Map<String, Object?>)> byHand(
    _Rig rig,
    Uint8List key, {
    void Function()? between,
  }) async {
    final wire = await rig.connect();
    final own = randomBytes(kNonceLength);
    final ask = {
      'v': 1,
      'want': 'line',
      'id': 'phone',
      'nonce': base64Encode(own),
    };
    wire.sendOpen(ask);
    final answer = (await wire.nextOpen(within: rig.wait))!;
    between?.call();
    final proof = {
      'proof': base64Encode(
        LineProofs(
          key: key,
          phoneId: 'phone',
          hostId: 'tv',
          phoneNonce: own,
          hostNonce: bytesOf(answer['nonce'])!,
        ).ofPhone,
      ),
    };
    wire.sendOpen(proof);
    await wire.next(within: rig.wait);
    return (ask, proof);
  }

  test('a phone that is taken off the list on its way in stays out', () async {
    final rig = await _Rig.start(isPairing: false);
    final key = rig.knows('phone');
    await byHand(
      rig,
      key,
      between: () {
        rig.phones.keys.clear();
        rig.host.drop('phone');
      },
    );
    expect(rig.lines, isEmpty);
  });

  test('an opening that was recorded opens nothing', () async {
    final rig = await _Rig.start(isPairing: false);
    final (ask, proof) = await byHand(rig, rig.knows('phone'));
    expect(rig.lines, hasLength(1));
    final wire = await rig.connect();
    wire.sendOpen(ask);
    await wire.nextOpen(within: rig.wait);
    wire.sendOpen(proof);
    expect(await wire.next(within: rig.wait), isNull);
    expect(rig.lines, hasLength(1));
  });

  test('four phones steer at once; a fifth hears why not, and one of the four '
      'comes back at once', () async {
    final rig = await _Rig.start(isPairing: false);
    for (var i = 0; i < 5; i++) {
      final (line, why) = await rig.open(
        await rig.connect(),
        rig.knows('phone $i'),
        phoneId: 'phone $i',
      );
      expect((
        line != null,
        why,
      ), i < 4 ? (true, null) : (false, RemoteRefusal.busy));
    }
    final again = await rig.open(
      await rig.connect(),
      rig.phones.keys['phone 0']!,
      phoneId: 'phone 0',
    );
    expect(again.$1, isNotNull);
    rig.host.drop('phone 1');
    final fifth = await rig.open(
      await rig.connect(),
      rig.phones.keys['phone 4']!,
      phoneId: 'phone 4',
    );
    expect(fifth.$1, isNotNull);
  });

  test('the first word on a line may be a long one', () async {
    final rig = await _Rig.start(isPairing: false);
    final key = rig.knows('phone');
    final long = 'ವಿಸ್ತರಣೆ ' * 400;
    for (var i = 1; i <= 10; i++) {
      final (line, _) = await rig.open(await rig.connect(), key);
      line!.send({'t': long});
      final heard = await (await rig.line(i)).next(within: rig.wait);
      expect(heard?['t'] == long, isTrue);
    }
  });

  test('switched off, it answers nobody and lets nobody stay', () async {
    final rig = await _Rig.start();
    final wire = await rig.connect();
    final (key, _) = await rig.pair(wire);
    final (line, _) = await rig.open(wire, key!);
    await rig.host.close();
    expect(await line!.next(), isNull);
    expect(rig.host.digits, isNull);
    await expectLater(
      Socket.connect(InternetAddress.loopbackIPv4, rig.port),
      throwsA(isA<SocketException>()),
    );
  });

  test('a phone that is taken off the list has done its last, also what waits '
      'to be read', () async {
    final rig = await _Rig.start();
    final wire = await rig.connect();
    final (key, _) = await rig.pair(wire);
    final (line, _) = await rig.open(wire, key!);
    final onHost = await rig.line(1);
    for (var i = 0; i < 5; i++) {
      line!.send({'t': 'key', 'n': i});
    }
    expect(await onHost.next(), {'t': 'key', 'n': 0});
    // The others have come by now, or come later: neither is read.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    rig.host.drop('phone');
    expect(await onHost.next(), isNull);
    expect(await line!.next(), isNull);
  });

  test(
    'a sealed frame that is not the next one from the other side ends the line',
    () async {
      for (final how in ['changed', 'again', 'cut short', 'sent back']) {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final near = await Socket.connect(
          InternetAddress.loopbackIPv4,
          server.port,
        );
        final far = await server.first;
        final key = randomBytes(32);
        final (a, b) = (randomBytes(16), randomBytes(16));
        final hearing = SealedLine(
          wire: RemoteWire(far),
          key: key,
          phoneNonce: a,
          hostNonce: b,
          isPhone: false,
        );
        // What goes out, caught on the way.
        final tap = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final out = await Socket.connect(
          InternetAddress.loopbackIPv4,
          tap.port,
        );
        final caught = RemoteWire(await tap.first)..limit = kLineFrame;
        SealedLine(
          wire: RemoteWire(out),
          key: key,
          phoneNonce: a,
          hostNonce: b,
          isPhone: true,
        ).send({'k': 'ok'});
        final frame = (await caught.next())!;
        expect(
          // Two letters alone may stand in any sealed frame by chance.
          utf8.decode(frame, allowMalformed: true).contains('"ok"'),
          isFalse,
        );
        final sending = RemoteWire(near);
        switch (how) {
          case 'changed':
            sending.send(Uint8List.fromList(frame)..[0] ^= 1);
          case 'again':
            sending.send(frame);
            expect(await hearing.next(), {'k': 'ok'});
            sending.send(frame);
          case 'cut short':
            sending.send(Uint8List.sublistView(frame, 0, 9));
          case _:
            // Its own first word, thrown back at it.
            sending.limit = kLineFrame;
            hearing.send({'k': 'ok'});
            sending.send((await sending.next())!);
        }
        expect(await hearing.next(), isNull, reason: how);
        for (final it in [sending, caught]) {
          it.close();
        }
        out.destroy();
        await server.close();
        await tap.close();
      }
    },
  );

  test('only the home network is let in', () {
    for (final (address, isHome) in [
      ('192.168.1.20', true),
      ('10.0.2.2', true),
      ('172.16.0.1', true),
      ('172.31.255.1', true),
      ('169.254.7.7', true),
      ('127.0.0.1', true),
      ('172.32.0.1', false),
      ('172.15.0.1', false),
      ('100.64.0.1', false),
      ('8.8.8.8', false),
      ('192.169.0.1', false),
      ('2001:db8::1', false),
    ]) {
      expect(isAtHome(InternetAddress(address)), isHome, reason: address);
    }
  });
}
