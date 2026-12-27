import 'dart:async';
import 'dart:convert' show base64Url, jsonDecode, jsonEncode, utf8;
import 'dart:math' show Random, min;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/features/party/domain/party_clock.dart';
import 'package:skystream/features/party/domain/party_room.dart';

/// An open connection to the server, as the line needs it.
abstract interface class PartyWire {
  /// What it says. It ends when the connection does, with [closeCode] known.
  Stream<Object?> get heard;
  int? get closeCode;

  void say(String text);
  void close();
}

/// A connection didn't come about: [status] is the server's answer, null for none.
final class PartyRefused implements Exception {
  const PartyRefused([this.status]);

  final int? status;

  @override
  String toString() => 'PartyRefused($status)';
}

/// What seals the words of a party, so that the server can't read them. What a piece
/// is for is bound to it, and whose it is: the id of who says it, or the number that a
/// title will have.
abstract interface class PartySeal {
  String seal(String text, PartySealed what, Object of);

  /// Null for what the party's key doesn't open, or what was sealed as something else.
  String? open(String sealed, PartySealed what, Object of);

  /// What the room will call who comes in with [secret].
  String idOf(String secret);
}

enum PartySealed { who, media, chat }

/// Who this device is in one party, for as long as that lasts: also what it comes
/// back with.
@immutable
final class PartyPass {
  const PartyPass({required this.secret, this.hostSecret});

  factory PartyPass.make({required bool isHost, Random? random}) {
    final from = random ?? Random.secure();
    String letters() =>
        [for (var i = 0; i < 32; i++) _letters[from.nextInt(_letters.length)]]
            .join();
    return PartyPass(secret: letters(), hostSecret: isHost ? letters() : null);
  }

  static const _letters = 'abcdefghijklmnopqrstuvwxyz0123456789';

  /// By it the room knows who comes back. Nobody else ever sees it.
  final String secret;

  /// Only whoever made the room has one.
  final String? hostSecret;

  /// Nothing of it, not even that it has a host's.
  @override
  String toString() => 'PartyPass()';
}

/// How the connection stands.
enum PartyLink {
  /// It is being made for the first time.
  coming,
  there,

  /// It broke, and is being made again.
  lost,
  ended,
}

/// Why it ended.
enum PartyEnd {
  /// This device left.
  left,

  /// No room has the code, or it is over.
  notThere,

  /// Another room has the code: a new one is to be made.
  taken,
  full,

  /// Too many tries from here.
  tooMany,

  /// The server takes nobody at the moment.
  closed,
  offline,

  /// The same person came in from somewhere else.
  elsewhere,
}

/// What didn't take effect in the room.
enum PartyNo {
  rights,
  late,
  big,
  fast,

  /// Another title, while the server can keep nothing more today.
  closed,
}

/// The party as this device knows it, unsealed.
@immutable
final class PartyNow {
  const PartyNow({
    this.link = PartyLink.coming,
    this.end,
    this.room,
    this.title,
    this.titleOf = 0,
    this.people = const {},
    this.chats = const [],
  });

  final PartyLink link;
  final PartyEnd? end;

  /// Null until the first word of the server.
  final PartyRoom? room;

  /// What plays, and which [PartyRoom.media] that is. Null where nothing is chosen
  /// or it can't be read here.
  final SharedTitle? title;
  final int titleOf;

  /// Who they are, by their ids. One whose name can't be read is missing.
  final Map<String, PartyPerson> people;

  /// What was written, the oldest first.
  final List<PartyChat> chats;

  PartyNow _with({
    PartyLink? link,
    PartyEnd? end,
    PartyRoom? room,
    (SharedTitle?, int)? title,
    Map<String, PartyPerson>? people,
    List<PartyChat>? chats,
  }) => PartyNow(
    link: link ?? this.link,
    end: end ?? this.end,
    room: room ?? this.room,
    title: title == null ? this.title : title.$1,
    titleOf: title == null ? titleOf : title.$2,
    people: people ?? this.people,
    chats: chats ?? this.chats,
  );
}

/// One device's connection to one party's room (SERVER.md, 2): it comes in, comes
/// back after a break, keeps the clock, seals what it says and opens what it hears.
///
/// It tells [onNow] of every change, and [onNo] what the room refused. What the
/// server sends is never taken as it stands: what can't be read is passed over.
///
/// A name and a message are bound to the id of who says them, a title to its number,
/// and a message has a mark of its own. So the server, which hands them on, can neither
/// put one under another's name nor bring an old one again; and nobody in the party can
/// write under another's, for the room says who sent it. Only both together could.
final class PartyLine {
  PartyLine({
    required this.connect,
    required this.seal,
    required this.pass,
    required this.me,
    required this.makes,
    required this.onNow,
    required this.onNo,
    Random? random,
  }) : _random = random ?? Random();

  /// Opens a connection, with what the server is told on it.
  final Future<PartyWire> Function(Map<String, String> headers) connect;
  final PartySeal seal;
  final PartyPass pass;
  final PartyPerson me;

  /// Whether the room is made by this, rather than come into.
  final bool makes;

  final void Function(PartyNow now) onNow;
  final void Function(PartyNo no) onNo;
  final Random _random;

  /// Tries to come back go on for this long.
  static const Duration longestBreak = Duration(minutes: 3);

  /// A look at the clock while nothing else happens.
  static const Duration looksEvery = Duration(minutes: 10);

  /// The letters of a message, before it is sealed.
  static const int mostLetters = 300;

  /// How many messages are kept. The server has the last 50.
  static const int _mostChats = 200;

  late final Stopwatch _watch = clock.stopwatch()..start();
  final DateTime _began = clock.now();
  late final PartyClock _clock = PartyClock(() => _watch.elapsed);

  PartyNow _now = const PartyNow();
  PartyNow get now => _now;

  /// This device's own, known before it comes in.
  late final String _id = seal.idOf(pass.secret);

  /// What the room gave to come back with.
  String? _back;

  PartyWire? _wire;
  StreamSubscription<Object?>? _hears;
  Timer? _again, _looks, _due;
  Duration? _lostAt;
  int _tries = 0;
  int _seq = -1;

  /// The last title that the party itself numbered: the server can't go back.
  int _lastMedia = 0;
  bool _isAsleep = false;

  /// Whether the server has let this device in once: from then on a refusal is a
  /// break like any other, but for a room that is over.
  bool _wasIn = false;

  bool get _hasEnded => _now.link == PartyLink.ended;

  /// The server's time in milliseconds, or null while it isn't known.
  int? get serverNow => _clock.isKnown ? _clock.now : null;

  void _tell(PartyNow now) => onNow(_now = now);

  // -- Coming in, and coming back ---------------------------------------------

  /// A try is under way. The server takes the last one that comes, and tells the one
  /// before it to go: two at once would throw each other out.
  bool _isOpening = false;

  /// Comes in.
  Future<void> open() async {
    if (_hasEnded || _wire != null || _isOpening) return;
    _isOpening = true;
    final PartyWire wire;
    try {
      wire = await connect({'x-hello': _hello(isNew: makes && !_wasIn)});
    } on PartyRefused catch (no) {
      _isOpening = false;
      return _refused(no.status);
    } on Object {
      _isOpening = false;
      return _refused(null);
    }
    _isOpening = false;
    if (_hasEnded) return wire.close();
    _wire = wire;
    _seq = -1;
    // What it knew may be from before the device slept.
    _clock.forget();
    _hears = wire.heard.listen(
      (said) => _hear(wire, said),
      onError: (Object _) {},
      onDone: () => _gone(wire),
    );
    _look();
    for (var i = 1; i < 4; i++) {
      Timer(Duration(milliseconds: 250 * i), () {
        if (_wire == wire) _look();
      });
    }
    _looks?.cancel();
    _looks = Timer.periodic(looksEvery, (_) {
      _clock.renew();
      _look();
    });
  }

  /// Sealed once: the server counts a person anew who comes back with another.
  late final String _who = seal.seal(
    // Some letters are many bytes, and the server takes 380.
    jsonEncode(
      PartyPerson(lineFromOutside(me.name, most: 40), face: me.face).toJson(),
    ),
    PartySealed.who,
    _id,
  );

  /// In a header, so that the server can refuse before there is a connection.
  String _hello({required bool isNew}) {
    final words = jsonEncode({
      'secret': pass.secret,
      'who': _who,
      if (isNew) 'make': true,
      'pass': ?_back,
      'host': ?pass.hostSecret,
    });
    return base64Url.encode(utf8.encode(words)).replaceAll('=', '');
  }

  void _refused(int? status) {
    if (_hasEnded) return;
    if (status == 404) return _end(PartyEnd.notThere);
    if (_wasIn) return _break();
    _end(switch (status) {
      409 => PartyEnd.taken,
      403 => PartyEnd.full,
      429 => PartyEnd.tooMany,
      null => PartyEnd.offline,
      _ => PartyEnd.closed,
    });
  }

  void _gone(PartyWire wire) {
    if (_wire != wire) return;
    final code = wire.closeCode;
    _drop();
    if (_hasEnded) return;
    switch (code) {
      case 4002:
        _end(PartyEnd.elsewhere);
      case 4003:
        _end(PartyEnd.notThere);
      case 4005:
        _end(PartyEnd.tooMany);
      default:
        _wasIn ? _break() : _end(PartyEnd.closed);
    }
  }

  /// The connection broke: it is made again, after longer each time.
  void _break() {
    final lostAt = _lostAt ??= _watch.elapsed;
    if (!_isAsleep && _watch.elapsed - lostAt > longestBreak) {
      return _end(PartyEnd.offline);
    }
    if (_now.link != PartyLink.lost) _tell(_now._with(link: PartyLink.lost));
    if (_isAsleep) return;
    final wait = Duration(seconds: min(15, 1 << min(_tries++, 4)));
    _again?.cancel();
    _again = Timer(wait, () => unawaited(open()));
  }

  void _drop() {
    unawaited(_hears?.cancel());
    _hears = null;
    _wire = null;
    _looks?.cancel();
    _due?.cancel();
  }

  void _end(PartyEnd why) {
    if (_hasEnded) return;
    final wire = _wire;
    _drop();
    _again?.cancel();
    wire?.close();
    _tell(_now._with(link: PartyLink.ended, end: why));
  }

  /// The app has left the screen: a phone cuts the connection then, and nothing
  /// is tried until it is [awake].
  void asleep() {
    _isAsleep = true;
    _again?.cancel();
  }

  void awake() {
    if (!_isAsleep || _hasEnded) return;
    _isAsleep = false;
    if (_wire != null) {
      _clock.forget();
      _look();
    } else if (_now.link == PartyLink.lost) {
      _lostAt = _watch.elapsed;
      _tries = 0;
      _again?.cancel();
      unawaited(open());
    }
  }

  /// Leaves for good.
  void leave() {
    if (_hasEnded) return;
    _say({'t': 'bye'}, isLast: true);
    _end(PartyEnd.left);
  }

  // -- What the room says -----------------------------------------------------

  void _hear(PartyWire wire, Object? said) {
    if (_wire != wire || said is! String) return;
    final Object? json;
    try {
      json = jsonDecode(said);
    } on FormatException {
      return;
    }
    if (json is! Map<String, Object?>) return;
    switch (json) {
      case {'t': 'room'}:
        final room = PartyRoom.fromJson(json);
        if (room == null || room.seq < _seq || room.media < _lastMedia) return;
        _seq = room.seq;
        _wasIn = true;
        _lostAt = null;
        _tries = 0;
        _tell(_now._with(link: PartyLink.there, room: room));
        _waitForDue(room);
      case {'t': 'media', 'm': final int m, 'media': final String sealed}:
        final title = SharedTitle.fromJson(
          _opened(sealed, PartySealed.media, m),
        );
        if (m < _lastMedia) return;
        // Only one that the party sealed counts.
        if (title != null) _lastMedia = m;
        _tell(_now._with(title: (title, m)));
      case {'t': 'people', 'who': final Map<String, Object?> who}:
        if (json['pass'] case final String back) _back = back;
        _tell(
          _now._with(
            people: Map.unmodifiable({
              ..._now.people,
              for (final MapEntry(key: id, value: sealed) in who.entries)
                if (sealed is String) id: ?_personOf(sealed, id),
            }),
          ),
        );
      case {'t': 'chats', 'list': final List<Object?> list}:
        _addChats(list);
      case {'t': 'chat'}:
        _addChats([json]);
      case {'t': 'time', 'c': final int look, 's': final int server}:
        final wasKnown = _clock.isKnown;
        _clock.heard(look, server);
        // Until now nobody knew here when anything is due, nor where the film is.
        if (!wasKnown && _clock.isKnown) {
          _waitForDue(_now.room);
          _tell(_now);
        }
      case {'t': 'there'}:
        _say({'t': 'here'}, isLast: true);
      case {'t': 'error', 'code': final String code}:
        final no = PartyNo.values.asNameMap()[code];
        // A party without its first film is none.
        if (no == PartyNo.closed && _media == 0) return _end(PartyEnd.closed);
        if (no != null) onNo(no);
    }
  }

  Object? _opened(String sealed, PartySealed what, Object of) {
    final text = seal.open(sealed, what, of);
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  PartyPerson? _personOf(String sealed, String id) =>
      switch (_opened(sealed, PartySealed.who, id)) {
        {'name': final String name} && final it => PartyPerson(
          lineFromOutside(name, most: 40),
          face: switch (it['face']) {
            final String face when face.length <= 40 => face,
            _ => null,
          },
        ),
        _ => null,
      };

  static const String _pause = 'pause';

  static String _textOf(Map<Object?, Object?> said) => switch (said['text']) {
    final String text => lineFromOutside(text, most: mostLetters),
    _ => '',
  };

  /// The marks of the messages that are here.
  final _chatMarks = <String>{};

  void _addChats(List<Object?> list) {
    final known = {for (final chat in _now.chats) chat.number};
    final added = [
      for (final it in list)
        if (it
            case {
              'n': final int number,
              'from': final String from,
              'at': final int at,
              'x': final String sealed,
            }
            when known.add(number))
          if (_opened(sealed, PartySealed.chat, from)
              case {'mark': final String mark} && final said
              when (said['act'] == _pause || _textOf(said).isNotEmpty) &&
                  _chatMarks.add('$from $mark'))
            PartyChat(
              number: number,
              from: from,
              at: at,
              text: _textOf(said),
              isPause: said['act'] == _pause,
            ),
    ];
    if (added.isEmpty) return;
    final all = [..._now.chats, ...added]
      ..sort((a, b) => a.number.compareTo(b.number));
    _tell(
      _now._with(
        chats: List.unmodifiable(
          all.length > _mostChats ? all.sublist(all.length - _mostChats) : all,
        ),
      ),
    );
  }

  /// A room that sleeps does nothing by itself: when something is due by time alone,
  /// the host tells it, and the others a little later if nothing came of that.
  void _waitForDue(PartyRoom? room) {
    _due?.cancel();
    final due = room?.due;
    final now = serverNow;
    if (due == null || now == null) return;
    // Said again where nothing comes of it, for two clocks are never the same.
    void wait(int milliseconds, int again) =>
        _due = Timer(Duration(milliseconds: milliseconds), () {
          _say({'t': 'due'});
          if (again > 0) wait(5000, again - 1);
        });
    wait(
      (due - now).clamp(0, 3600000) +
          (room!.isHost ? 0 : 1000 + _random.nextInt(1000)),
      2,
    );
  }

  // -- What this device says --------------------------------------------------

  /// Without the clock nothing goes on, so the first one isn't missed.
  void _look() =>
      _say({'t': 'time', 'c': _clock.ask()}, canBeMissed: _clock.isKnown);

  /// The room closes on one who says more than 40 things at once and one more every
  /// ten seconds, whatever connection they come by. A few less are said here.
  final _words = _Allowance(40 - _spare, const Duration(seconds: 10));
  static const int _spare = 4;

  /// It takes five messages at once and one more every two seconds.
  final _written = _Allowance(5, const Duration(seconds: 2));

  /// False where there is no connection, or too much has been said: nothing is said
  /// later in its place, for by then the room has gone on. What can be missed leaves
  /// the last ten to what can't; and what costs a place in the party [isLast], and
  /// takes of those few that the room allows beyond.
  bool _say(
    Map<String, Object?> what, {
    bool canBeMissed = false,
    bool isLast = false,
  }) {
    final wire = _wire;
    if (wire == null) return false;
    final leaves = isLast ? -_spare : (canBeMissed ? 9 : 0);
    if (!_words.take(_watch.elapsed, leaves: leaves)) return false;
    wire.say(jsonEncode(what));
    return true;
  }

  /// The wall clock and the stopwatch, apart by this at the last look.
  Duration? _apart;

  /// Whether the device slept, a computer that was closed say: the stopwatch stood
  /// still meanwhile, and the party went on. The server's clock is asked anew then.
  void minds() {
    final apart = clock.now().difference(_began) - _watch.elapsed;
    final before = _apart ??= apart;
    if ((apart - before).abs() < const Duration(seconds: 1)) return;
    _apart = apart;
    _clock.forget();
    _look();
  }

  int get _media => _now.room?.media ?? 0;

  /// Another title or episode plays, [at] its place.
  bool pick(SharedTitle title, {required Duration at, required bool plays}) =>
      _say({
        't': 'media',
        'after': _media,
        'media': seal.seal(
          jsonEncode(title.toJson()),
          PartySealed.media,
          _media + 1,
        ),
        'pos': secondsOf(at),
        'playing': plays,
      });

  /// It plays or stands, [at] a place. What the viewer did here is known here at
  /// once, and not when the room has said it back. It [canBeMissed] where nobody
  /// pressed anything.
  bool move({
    required bool plays,
    required Duration at,
    bool canBeMissed = false,
  }) {
    if (!_say({
      't': 'state',
      'm': _media,
      'playing': plays,
      'pos': secondsOf(at),
    }, canBeMissed: canBeMissed)) {
      return false;
    }
    final room = _now.room;
    final now = serverNow;
    if (room != null && now != null && (room.mayLead || room.mayPause)) {
      _tell(
        _now._with(
          room: room.told(plays: plays, place: at, at: now),
        ),
      );
    }
    return true;
  }

  bool found() => _say({'t': 'found', 'm': _media});
  bool ready() => _say({'t': 'ready', 'm': _media});
  bool none() => _say({'t': 'none', 'm': _media});
  bool wait() => _say({'t': 'wait', 'm': _media});
  bool away({required bool isAway}) => _say({'t': 'away', 'on': isAway});
  bool letEveryone({required bool pause}) =>
      _say({'t': 'everyone', 'on': pause});

  /// "Is the host still there?"
  bool askForHost() => _say({'t': 'host'});

  /// Writes [text] to all. False for nothing to send, without a connection, and
  /// where too much has been written just now.
  bool write(String text) {
    final line = lineFromOutside(text, most: mostLetters);
    return line.isNotEmpty && _write({'text': line});
  }

  /// Tells the others who it was that paused.
  bool tellOfPause() => _write({'act': _pause});

  bool _write(Map<String, String> what) =>
      _wire != null &&
      _written.take(_watch.elapsed) &&
      _say({
        't': 'chat',
        'x': seal.seal(
          jsonEncode({
            'mark': _random.nextInt(1 << 32).toRadixString(36),
            ...what,
          }),
          PartySealed.chat,
          _id,
        ),
      }, canBeMissed: true);
}

/// So many at once, and one more every so often.
final class _Allowance {
  _Allowance(this.most, this.oneMoreEvery);

  final int most;
  final Duration oneMoreEvery;

  late double _left = most.toDouble();
  Duration _countedAt = Duration.zero;

  /// Whether there is one [now], which it takes, with so many still left after it.
  /// Less than none may be left: so many beyond [most].
  bool take(Duration now, {int leaves = 0}) {
    final more =
        (now - _countedAt).inMilliseconds / oneMoreEvery.inMilliseconds;
    _left = min(most.toDouble(), _left + more);
    _countedAt = now;
    if (_left < leaves + 1) return false;
    _left--;
    return true;
  }
}
