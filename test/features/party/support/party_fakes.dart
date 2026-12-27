import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:skystream/features/party/domain/party_line.dart';

/// Seals nothing.
final class PlainSeal implements PartySeal {
  const PlainSeal();

  @override
  String idOf(String secret) => 'id of $secret';

  @override
  String seal(String text, PartySealed what, Object of) => text;

  @override
  String? open(String sealed, PartySealed what, Object of) => sealed;
}

/// A connection without a net: [said] is what the app told, and the test [tell]s it
/// what the server says.
class FakePartyWire implements PartyWire {
  final _heard = StreamController<Object?>();
  final said = <Map<String, Object?>>[];
  bool isClosed = false;

  @override
  int? closeCode;

  @override
  Stream<Object?> get heard => _heard.stream;

  @override
  void say(String text) => said.add(jsonDecode(text) as Map<String, Object?>);

  @override
  void close() => isClosed = true;

  void tell(Map<String, Object?> it) {
    if (!_heard.isClosed) _heard.add(jsonEncode(it));
  }

  void tellAnything(Object? it) => _heard.add(it);

  void breaks([int? code]) {
    closeCode = code;
    unawaited(_heard.close());
  }

  Iterable<Map<String, Object?>> all(String kind) =>
      said.where((it) => it['t'] == kind);
}

/// A room as the server has it (SERVER.md, 2), as far as the tests of a whole party
/// need it: who is in it, what plays, and who is waited for.
final class FakePartyServer {
  static const int _epoch = 1798430000000;

  final _members = <String, _Member>{};
  final _chats = <Map<String, Object?>>[];
  String? _host, _hostSecret;
  bool isThere = false, everyone = true, plays = false;
  int media = 0;
  int _seq = 0, _at = 0, _chat = 0;
  double _pos = 0;
  Object? _title;
  int? _due;

  /// Whether it can write down another film today.
  bool takesFilms = true;

  /// What it answers to a film that is picked, or null where it takes it.
  String? refusesFilm;

  /// Whether a connection comes about at all.
  bool isReachable = true;

  int get _now => _epoch + clock.now().millisecondsSinceEpoch;
  bool get _waits => _members.values.any((it) => it.isWaitedFor);
  double get pos => plays && !_waits ? _pos + (_now - _at) / 1000 : _pos;

  Future<PartyWire> connect(Map<String, String> headers) async {
    if (!isReachable) throw const PartyRefused();
    final hello = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(headers['x-hello']!))),
    ) as Map<String, Object?>;
    if (hello['make'] == true) {
      if (isThere) throw const PartyRefused(409);
      isThere = true;
      _hostSecret = hello['host'] as String?;
    }
    if (!isThere) throw const PartyRefused(404);
    final id = 'id of ${hello['secret']}';
    final wire = _RoomWire(this, id);
    final member = _members[id] ??= _Member(hello['who']! as String);
    member.wire = wire;
    if (hello['host'] != null && hello['host'] == _hostSecret) _host = id;
    scheduleMicrotask(() {
      for (final it in _members.values) {
        it.wire?.tell({
          't': 'people',
          'who': {
            for (final MapEntry(:key, :value) in _members.entries)
              key: value.who,
          },
        });
      }
      if (_title != null) {
        wire.tell({'t': 'media', 'm': media, 'media': _title});
      }
      wire.tell({'t': 'chats', 'list': _chats});
      _tellRoom();
    });
    return wire;
  }

  /// The connection of [id] is gone, and nobody there has noticed: what is said on
  /// it comes nowhere.
  void swallows(String id) => _members[id]!.wire!.isClosed = true;

  /// Every connection breaks, or [only] that one's.
  void breakOff({String? only}) {
    for (final MapEntry(:key, value: it) in _members.entries) {
      if (only != null && key != only) continue;
      it.wire?.breaks();
      it.wire = null;
    }
  }

  void _hear(String id, Map<String, Object?> said) {
    final me = _members[id]!;
    final isHost = id == _host || (_members[_host]?.isAway ?? true);
    void no(String code) => me.wire?.tell({'t': 'error', 'code': code});
    switch (said) {
      case {'t': 'time', 'c': final int look}:
        return me.wire?.tell({'t': 'time', 'c': look, 's': _now});
      case {'t': 'media', 'after': final int after, 'media': final title!}:
        if (!isHost || after != media) {
          no(isHost ? 'late' : 'rights');
        } else if (refusesFilm case final code?) {
          no(code);
          // The other two aren't followed by how the room is.
          if (code == 'fast' || code == 'big') return;
        } else if (!takesFilms) {
          no('closed');
        } else {
          media++;
          _title = title;
          for (final it in _members.values) {
            it
              ..hasFound = it.isReady = it.hasNone = it.isWaitedFor = false
              ..wire?.tell({'t': 'media', 'm': media, 'media': title});
          }
          plays = false;
          _hasBegun = false;
          _set(plays: said['playing'] == true, pos: said['pos']! as num);
        }
      case {'t': 'state', 'm': final int m, 'playing': final bool on}:
        if (m != media || !isHost && !everyone) {
          no(m != media ? 'late' : 'rights');
        } else {
          _set(plays: on, pos: isHost ? said['pos']! as num : pos);
        }
      case {'t': 'chat', 'x': final sealed!}:
        final chat = {'n': ++_chat, 'from': id, 'at': _now, 'x': sealed};
        _chats.add(chat);
        for (final it in _members.values) {
          it.wire?.tell({'t': 'chat', ...chat});
        }
        return;
      case {'t': 'found', 'm': final int m} when m == media:
        me
          ..hasFound = true
          ..hasNone = false;
      case {'t': 'ready', 'm': final int m} when m == media:
        _freeze();
        me
          ..isReady = true
          ..hasNone = me.isWaitedFor = false;
      case {'t': 'none', 'm': final int m} when m == media:
        _freeze();
        me
          ..hasNone = true
          ..isWaitedFor = false;
      case {'t': 'wait', 'm': final int m} when m == media && me.isReady:
        _freeze();
        me.isWaitedFor = true;
        _due = _now + 30000;
      case {'t': 'away', 'on': final bool on}:
        _freeze();
        me.isAway = on;
        if (on) me.isWaitedFor = false;
      case {'t': 'everyone', 'on': final bool on} when isHost:
        everyone = on;
      case {'t': 'due'} when _due != null && _now >= _due!:
        _freeze();
        for (final it in _members.values) {
          it.isWaitedFor = false;
        }
      case {'t': 'bye'}:
        _freeze();
        _members.remove(id);
    }
    if (!_waits) _due = null;
    _tellRoom();
  }

  /// The place as it is, before what counts for it changes.
  void _freeze() {
    _pos = pos;
    _at = _now;
  }

  bool _hasBegun = false;

  void _set({required bool plays, required num pos}) {
    _pos = pos.toDouble();
    _at = _now;
    this.plays = plays;
    if (!plays || _hasBegun) return;
    _hasBegun = true;
    for (final it in _members.values) {
      it.isWaitedFor = !it.isReady && !it.hasNone && !it.isAway;
    }
    if (_waits) _due = _now + 30000;
  }

  void _tellRoom() {
    _seq++;
    for (final MapEntry(key: id, value: member) in _members.entries) {
      member.wire?.tell({
        't': 'room',
        'seq': _seq,
        'you': id,
        'host': _host,
        'hostIdle': _members[_host]?.isAway ?? true,
        'everyone': everyone,
        'm': media,
        'playing': plays,
        'pos': _pos,
        'at': _at,
        'due': _due,
        'members': [
          for (final MapEntry(:key, :value) in _members.entries)
            {
              'id': key,
              'found': value.hasFound,
              'ready': value.isReady,
              'none': value.hasNone,
              'waiting': value.isWaitedFor,
              'away': value.isAway,
            },
        ],
      });
    }
  }
}

final class _Member {
  _Member(this.who);

  final String who;
  _RoomWire? wire;
  bool hasFound = false,
      isReady = false,
      hasNone = false,
      isWaitedFor = false,
      isAway = false;
}

final class _RoomWire extends FakePartyWire {
  _RoomWire(this._server, this._id);

  final FakePartyServer _server;
  final String _id;

  @override
  void say(String text) {
    super.say(text);
    final it = said.last;
    if (!isClosed) scheduleMicrotask(() => _server._hear(_id, it));
  }
}
