/// The watch party for the film's own window on Windows and Linux, which knows no
/// widget: what stands there, as plain values in the viewer's language, and what its
/// presses do. `lib/features/player/presentation/osd` draws it.
library;

import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

part 'window_party.g.dart';

/// `lib/app` gives the one there is, together with `filmPartyProvider`'s.
@Riverpod(keepAlive: true)
WindowParty? windowParty(Ref ref) => null;

/// It tells of every change of what [glimpse] and [board] give.
abstract interface class WindowParty implements Listenable {
  /// What stands over the film while no panel is open.
  PartyGlimpse glimpse(AppLocalizations l10n);

  /// What stands in its panel.
  PartyBoard board(AppLocalizations l10n);

  /// Begins one with [film], at its place. [name] is what stands in the line for it
  /// by then ([PartyBoard.ownName]); left empty, the viewer is "Guest".
  void begin(RunningFilm film, {required String name});

  /// Sends what fits into one message, and gives back what stays in the field: the
  /// rest, or all of it while the party can't be reached.
  String write(String text);

  /// What stands in the field and isn't sent, for the next time the panel opens in
  /// the same party.
  abstract String draft;

  /// Copies the code, and whether that worked.
  Future<bool> copyCode();

  /// Whether everybody may pause, which the host says.
  void letEveryone({required bool pause});

  void leave();
}

/// What stands over the film.
@immutable
final class PartyGlimpse {
  const PartyGlimpse({this.sign, this.signFace, this.chats = const []});

  /// At the top in the middle, as "Waiting for Ravi", and that one's face.
  final String? sign;
  final PartyLook? signFace;

  /// At the bottom where a line ends, the newest last.
  final List<PartySaid> chats;

  bool get isEmpty => sign == null && chats.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is PartyGlimpse &&
      other.sign == sign &&
      other.signFace == signFace &&
      listEquals(other.chats, chats);

  @override
  int get hashCode => Object.hash(sign, signFace, Object.hashAll(chats));
}

/// How far the viewer's party is.
enum PartyStand {
  /// There is none, or the last one is over ([PartyBoard.word] says so).
  none,

  /// The room is looked for.
  coming,

  /// It runs.
  there,

  /// It runs, and this device looks for its connection.
  lost,
}

/// What stands in the panel.
@immutable
final class PartyBoard {
  const PartyBoard({
    required this.stand,
    this.word,
    this.ownName = '',
    this.code,
    this.people = const [],
    this.chats = const [],
    this.everyone,
  });

  final PartyStand stand;

  /// Why the last one is over, or that this one connects.
  final String? word;

  /// What the line for the viewer's name holds at first, on the way to begin one:
  /// what the others would see. Empty where none is known.
  final String ownName;

  /// What the others type to come in, as people read it: "M4K7 PX2Q". It is the
  /// party's key as well, so it goes into no log and into no id.
  final String? code;

  final List<PartyOne> people;

  /// All that was written, the newest last.
  final List<PartySaid> chats;

  /// Whether everybody may pause. Null on every device but the host's.
  final bool? everyone;

  @override
  bool operator ==(Object other) =>
      other is PartyBoard &&
      other.stand == stand &&
      other.word == word &&
      other.ownName == ownName &&
      other.code == code &&
      other.everyone == everyone &&
      listEquals(other.people, people) &&
      listEquals(other.chats, chats);

  @override
  int get hashCode => Object.hash(
    stand,
    word,
    ownName,
    code,
    everyone,
    Object.hashAll(people),
    Object.hashAll(chats),
  );

  /// Not its code.
  @override
  String toString() => 'PartyBoard(${stand.name}, ${people.length} people)';
}

/// The two colours of somebody's drawn face.
typedef PartyLook = ({Color ground, Color ink});

/// Somebody who is there: "Ravi", and "Ready" under it.
typedef PartyOne = ({String name, String state, PartyLook face, bool isHost});

/// A message, or, without a [name], a line such as "Ravi paused for everyone".
/// [number] tells it from every other.
typedef PartySaid = ({
  int number,
  String? name,
  String text,
  PartyLook face,
  bool isMine,
});
