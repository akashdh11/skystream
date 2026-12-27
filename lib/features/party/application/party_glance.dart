import 'dart:async' show Timer;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show ChangeNotifier, immutable;
import 'package:skystream/features/party/application/party_driver.dart'
    show PartyRefusal;
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

/// What stands at the top of the film.
@immutable
sealed class PartySign {
  const PartySign();
}

/// The party has ended by itself.
final class SignEnd extends PartySign {
  const SignEnd(this.why);

  final PartyEnd why;

  @override
  bool operator ==(Object other) => other is SignEnd && other.why == why;

  @override
  int get hashCode => why.hashCode;
}

/// The connection broke, and is being made again.
final class SignLost extends PartySign {
  const SignLost();
}

/// The viewer pressed what is the host's.
final class SignNo extends PartySign {
  const SignNo(this.why);

  final PartyRefusal why;

  @override
  bool operator ==(Object other) => other is SignNo && other.why == why;

  @override
  int get hashCode => why.hashCode;
}

/// The film stands for these, by their ids. This device is not among them: the
/// player shows by itself that it loads.
final class SignWaits extends PartySign {
  const SignWaits(this.first, this.count);

  final String first;
  final int count;

  @override
  bool operator ==(Object other) =>
      other is SignWaits && other.first == first && other.count == count;

  @override
  int get hashCode => Object.hash(first, count);
}

/// What of a party is seen over the film: the last messages, each for a moment, and
/// one sign at the top. Without a party nothing of it runs.
final class PartyGlance extends ChangeNotifier {
  /// How long a message stands.
  static const Duration chatStands = Duration(seconds: 8);
  static const Duration refusalStands = Duration(seconds: 3);
  static const Duration endStands = Duration(seconds: 6);

  /// As many messages stand at once.
  static const int mostChats = 3;

  PartyNow? _now;
  final _chats = <({PartyChat chat, Duration until})>[];
  final Stopwatch _watch = clock.stopwatch()..start();

  /// The last message that has been here, shown or not.
  int _last = 0;
  bool _wasIn = false;
  PartyRefusal? _no;
  bool _showsEnd = false;
  Timer? _chatsEnd, _noEnds, _endEnds;

  /// The oldest first.
  List<PartyChat> get chats => [for (final it in _chats) it.chat];

  PartySign? get sign {
    final now = _now;
    if (now == null) return null;
    if (now.link == PartyLink.ended) {
      return _showsEnd ? SignEnd(now.end!) : null;
    }
    if (now.link == PartyLink.lost) return const SignLost();
    if (_no case final no?) return SignNo(no);
    final room = now.room;
    if (room == null || !room.plays) return null;
    final others = [
      for (final it in room.waitedFor)
        if (it.id != room.you) it.id,
    ];
    return others.isEmpty ? null : SignWaits(others.first, others.length);
  }

  /// Whether there is a party to show something of, its end for a moment included.
  bool get isOn => switch (_now?.link) {
    null => false,
    PartyLink.ended => _showsEnd,
    _ => true,
  };

  /// The party as it is now, or null once this device has left.
  void heard(PartyNow? now) {
    final before = _now;
    _now = now;
    if (now == null || before?.link == PartyLink.ended) _clear();
    if (now == null) return notifyListeners();
    if (now.link == PartyLink.ended) {
      if (before?.link != PartyLink.ended && _wasIn) {
        _showsEnd = true;
        _endEnds = Timer(endStands, () {
          _showsEnd = false;
          notifyListeners();
        });
      }
      return notifyListeners();
    }
    final newest = now.chats.lastOrNull?.number ?? 0;
    // What was written before this device came in is read in the panel.
    if (_wasIn) {
      final until = _watch.elapsed + chatStands;
      for (final chat in now.chats) {
        if (chat.number > _last && chat.from != now.room?.you) {
          _chats.add((chat: chat, until: until));
        }
      }
      if (_chats.length > mostChats) {
        _chats.removeRange(0, _chats.length - mostChats);
      }
      _waitForChats();
    }
    if (newest > _last) _last = newest;
    if (now.link == PartyLink.there) _wasIn = true;
    notifyListeners();
  }

  void refused(PartyRefusal why) {
    _no = why;
    _noEnds?.cancel();
    _noEnds = Timer(refusalStands, () {
      _no = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void _waitForChats() {
    _chatsEnd?.cancel();
    if (_chats.isEmpty) return;
    _chatsEnd = Timer(_chats.first.until - _watch.elapsed, () {
      _chats.removeWhere((it) => it.until <= _watch.elapsed);
      _waitForChats();
      notifyListeners();
    });
  }

  void _clear() {
    _chatsEnd?.cancel();
    _noEnds?.cancel();
    _endEnds?.cancel();
    _chats.clear();
    _last = 0;
    _wasIn = _showsEnd = false;
    _no = null;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }
}
