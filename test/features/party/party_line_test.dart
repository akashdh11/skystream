// One device's connection to a party's room, against a server that stands in: it
// comes in, comes back after a break, says what is due, keeps the server's clock,
// and passes over what it can't read. Words go out sealed and only sealed.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

import 'support/party_fakes.dart';

const _title = SharedTitle(name: 'Glass Harbor', isFilm: true, year: 2021);
const _me = PartyPerson('Mira', face: 'wink');

/// Seals by turning the text round, and says what it is for and whose it is.
final class _Seal implements PartySeal {
  /// What it was asked to seal.
  final sealed = <PartySealed>[];

  @override
  String idOf(String secret) => 'b';

  @override
  String seal(String text, PartySealed what, Object of) {
    sealed.add(what);
    return '${what.name} $of:${base64Url.encode(utf8.encode(text))}';
  }

  @override
  String? open(String sealed, PartySealed what, Object of) {
    final from = '${what.name} $of:';
    return sealed.startsWith(from)
        ? utf8.decode(base64Url.decode(sealed.substring(from.length)))
        : null;
  }
}

Map<String, Object?> _room({
  int seq = 1,
  String host = 'a',
  int m = 0,
  bool plays = false,
  double pos = 0,
  int at = 0,
  int? due,
  List<Map<String, Object?>> members = const [
    {'id': 'a'},
    {'id': 'b'},
  ],
}) => {
  't': 'room',
  'seq': seq,
  'you': 'b',
  'host': host,
  'everyone': true,
  'hostIdle': false,
  'm': m,
  'playing': plays,
  'pos': pos,
  'at': at,
  'due': due,
  'members': members,
};

/// A server that lets in, or answers with what is in [refusals].
final class _Server {
  _Server(this.time, {bool makes = false}) {
    line = PartyLine(
      connect: (headers) async {
        final hello = headers['x-hello']!;
        hellos.add(
          jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(hello))))
              as Map<String, Object?>,
        );
        if (refusals.isNotEmpty) {
          final status = refusals.removeAt(0);
          if (status != 0) throw PartyRefused(status == -1 ? null : status);
        }
        await holds?.future;
        final wire = FakePartyWire();
        wires.add(wire);
        return wire;
      },
      seal: seal,
      pass: PartyPass.make(isHost: makes, random: Random(1)),
      me: _me,
      makes: makes,
      onNow: seen.add,
      onNo: nos.add,
      random: Random(1),
    );
    unawaited(line.open());
    time.flushMicrotasks();
  }

  final FakeAsync time;
  late final PartyLine line;
  final wires = <FakePartyWire>[];
  final hellos = <Map<String, Object?>>[];

  final seal = _Seal();

  /// Until this is done nobody is let in.
  Completer<void>? holds;

  /// 0 lets in, -1 is no answer.
  final refusals = <int>[];
  final seen = <PartyNow>[];
  final nos = <PartyNo>[];

  FakePartyWire get wire => wires.last;
  PartyNow get now => line.now;

  void tell(Map<String, Object?> it) {
    wire.tell(it);
    time.flushMicrotasks();
  }

  void after(Duration by) => time.elapse(by);

  /// The server's clock is this much ahead of the test's stopwatch.
  static const ahead = 1798430000000;

  /// Answers each look so far.
  void answerLooks() {
    for (final look in [...wire.all('time')]) {
      tell({'t': 'time', 'c': look['c'], 's': ahead + (look['c']! as int)});
    }
    wire.said.removeWhere((it) => it['t'] == 'time');
  }
}

void _run(void Function(FakeAsync time) body) => fakeAsync(body);

/// A message as the server hands it on.
Map<String, Object?> _chat(
  int number,
  String text, {
  String by = 'a',
  String? mark,
}) => {
  't': 'chat',
  'n': number,
  'from': 'a',
  'at': number,
  'x': _Seal().seal(
    jsonEncode({'mark': mark ?? '$number', 'text': text}),
    PartySealed.chat,
    by,
  ),
};

void main() {
  test('whoever makes a room says so once, and is its host on each return', () {
    _run((time) {
      final server = _Server(time, makes: true);
      final first = server.hellos.single;
      expect(first['make'], isTrue);
      expect((first['secret']! as String).length, 32);
      expect((first['host']! as String).length, 32);
      expect(first['who'], startsWith('who b:'));
      expect('$first', isNot(contains('Mira')));
      server
        ..tell(_room())
        ..wire.breaks();
      server.after(const Duration(seconds: 2));
      final second = server.hellos.last;
      expect(server.hellos, hasLength(2));
      expect(second.containsKey('make'), isFalse);
      expect(second['host'], first['host']);
      expect(second['secret'], first['secret']);
    });
  });

  test('what the room says is known here, names and title unsealed', () {
    _run((time) {
      final server = _Server(time);
      expect(server.now.link, PartyLink.coming);
      final seal = _Seal();
      server
        ..tell({
          't': 'people',
          'who': {
            'a': seal.seal(
              '{"name":" Ravi\\n","face":"shades"}',
              PartySealed.who,
              'a',
            ),
            'b': seal.seal('{"name":"Mira","face":-4}', PartySealed.who, 'b'),
            'c': 'not sealed by us',
            'd': seal.seal('{"name":"\\u202e "}', PartySealed.who, 'd'),
            'e': 5,
            // The server gave somebody else's name to them.
            'f': seal.seal('{"name":"Ravi"}', PartySealed.who, 'a'),
          },
        })
        ..tell({
          't': 'media',
          'm': 1,
          'media': seal.seal(jsonEncode(_title.toJson()), PartySealed.media, 1),
        })
        ..tell({
          't': 'chats',
          'list': [
            _chat(2, 'two'),
            _chat(1, 'one'),
            {'n': 3, 'from': 'a', 'at': 4, 'x': 'rubbish'},
            // A title in the place of a message: it was sealed as something else.
            {
              'n': 4,
              'from': 'a',
              'at': 4,
              'x': seal.seal('{"text":"no"}', PartySealed.media, 'a'),
            },
          ],
        })
        ..tell(_room(m: 1));
      final now = server.now;
      expect(now.link, PartyLink.there);
      expect(now.people, {
        'a': const PartyPerson('Ravi', face: 'shades'),
        'b': const PartyPerson('Mira'),
        // Somebody who gave no name that can be read is there all the same.
        'd': const PartyPerson(''),
      });
      expect((now.title, now.titleOf, now.room!.media), (_title, 1, 1));
      expect([for (final chat in now.chats) chat.text], ['one', 'two']);
      // The same message once more is no second one.
      server.tell(_chat(2, 'two'));
      expect(server.now.chats, hasLength(2));
    });
  });

  test('the list on a return adds to what is here, whatever it leaves out', () {
    _run((time) {
      final server = _Server(time)
        ..tell(_room())
        ..tell(_chat(1, 'one'))
        ..tell(_chat(2, 'two'))
        ..wire.breaks();
      server.after(const Duration(seconds: 2));
      expect(server.hellos, hasLength(2));
      // The server has slept: it lost the second one, and counts on far ahead.
      server
        ..tell({
          't': 'chats',
          'list': [_chat(1, 'one'), _chat(1834201, 'three')],
        })
        ..tell(_room(seq: 1834202));
      expect(server.now.room!.seq, 1834202);
      expect(
        [for (final chat in server.now.chats) chat.text],
        ['one', 'two', 'three'],
      );
    });
  });

  test('the server can neither change who wrote, nor bring back what was', () {
    _run((time) {
      final seal = _Seal();
      Map<String, Object?> titled(int m, int said) => {
        't': 'media',
        'm': m,
        'media': seal.seal(
          jsonEncode(_title.toJson()),
          PartySealed.media,
          said,
        ),
      };
      final server = _Server(time)
        ..tell(_room())
        ..tell(_chat(1, 'mine', mark: 'x'))
        ..tell(_chat(3, 'mine', mark: 'x'))
        // What "a" said doesn't open as somebody else's.
        ..tell({..._chat(4, 'mine', mark: 'y'), 'from': 'b'})
        ..tell(_chat(5, 'mine', mark: 'y', by: 'b'));
      expect([for (final it in server.now.chats) it.number], [1]);

      server
        ..tell(titled(2, 2))
        ..tell(_room(seq: 2, m: 2))
        ..tell(titled(1, 1))
        ..tell(_room(seq: 3, m: 1));
      expect((server.now.title, server.now.titleOf), (_title, 2));
      expect(server.now.room!.media, 2);
      // An old title under a new number is none.
      server.tell(titled(3, 1));
      expect((server.now.title, server.now.titleOf), (null, 3));
    });
  });

  test(
    'an old word of the room, and one that cannot be read, change nothing',
    () {
      _run((time) {
        final server = _Server(time)..tell(_room(seq: 5, plays: true));
        final told = server.seen.length;
        server
          ..tell(_room(seq: 4))
          ..tell({'t': 'room', 'seq': 'x'})
          ..tell({'t': 'later', 'a': 1})
          ..wire.tellAnything('{')
          ..wire.tellAnything('[1]')
          ..wire.tellAnything(const [1, 2]);
        time.flushMicrotasks();
        expect(server.seen, hasLength(told));
        expect(server.now.room!.plays, isTrue);
      });
    },
  );

  test('a refusal ends the first try, and says why', () {
    for (final (status, why) in const [
      (404, PartyEnd.notThere),
      (409, PartyEnd.taken),
      (403, PartyEnd.full),
      (429, PartyEnd.tooMany),
      (503, PartyEnd.closed),
      (200, PartyEnd.closed),
      (-1, PartyEnd.offline),
    ]) {
      _run((time) {
        final seen = <PartyNow>[];
        final line = PartyLine(
          connect: (_) async =>
              throw PartyRefused(status == -1 ? null : status),
          seal: _Seal(),
          pass: PartyPass.make(isHost: false),
          me: _me,
          makes: false,
          onNow: seen.add,
          onNo: (_) {},
        );
        unawaited(line.open());
        time.elapse(const Duration(minutes: 5));
        expect((seen.single.link, seen.single.end), (PartyLink.ended, why));
        expect(time.pendingTimers, isEmpty);
      });
    }
  });

  test(
    'a break is made good, later each time, and given up after 3 minutes',
    () {
      _run((time) {
        final server = _Server(time)..tell(_room());
        server.refusals.addAll([-1, 503, 429, 0]);
        server.wire.breaks(1006);
        time.flushMicrotasks();
        expect(server.now.link, PartyLink.lost);
        // What was known stays.
        expect(server.now.room, isNotNull);
        final tries = <int>[];
        for (var second = 1; second <= 20; second++) {
          final before = server.hellos.length;
          server.after(const Duration(seconds: 1));
          if (server.hellos.length > before) tries.add(second);
        }
        expect(tries, [1, 3, 7, 15]);
        server.tell(_room());
        expect(server.now.link, PartyLink.there);

        server.refusals.addAll(List.filled(99, -1));
        server.wire.breaks(1006);
        server.after(const Duration(minutes: 4));
        expect(server.now.end, PartyEnd.offline);
        expect(time.pendingTimers, isEmpty);
      });
    },
  );

  test('a room that is over is not looked for again', () {
    for (final (code, why) in const [
      (4002, PartyEnd.elsewhere),
      (4003, PartyEnd.notThere),
      (4005, PartyEnd.tooMany),
    ]) {
      _run((time) {
        final server = _Server(time)..tell(_room());
        server.wire.breaks(code);
        server.after(const Duration(minutes: 1));
        expect((server.now.end, server.hellos.length), (why, 1));
      });
    }
    _run((time) {
      final server = _Server(time)..tell(_room());
      server.refusals.add(404);
      server.wire.breaks(1006);
      server.after(const Duration(minutes: 1));
      expect((server.now.end, server.hellos.length), (PartyEnd.notThere, 2));
    });
  });

  test('while the app sleeps nothing is tried, and at once as it wakes', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      server.line.asleep();
      server.wire.breaks(1006);
      server.after(const Duration(hours: 1));
      expect(server.hellos, hasLength(1));
      expect(server.now.link, PartyLink.lost);
      server.line.awake();
      time.flushMicrotasks();
      expect(server.hellos, hasLength(2));
    });
  });

  test('a try that waits its turn ends as the app goes to sleep', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      server.wire.breaks(1006);
      time.flushMicrotasks();
      server.line.asleep();
      server.after(const Duration(minutes: 1));
      expect(server.hellos, hasLength(1));
      server.line.awake();
      time.flushMicrotasks();
      expect(server.hellos, hasLength(2));
    });
  });

  test('sleep in the middle of a try begins no second one', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      final holds = server.holds = Completer();
      server.wire.breaks(1006);
      server.after(const Duration(seconds: 1));
      expect(server.hellos, hasLength(2));
      server.line
        ..asleep()
        ..awake();
      server.after(const Duration(seconds: 5));
      expect(server.hellos, hasLength(2), reason: 'two throw each other out');
      holds.complete();
      server.after(const Duration(minutes: 1));
      expect((server.hellos.length, server.wires.length), (2, 2));
      server.tell(_room());
      expect(server.now.link, PartyLink.there);
    });
  });

  test('the name is sealed once, however often this device comes back', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      for (var i = 0; i < 3; i++) {
        server.wire.breaks(1006);
        server
          ..after(const Duration(seconds: 2))
          ..tell(_room());
      }
      expect(server.hellos, hasLength(4));
      // The server counts who it is by this, and lets 40 in.
      expect({for (final hello in server.hellos) hello['who']}, hasLength(1));
      expect(
        server.seal.sealed.where((it) => it == PartySealed.who),
        hasLength(1),
      );
    });
  });

  test('much that was said leaves room for what costs a place', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      for (var i = 0; i < 60; i++) {
        server.line.move(plays: i.isEven, at: Duration.zero);
      }
      expect(server.line.found(), isFalse);
      server.tell({'t': 'there'});
      expect(server.wire.all('here'), hasLength(1));
      server.line.leave();
      expect(server.wire.all('bye'), hasLength(1));
      expect(server.wire.said.length, lessThanOrEqualTo(40));
    });
  });

  test('back after much was said, the clock is asked for all the same', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      for (var i = 0; i < 30; i++) {
        server.line.move(plays: i.isEven, at: Duration.zero);
      }
      server.wire.breaks(1006);
      server.after(const Duration(seconds: 1));
      expect(server.wires, hasLength(2));
      expect(server.wire.all('time'), isNotEmpty);
    });
  });

  test('the clock is looked at four times, and every ten minutes', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      expect(server.line.serverNow, isNull);
      server.after(const Duration(seconds: 1));
      expect(server.wire.all('time'), hasLength(4));
      server.answerLooks();
      expect(server.line.serverNow, isNotNull);
      server.after(const Duration(minutes: 9));
      expect(server.wire.all('time'), isEmpty);
      server.after(const Duration(minutes: 22));
      expect(server.wire.all('time'), hasLength(3));
    });
  });

  test('of several answers the one with the shortest way counts', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      final look = server.wire.all('time').single['c'];
      // 400 ms there, none back.
      server.after(const Duration(milliseconds: 400));
      server.tell({'t': 'time', 'c': look, 's': _Server.ahead + 400});
      expect(server.line.serverNow, _Server.ahead + 400 + 200);
      // The third look went out at 500 ms, and is back after ten.
      server.after(const Duration(milliseconds: 110));
      final third = server.wire.all('time').last['c'];
      server.tell({'t': 'time', 'c': third, 's': _Server.ahead + 505});
      expect(server.line.serverNow, _Server.ahead + 510);
      // An answer to nothing that was asked counts nothing.
      server.tell({'t': 'time', 'c': 12345, 's': 1});
      expect(server.line.serverNow, _Server.ahead + 510);
    });
  });

  test('what is due is said by the host at its time, by the others later', () {
    for (final isHost in [true, false]) {
      _run((time) {
        final server = _Server(time)..tell(_room());
        server.answerLooks();
        final start = server.line.serverNow!;
        server.tell(
          _room(seq: 2, host: isHost ? 'b' : 'a', due: start + 30000),
        );
        server.after(const Duration(milliseconds: 29900));
        expect(server.wire.all('due'), isEmpty);
        server.after(const Duration(milliseconds: 200));
        expect(server.wire.all('due'), hasLength(isHost ? 1 : 0));
        server.after(const Duration(seconds: 2));
        expect(server.wire.all('due'), hasLength(1));
        // It may have come too early by the server's clock.
        server.after(const Duration(minutes: 5));
        expect(server.wire.all('due'), hasLength(3));
      });
    }
    _run((time) {
      final server = _Server(time)..tell(_room());
      server.answerLooks();
      server.tell(_room(seq: 2, due: server.line.serverNow! + 30000));
      server.after(const Duration(seconds: 20));
      server.tell(_room(seq: 3));
      server.after(const Duration(minutes: 5));
      expect(server.wire.all('due'), isEmpty);
    });
  });

  test('a room heard before its clock is told of what is due all the same', () {
    _run((time) {
      final server = _Server(time);
      server.tell(_room(due: _Server.ahead + 5000));
      server.answerLooks();
      server.after(const Duration(seconds: 8));
      expect(server.wire.all('due'), hasLength(1));
    });
  });

  test('the host that is asked for answers at once', () {
    _run((time) {
      final server = _Server(time)
        ..tell(_room(host: 'b'))
        ..tell({'t': 'there'});
      expect(server.wire.all('here'), hasLength(1));
    });
  });

  test('what goes out is sealed, and as the server wants it', () {
    _run((time) {
      final server = _Server(time)..tell(_room(m: 4));
      server.answerLooks();
      final line = server.line;
      line
        ..pick(_title, at: const Duration(milliseconds: 1500), plays: false)
        ..move(plays: true, at: const Duration(seconds: -3))
        ..found()
        ..ready()
        ..none()
        ..wait()
        ..away(isAway: true)
        ..letEveryone(pause: false)
        ..askForHost();
      expect(line.write('  a\nb  '), isTrue);
      expect(line.write(' \u202E '), isFalse);
      final said = [...server.wire.said]
        ..removeWhere((it) => it['t'] == 'time');
      expect(said.first, {
        't': 'media',
        'after': 4,
        'media': allOf(startsWith('media 5:'), isNot(contains('Glass'))),
        'pos': 1.5,
        'playing': false,
      });
      expect(said.sublist(1, 9), [
        {'t': 'state', 'm': 4, 'playing': true, 'pos': 0},
        {'t': 'found', 'm': 4},
        {'t': 'ready', 'm': 4},
        {'t': 'none', 'm': 4},
        {'t': 'wait', 'm': 4},
        {'t': 'away', 'on': true},
        {'t': 'everyone', 'on': false},
        {'t': 'host'},
      ]);
      expect(said.last['t'], 'chat');
      final chat = _Seal().open(
        said.last['x']! as String,
        PartySealed.chat,
        'b',
      )!;
      expect(jsonDecode(chat), {'mark': isA<String>(), 'text': 'a b'});
      server.tell({
        't': 'chat',
        'n': 1,
        'from': 'b',
        'at': 1,
        'x': said.last['x'],
      });
      expect(server.now.chats.single.text, 'a b');
    });
  });

  test('a press counts here at once, and the room has the last word', () {
    _run((time) {
      final server = _Server(time)..tell(_room(m: 1, plays: true, pos: 10));
      server.answerLooks();
      server.line.move(plays: false, at: const Duration(seconds: 12));
      expect(server.now.room!.plays, isFalse);
      expect(server.now.room!.place, const Duration(seconds: 12));
      server
        ..tell({'t': 'error', 'code': 'rights'})
        ..tell(_room(m: 1, plays: true, pos: 12));
      expect(server.nos, [PartyNo.rights]);
      expect(server.now.room!.plays, isTrue);
    });
  });

  test('it comes back with the pass that the room gave', () {
    _run((time) {
      final server = _Server(time);
      expect(server.hellos.single, isNot(contains('pass')));
      server
        ..tell({'t': 'people', 'who': <String, Object?>{}, 'pass': 'by here'})
        ..tell(_room())
        // Somebody came, and that word has none.
        ..tell({'t': 'people', 'who': <String, Object?>{}})
        ..wire.breaks(1006)
        ..after(const Duration(seconds: 2));
      expect(server.hellos.last['pass'], 'by here');
    });
  });

  test('a server that takes no film today ends a party without one only', () {
    _run((time) {
      final server = _Server(time)
        ..tell(_room())
        ..tell({'t': 'error', 'code': 'closed'});
      expect(server.now.end, PartyEnd.closed);
    });
    _run((time) {
      final server = _Server(time)
        ..tell(_room(m: 1))
        ..tell({'t': 'error', 'code': 'closed'})
        ..tell(_room(seq: 2, m: 1));
      expect(server.now.link, PartyLink.there);
      expect(server.nos, [PartyNo.closed]);
    });
  });

  test('a new connection brings no new words', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      var said = 0;
      while (server.line.askForHost()) {
        said++;
      }
      server
        ..wire.breaks(1006)
        ..after(const Duration(seconds: 1))
        ..tell(_room());
      expect(said, lessThan(37));
      expect(server.line.askForHost(), isFalse);
      server.after(const Duration(seconds: 60));
      expect(server.line.askForHost(), isTrue);
    });
  });

  test('leaving says so, and nothing is said or heard after it', () {
    _run((time) {
      final server = _Server(time)..tell(_room());
      server.line.leave();
      expect(server.wire.said.last, {'t': 'bye'});
      expect(server.wire.isClosed, isTrue);
      expect(server.now.end, PartyEnd.left);
      final said = server.wire.said.length;
      expect(server.line.ready(), isFalse);
      server.after(const Duration(hours: 1));
      expect(server.wire.said, hasLength(said));
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('neither the pass nor a party says a secret in a log', () {
    final pass = PartyPass.make(isHost: true);
    expect('$pass', isNot(contains(pass.secret)));
    expect('$pass', isNot(contains(pass.hostSecret!)));
  });
}
