import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/src/doh/doh_message.dart';

/// The bytes written out in [hex], with a space between two of them.
Uint8List _bytes(String hex) => Uint8List.fromList([
  for (final byte in hex.trim().split(RegExp(r'\s+')))
    int.parse(byte, radix: 16),
]);

/// The head of an answer without an error to one question, with [records]
/// records, and the question: www.example.com, A, IN. The name stands at byte
/// 12.
String _head({String flags = '81 80', String records = '00 01'}) =>
    '00 00  $flags  00 01  $records  00 00  00 00 '
    '03 77 77 77  07 65 78 61 6d 70 6c 65  03 63 6f 6d  00  00 01  00 01 ';

/// The address record of the name at byte 12, kept 300 s: 192.0.2.7.
const String _addressRecord =
    'c0 0c  00 01  00 01  00 00 01 2c  00 04  c0 00 02 07';

/// The lifetime an answer has that gives [ttl] as an address's, in hex.
Duration _lifetimeOf(String ttl) =>
    _read(_bytes('${_head()} c0 0c  00 01  00 01  $ttl  00 04  c0 00 02 07'))
        .lifetime;

DnsReading _json(Object? json, {String host = 'www.example.com'}) =>
    readDnsJson(Uint8List.fromList(utf8.encode(jsonEncode(json))), host);

/// Reads [message] as an answer about [host], which is what [_head] asks for.
DnsReading _read(Uint8List message, {String host = 'www.example.com'}) =>
    readDnsMessage(message, host);

void main() {
  group('isDnsName', () {
    final longest = [for (var i = 0; i < 126; i++) 'a', 'b'].join('.');

    for (final name in [
      'example.com',
      'EXAMPLE.com',
      'localhost',
      'xn--bcher-kva.example',
      '_dmarc.example.com',
      '1.example',
      'example.com.',
      '${'a' * 63}.example',
      longest,
    ]) {
      test('"$name" can be asked for', () => expect(isDnsName(name), isTrue));
    }

    for (final (what, name) in [
      ('nothing', ''),
      ('a dot', '.'),
      ('an empty label', 'a..example'),
      ('an empty label at the front', '.example'),
      ('two dots at the end', 'example..'),
      ('a label of 64 characters', '${'a' * 64}.example'),
      ('254 characters', 'a$longest'),
      ('a letter outside ASCII', 'bücher.example'),
      ('an escaped letter, as Uri.host has it', 'b%c3%bccher.example'),
      ('a space', 'a b.example'),
      ('an IPv6 address', '2001:db8::1'),
      ('a line break at the end', 'example.com\n'),
    ]) {
      test('$what can not', () => expect(isDnsName(name), isFalse));
    }

    test('the longest name has 253 characters', () {
      expect(longest, hasLength(253));
    });
  });

  group('dnsQuestion', () {
    // Both from RFC 8484, section 4.1.1.
    test('is the one of the standard for www.example.com', () {
      expect(
        base64Url.encode(dnsQuestion('www.example.com')),
        'AAABAAABAAAAAAAAA3d3dwdleGFtcGxlA2NvbQAAAQAB',
      );
    });

    test('is the one of the standard for a name with a long label', () {
      expect(
        base64Url.encode(
          dnsQuestion(
            'a.62characterlabel-makes-base64url-distinct-from-standard-base64'
            '.example.com',
          ),
        ),
        'AAABAAABAAAAAAAAAWE-NjJjaGFyYWN0ZXJsYWJlbC1tYWtlcy1iYXNlNjR1cmwtZGlz'
        'dGluY3QtZnJvbS1zdGFuZGFyZC1iYXNlNjQHZXhhbXBsZQNjb20AAAEAAQ==',
      );
    });

    test('a dot at the end makes no difference', () {
      expect(dnsQuestion('example.com.'), dnsQuestion('example.com'));
    });
  });

  group('readDnsMessage', () {
    test('reads the address and its lifetime', () {
      expect(_read(_bytes('${_head()} $_addressRecord')), (
        code: 0,
        address: '192.0.2.7',
        lifetime: const Duration(minutes: 5),
      ));
    });

    test('takes no answer about another name', () {
      final answer = _bytes('${_head()} $_addressRecord');

      for (final host in ['www.example.org', 'example.com', 'wwwexample.com']) {
        expect(
          () => _read(answer, host: host),
          throwsFormatException,
          reason: host,
        );
      }
      for (final host in ['WWW.example.COM', 'www.example.com.']) {
        expect(_read(answer, host: host).address, '192.0.2.7', reason: host);
      }
    });

    test('takes one at its word that repeats no question', () {
      final reading = _read(
        _bytes(
          '00 00  81 80  00 00  00 01  00 00  00 00 '
          '00  00 01  00 01  00 00 01 2c  00 04  c0 00 02 07',
        ),
      );

      expect(reading.address, '192.0.2.7');
    });

    test('takes the first address, behind another name for the name', () {
      final reading = _read(
        _bytes(
          '${_head(records: '00 03')} '
          // www.example.com is cdn.example.com: a label and a pointer.
          'c0 0c  00 05  00 01  00 00 00 3c  00 06  03 63 64 6e  c0 10 '
          // cdn.example.com, which begins at byte 45, has two addresses.
          'c0 2d  00 01  00 01  00 00 00 14  00 04  c0 00 02 08 '
          'c0 2d  00 01  00 01  00 00 00 1e  00 04  c0 00 02 09',
        ),
      );

      expect(reading.address, '192.0.2.8');
      expect(reading.lifetime, const Duration(seconds: 20));
    });

    for (final (what, name) in [
      ('written out', '03 77 77 77  03 63 6f 6d  00'),
      ('of labels and a pointer', '03 77 77 77  c0 10'),
      ('of nothing but the root', '00'),
      ('that points at itself', 'c0 21'),
      ('that points past the end', 'ff ff'),
    ]) {
      test('steps over a name $what', () {
        final reading = _read(
          _bytes(
            '${_head()} $name  00 01  00 01  00 00 01 2c  00 04  c0 00 02 07',
          ),
        );

        expect(reading.address, '192.0.2.7');
      });
    }

    test('an answer without an IPv4 address has none', () {
      // RFC 8484's own example (section 4.2.2), an IPv6 address.
      final reading = _read(
        _bytes(
          '00 00 81 80 00 01 00 01  00 00 00 00 03 77 77 77 '
          '07 65 78 61 6d 70 6c 65  03 63 6f 6d 00 00 1c 00 '
          '01 c0 0c 00 1c 00 01 00  00 0e 7d 00 10 20 01 0d '
          'b8 ab cd 00 12 00 01 00  02 00 03 00 04',
        ),
      );

      expect(reading, (code: 0, address: null, lifetime: Duration.zero));
    });

    test('an answer without records has no address', () {
      expect(_read(_bytes(_head(records: '00 00'))).address, isNull);
    });

    test('an address of another class is none', () {
      expect(
        _read(
          _bytes(
            '${_head()} c0 0c  00 01  00 03  00 00 01 2c  00 04  c0 00 02 07',
          ),
        ).address,
        isNull,
      );
    });

    for (final (code, flags) in [
      (1, '81 81'),
      (2, '81 82'),
      (3, '81 83'),
      (4, '81 84'),
      (5, '81 85'),
    ]) {
      test('tells the code $code, and no address with it', () {
        expect(_read(_bytes('${_head(flags: flags)} $_addressRecord')), (
          code: code,
          address: null,
          lifetime: Duration.zero,
        ));
      });
    }

    test('holds a lifetime between nothing and a day', () {
      expect(_lifetimeOf('00 00 00 00'), Duration.zero);
      expect(_lifetimeOf('00 01 51 80'), const Duration(days: 1));
      expect(_lifetimeOf('00 01 51 81'), const Duration(days: 1));
      expect(_lifetimeOf('7f ff ff ff'), const Duration(days: 1));
      // The top bit set means none at all (RFC 2181, section 8).
      expect(_lifetimeOf('80 00 00 00'), Duration.zero);
      expect(_lifetimeOf('ff ff ff ff'), Duration.zero);
    });

    group('has no answer to read in', () {
      for (final (what, hex) in [
        ('nothing', null),
        ('a question', '${_head(flags: '01 00')} $_addressRecord'),
        (
          'an address of three bytes',
          '${_head()} c0 0c  00 01  00 01  00 00 01 2c  00 03  c0 00 02',
        ),
        (
          'a name with a label of a kind there is not',
          '${_head()} 40 00  00 01  00 01  00 00 01 2c  00 04  c0 00 02 07',
        ),
      ]) {
        test(what, () {
          expect(
            () => _read(hex == null ? Uint8List(0) : _bytes(hex)),
            throwsFormatException,
          );
        });
      }

      test('a name of more than 255 bytes, which no question can hold', () {
        // Three labels of 63 letters and one of [last], and the end.
        DnsReading ask(int last) {
          final labels = ['a' * 63, 'b' * 63, 'c' * 63, 'd' * last];
          return _read(
            Uint8List.fromList([
              ..._bytes('00 00  81 80  00 01  00 01  00 00  00 00'),
              for (final label in labels) ...[label.length, ...label.codeUnits],
              ..._bytes('00  00 01  00 01 $_addressRecord'),
            ]),
            host: labels.join('.'),
          );
        }

        expect(ask(61).address, '192.0.2.7');
        expect(() => ask(62), throwsFormatException);
      });

      test('one that is cut off, whichever byte it ends at', () {
        final whole = _bytes(
          '${_head(records: '00 02')} '
          'c0 0c  00 05  00 01  00 00 00 3c  00 06  03 63 64 6e  c0 10 '
          'c0 2d  00 01  00 01  00 00 00 14  00 04  c0 00 02 08',
        );
        expect(_read(whole).address, '192.0.2.8');

        for (var length = 0; length < whole.length; length++) {
          expect(
            () => _read(Uint8List.sublistView(whole, 0, length)),
            throwsFormatException,
            reason: 'the first $length bytes of ${whole.length}',
          );
        }
      });
    });

    test('reads nonsense without any other error', () {
      final random = Random(1);
      final whole = _bytes('${_head()} $_addressRecord');

      for (var i = 0; i < 5000; i++) {
        final damaged = Uint8List.fromList(whole);
        for (var hits = random.nextInt(4); hits >= 0; hits--) {
          damaged[random.nextInt(damaged.length)] = random.nextInt(256);
        }
        try {
          _read(damaged);
        } on FormatException {
          // As it should be.
        }
      }
    });

    for (final (what, counts, filling) in [
      ('questions', 'ff ff  00 00', '00'),
      ('records', '00 00  ff ff', '00'),
      ('records with a pointer for a name', '00 00  ff ff', 'c0 00 00 00 00'),
      ('labels', '00 00  ff ff', '01'),
      ('labels as long as can be', '00 00  ff ff', '3f'),
    ]) {
      test('reads 64 KB of nothing but $what in under 5 ms', () {
        final message = Uint8List(64 * 1024);
        final head = _bytes('00 00  81 80  $counts  00 00  00 00');
        final pattern = _bytes(filling);
        for (var i = 0; i < message.length; i++) {
          message[i] = i < head.length
              ? head[i]
              : pattern[(i - head.length) % pattern.length];
        }

        // The best of many: the Mac may take the time away from any one.
        var best = const Duration(days: 1);
        for (var i = 0; i < 50; i++) {
          final watch = Stopwatch()..start();
          expect(() => _read(message), throwsFormatException);
          watch.stop();
          if (watch.elapsed < best) best = watch.elapsed;
        }

        expect(best, lessThan(const Duration(milliseconds: 5)));
      });
    }
  });

  group('readDnsJson', () {
    test('takes the first IPv4 address and its lifetime', () {
      expect(
        _json({
          'Status': 0,
          'Answer': [
            {'type': 5, 'TTL': 60, 'data': 'cdn.example.com.'},
            {'type': 1, 'TTL': 20, 'data': '192.0.2.8'},
            {'type': 1, 'TTL': 30, 'data': '192.0.2.9'},
          ],
        }),
        (code: 0, address: '192.0.2.8', lifetime: const Duration(seconds: 20)),
      );
    });

    test('an address without a lifetime is kept for 5 minutes', () {
      expect(
        _json({
          'Status': 0,
          'Answer': [
            {'type': 1, 'data': '192.0.2.8'},
          ],
        }).lifetime,
        const Duration(minutes: 5),
      );
    });

    test('holds a lifetime between nothing and a day', () {
      Duration lifetimeOf(int ttl) => _json({
        'Status': 0,
        'Answer': [
          {'type': 1, 'TTL': ttl, 'data': '192.0.2.8'},
        ],
      }).lifetime;

      expect(lifetimeOf(-1), Duration.zero);
      expect(lifetimeOf(86401), const Duration(days: 1));
    });

    for (final (what, json) in [
      ('no answer section', {'Status': 0}),
      ('an answer section that is null', {'Status': 0, 'Answer': null}),
      ('an empty one', {'Status': 0, 'Answer': <Object?>[]}),
      (
        'only an IPv6 address',
        {
          'Status': 0,
          'Answer': [
            {'type': 28, 'TTL': 60, 'data': '2001:db8::1'},
          ],
        },
      ),
    ]) {
      test('$what is an answer without an address', () {
        expect(_json(json), (code: 0, address: null, lifetime: Duration.zero));
      });
    }

    group('the question it repeats', () {
      DnsReading about(Object? question, {String host = 'www.example.com'}) =>
          _json({
            'Status': 0,
            'Question': question,
            'Answer': [
              {'type': 1, 'TTL': 60, 'data': '192.0.2.8'},
            ],
          }, host: host);

      test('is about the name', () {
        for (final name in ['www.example.com', 'WWW.Example.com.']) {
          expect(
            about([
              {'name': name, 'type': 1},
            ]).address,
            '192.0.2.8',
            reason: name,
          );
        }
        expect(
          () => about([
            {'name': 'www.example.org.', 'type': 1},
          ]),
          throwsFormatException,
        );
      });

      test('is not held against an answer when it can\'t be compared', () {
        for (final question in [
          null,
          'www.example.org',
          <Object?>[],
          [1],
          {'name': 'www.example.org'},
          [
            {'name': 7},
          ],
        ]) {
          expect(about(question).address, '192.0.2.8', reason: '$question');
        }
        expect(
          about([
            {'name': 'bücher.example.', 'type': 1},
          ], host: 'xn--bcher-kva.example').address,
          '192.0.2.8',
        );
      });
    });

    test('tells the code', () {
      expect(_json({'Status': 3}), (
        code: 3,
        address: null,
        lifetime: Duration.zero,
      ));
    });

    for (final (what, json) in <(String, Object?)>[
      ('null', null),
      ('a list', <Object?>[]),
      ('a text', 'example.com'),
      ('no status', <String, Object?>{}),
      ('a status that is no number', {'Status': 'NOERROR'}),
      ('an answer section that is no list', {'Status': 0, 'Answer': 'A'}),
      (
        'a record that is no object',
        {
          'Status': 0,
          'Answer': [1],
        },
      ),
      (
        'an address that is none',
        {
          'Status': 0,
          'Answer': [
            {'type': 1, 'TTL': 60, 'data': 'example.com'},
          ],
        },
      ),
      (
        'a lifetime that is no number',
        {
          'Status': 0,
          'Answer': [
            {'type': 1, 'TTL': '60', 'data': '192.0.2.8'},
          ],
        },
      ),
    ]) {
      test('$what is no answer that can be read', () {
        expect(() => _json(json), throwsFormatException);
      });
    }

    test('neither is a page, or half a letter', () {
      expect(
        () => readDnsJson(ascii.encode('<html></html>'), 'a.test'),
        throwsFormatException,
      );
      expect(
        () => readDnsJson(_bytes('22 c3 22'), 'a.test'),
        throwsFormatException,
      );
    });
  });
}
