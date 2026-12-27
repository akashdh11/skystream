// What of a party is seen over the film: messages for a moment and never the
// viewer's own, and one sign at the top.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/party/application/party_driver.dart';
import 'package:skystream/features/party/application/party_glance.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

PartyChat _chat(int number, {String from = 'ravi'}) =>
    PartyChat(number: number, from: from, at: number, text: 'text $number');

PartyNow _now({
  PartyLink link = PartyLink.there,
  PartyEnd? end,
  List<PartyChat> chats = const [],
  List<String> waitedFor = const [],
  bool plays = true,
}) => PartyNow(
  link: link,
  end: end,
  chats: chats,
  room: PartyRoom(
    seq: 1,
    you: 'me',
    host: 'me',
    plays: plays,
    members: [
      for (final id in ['me', 'ravi', 'mira'])
        PartyMember(id, isWaitedFor: waitedFor.contains(id)),
    ],
  ),
);

void _run(void Function(FakeAsync time, PartyGlance glance) body) =>
    fakeAsync((time) {
      final glance = PartyGlance();
      body(time, glance);
      glance.dispose();
      expect(time.pendingTimers, isEmpty);
    });

List<int> _seen(PartyGlance glance) => [
  for (final chat in glance.chats) chat.number,
];

void main() {
  test('a message stands for eight seconds, and three at most', () {
    _run((time, glance) {
      glance.heard(_now());
      glance.heard(_now(chats: [_chat(1)]));
      time.elapse(const Duration(seconds: 5));
      glance.heard(_now(chats: [_chat(1), _chat(2)]));
      expect(_seen(glance), [1, 2]);
      time.elapse(const Duration(seconds: 4));
      expect(_seen(glance), [2]);
      glance.heard(_now(chats: [for (var i = 1; i <= 6; i++) _chat(i)]));
      expect(_seen(glance), [4, 5, 6]);
      time.elapse(const Duration(seconds: 9));
      expect(_seen(glance), isEmpty);
    });
  });

  test(
    'what was written before this device came, and its own, is not shown',
    () {
      _run((time, glance) {
        glance
          ..heard(_now(link: PartyLink.coming, chats: [_chat(1), _chat(2)]))
          ..heard(_now(chats: [_chat(1), _chat(2)]));
        expect(_seen(glance), isEmpty);
        glance.heard(
          _now(
            chats: [
              _chat(1),
              _chat(2),
              _chat(3, from: 'me'),
            ],
          ),
        );
        expect(_seen(glance), isEmpty);
        glance.heard(
          _now(
            chats: [
              _chat(3, from: 'me'),
              _chat(4),
            ],
          ),
        );
        expect(_seen(glance), [4]);
      });
    },
  );

  test('the sign: whom the film waits for, but for the viewer', () {
    _run((time, glance) {
      glance.heard(_now());
      expect(glance.sign, isNull);
      glance.heard(_now(waitedFor: ['me']));
      expect(glance.sign, isNull);
      glance.heard(_now(waitedFor: ['me', 'ravi']));
      expect(glance.sign, const SignWaits('ravi', 1));
      glance.heard(_now(waitedFor: ['ravi', 'mira']));
      expect(glance.sign, const SignWaits('ravi', 2));
      glance.heard(_now(waitedFor: ['ravi'], plays: false));
      expect(glance.sign, isNull);

      glance.refused(PartyRefusal.pause);
      expect(glance.sign, const SignNo(PartyRefusal.pause));
      glance.heard(_now(link: PartyLink.lost));
      expect(glance.sign, const SignLost());
      glance.heard(_now());
      time.elapse(const Duration(seconds: 4));
      expect(glance.sign, isNull);
    });
  });

  test(
    'its end is said for a moment, and only where this device was in it',
    () {
      _run((time, glance) {
        expect(glance.isOn, isFalse);
        glance.heard(_now());
        expect(glance.isOn, isTrue);
        glance.heard(_now(link: PartyLink.ended, end: PartyEnd.notThere));
        expect(glance.sign, const SignEnd(PartyEnd.notThere));
        time.elapse(const Duration(seconds: 7));
        expect((glance.sign, glance.isOn), (null, false));

        glance
          ..heard(_now(link: PartyLink.coming))
          ..heard(_now(link: PartyLink.ended, end: PartyEnd.full));
        expect((glance.sign, glance.isOn), (null, false));
        glance.heard(null);
        expect(glance.isOn, isFalse);
      });
    },
  );
}
