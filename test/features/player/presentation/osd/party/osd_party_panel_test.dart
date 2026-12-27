// What the party's panel on mpv's screen does: its pages, its keys, the mouse, and
// what is typed. The party is a stand-in.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/party/osd_party_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../support/fake_running_film.dart';
import '../../../support/osd_scene_painter.dart';
import 'stand_in_party.dart';

class _Stage {
  _Stage(
    this.party, {
    this.size = const Size(1440, 810),
    this.locale = const Locale('en'),
    this.letters = 1,
  });

  final StandInParty party;
  final Size size;
  final Locale locale;
  final double letters;
  final osd = FakeEngineOsd();

  /// What the film was told, and the player.
  final told = <String>[];
  RunningFilm? film = FakeRunningFilm(
    FilmNow(
      item: MultimediaItem(title: 'Glass Harbor', url: 'here', posterUrl: ''),
    ),
  );

  late final _l10n = lookupAppLocalizations(locale);
  late final panel = OsdPartyPanel(
    party,
    l10n: () => _l10n,
    film: () => film,
    onFilmKey: (key, phase, _) => told.add('${key.name} ${phase.name}'),
    onCopied: () => told.add('copied'),
  );
  late final OsdHost _host;

  Future<void> show(WidgetTester tester, {bool byKey = false}) async {
    osd.resize(size);
    _host = OsdHost(
      osd,
      views: {OsdLayer.partyPanel: panel, OsdLayer.partyWaits: panel.waits},
      look: (screen, scale, measure) => OsdLook(
        PlayerMetrics(
          device: DeviceClass.desktop,
          window: screen / scale,
          textScaler: TextScaler.linear(letters),
        ),
        scale: scale,
        measure: measure,
        direction: locale.languageCode == 'ar'
            ? TextDirection.rtl
            : TextDirection.ltr,
      ),
      onEvent: panel.on,
    );
    unawaited(
      panel
          .open(device: DeviceClass.desktop, byKey: byKey)
          .then((_) => told.add('closed')),
    );
    await rest(tester);
  }

  Future<void> rest(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 40));

  Iterable<(OsdPart, Offset)> get parts => _host.scenes.values.expand(partsOf);

  Rect? placeOf(String id) => parts
      .where((found) => found.$1.id == id)
      .map(
        (found) => switch (found.$1) {
          OsdBox(:final rect) || OsdTextField(:final rect) => rect,
          final part => throw StateError('$part has no place'),
        }.shift(found.$2),
      )
      .firstOrNull;

  List<String> get texts => [
    for (final (part, _) in parts)
      if (part case final OsdText text)
        [text.text, for (final span in text.more) span.text].join(),
  ];

  /// How far down the text is that begins with [words], or null without one that
  /// can be seen.
  double? topOf(String words) => parts
      .where(
        (found) => switch (found.$1) {
          final OsdText part => part.text.startsWith(words),
          _ => false,
        },
      )
      .map((found) => (found.$1 as OsdText).at.dy + found.$2.dy)
      .firstOrNull;

  OsdTextField get field =>
      parts.map((found) => found.$1).whereType<OsdTextField>().single;

  /// The part that shows that it has the focus.
  String? get focus => panel.focus;

  Future<void> click(WidgetTester tester, String id) async {
    final place = placeOf(id);
    expect(place, isNotNull, reason: '$id is on the screen');
    await clickAt(tester, place!.center);
  }

  Future<void> clickAt(WidgetTester tester, Offset at) async {
    osd.move(at.dx, at.dy);
    await rest(tester);
    osd.press('MBTN_LEFT');
    // Long enough for no second click.
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Each of [keys], as mpv calls them.
  Future<void> keys(WidgetTester tester, String keys) async {
    for (final key in keys.split(' ')) {
      osd.press(key);
      await rest(tester);
    }
  }

  /// Types [text] letter by letter.
  Future<void> type(WidgetTester tester, String text) async {
    for (final letter in text.characters) {
      osd.press(letter == ' ' ? 'SPACE' : letter, text: letter);
      await tester.idle();
    }
    await rest(tester);
  }

  Future<void> wheel(WidgetTester tester, String way, {int times = 1}) async {
    final at = Offset(size.width - 200, size.height / 2);
    osd.move(at.dx, at.dy);
    for (var i = 0; i < times; i++) {
      osd.press(way);
    }
    await rest(tester);
  }

  void close() {
    panel.dispose();
    _host.dispose();
    expect(osd.layers, isEmpty);
    expect(party.heardBy, 0, reason: 'nobody listens to it any more');
  }
}

void _test(
  String what,
  _Stage Function() make,
  Future<void> Function(WidgetTester tester, _Stage stage) body, {
  bool byKey = true,
}) => testWidgets(what, (tester) async {
  final stage = make();
  await stage.show(tester, byKey: byKey);
  await body(tester, stage);
  stage.close();
});

_Stage _none() => _Stage(StandInParty());
_Stage _nameless() =>
    _Stage(StandInParty(const PartyBoard(stand: PartyStand.none)));
_Stage _runs() => _Stage(StandInParty.runs());

/// More than there is room for.
List<PartySaid> _many([int count = 60]) => [
  for (var i = 1; i <= count; i++) said(i, 'Message $i.'),
];
_Stage _full() => _Stage(StandInParty.runs(chats: _many()));

void main() {
  setUpAll(OsdTextMeasurer.load);

  group('without a party', () {
    _test('it begins one, and the code comes first', _none, (
      tester,
      stage,
    ) async {
      expect(stage.texts, contains('Start a watch party'));
      expect(stage.focus, 'party.start');
      await stage.keys(tester, 'ENTER');
      expect(stage.party.told, ['begin Glass Harbor, Mira']);
      expect(stage.texts, isNot(contains('Start a watch party')));
      expect(stage.placeOf('party.code'), isNotNull);
      expect(stage.placeOf('party.back'), isNull, reason: 'nothing to go to');
      stage.party.now = StandInParty.running();
      await stage.rest(tester);
      expect(stage.texts.contains(standInCode), isTrue);
      expect(stage.placeOf('party.back'), isNotNull);
      expect(stage.focus, 'party.code');
      // On to what they write.
      await stage.click(tester, 'party.back');
      expect(stage.texts, contains('No messages yet'));
      expect(stage.placeOf('party.code'), isNull);
      await stage.click(tester, 'party.faces');
      expect(stage.placeOf('party.code'), isNotNull);
      expect(stage.texts.contains(standInCode), isTrue);
    });

    _test('it shows the name that the others will see, to type another', _none, (
      tester,
      stage,
    ) async {
      expect(stage.field.text, 'Mira');
      await stage.keys(tester, 'UP');
      expect(stage.focus, 'party.ownName');
      await stage.type(tester, ' N');
      expect(stage.field.text, 'Mira N');
      await stage.keys(tester, 'ENTER');
      expect(stage.party.told, ['begin Glass Harbor, Mira N']);
      // The next one is about to begin: it shows the one that is known by then.
      stage.party.now = const PartyBoard(
        stand: PartyStand.none,
        ownName: 'Noor',
      );
      await stage.rest(tester);
      expect(stage.field.text, 'Noor');
    });

    _test('the name that was typed goes with it', _nameless, (
      tester,
      stage,
    ) async {
      expect(stage.focus, 'party.ownName');
      expect(stage.field.placeholder, 'Guest');
      await stage.type(tester, 'Noor');
      expect(stage.field.text, 'Noor');
      await stage.keys(tester, 'ENTER');
      expect(stage.party.told, ['begin Glass Harbor, Noor']);
    });

    _test('and none goes as none', _nameless, (tester, stage) async {
      await stage.click(tester, 'party.start');
      expect(stage.party.told, ['begin Glass Harbor, ']);
    });

    _test('nothing begins without a film', _none, (tester, stage) async {
      stage.film = null;
      await stage.click(tester, 'party.start');
      expect(stage.party.told, isEmpty);
      expect(stage.texts, contains('Start a watch party'));
    });

    _test(
      'it says why the last one is over',
      () => _Stage(
        StandInParty(
          const PartyBoard(stand: PartyStand.none, word: 'The party is over.'),
        ),
      ),
      (tester, stage) async {
        expect(
          stage.topOf('The party is over.'),
          lessThan(stage.topOf('Everyone plays it')!),
        );
      },
    );
  });

  group('who is there', () {
    Future<void> toPeople(WidgetTester tester, _Stage stage) =>
        stage.click(tester, 'party.faces');

    _test('the code is copied, and the player says so', _runs, (
      tester,
      stage,
    ) async {
      await toPeople(tester, stage);
      await stage.click(tester, 'party.code');
      expect(stage.party.told, ['copy']);
      expect(stage.told, ['copied']);
      stage.party.copies = false;
      await stage.click(tester, 'party.code');
      expect(stage.told, ['copied'], reason: 'it did not work');
    });

    _test(
      'there is nothing to copy while the room is looked for',
      () {
        return _Stage(
          StandInParty(
            const PartyBoard(stand: PartyStand.coming, word: 'Connecting…'),
          ),
        );
      },
      (tester, stage) async {
        expect(stage.focus, 'party.code');
        await stage.keys(tester, 'ENTER');
        await stage.click(tester, 'party.code');
        expect(stage.party.told, isEmpty);
        expect(stage.osd.layers.keys, contains(OsdLayer.partyWaits.index));
        stage.party.now = StandInParty.running();
        await stage.rest(tester);
        expect(
          stage.osd.layers.keys,
          isNot(contains(OsdLayer.partyWaits.index)),
          reason: 'nothing turns any more',
        );
      },
    );

    _test('the host lets everybody pause, or not', _runs, (
      tester,
      stage,
    ) async {
      await toPeople(tester, stage);
      await stage.keys(tester, 'DOWN SPACE');
      expect(stage.focus, 'party.everyone');
      expect(stage.party.told, ['everyone false']);
      await stage.keys(tester, 'ENTER');
      expect(stage.party.told, ['everyone false', 'everyone true']);
    });

    _test(
      'and nobody else',
      () {
        return _Stage(StandInParty(StandInParty.running(everyone: null)));
      },
      (tester, stage) async {
        await toPeople(tester, stage);
        expect(stage.texts, isNot(contains('Everyone can pause')));
        await stage.keys(tester, 'DOWN');
        expect(stage.focus, 'party.leave');
      },
    );

    _test('leaving closes the panel first', _runs, (tester, stage) async {
      await toPeople(tester, stage);
      await stage.click(tester, 'party.leave');
      expect(stage.party.told, ['leave']);
      expect(stage.told, ['closed']);
      expect(stage.panel.isOpen, isFalse);
      expect(stage.osd.layers, isEmpty);
    });

    _test(
      'ten are more than a low window has room for: the focus brings what it is '
      'at',
      () => _Stage(
        StandInParty(
          StandInParty.running(
            people: [
              for (var i = 0; i < 10; i++)
                (
                  name: 'Somebody with a long name $i',
                  state: 'Ready',
                  face: raviLook,
                  isHost: i == 0,
                ),
            ],
          ),
        ),
        size: const Size(960, 540),
      ),
      (tester, stage) async {
        await toPeople(tester, stage);
        bool shows(String id) {
          final place = stage.placeOf(id);
          return place != null && place.top >= 56 && place.bottom <= 540;
        }

        expect(shows('party.code'), isTrue);
        expect(shows('party.leave'), isFalse);
        await stage.keys(tester, 'DOWN DOWN');
        expect(stage.focus, 'party.leave');
        expect(shows('party.leave'), isTrue);
        await stage.keys(tester, 'UP UP');
        expect(shows('party.code'), isTrue);
        await stage.wheel(tester, 'WHEEL_DOWN', times: 20);
        expect(shows('party.leave'), isTrue);
        await stage.wheel(tester, 'WHEEL_UP', times: 20);
        expect(shows('party.code'), isTrue);
      },
    );
  });

  group('what is written', () {
    _test(
      'the code is in the head to be read, and no press copies it there',
      _runs,
      (tester, stage) async {
        final shown = stage.parts
            .where(
              (it) => switch (it.$1) {
                OsdText(:final text) => text == standInCode,
                _ => false,
              },
            )
            .toList();
        expect(shown.length, 1);
        final (text, offset) = shown.single;
        final at = (text as OsdText).at + offset;
        expect(at.dy, lessThan(56));
        expect(at.dx, lessThan(stage.placeOf('party.close')!.left));
        await stage.clickAt(tester, at + const Offset(10, 8));
        expect(stage.party.told, isEmpty);
        expect(stage.field.text, isEmpty);
      },
    );

    _test(
      'in large text its title needs that room',
      () => _Stage(StandInParty.runs(), letters: 2),
      (tester, stage) async {
        expect(stage.texts.contains(standInCode), isFalse);
        await stage.click(tester, 'party.faces');
        expect(stage.texts.contains(standInCode), isTrue);
      },
    );

    _test('Enter and the button send it', _runs, (tester, stage) async {
      expect(stage.focus, 'party.message');
      await stage.type(tester, 'Hello there');
      expect(stage.field.text, 'Hello there');
      await stage.keys(tester, 'ENTER');
      expect(stage.party.told, ['write Hello there']);
      expect(stage.field.text, isEmpty);
      await stage.type(tester, 'Again');
      await stage.click(tester, 'party.send');
      expect(stage.party.told.last, 'write Again');
      expect(stage.field.text, isEmpty);
      expect(stage.field.focused, isTrue, reason: 'one writes on');
    });

    _test('what did not go stays, and so does the rest of it', _runs, (
      tester,
      stage,
    ) async {
      stage.party.rest = (text) => text;
      await stage.type(tester, 'Still here');
      await stage.keys(tester, 'ENTER');
      expect(stage.field.text, 'Still here');
      stage.party.rest = (text) => text.substring(6);
      await stage.keys(tester, 'ENTER');
      expect(stage.field.text, 'here');
      expect(stage.field.caret, 4);
    });

    _test('what was not sent is there again', _runs, (tester, stage) async {
      await stage.type(tester, 'Not yet');
      await stage.keys(tester, 'ESC');
      expect(stage.panel.isOpen, isFalse);
      unawaited(stage.panel.open(device: DeviceClass.desktop));
      await stage.rest(tester);
      expect(stage.field.text, 'Not yet');
      expect(stage.field.caret, 7);
      await stage.keys(tester, 'ENTER');
      expect(stage.party.told, ['write Not yet']);
      stage.panel.close();
      expect(stage.party.draft, isEmpty);
    });

    _test('no letter is the film\'s, wherever the focus is', _runs, (
      tester,
      stage,
    ) async {
      await stage.type(tester, 'fm k');
      expect(stage.field.text, 'fm k');
      await stage.keys(tester, 'TAB TAB');
      expect(stage.focus, 'party.close');
      expect(stage.field.focused, isFalse);
      // It goes to where one writes, and so does what comes after it.
      await stage.type(tester, 'jo');
      expect(stage.field.text, 'fm kjo');
      expect(stage.focus, 'party.message');
      await stage.click(tester, 'party.faces');
      await stage.type(tester, 'fm');
      expect(stage.told, isEmpty);
      expect(stage.party.told, isEmpty);
      // The keys of a keyboard that play stay the film's, as in the options panel.
      await stage.keys(tester, 'PLAYPAUSE');
      expect(stage.told, ['playPause down', 'playPause up']);
    });

    _test('a letter of another script counts as what it types', _runs, (
      tester,
      stage,
    ) async {
      await stage.keys(tester, 'TAB');
      stage.osd.press('f', text: 'а');
      await stage.rest(tester);
      expect(stage.field.text, 'а');
      stage.osd.press('Ctrl+f');
      await stage.rest(tester);
      expect(stage.field.text, 'а');
    });

    _test('the wheel goes through it, and the newest stays below', _full, (
      tester,
      stage,
    ) async {
      final newest = stage.topOf('Message 60.')!;
      expect(stage.topOf('Message 1.'), isNull);
      stage.party.now = StandInParty.running(chats: _many(61));
      await stage.rest(tester);
      expect(stage.topOf('Message 61.'), closeTo(newest, 1));

      // Somebody reads what was: nothing moves under their eyes.
      await stage.wheel(tester, 'WHEEL_UP', times: 6);
      final read = stage.topOf('Message 40.')!;
      expect(stage.topOf('Message 61.'), isNull);
      stage.party.now = StandInParty.running(chats: _many(64));
      await stage.rest(tester);
      expect(stage.topOf('Message 40.'), closeTo(read, 1));
      expect(stage.topOf('Message 64.'), isNull);

      await stage.wheel(tester, 'WHEEL_DOWN', times: 30);
      expect(stage.topOf('Message 64.'), closeTo(newest, 1));
      await stage.wheel(tester, 'WHEEL_UP', times: 200);
      expect(stage.topOf('Message 1.'), isNotNull);
      final first = stage.topOf('Message 1.')!;
      await stage.wheel(tester, 'WHEEL_UP', times: 5);
      expect(stage.topOf('Message 1.'), first, reason: 'that is all');
    });

    _test('who writes is at the newest again', _full, (tester, stage) async {
      await stage.wheel(tester, 'WHEEL_UP', times: 6);
      expect(stage.topOf('Message 60.'), isNull);
      await stage.type(tester, 'Me');
      await stage.keys(tester, 'ENTER');
      stage.party.now = StandInParty.running(
        chats: [..._many(), own(61, 'Me')],
      );
      await stage.rest(tester);
      expect(stage.topOf('Me'), isNotNull);
    });

    _test('a finger draws it along', _full, (tester, stage) async {
      const from = Offset(1200, 400);
      final before = stage.topOf('Message 55.')!;
      stage.osd
        ..move(from.dx, from.dy)
        ..down('MBTN_LEFT')
        ..move(from.dx, from.dy + 60);
      await stage.rest(tester);
      stage.osd.up('MBTN_LEFT');
      await stage.rest(tester);
      expect(stage.topOf('Message 55.'), closeTo(before + 60, 1));
    });

    _test(
      'a name stands once over what one says in a row',
      () {
        return _Stage(
          StandInParty.runs(
            chats: [
              said(1, 'One'),
              said(2, 'Two'),
              said(3, 'Ravi paused for everyone', name: null),
              said(4, 'Three'),
              own(5, 'Four'),
              said(6, 'Five'),
            ],
          ),
        );
      },
      (tester, stage) async {
        expect(stage.texts.where((text) => text == 'Ravi'), hasLength(3));
        expect(stage.texts, isNot(contains('Mira')));
      },
    );
  });

  group('the way through it', () {
    _test('Tab goes round, and the arrows by where things are', _runs, (
      tester,
      stage,
    ) async {
      final seen = <String?>[];
      for (var i = 0; i < 5; i++) {
        seen.add(stage.focus);
        await stage.keys(tester, 'TAB');
      }
      expect(seen, [
        'party.message',
        'party.send',
        'party.close',
        'party.faces',
        'party.message',
      ]);
      await stage.keys(tester, 'Shift+TAB');
      expect(stage.focus, 'party.message');
      await stage.keys(tester, 'RIGHT');
      expect(stage.focus, 'party.send');
      await stage.keys(tester, 'LEFT');
      expect(stage.focus, 'party.message');
      await stage.keys(tester, 'UP');
      expect(stage.focus, 'party.faces');
      await stage.keys(tester, 'UP UP');
      expect(stage.focus, 'party.close');
      await stage.keys(tester, 'DOWN DOWN DOWN');
      expect(stage.focus, 'party.message');
    });

    _test(
      'mirrored where the page is',
      () => _Stage(StandInParty.runs(), locale: const Locale('ar')),
      (tester, stage) async {
        expect(stage.placeOf('party.close')!.left, lessThan(480));
        expect(
          stage.placeOf('party.send')!.left,
          lessThan(stage.placeOf('party.message')!.left),
        );
        await stage.keys(tester, 'LEFT');
        expect(stage.focus, 'party.send');
      },
    );

    for (final (how, page) in [
      ('ESC', 'party.message'),
      ('ESC', 'party.code'),
      ('MBTN_BACK', 'party.code'),
    ]) {
      _test('$how closes it from $page', _runs, (tester, stage) async {
        if (page == 'party.code') await stage.click(tester, 'party.faces');
        await stage.keys(tester, how);
        expect(stage.told, ['closed']);
        expect(stage.osd.layers, isEmpty);
      });
    }

    _test('so does a click beside it, or on the ×', _runs, (
      tester,
      stage,
    ) async {
      await stage.clickAt(tester, const Offset(300, 400));
      expect(stage.told, ['closed']);
      unawaited(stage.panel.open(device: DeviceClass.desktop));
      await stage.rest(tester);
      expect(stage.focus, isNull, reason: 'opened with the mouse');
      expect(stage.field.focused, isTrue, reason: 'and one can type at once');
      // Between two of its parts is not beside it.
      await stage.clickAt(tester, const Offset(1200, 300));
      expect(stage.panel.isOpen, isTrue);
      await stage.click(tester, 'party.close');
      expect(stage.panel.isOpen, isFalse);
    });

    _test('a glyph says its name after a while', _runs, (tester, stage) async {
      final send = stage.placeOf('party.send')!.center;
      stage.osd.move(send.dx, send.dy);
      await stage.rest(tester);
      expect(stage.texts, isNot(contains('Send')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(stage.texts, contains('Send'));
    });

    _test('it stays with the party as that ends', _runs, (tester, stage) async {
      await stage.type(tester, 'He');
      stage.party.now = const PartyBoard(
        stand: PartyStand.none,
        word: 'The party is over.',
        ownName: 'Mira',
      );
      await stage.rest(tester);
      expect(stage.texts, contains('The party is over.'));
      expect(stage.focus, 'party.start');
      stage.party.now = StandInParty.running();
      await stage.rest(tester);
      expect(stage.field.text, isEmpty, reason: 'that was for the others');
    });
  });

  group('what a screen reader is told', () {
    _test('of the page and of what has the focus', _runs, (
      tester,
      stage,
    ) async {
      expect(stage.panel.spoken?.name, 'Watch party');
      expect(stage.panel.spoken?.says, 'Message');
      await stage.type(tester, 'Hi');
      expect(stage.panel.spoken?.says, 'Message: Hi');
      await stage.keys(tester, 'TAB');
      expect(stage.panel.spoken?.says, 'Send');
      await stage.keys(tester, 'TAB TAB');
      expect(stage.panel.spoken?.says, '2 people here, Invite');
      await stage.keys(tester, 'ENTER');
      expect(stage.panel.spoken?.name, 'Here now');
      expect(
        stage.panel.spoken?.says == 'Copy code: A B 1 2   C D 3 4',
        isTrue,
        reason: 'the code, letter by letter',
      );
      await stage.keys(tester, 'DOWN');
      expect(stage.panel.spoken?.says, 'Everyone can pause: On');
      await stage.keys(tester, 'DOWN');
      expect(stage.panel.spoken?.says, 'Leave the party');
      stage.party.now = StandInParty.running(
        stand: PartyStand.lost,
        word: 'Connecting again…',
      );
      expect(stage.panel.spoken?.news, 'Connecting again…');
    });

    _test('of nothing once it is closed', _runs, (tester, stage) async {
      stage.panel.close();
      expect(stage.panel.spoken, isNull);
    });
  });

  _test('closed it costs nothing', _runs, (tester, stage) async {
    expect(stage.party.heardBy, 1);
    stage.panel.close();
    await stage.rest(tester);
    expect(stage.party.heardBy, 0);
    expect(stage.osd.layers, isEmpty);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
