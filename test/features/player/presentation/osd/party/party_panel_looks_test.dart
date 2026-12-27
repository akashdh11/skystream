// The party's panel on mpv's screen stands beside the party's own: each page of it
// drawn both ways from the same party.
//
// The code is a key. What is held against the widgets here says each text in its
// failures, so the code is taken out before, and its box is looked at by itself.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfCodeBox,
        NfContext,
        NfIconButton,
        NfIcons,
        NfRowCaption;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/party/presentation/party_face.dart';
import 'package:skystream/features/party/presentation/party_lobby.dart'
    show PartyRights;
import 'package:skystream/features/party/presentation/party_panel.dart';
import 'package:skystream/features/party/presentation/party_people.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart'
    show OsdLook;
import 'package:skystream/features/player/presentation/osd/party/osd_party_panel.dart';
import 'package:skystream/features/player/presentation/osd/party/party_stop.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_metrics.dart'
    show PanelMetrics;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/osd_scene_painter.dart';
import '../panel/osd_panel_picture.dart';
import 'party_alike.dart';

/// The party's own panel, where the player puts it.
class _Panel extends ConsumerWidget {
  const _Panel(this.there);

  final AlikeStage there;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final party = ref.watch(filmPartyProvider)!;
    final metrics = PanelMetrics(
      device: DeviceClass.desktop,
      window: MediaQuery.sizeOf(context),
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    return Align(
      alignment: metrics.fromBelow
          ? Alignment.bottomCenter
          : AlignmentDirectional.centerEnd,
      child: SizedBox.fromSize(
        size: metrics.size,
        child: ColoredBox(
          color: context.nf.colors.sheet,
          child: party.panel(context, there.stage.running!, close: () {}),
        ),
      ),
    );
  }
}

final _panel = find.byType(PartyPanel);

/// All of the page with the people but the box with the code.
final _butTheCode = find.byElementPredicate((element) {
  final widget = element.widget;
  return '${widget.runtimeType}' == '_Head' ||
      widget is PartyPeople ||
      widget is PartyRights ||
      widget is NfRowCaption &&
          element.findAncestorWidgetOfExactType<PartyInvite>() != null;
});

/// All of the page with the messages but the code in its head.
final _butTheHeadsCode = find.byElementPredicate((element) {
  final widget = element.widget;
  return '${widget.runtimeType}' == '_Chat' ||
      (widget is NfIconButton ||
              widget is Semantics && (widget.properties.header ?? false)) &&
          _isIn(element, '_Head');
});

bool _isIn(Element element, String type) {
  var isIn = false;
  element.visitAncestorElements((above) {
    isIn = '${above.widget.runtimeType}' == type;
    return !isIn;
  });
  return isIn;
}

/// [scene] without what [isTaken] says, which gets a part with where it is.
OsdScene _without(
  OsdScene scene,
  bool Function(OsdPart part, Offset by) isTaken,
) {
  List<OsdPart> left(List<OsdPart> parts, Offset by) => [
    for (final part in parts)
      if (part is OsdGroup)
        OsdGroup(
          left(part.children, by + part.offset),
          offset: part.offset,
          clip: part.clip,
        )
      else if (!isTaken(part, by))
        part,
  ];
  return OsdScene(left(scene.children, Offset.zero));
}

/// [scene] without the words and the glyphs that stand on the part [id].
OsdScene _withoutOn(OsdScene scene, String id) {
  Rect? place;
  for (final (part, offset) in partsOf(scene)) {
    if (part case OsdBox(id: final its, :final rect) when its == id) {
      place = rect.shift(offset);
    }
  }
  return _without(
    scene,
    (part, by) => switch (part) {
      OsdText(:final at) => place?.inflate(1).contains(at + by) ?? false,
      OsdIcon(:final center) => place?.contains(center + by) ?? false,
      _ => false,
    },
  );
}

/// What of the panel shows the code, which is held against the widgets by itself.
enum _Code { none, inHead, inBox }

/// The party's panel for both, with what a test does to it.
class _Both {
  _Both(this.tester, this.its, {String? name = 'Mira'})
    : there = AlikeStage(name: name);

  final WidgetTester tester;
  final AlikeCase its;
  final AlikeStage there;
  late final WindowParty party = there.partyOf(tester);
  late final OsdPartyPanel drawn;

  Future<void> show() async {
    await there.show(tester, its, _Panel(there));
    drawn = OsdPartyPanel(
      party,
      l10n: () => lookupAppLocalizations(its.locale),
      film: () => there.stage.running,
      onFilmKey: (_, _, _) {},
      onCopied: () {},
    );
    addTearDown(drawn.dispose);
    unawaited(drawn.open(device: DeviceClass.desktop));
  }

  /// One runs, and both show what was written.
  Future<void> begin() async {
    party.begin(there.stage.running!, name: 'Mira');
    await settle(tester);
  }

  Future<void> tap(String stop) async {
    await tester.tap(findStop(stop));
    await settle(tester);
  }

  /// Both show who is there, on a computer: only a phone and a tablet have "Share"
  /// there, and the film has a window of its own on Windows and Linux alone.
  Future<void> toPeople() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tap('party-people');
    drawn.on(OsdClick(PartyStop.faces.id, Offset.zero, 0));
    await tester.pump();
  }

  List<OsdScene> get scenes {
    final look = there.lookOf(tester);
    return [?drawn.scene(look), ?drawn.waits.scene(look)];
  }

  double get by => 2.5 * its.letters;

  Future<void> compare(String name, {_Code code = _Code.none}) async {
    final scenes = this.scenes;
    expect(scenes, isNotEmpty, reason: 'it is drawn');
    final look = there.lookOf(tester);
    final Size(:width, :height) = its.size;
    await savePictures(
      tester,
      '$name ${its.name}',
      scenes,
      of: Rect.fromLTWH(look.mirrored ? 0 : width - 520, 0, 520, height),
    );
    if (code == _Code.inHead) _compareHeadsCode(scenes, look);
    final letters = _letters;
    expectDrawnAs(
      tester,
      switch (code) {
        _Code.none => _panel,
        _Code.inHead => _butTheHeadsCode,
        _Code.inBox => _butTheCode,
      },
      switch (code) {
        _Code.none => scenes,
        _Code.inHead => [
          for (final it in scenes)
            _without(it, (part, _) => part is OsdText && part.text == letters),
        ],
        _Code.inBox => [
          for (final it in scenes) _withoutOn(it, PartyStop.code.id),
        ],
      },
      look.measure,
      by: by,
    );
  }

  String? get _letters => party.board(lookupAppLocalizations(its.locale)).code;

  /// The code in the head is where the widgets have it, or nowhere, as in large
  /// text.
  void _compareHeadsCode(List<OsdScene> scenes, OsdLook look) {
    final letters = _letters;
    expect(letters != null, isTrue, reason: 'there is a code');
    final shown = find.byElementPredicate(
      (element) => switch (element.widget) {
        Text(:final data) => data == letters && _isIn(element, '_Head'),
        _ => false,
      },
      description: 'the code in the head',
    );
    final drawn = [
      for (final (part, offset) in scenes.expand(partsOf))
        if (part case final OsdText text when text.text == letters)
          (text, offset),
    ];
    expect(shown.evaluate().length, its.letters > 1 ? 0 : 1);
    expect(drawn.length, shown.evaluate().length);
    if (drawn.isEmpty) return;
    final (text, offset) = drawn.single;
    final place = tester.getRect(shown);
    final at = text.at + offset;
    expect(at.dx, closeTo(place.left, by));
    expect(at.dy, closeTo(place.top, by));
    expect(widthOf(text, look.measure), closeTo(place.width, by));
    expect(text.direction, TextDirection.ltr);
    expect(text.color, tester.widget<Text>(shown).style!.color);
    compareBoxes(
      find.ancestor(of: shown, matching: find.byType(DecoratedBox)).first,
    );
  }

  /// That the parts [of] stand on boxes in the same place.
  void compareBoxes(Finder of) => expectBoxesAs(tester, of, scenes, by: by);

  Future<void> end() async {
    await there.end(tester);
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  /// Both, on each screen of [alikeCases].
  void both(
    String what,
    Future<void> Function(_Both both) body, {
    String? name = 'Mira',
    List<AlikeCase> cases = alikeCases,
  }) {
    for (final its in cases) {
      testWidgets('$what: ${its.name}', (tester) async {
        final both = _Both(tester, its, name: name);
        await both.show();
        await body(both);
        await both.end();
      });
    }
  }

  both('the way to begin one', (both) async {
    await both.compare('start');
    both.compareBoxes(find.byType(NfButton));
  });

  // High enough for the field to stay where it is: at the edge of a low window the
  // app's goes up a little under the press, and this one stays under the mouse.
  final highCases = [
    for (final (:name, :size, :locale, :letters) in alikeCases)
      (
        name: name,
        size: Size(size.width, size.height + (letters > 1 ? 80 : 0)),
        locale: locale,
        letters: letters,
      ),
  ];

  both('and the name it asks for', name: null, cases: highCases, (both) async {
    await both.tap('party-name');
    await both.compare('name');
    both.compareBoxes(find.byType(NfButton));
  });

  both('the room is looked for', (both) async {
    both.there.stage.holdsDoor = Completer();
    both.party.begin(both.there.stage.running!, name: 'Mira');
    await settle(both.tester);
    await both.compare('coming', code: _Code.inBox);
    both.compareBoxes(find.byType(NfCodeBox));
    // What turns there has a layer of its own.
    final ring = both.scenes.last.children.expand(
      (part) => part is OsdGroup ? part.children : [part],
    );
    expect(ring.whereType<OsdArc>(), hasLength(1));
    both.there.stage.holdsDoor!.complete();
    await settle(both.tester);
  });

  both('two are there', (both) async {
    await both.begin();
    both.there.stage.friend('Ravi');
    await settle(both.tester);
    await both.toPeople();
    await both.compare('two', code: _Code.inBox);
    both
      ..compareBoxes(find.byType(NfCodeBox))
      ..compareBoxes(find.byType(PartyFace));
  });

  both('ten with long names', (both) async {
    await both.begin();
    for (var i = 1; i < 10; i++) {
      both.there.stage.friend(
        i.isEven
            // Flutter measures a letter as it stands beside the next one, mpv's
            // screen as it stands before the "…": at one width in a hundred that
            // is a letter more. This name's cut is at none of them.
            ? 'Somebody whose name goes on and on for long $i'
            : 'اسم طويل جدًا لا ينتهي أبدًا في سطر واحد $i',
      );
    }
    await settle(both.tester);
    await both.tap('party-message');
    await both.compare('ten chat', code: _Code.inHead);
    both.compareBoxes(find.byType(PartyFace));
    await both.toPeople();
    await both.compare('ten', code: _Code.inBox);
  });

  both('nobody has written', (both) async {
    await both.begin();
    await both.tap('party-message');
    await both.compare('empty', code: _Code.inHead);
  });

  both('they write', (both) async {
    await both.begin();
    final ravi = both.there.stage.friend('Ravi');
    final lena = both.there.stage.friend('Lena with a much longer name');
    await settle(both.tester);
    await both.tap('party-message');
    ravi.line.write('Hello');
    ravi.line.write('This one goes on, and is long enough for a second line');
    await settle(both.tester);
    both.party.write('Hi');
    await settle(both.tester, 20);
    both.party.write('Mine is long as well, so that it takes more than a line');
    await settle(both.tester, 20);
    lena.line
      ..write('مرحبا بالجميع')
      ..tellOfPause();
    await settle(both.tester, 20);
    lena.line.write('Sorry, the door');
    await settle(both.tester);
    await both.compare('chat', code: _Code.inHead);
    both.compareBoxes(
      find
          .descendant(
            of: find.descendant(
              of: _panel,
              matching: find.byWidgetPredicate(
                (widget) => '${widget.runtimeType}' == '_Message',
              ),
            ),
            matching: find.byType(DecoratedBox),
          )
          .hitTestable(),
    );
  });

  both('the connection breaks', (both) async {
    await both.begin();
    await both.tap('party-message');
    both.there.stage.server.breakOff();
    await both.tester.pump();
    await both.tester.pump();
    expect(
      find.text(lookupAppLocalizations(both.its.locale).partyAgain),
      findsOneWidget,
    );
    await both.compare('lost', code: _Code.inHead);
    await settle(both.tester, 60);
  });

  both('the last one is over', (both) async {
    await both.begin();
    both.there.stage.server
      ..isThere = false
      ..breakOff();
    await settle(both.tester, 100);
    final word = both.party.board(lookupAppLocalizations(both.its.locale)).word;
    expect(word, isNotNull);
    await both.compare('over');
  });

  testWidgets('the code stands in its box, as large as it has room', (
    tester,
  ) async {
    for (final its in alikeCases) {
      final both = _Both(tester, its);
      await both.show();
      await both.begin();
      await both.toPeople();
      final code = both.party.board(lookupAppLocalizations(its.locale)).code!;
      final box = tester.getRect(find.byType(NfCodeBox));
      final parts = [
        for (final (part, offset) in both.scenes.expand(partsOf))
          (part, offset),
      ];
      final drawn = [
        for (final (part, _) in parts)
          if (part case final OsdText text when text.text == code) text,
      ];
      expect(drawn.length, 1, reason: 'it is there once: ${its.name}');
      final width = widthOf(drawn.single, OsdTextMeasurer.loaded!);
      expect(
        drawn.single.at.dx >= box.left &&
            drawn.single.at.dx + width <= box.right,
        isTrue,
        reason: 'it lies in its box: ${its.name}',
      );
      expect(drawn.single.direction, TextDirection.ltr);
      final glyph = parts.where(
        (it) => switch (it.$1) {
          OsdIcon(:final icon) => icon == NfIcons.copy,
          _ => false,
        },
      );
      expect(glyph, hasLength(1));
      expect(
        [
          for (final (part, _) in parts)
            if ('${part.id}'.contains(code)) 'a part',
        ],
        isEmpty,
        reason: 'no part is called by it',
      );
      await both.end();
    }
  });
}
