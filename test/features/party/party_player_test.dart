// What the player has of a party (batch 1, part 5; drawings w2 and w3): the panel
// with its messages and the people, and what stands over the film.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusGroup, FocusGroupKind;
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/domain/party_line.dart' show PartyLine;
import 'package:skystream/features/party/domain/party_room.dart'
    show PartyPerson;
import 'package:skystream/features/party/presentation/party_face.dart';
import 'package:skystream/features/party/presentation/party_over.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/party_stage.dart';

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a party begins with the film that plays, at its place', (
    tester,
  ) async {
    final stage = await _play(tester, at: const Duration(minutes: 12));
    expect(findStop('party-message'), findsNothing);
    await _tap(tester, 'party-start');
    final going = _going(tester)!;
    expect(going.now.title!.name, 'Glass Harbor');
    expect(going.room!.plays, isTrue);
    expect(stage.server.pos, closeTo(12 * 60, 5));
    // The code comes first: the others wait for it.
    expect(find.text(going.shownCode), findsOneWidget);
    expect(find.text('Mira (you)'), findsOneWidget);
    expect(stage.launches, isEmpty);
    expect(stage.finder.asked, isEmpty, reason: 'it plays already');
    await _tap(tester, 'party-chat');
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.text(going.shownCode), findsOneWidget);
    await _tap(tester, 'party-people');
    expect(find.text(going.shownCode), findsOneWidget);
    await _end(tester, stage);
  });

  testWidgets('a screen reader finds the name and the button apart', (
    tester,
  ) async {
    final stage = await _play(tester);
    // A Mac tells VoiceOver of nothing that stands under a field.
    final name = tester.getSemantics(find.byType(EditableText));
    expect(name, isSemantics(label: 'Your name', isTextField: true));
    expect(name.childrenCount, 0);
    expect(
      tester.getSemantics(find.text('Start a watch party')),
      isSemantics(label: 'Start a watch party', isButton: true),
    );
    await _end(tester, stage);
  });

  testWidgets('they write to each other', (tester) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    await _write(tester, 'Hello');
    expect(ravi.now.chats.last.text, 'Hello');
    expect(find.text('Hello'), findsOneWidget);
    expect(_field(tester).text, isEmpty);
    ravi.line.write('Hi there');
    ravi.line.write('Good film');
    await settle(tester);
    // The name stands once over two in a row.
    expect(find.text('Ravi'), findsOneWidget);
    final own = tester.getRect(find.text('Hello'));
    final other = tester.getRect(find.text('Hi there'));
    final panel = tester.getRect(find.byKey(_panel));
    expect(panel.right - own.right, lessThan(own.left - panel.left));
    expect(other.left - panel.left, lessThan(panel.right - other.right));
    expect(
      other.top,
      lessThan(tester.getRect(find.text('Good film')).top),
      reason: 'the newest is the lowest',
    );
    // Nothing is sent of nothing.
    final before = ravi.now.chats.length;
    await _write(tester, '   ');
    expect(ravi.now.chats, hasLength(before));
    await _end(tester, stage);
  });

  testWidgets('what is too long stays for the next message', (tester) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    await _write(tester, 'a' * (PartyLine.mostLetters + 7));
    expect(ravi.now.chats.last.text, hasLength(PartyLine.mostLetters));
    expect(_field(tester).text, 'a' * 7);
    await _end(tester, stage);
  });

  testWidgets('unsent words are there again, however the panel closed', (
    tester,
  ) async {
    final stage = await _play(tester);
    await _withRavi(tester, stage);
    await tester.enterText(findStop('party-message'), 'Not sent yet');
    // A keyboard that floats leaves no room at the edge that would tell of it.
    await tester.tap(find.byKey(_button));
    await settle(tester);
    expect(find.byKey(_panel), findsNothing);
    await tester.tap(find.byKey(_button));
    await settle(tester);
    expect(_field(tester).text, 'Not sent yet');
    await _tap(tester, 'party-people');
    await _tap(tester, 'party-chat');
    expect(_field(tester).text, 'Not sent yet');
    await _tap(tester, 'party-send');
    await tester.tap(find.byKey(_button));
    await settle(tester);
    await tester.tap(find.byKey(_button));
    await settle(tester);
    expect(_field(tester).text, isEmpty);
    await _end(tester, stage);
  });

  testWidgets('over a keyboard there is room for the last words and the line', (
    tester,
  ) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    for (final word in ['One', 'Two', 'Three']) {
      ravi.line.write(word);
    }
    await _write(tester, 'Hello');
    await tester.enterText(findStop('party-message'), 'Not sent yet');
    // What a phone that lies has left above its keyboard.
    await tester.binding.setSurfaceSize(const Size(914, 150));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.physicalSize =
        const Size(914, 150) * tester.view.devicePixelRatio;
    await settle(tester);
    expect(tester.takeException(), isNull);
    final panel = tester.getRect(find.byKey(_panel));
    final line = tester.getRect(findStop('party-message'));
    final last = tester.getRect(find.text('Hello'));
    expect(panel.height, 150);
    expect(line.bottom, lessThanOrEqualTo(panel.bottom));
    expect(last.top, greaterThanOrEqualTo(panel.top));
    expect(last.bottom, lessThan(line.top));
    expect(findStop('party-close'), findsNothing);
    expect(findStop('party-people'), findsNothing);
    expect(_field(tester).text, 'Not sent yet');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await _end(tester, stage);
  });

  group('with a keyboard on the screen of a phone that lies', () {
    Future<(PartyStage, Friend)> writes(
      WidgetTester tester, {
      FormFactorPreset preset = FormFactorPreset.phoneLandscape,
      int words = 6,
    }) async {
      final stage = await _play(tester, preset: preset);
      final ravi = await _withRavi(tester, stage);
      for (var i = 0; i < words; i++) {
        ravi.line.write('Word $i');
      }
      await tester.tap(findStop('party-message'));
      _keyboard(tester, up: true);
      await settle(tester);
      expect(_writes(tester), isTrue);
      return (stage, ravi);
    }

    testWidgets('a tap on the film puts that away, and the next one closes the '
        'panel', (tester) async {
      final (stage, _) = await writes(tester);
      expect(findStop('party-close'), findsNothing);
      await tester.tap(find.byKey(_button));
      _keyboard(tester, up: false);
      await settle(tester);
      expect(_writes(tester), isFalse);
      expect(find.byKey(_panel), findsOneWidget);
      expect(findStop('party-close'), findsOneWidget);
      await tester.tap(find.byKey(_button));
      await settle(tester);
      expect(find.byKey(_panel), findsNothing);
      await _end(tester, stage);
    });

    testWidgets('so does a drag over the messages', (tester) async {
      final (stage, _) = await writes(tester);
      await tester.drag(find.byType(ListView), const Offset(0, 40));
      await settle(tester);
      expect(_writes(tester), isFalse);
      expect(find.byKey(_panel), findsOneWidget);
      await _end(tester, stage);
    });

    testWidgets('and a tap on them, before there are any', (tester) async {
      final (stage, _) = await writes(tester, words: 0);
      await tester.tap(find.text('No messages yet'));
      await settle(tester);
      expect(_writes(tester), isFalse);
      expect(find.byKey(_panel), findsOneWidget);
      await _end(tester, stage);
    });
  });

  testWidgets('on a computer one writes on after a look at the messages', (
    tester,
  ) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    for (var i = 0; i < 40; i++) {
      ravi.line.write('Word $i');
    }
    await tester.tap(findStop('party-message'));
    await settle(tester);
    await tester.drag(find.byType(ListView), const Offset(0, 200));
    await settle(tester);
    expect(_writes(tester), isTrue);
    await tester.tap(find.byKey(_button));
    await settle(tester);
    expect(find.byKey(_panel), findsNothing, reason: 'no keyboard is up');
    await _end(tester, stage);
  });

  testWidgets('a break keeps what was written, and says what it does', (
    tester,
  ) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    stage.server.breakOff();
    await tester.pump();
    await tester.pump();
    expect(find.text('Connecting again…'), findsWidgets);
    await tester.enterText(findStop('party-message'), 'Still here');
    await tester.tap(findStop('party-send'));
    await tester.pump();
    expect(_field(tester).text, 'Still here');
    await settle(tester, 60);
    expect(find.text('Connecting again…'), findsNothing);
    await tester.tap(findStop('party-send'));
    await settle(tester);
    expect(ravi.now.chats.last.text, 'Still here');
    await _end(tester, stage);
  });

  testWidgets('who paused stands among the messages', (tester) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    stage.running!.togglePlay();
    await settle(tester);
    expect(find.text('You paused for everyone'), findsOneWidget);
    ravi.line.tellOfPause();
    await settle(tester);
    expect(find.text('Ravi paused for everyone'), findsOneWidget);
    await _end(tester, stage);
  });

  testWidgets('leaving closes the panel and leaves the film alone', (
    tester,
  ) async {
    final stage = await _play(tester);
    await _withRavi(tester, stage);
    await _tap(tester, 'party-people');
    await _tap(tester, 'party-leave');
    expect(_going(tester), isNull);
    expect(find.byKey(_panel), findsNothing);
    expect(stage.running!.pace.value.plays, isTrue);
    expect(stage.running!.holder, isNull);
    await _end(tester, stage);
  });

  testWidgets('over the film: the newest of the others, for a while', (
    tester,
  ) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    await _tap(tester, 'party-close');
    expect(find.byType(PartyMessages), findsNothing);
    for (var i = 1; i < 5; i++) {
      ravi.line.write('Word $i');
    }
    await settle(tester);
    expect(find.textContaining('Word 1'), findsNothing);
    for (var i = 2; i < 5; i++) {
      expect(find.textContaining('Word $i'), findsOneWidget);
    }
    expect(find.byType(PartyFace), findsNWidgets(3));
    await settle(tester, 80);
    expect(find.byType(PartyMessages), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('over the film: whom it waits for, and what may not be done', (
    tester,
  ) async {
    final stage = await _play(tester);
    final ravi = await _withRavi(tester, stage);
    await _tap(tester, 'party-close');
    ravi.line
      ..found()
      ..ready();
    await settle(tester);
    ravi.line.wait();
    await settle(tester);
    expect(find.text('Waiting for Ravi'), findsOneWidget);
    ravi.line.ready();
    await settle(tester);
    expect(find.byType(PartySignPill), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('one that has ended says so, and another can begin', (
    tester,
  ) async {
    final stage = PartyStage();
    await _play(tester, stage: stage, isOpen: false);
    stage.server.isReachable = false;
    _session(tester).join('AAAA2222', me: const PartyPerson('Mira'));
    await settle(tester, 300);
    await tester.tap(find.byKey(_button));
    await settle(tester);
    expect(
      find.text("The party can't be reached. Check your connection."),
      findsOneWidget,
    );
    stage.server.isReachable = true;
    await _tap(tester, 'party-start');
    expect(find.text('Mira (you)'), findsOneWidget);
    expect(_going(tester)!.now.title!.name, 'Glass Harbor');
    await _end(tester, stage);
  });

  testWidgets('a channel is not for a party', (tester) async {
    final stage = await _play(tester);
    final party = ProviderScope.containerOf(
      tester.element(find.byType(_Player)),
      listen: false,
    ).read(filmPartyProvider)!;
    final item = stage.running!.now.value.item;
    expect(party.isFor(FilmNow(item: item)), isTrue);
    expect(party.isFor(FilmNow(item: item, isLive: true)), isFalse);
    await _end(tester, stage);
  });

  testWidgets('on a TV the remote reaches the people and the field', (
    tester,
  ) async {
    final stage = await _play(tester, preset: FormFactorPreset.tv);
    await _withRavi(tester, stage, start: () => press(tester, 'O'));
    expect(findStop('party-close'), findsNothing);
    expectFocus('party-people');
    await press(tester, 'D');
    expectFocus('party-message');
    await press(tester, 'U');
    expectFocus('party-people');
    await press(tester, 'O');
    await settle(tester);
    expect(find.text('Mira (you)'), findsOneWidget);
    await _end(tester, stage);
  });

  for (final (preset, scale, locale) in [
    (FormFactorPreset.desktop, 1.0, null),
    (FormFactorPreset.desktop, 2.0, null),
    (FormFactorPreset.phonePortrait, 1.0, const Locale('ar')),
    (FormFactorPreset.tv, 1.4, const Locale('hi')),
  ]) {
    testWidgets('it fits: ${preset.name}, $scale, ${locale ?? 'en'}', (
      tester,
    ) async {
      final stage = await _play(
        tester,
        preset: preset,
        textScale: scale,
        locale: locale,
      );
      final ravi = await _withRavi(tester, stage, name: 'A long name ' * 4);
      for (var i = 0; i < 8; i++) {
        stage.friend('Somebody with a name that goes on for long $i');
      }
      await settle(tester);
      ravi.line
        ..write('A message that is long enough for more than one line. ' * 4)
        ..tellOfPause();
      await settle(tester);
      expect(tester.takeException(), isNull);
      await _tap(tester, 'party-people');
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(_button));
      await settle(tester);
      ravi.line.write('Another long one, over the film this time. ' * 5);
      await settle(tester);
      expect(find.byType(PartyMessages), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester, stage);
    });
  }
}

const _panel = Key('panel'), _button = Key('button');

/// The player's places for the party (`party_over_film.dart`, `party_panel.dart`),
/// without the player.
class _Player extends ConsumerStatefulWidget {
  const _Player(this.stage, {required this.isOpen});

  final PartyStage stage;
  final bool isOpen;

  @override
  ConsumerState<_Player> createState() => _PlayerState();
}

class _PlayerState extends ConsumerState<_Player> {
  late bool _isOpen = widget.isOpen;

  /// The player's own panel brings the focus in as it opens.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isOpen) FocusEngine.of(context).requestEntry('overlay');
    });
  }

  @override
  Widget build(BuildContext context) {
    final party = ref.watch(filmPartyProvider)!;
    final film = widget.stage.running!;
    return Row(
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: party,
            builder: (context, _) => Stack(
              children: [
                Align(
                  child: GestureDetector(
                    key: _button,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _isOpen = !_isOpen),
                    child: const SizedBox.square(dimension: 40),
                  ),
                ),
                if (party.isOn && !_isOpen) ...[
                  Align(
                    alignment: AlignmentDirectional.bottomEnd,
                    child: party.messages(context, film),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: party.sign(context, film),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_isOpen)
          SizedBox(
            key: _panel,
            width: 320,
            child: FocusGroup(
              id: 'overlay',
              kind: FocusGroupKind.panel,
              child: party.panel(
                context,
                film,
                close: () => setState(() => _isOpen = false),
              ),
            ),
          ),
      ],
    );
  }
}

PartySession _session(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(_Player)),
  listen: false,
).read(partySessionProvider.notifier);

PartyGoing? _going(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(_Player)),
  listen: false,
).read(partySessionProvider);

TextEditingController _field(WidgetTester tester) => tester
    .widget<EditableText>(
      find.descendant(
        of: findStop('party-message'),
        matching: find.byType(EditableText),
      ),
    )
    .controller;

/// The film plays, with the party's panel beside it.
Future<PartyStage> _play(
  WidgetTester tester, {
  PartyStage? stage,
  Duration at = Duration.zero,
  bool isOpen = true,
  FormFactorPreset preset = FormFactorPreset.desktop,
  double textScale = 1,
  Locale? locale,
}) async {
  final it = stage ?? PartyStage();
  it.plays(
    FilmNow(
      item: MultimediaItem(title: 'Glass Harbor', url: 'here', posterUrl: ''),
    ),
    at: at,
  );
  await pumpParty(
    tester,
    it,
    _Player(it, isOpen: isOpen),
    preset: preset,
    textScale: textScale,
    locale: locale,
  );
  await settle(tester);
  return it;
}

/// A party runs, with somebody else in it, and the panel shows the messages.
/// [start] begins it by a remote's keys, which go on from there.
Future<Friend> _withRavi(
  WidgetTester tester,
  PartyStage stage, {
  String name = 'Ravi',
  Future<void> Function()? start,
}) async {
  if (start == null) {
    await _tap(tester, 'party-start');
  } else {
    await start();
    await settle(tester);
  }
  final ravi = stage.friend(name);
  await settle(tester);
  if (start == null) {
    await _tap(tester, 'party-chat');
  } else {
    await press(tester, 'UUU');
    expectFocus('party-chat');
    await press(tester, 'O');
    await settle(tester);
  }
  return ravi;
}

/// Whether what is typed goes into the line for a message.
bool _writes(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

/// The system's own, which covers more than half of a phone that lies.
void _keyboard(WidgetTester tester, {required bool up}) {
  tester.view.viewInsets = FakeViewPadding(
    bottom: up ? 240 * tester.view.devicePixelRatio : 0,
  );
  addTearDown(tester.view.resetViewInsets);
}

Future<void> _write(WidgetTester tester, String text) async {
  await tester.enterText(findStop('party-message'), text);
  await _tap(tester, 'party-send');
}

Future<void> _tap(WidgetTester tester, String stop) async {
  await tester.ensureVisible(findStop(stop));
  await tester.pump();
  await tester.tap(findStop(stop));
  await settle(tester);
}

/// Everybody goes, so that no timer is left.
Future<void> _end(WidgetTester tester, PartyStage stage) async {
  await tester.pumpWidget(const SizedBox());
  stage.end();
  await settle(tester, 100);
}
