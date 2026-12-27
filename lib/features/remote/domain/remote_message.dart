/// What a phone and the device it steers say to each other over their sealed
/// line: [RemoteOrder] from the phone, [RemoteNews] from the device.
///
/// Each is a small JSON map, `t` its kind. A kind that one side doesn't know
/// reads as null and is passed over: the other may have a newer version.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:skystream/common/browse/shared_title.dart';

/// The buttons of the remote that are keys of a TV's own.
enum RemoteKey { up, down, left, right, ok }

/// The other buttons.
enum RemoteButton { back, home, search }

/// What a phone does to the film.
enum FilmOrder { play, pause, next, previous, leave }

/// The longest text that is typed on a phone.
const int kMostTyped = 2000;

/// The longest name of a phone or a device.
const int kMostNamed = 60;

/// [name] on one line and no longer than [kMostNamed], or null for nothing: the
/// other side says it, and it stands on this one's screen.
String? nameOf(Object? name) {
  if (name is! String) return null;
  final plain = lineFromOutside(name, most: kMostNamed);
  return plain.isEmpty ? null : plain;
}

/// Whether somebody may take the name [one] for [other]: they differ in nothing
/// but capitals, spaces and what nobody sees.
bool looksLikeName(String one, String other) => _asSeen(one) == _asSeen(other);

String _asSeen(String name) => name.replaceAll(_unseen, '').toLowerCase();

final RegExp _unseen = RegExp(
  r'[\s\u2800\p{Default_Ignorable_Code_Point}]+',
  unicode: true,
);

// -- From the phone ------------------------------------------------------------

@immutable
sealed class RemoteOrder {
  const RemoteOrder();

  Map<String, Object?> toJson();

  static RemoteOrder? fromJson(Map<String, Object?> json) => switch (json) {
    {'t': 'hello'} => HelloOrder(name: nameOf(json['name'])),
    {'t': 'ping'} => const PingOrder(),
    {'t': 'key', 'key': final String key, 'down': final bool isDown}
        when _keys.containsKey(key) =>
      KeyOrder(_keys[key]!, isDown: isDown),
    {'t': 'button', 'button': final String button}
        when _buttons.containsKey(button) =>
      ButtonOrder(_buttons[button]!),
    {'t': 'film', 'do': final String act} when _acts.containsKey(act) =>
      FilmActOrder(_acts[act]!),
    {'t': 'jump', 'by': final int by} when by.abs() <= _mostJump.inSeconds =>
      JumpByOrder(Duration(seconds: by)),
    {'t': 'jump', 'to': final int to}
        when to >= 0 && to <= _mostJump.inMilliseconds =>
      JumpToOrder(Duration(milliseconds: to)),
    {'t': 'subtitle'} => SubtitleOrder(_idOf(json['id'])),
    {'t': 'audio', 'id': final String id} => AudioOrder(id),
    {'t': 'volume', 'level': final int level} when level >= 0 => VolumeOrder(
      level,
    ),
    {'t': 'text', 'text': final String text, 'done': final bool isDone}
        when text.length <= kMostTyped && (json['only'] is int?) =>
      TextOrder(text, isDone: isDone, only: json['only'] as int?),
    {'t': 'play', 'no': final int number, 'title': final title} =>
      switch (SharedTitle.fromJson(title)) {
        final title? => PlayOrder(
          number,
          title,
          left: PlaceLeft._fromJson(json['left']),
        ),
        null => null,
      },
    _ => null,
  };

  /// No film is longer, and a number without bounds would turn into a negative
  /// time.
  static const _mostJump = Duration(days: 7);

  static final _keys = RemoteKey.values.asNameMap();
  static final _buttons = RemoteButton.values.asNameMap();
  static final _acts = FilmOrder.values.asNameMap();
}

String? _idOf(Object? id) => id is String ? id : null;

/// The first word: what the phone is called.
final class HelloOrder extends RemoteOrder {
  const HelloOrder({this.name});
  final String? name;

  @override
  Map<String, Object?> toJson() => {'t': 'hello', 'name': ?name};
}

/// "Are you there?"
final class PingOrder extends RemoteOrder {
  const PingOrder();

  @override
  Map<String, Object?> toJson() => const {'t': 'ping'};
}

/// A key goes down or comes up.
final class KeyOrder extends RemoteOrder {
  const KeyOrder(this.key, {required this.isDown});
  final RemoteKey key;
  final bool isDown;

  @override
  Map<String, Object?> toJson() => {
    't': 'key',
    'key': key.name,
    'down': isDown,
  };
}

final class ButtonOrder extends RemoteOrder {
  const ButtonOrder(this.button);
  final RemoteButton button;

  @override
  Map<String, Object?> toJson() => {'t': 'button', 'button': button.name};
}

final class FilmActOrder extends RemoteOrder {
  const FilmActOrder(this.act);
  final FilmOrder act;

  @override
  Map<String, Object?> toJson() => {'t': 'film', 'do': act.name};
}

/// On or back by so many seconds.
final class JumpByOrder extends RemoteOrder {
  const JumpByOrder(this.by);
  final Duration by;

  @override
  Map<String, Object?> toJson() => {'t': 'jump', 'by': by.inSeconds};
}

final class JumpToOrder extends RemoteOrder {
  const JumpToOrder(this.to);
  final Duration to;

  @override
  Map<String, Object?> toJson() => {'t': 'jump', 'to': to.inMilliseconds};
}

/// Another subtitle; null for none.
final class SubtitleOrder extends RemoteOrder {
  const SubtitleOrder(this.id);
  final String? id;

  @override
  Map<String, Object?> toJson() => {'t': 'subtitle', 'id': ?id};
}

final class AudioOrder extends RemoteOrder {
  const AudioOrder(this.id);
  final String id;

  @override
  Map<String, Object?> toJson() => {'t': 'audio', 'id': id};
}

/// In percent, as [VolumeNews] has it.
final class VolumeOrder extends RemoteOrder {
  const VolumeOrder(this.level);
  final int level;

  @override
  Map<String, Object?> toJson() => {'t': 'volume', 'level': level};
}

/// All that stands in the field now; [isDone] with the keyboard's own button.
final class TextOrder extends RemoteOrder {
  const TextOrder(this.text, {this.isDone = false, this.only});
  final String text;
  final bool isDone;

  /// The one field that may have it, a [FieldNews.number], where it was typed for
  /// a hidden one: a password goes nowhere else, least of all into Search.
  final int? only;

  @override
  Map<String, Object?> toJson() => {
    't': 'text',
    'text': text,
    'done': isDone,
    'only': ?only,
  };

  @override
  String toString() => 'TextOrder';
}

/// "Play this", answered by a [PlayNews] with the same [number].
final class PlayOrder extends RemoteOrder {
  const PlayOrder(this.number, this.title, {this.left});
  final int number;
  final SharedTitle title;

  /// Where the phone left it, or null where it starts over there.
  final PlaceLeft? left;

  @override
  Map<String, Object?> toJson() => {
    't': 'play',
    'no': number,
    'title': title.toJson(),
    'left': ?left?._toJson(),
  };
}

/// Where a phone left a film, and how long [ago]: an age and no time of day, since
/// two clocks can differ.
@immutable
final class PlaceLeft {
  const PlaceLeft(this.place, {required this.ago});
  final Duration place;
  final Duration ago;

  /// Null for what is none: the title plays all the same.
  static PlaceLeft? _fromJson(Object? json) => switch (json) {
    {'at': final int at, 'ago': final int ago}
        when at >= 0 &&
            at <= RemoteOrder._mostJump.inMilliseconds &&
            ago >= 0 &&
            ago <= _mostAgo.inSeconds =>
      PlaceLeft(
        Duration(milliseconds: at),
        ago: Duration(seconds: ago),
      ),
    _ => null,
  };

  static const _mostAgo = Duration(days: 36500);

  Map<String, Object?> _toJson() => {
    'at': place.inMilliseconds,
    'ago': ago.inSeconds.clamp(0, _mostAgo.inSeconds),
  };
}

// -- From the device -----------------------------------------------------------

@immutable
sealed class RemoteNews {
  const RemoteNews();

  Map<String, Object?> toJson();

  static RemoteNews? fromJson(Map<String, Object?> json) => switch (json) {
    {'t': 'hello', 'tv': final bool isTv} => HelloNews(
      name: nameOf(json['name']),
      isTv: isTv,
    ),
    {'t': 'pong'} => const PongNews(),
    {'t': 'film'} => FilmNews(RemoteFilm._fromJson(json['film'])),
    {
      't': 'pace',
      'stage': final String stage,
      'plays': final bool plays,
      'moves': final bool isMoving,
      'rate': final num rate,
      'place': final int place,
    }
        when _stages.containsKey(stage) =>
      PaceNews(
        stage: _stages[stage]!,
        plays: plays,
        isMoving: isMoving,
        rate: rate.toDouble(),
        place: Duration(milliseconds: place),
        loadedTo: switch (json['loaded']) {
          final int loaded => Duration(milliseconds: loaded),
          _ => null,
        },
      ),
    {
      't': 'tracks',
      'subtitles': final List<Object?> subtitles,
      'audio': final List<Object?> audio,
    } =>
      TracksNews(
        subtitles: RemoteTrack._listOf(subtitles),
        audio: RemoteTrack._listOf(audio),
      ),
    {'t': 'volume', 'level': final int level, 'most': final int most} =>
      VolumeNews(level: level, most: most),
    {'t': 'volume'} => const VolumeNews.none(),
    {'t': 'field', 'on': final bool isOpen} => FieldNews(
      isOpen: isOpen,
      text: switch (json['text']) {
        final String text when text.length <= kMostTyped => text,
        _ => null,
      },
      isHidden: json['hidden'] == true,
      isSecret: json['secret'] == true,
      number: switch (json['no']) {
        final int number => number,
        _ => 0,
      },
    ),
    {
      't': 'picture',
      'no': final int number,
      'at': final int at,
      'of': final int of,
      'data': final String data,
    } =>
      switch (_bytesOf(data)) {
        final bytes? => PictureNews(number, at: at, of: of, bytes: bytes),
        null => null,
      },
    {'t': 'play', 'no': final int number, 'ok': final bool isTaken} => PlayNews(
      number,
      isTaken: isTaken,
    ),
    _ => null,
  };

  static final _stages = RemoteStage.values.asNameMap();

  static Uint8List? _bytesOf(String data) {
    try {
      return base64Decode(data);
    } on FormatException {
      return null;
    }
  }
}

/// The first word: what the device is called, and whether it is a TV.
final class HelloNews extends RemoteNews {
  const HelloNews({this.name, required this.isTv});
  final String? name;
  final bool isTv;

  @override
  Map<String, Object?> toJson() => {'t': 'hello', 'name': ?name, 'tv': isTv};
}

final class PongNews extends RemoteNews {
  const PongNews();

  @override
  Map<String, Object?> toJson() => const {'t': 'pong'};
}

/// The film in the device's player, or null.
final class FilmNews extends RemoteNews {
  const FilmNews(this.film);
  final RemoteFilm? film;

  @override
  Map<String, Object?> toJson() => {'t': 'film', 'film': ?film?._toJson()};
}

/// What plays, as far as the phone shows it.
@immutable
final class RemoteFilm {
  const RemoteFilm({
    required this.name,
    this.line,
    this.length = Duration.zero,
    this.isLive = false,
    this.hasNext = false,
    this.picture,
  });

  final String name;

  /// The episode, as the device writes it.
  final String? line;

  /// Zero while it isn't known, and for a channel.
  final Duration length;
  final bool isLive;
  final bool hasNext;

  /// The number its picture comes under ([PictureNews]), or null without one.
  final int? picture;

  Map<String, Object?> _toJson() => {
    'name': name,
    'line': ?line,
    'length': length.inMilliseconds,
    'live': isLive,
    'next': hasNext,
    'picture': ?picture,
  };

  static RemoteFilm? _fromJson(Object? json) {
    if (json case {
      'length': final int length,
      'live': final bool isLive,
      'next': final bool hasNext,
    }) {
      return RemoteFilm(
        name: _lineOf(json['name']) ?? '',
        line: _lineOf(json['line']),
        length: Duration(milliseconds: length < 0 ? 0 : length),
        isLive: isLive,
        hasNext: hasNext,
        picture: switch (json['picture']) {
          final int picture => picture,
          _ => null,
        },
      );
    }
    return null;
  }

  static String? _lineOf(Object? text) {
    if (text is! String) return null;
    final line = lineFromOutside(text, most: 300);
    return line.isEmpty ? null : line;
  }

  @override
  bool operator ==(Object other) =>
      other is RemoteFilm &&
      other.name == name &&
      other.line == line &&
      other.length == length &&
      other.isLive == isLive &&
      other.hasNext == hasNext &&
      other.picture == picture;

  @override
  int get hashCode => Object.hash(name, line, length, isLive, hasNext, picture);
}

/// How far a film has come, as `FilmStage` says it.
enum RemoteStage { loading, ready, ended, failed }

/// How the film plays at this moment. It comes with each change but the steady
/// run of the place, which the phone counts on by itself.
final class PaceNews extends RemoteNews {
  const PaceNews({
    this.stage = RemoteStage.loading,
    this.plays = true,
    this.isMoving = false,
    this.rate = 1,
    this.place = Duration.zero,
    this.loadedTo,
  });

  final RemoteStage stage;
  final bool plays;
  final bool isMoving;
  final double rate;
  final Duration place;
  final Duration? loadedTo;

  @override
  Map<String, Object?> toJson() => {
    't': 'pace',
    'stage': stage.name,
    'plays': plays,
    'moves': isMoving,
    'rate': rate,
    'place': place.inMilliseconds,
    'loaded': ?loadedTo?.inMilliseconds,
  };
}

@immutable
final class RemoteTrack {
  const RemoteTrack({required this.id, required this.name, this.isOn = false});
  final String id;
  final String name;
  final bool isOn;

  Map<String, Object?> _toJson() => {'id': id, 'name': name, 'on': isOn};

  static List<RemoteTrack> _listOf(List<Object?> json) => [
    for (final track in json)
      if (track case {
        'id': final String id,
        'name': final String name,
        'on': final bool isOn,
      })
        RemoteTrack(id: id, name: RemoteFilm._lineOf(name) ?? id, isOn: isOn),
  ];

  @override
  bool operator ==(Object other) =>
      other is RemoteTrack &&
      other.id == id &&
      other.name == name &&
      other.isOn == isOn;

  @override
  int get hashCode => Object.hash(id, name, isOn);
}

/// What there is to choose from.
final class TracksNews extends RemoteNews {
  const TracksNews({this.subtitles = const [], this.audio = const []});

  /// None of them on: they are off.
  final List<RemoteTrack> subtitles;
  final List<RemoteTrack> audio;

  /// So many of each are sent: a film can have hundreds of subtitles, and a
  /// frame has its limit.
  static const int most = 100;

  @override
  Map<String, Object?> toJson() => {
    't': 'tracks',
    'subtitles': [for (final track in subtitles.take(most)) track._toJson()],
    'audio': [for (final track in audio.take(most)) track._toJson()],
  };
}

/// The volume in percent, up to [most]; [level] is null where a phone can't set
/// it.
final class VolumeNews extends RemoteNews {
  const VolumeNews({required int this.level, this.most = 100});
  const VolumeNews.none() : level = null, most = 100;
  final int? level;
  final int most;

  @override
  Map<String, Object?> toJson() => {
    't': 'volume',
    if (level != null) ...{'level': level, 'most': most},
  };
}

/// Whether the device's focus is in a text field, and what stands in it: the
/// phone's keyboard writes there.
///
/// What stands in a [isHidden] one, a password's, a key's or an address's, stays
/// on the device. A [isSecret] one shows dots there, and so does the phone.
final class FieldNews extends RemoteNews {
  const FieldNews({
    required this.isOpen,
    this.text,
    this.isHidden = false,
    this.isSecret = false,
    this.number = 0,
  });
  final bool isOpen;
  final String? text;
  final bool isHidden;
  final bool isSecret;

  /// Which field it is: no two that the focus comes into have the same.
  final int number;

  @override
  Map<String, Object?> toJson() => {
    't': 'field',
    'on': isOpen,
    if (!isHidden) 'text': ?text,
    if (isHidden) 'hidden': true,
    if (isSecret) 'secret': true,
    if (isOpen) 'no': number,
  };

  @override
  String toString() => 'FieldNews(isOpen: $isOpen)';
}

/// A piece of the film's picture, as its file is: the phone can't fetch it by
/// itself, for the address may be good on the device alone, or hold a key.
final class PictureNews extends RemoteNews {
  const PictureNews(
    this.number, {
    required this.at,
    required this.of,
    required this.bytes,
  });

  /// Of [RemoteFilm.picture].
  final int number;

  /// Where the piece begins, and how long the whole is.
  final int at;
  final int of;
  final Uint8List bytes;

  /// The largest picture that is sent, and how much of it at a time.
  static const int most = 1 << 20;
  static const int piece = 24 * 1024;

  @override
  Map<String, Object?> toJson() => {
    't': 'picture',
    'no': number,
    'at': at,
    'of': of,
    'data': base64Encode(bytes),
  };
}

/// What became of a [PlayOrder].
final class PlayNews extends RemoteNews {
  const PlayNews(this.number, {required this.isTaken});
  final int number;
  final bool isTaken;

  @override
  Map<String, Object?> toJson() => {'t': 'play', 'no': number, 'ok': isTaken};
}
