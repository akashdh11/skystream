import 'package:flutter/foundation.dart' show immutable;

/// One who is in a watch party, as the room knows them: by an id it made, and what
/// their device has said. Their name is sealed and comes apart.
@immutable
final class PartyMember {
  const PartyMember(
    this.id, {
    this.hasFound = false,
    this.isReady = false,
    this.hasNone = false,
    this.isWaitedFor = false,
    this.isAway = false,
    this.isSlow = false,
  });

  static PartyMember? fromJson(Object? json) => switch (json) {
    {'id': final String id} && final Map<Object?, Object?> it => PartyMember(
      id,
      hasFound: it['found'] == true,
      isReady: it['ready'] == true,
      hasNone: it['none'] == true,
      isWaitedFor: it['waiting'] == true,
      isAway: it['away'] == true,
      isSlow: it['slow'] == true,
    ),
    _ => null,
  };

  final String id;

  /// The film was found on their device.
  final bool hasFound;

  /// It is loaded there, and stands or plays with the others.
  final bool isReady;

  /// None of their extensions has it.
  final bool hasNone;

  /// The others wait for them.
  final bool isWaitedFor;

  /// They have left the player or the app, and may come back.
  final bool isAway;

  /// Theirs has stalled too often to be waited for: it catches up alone.
  final bool isSlow;

  @override
  bool operator ==(Object other) =>
      other is PartyMember &&
      other.id == id &&
      other.hasFound == hasFound &&
      other.isReady == isReady &&
      other.hasNone == hasNone &&
      other.isWaitedFor == isWaitedFor &&
      other.isAway == isAway &&
      other.isSlow == isSlow;

  @override
  int get hashCode =>
      Object.hash(id, hasFound, isReady, hasNone, isWaitedFor, isAway, isSlow);
}

/// A watch party's room, as the server told it last (SERVER.md, 2).
///
/// Times are the server's, in milliseconds.
@immutable
final class PartyRoom {
  const PartyRoom({
    required this.seq,
    required this.you,
    required this.host,
    required this.members,
    this.isHostGone = false,
    this.everyone = true,
    this.media = 0,
    this.plays = false,
    this.place = Duration.zero,
    this.at = 0,
    this.due,
  });

  /// What the server sent, or null where it can't be read.
  static PartyRoom? fromJson(Map<Object?, Object?> json) {
    if (json case {
      'seq': final int seq,
      'you': final String you,
      'host': final String host,
      'members': final List<Object?> members,
    }) {
      return PartyRoom(
        seq: seq,
        you: you,
        host: host,
        members: List.unmodifiable([
          for (final it in members) ?PartyMember.fromJson(it),
        ]),
        isHostGone: json['hostIdle'] == true,
        everyone: json['everyone'] != false,
        media: switch (json['m']) {
          final int m when m > 0 => m,
          _ => 0,
        },
        plays: json['playing'] == true,
        place: placeOf(json['pos']) ?? Duration.zero,
        at: switch (json['at']) {
          final int at => at,
          _ => 0,
        },
        due: switch (json['due']) {
          final int due => due,
          _ => null,
        },
      );
    }
    return null;
  }

  /// A room with a smaller one than the last is an old one.
  final int seq;

  final String you, host;
  final List<PartyMember> members;

  /// The host is gone or away: until then everybody may do what they may.
  final bool isHostGone;

  /// Whether the others may pause, and go on.
  final bool everyone;

  /// Counts what plays: 0 while nothing is chosen.
  final int media;

  final bool plays;

  /// Where the film was [at] that time.
  final Duration place;
  final int at;

  /// When something is due that the room has to be told of, or null.
  final int? due;

  PartyMember? get me => memberOf(you);

  PartyMember? memberOf(String id) {
    for (final member in members) {
      if (member.id == id) return member;
    }
    return null;
  }

  bool get isHost => you == host;

  /// Whether this device may pick what plays, and jump.
  bool get mayLead => isHost || isHostGone;

  /// Whether it may pause, and go on.
  bool get mayPause => mayLead || everyone;

  Iterable<PartyMember> get waitedFor => members.where((it) => it.isWaitedFor);

  /// Whether the film runs: it plays, and nobody is waited for.
  bool get runs => plays && waitedFor.isEmpty;

  /// Where the film is at [now].
  Duration placeAt(int now) =>
      runs && now > at ? place + Duration(milliseconds: now - at) : place;

  /// The room as it will be once it has heard what this device just did [at] that
  /// time, for the while until it says so itself.
  PartyRoom told({
    required bool plays,
    required Duration place,
    required int at,
  }) => PartyRoom(
    seq: seq,
    you: you,
    host: host,
    members: members,
    isHostGone: isHostGone,
    everyone: everyone,
    media: media,
    plays: plays,
    place: place,
    at: at,
    due: due,
  );
}

/// A place in a film, from the seconds that go over the wire. No film is longer than
/// two days.
Duration? placeOf(Object? seconds) =>
    seconds is num && seconds.isFinite && seconds >= 0 && seconds < 172800
    ? Duration(milliseconds: (seconds * 1000).round())
    : null;

/// The seconds of [place], as they go over the wire.
double secondsOf(Duration place) =>
    place.isNegative ? 0 : place.inMilliseconds / 1000;

/// Who somebody in the party is, as their own device says it.
@immutable
final class PartyPerson {
  const PartyPerson(this.name, {this.face});

  /// Empty for one who gave none.
  final String name;

  /// The name of the drawn face they have, or null for none of their own.
  final String? face;

  Map<String, Object?> toJson() => {'name': name, 'face': ?face};

  @override
  bool operator ==(Object other) =>
      other is PartyPerson && other.name == name && other.face == face;

  @override
  int get hashCode => Object.hash(name, face);
}

/// Something that was written in the party.
@immutable
final class PartyChat {
  const PartyChat({
    required this.number,
    required this.from,
    required this.at,
    this.text = '',
    this.isPause = false,
  });

  /// They count up, over all of the room.
  final int number;

  /// Who sent it, as the room says.
  final String from;

  final int at;
  final String text;

  /// Nothing was written: they paused the film for everybody.
  final bool isPause;

  @override
  bool operator ==(Object other) =>
      other is PartyChat &&
      other.number == number &&
      other.from == from &&
      other.at == at &&
      other.text == text &&
      other.isPause == isPause;

  @override
  int get hashCode => Object.hash(number, from, at, text, isPause);
}
