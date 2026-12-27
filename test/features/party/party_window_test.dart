// What the film's own window on Windows and Linux draws of a party (batch 1, part 5):
// the same as the app's, as plain values.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_player_mpv/osd.dart' show OsdTextEditing;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/party/domain/party_line.dart' show PartyLine;
import 'package:skystream/l10n/generated/app_localizations_ar.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'support/party_stage.dart';

final _l10n = AppLocalizationsEn();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void test_(
    String what,
    void Function(
      PartyStage stage,
      WindowParty party,
      void Function([int seconds]) settle,
    )
    body, {
    String? name = 'Mira',
  }) => test(
    what,
    () => fakeAsync((time) {
      final stage = PartyStage(name: name);
      final container = ProviderContainer(overrides: stage.overrides);
      final party = container.read(windowPartyProvider)!;
      stage.plays(
        FilmNow(
          item: MultimediaItem(
            title: 'Glass Harbor',
            url: 'here',
            posterUrl: '',
          ),
        ),
        at: const Duration(minutes: 5),
      );
      body(
        stage,
        party,
        ([seconds = 2]) => time.elapse(Duration(seconds: seconds)),
      );
      container.dispose();
      stage.end();
      time.elapse(const Duration(seconds: 5));
    }),
  );

  test('its line takes a message as long as the party sends', () {
    expect(OsdTextEditing.longest, PartyLine.mostLetters);
  });

  test_('one begins, others come, and they write', (stage, party, settle) {
    var changes = 0;
    party.addListener(() => changes++);
    expect(party.board(_l10n).stand, PartyStand.none);
    expect(party.board(_l10n).ownName, 'Mira');
    expect(party.glimpse(_l10n).isEmpty, isTrue);
    party.begin(stage.running!, name: 'Mira');
    expect(party.board(_l10n).stand, PartyStand.coming);
    expect(party.board(_l10n).word, 'Connecting…');
    expect(party.board(_l10n).code, isNull);
    settle();
    var board = party.board(_l10n);
    expect(board.stand, PartyStand.there);
    expect(board.code, matches(RegExp(r'^\w{4} \w{4}$')));
    expect('$board', isNot(contains(board.code!)));
    expect(board.everyone, isTrue);
    expect(stage.server.pos, closeTo(302, 3));

    final ravi = stage.friend('Ravi');
    settle();
    board = party.board(_l10n);
    expect(
      [for (final it in board.people) '${it.name}: ${it.state} ${it.isHost}'],
      ['Mira (you): Host true', 'Ravi: Looking for a source false'],
    );
    expect(party.write('Hello'), isEmpty);
    expect(party.write('a' * (PartyLine.mostLetters + 3)), 'aaa');
    expect(party.write(' '), ' ');
    ravi.line.write('Hi');
    ravi.line.tellOfPause();
    settle();
    board = party.board(_l10n);
    expect(
      [for (final it in board.chats) (it.name, it.isMine)],
      [('Mira', true), ('Mira', true), ('Ravi', false), (null, false)],
    );
    expect(board.chats.last.text, 'Ravi paused for everyone');
    // Over the film only what the others say, and only for a while.
    expect(
      [for (final it in party.glimpse(_l10n).chats) it.text],
      ['Hi', 'Ravi paused for everyone'],
    );
    settle(10);
    expect(party.glimpse(_l10n).chats, isEmpty);
    expect(changes, greaterThan(5));
    party.letEveryone(pause: false);
    settle();
    expect(party.board(_l10n).everyone, isFalse);
    party.leave();
    settle();
    expect(
      party.board(_l10n),
      const PartyBoard(stand: PartyStand.none, ownName: 'Mira'),
    );
  });

  test_('whom it waits for has a face, and a break says so', (
    stage,
    party,
    settle,
  ) {
    party.begin(stage.running!, name: 'Mira');
    settle();
    final ravi = stage.friend('Ravi');
    settle();
    ravi.line.ready();
    settle();
    ravi.line.wait();
    settle();
    var over = party.glimpse(_l10n);
    expect(over.sign, 'Waiting for Ravi');
    expect(over.signFace, party.board(_l10n).people.last.face);
    // In a language that goes the other way his name keeps its own direction.
    final arabic = AppLocalizationsAr();
    const held = '\u2068Ravi\u2069';
    expect(party.glimpse(arabic).sign, arabic.partyWaitingFor(held));
    expect(party.board(arabic).people.last.name, held);
    ravi.line.ready();
    settle();
    expect(party.glimpse(_l10n).sign, isNull);
    stage.server.isReachable = false;
    stage.server.breakOff();
    settle();
    over = party.glimpse(_l10n);
    expect(over.sign, 'Connecting again…');
    expect(over.signFace, isNull);
    expect(party.board(_l10n).stand, PartyStand.lost);
    expect(party.board(_l10n).code, isNotNull);
    expect(party.write('Still here'), 'Still here');
    party.draft = 'Still here';
    settle();
    expect(party.draft, 'Still here');
    party.leave();
    expect(party.draft, isEmpty);
  });

  test_('who has no name is asked for one', name: null, (stage, party, settle) {
    expect(party.board(_l10n).ownName, isEmpty);
    party.begin(stage.running!, name: ' Noor ');
    settle();
    expect(party.board(_l10n).people.single.name, 'Noor (you)');
    party.leave();
    expect(party.board(_l10n).ownName, 'Noor');
  });

  test('without a server there is none', () {
    final stage = PartyStage();
    final container = ProviderContainer(
      overrides: stage.overridesOf(hasServer: false),
    );
    addTearDown(container.dispose);
    expect(container.read(windowPartyProvider), isNull);
  });
}
