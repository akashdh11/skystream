// A party that is as a test says it is, and notes what it is told.
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// No party's: a code is a key, and this one opens nothing.
const standInCode = 'AB12 CD34';

const PartyLook miraLook = (ground: Color(0xFFE8A33D), ink: Color(0xFF241A08));
const PartyLook raviLook = (ground: Color(0xFF5B8DEF), ink: Color(0xFF0A1426));

const PartyOne mira = (
  name: 'Mira (you)',
  state: 'Host',
  face: miraLook,
  isHost: true,
);
const PartyOne ravi = (
  name: 'Ravi',
  state: 'Ready',
  face: raviLook,
  isHost: false,
);

/// What Ravi writes, or [name].
PartySaid said(int number, String text, {String? name = 'Ravi'}) =>
    (number: number, name: name, text: text, face: raviLook, isMine: false);

/// What the viewer writes.
PartySaid own(int number, String text) =>
    (number: number, name: 'Mira', text: text, face: miraLook, isMine: true);

class StandInParty extends ChangeNotifier implements WindowParty {
  StandInParty([
    this._board = const PartyBoard(stand: PartyStand.none, ownName: 'Mira'),
  ]);

  /// One that runs, with the viewer as its host.
  StandInParty.runs({List<PartySaid> chats = const []})
    : _board = running(chats: chats);

  static PartyBoard running({
    PartyStand stand = PartyStand.there,
    List<PartyOne> people = const [mira, ravi],
    List<PartySaid> chats = const [],
    bool? everyone = true,
    String? word,
  }) => PartyBoard(
    stand: stand,
    word: word,
    code: standInCode,
    people: people,
    chats: chats,
    everyone: everyone,
  );

  PartyBoard get now => _board;
  PartyBoard _board;
  set now(PartyBoard board) {
    _board = board;
    notifyListeners();
  }

  PartyGlimpse get seen => _seen;
  PartyGlimpse _seen = const PartyGlimpse();
  set seen(PartyGlimpse seen) {
    _seen = seen;
    notifyListeners();
  }

  /// What it was told, in its order.
  final told = <String>[];

  /// What stays in the field of each message that is written.
  String Function(String text) rest = (_) => '';

  /// Whether the code gets into the clipboard. Nothing is ever put there.
  bool copies = true;

  /// How many listen to it.
  int heardBy = 0;

  @override
  void addListener(VoidCallback listener) {
    heardBy++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    heardBy--;
    super.removeListener(listener);
  }

  @override
  PartyGlimpse glimpse(AppLocalizations l10n) => _seen;

  @override
  PartyBoard board(AppLocalizations l10n) => _board;

  @override
  void begin(RunningFilm film, {required String name}) {
    told.add('begin ${film.now.value.item.title}, $name');
    now = const PartyBoard(stand: PartyStand.coming, word: 'Connecting…');
  }

  @override
  String write(String text) {
    told.add('write $text');
    return rest(text);
  }

  @override
  String draft = '';

  @override
  Future<bool> copyCode() async {
    told.add('copy');
    return copies;
  }

  @override
  void letEveryone({required bool pause}) {
    told.add('everyone $pause');
    now = running(chats: _board.chats, people: _board.people, everyone: pause);
  }

  @override
  void leave() {
    told.add('leave');
    now = const PartyBoard(stand: PartyStand.none);
  }
}
