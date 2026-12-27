import '../../../../../common/playback/window_party.dart';

/// What the party's panel shows.
enum PartyPage {
  /// The way to begin one.
  start,

  /// The code, who is there, and what one may do.
  people,

  /// What was written.
  chat;

  /// While the room is looked for there is only the code to wait for.
  static PartyPage of(PartyStand stand, {required bool showsPeople}) =>
      switch (stand) {
        PartyStand.none => start,
        PartyStand.coming => people,
        PartyStand.there || PartyStand.lost => showsPeople ? people : chat,
      };
}

/// What can have the focus in the party's panel.
enum PartyStop {
  back,
  close,

  /// Where the viewer says who they are.
  ownName,
  start,
  code,
  everyone,
  leave,

  /// Who is there, which opens the list of them.
  faces,
  message,
  send;

  /// Its part on the screen.
  String get id => 'party.$name';

  static final Map<String, PartyStop> _ids = {
    for (final stop in values) stop.id: stop,
  };
  static PartyStop? of(String? id) => _ids[id];

  /// Those of [page], one row under the other.
  static List<List<PartyStop>> rowsOf(PartyPage page, PartyBoard board) =>
      switch (page) {
        PartyPage.start => [
          const [close],
          const [ownName],
          const [start],
        ],
        PartyPage.people => [
          [if (board.stand != PartyStand.coming) back, close],
          const [code],
          if (board.everyone != null) const [everyone],
          const [leave],
        ],
        PartyPage.chat => const [
          [close],
          [faces],
          [message, send],
        ],
      };

  /// Where one begins on [page].
  static PartyStop entryOf(PartyPage page, PartyBoard board) => switch (page) {
    PartyPage.start => board.ownName.isEmpty ? ownName : start,
    PartyPage.people => code,
    PartyPage.chat => message,
  };
}
