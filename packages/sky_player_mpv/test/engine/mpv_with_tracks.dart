import 'dart:convert';

import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';

import 'made_up_disk.dart';

typedef Track = Map<String, Object?>;

Track picture(int id, {int? height, List<int>? programs}) => {
  'id': id,
  'type': 'video',
  'codec': 'h264',
  'demux-h': ?height,
  if (programs != null) ...{
    'program-ids': programs,
    'hls-bitrate': 1000000 * id,
  },
};

Track sound(
  int id, {
  String? language,
  String? title,
  bool isDefault = false,
  List<int>? programs,
}) => {
  'id': id,
  'type': 'audio',
  'codec': 'aac',
  'lang': ?language,
  'title': ?title,
  'default': isDefault,
  'program-ids': ?programs,
};

Track text(
  int id, {
  String? language,
  bool isForced = false,
  bool isDefault = false,
}) => {
  'id': id,
  'type': 'sub',
  'codec': 'subrip',
  'lang': ?language,
  'forced': isForced,
  'default': isDefault,
};

/// What mpv was given with `sub-add`, and how.
typedef Given = ({
  String text,
  String flag,
  String label,
  String language,
  Object? encoding,
});

/// Gives a fake mpv tracks that follow what the engine writes, as mpv 0.42's do.
final class MpvWithTracks {
  MpvWithTracks(this.fake, this._disk) {
    fake.reactions.addAll({
      'vid': (value) {
        _pick('video', value);
        if (dropsOthers) {
          _pick('audio', 'no');
          _pick('sub', 'no');
        }
        fake.change('video-params/gamma', null);
      },
      'aid': (value) =>
          _pick('audio', undecodable.contains(value) ? 'no' : value),
      // One subtitle can't be both: mpv says yes, and does nothing.
      'sid': (value) =>
          value == second && value != 'no' ? null : _pick('sub', value),
      'secondary-sid': (value) => value == playing('sub') && value != 'no'
          ? null
          : _pick('sub', value, isSecond: true),
    });
    fake.results.addAll({'sub-add': _addSubtitle, 'sub-remove': _remove});
  }

  final FakeMpvClient fake;
  final MadeUpDisk _disk;

  /// The sounds it has no decoder for.
  final Set<int> undecodable = {};

  /// Whether another picture costs the sound and the subtitle.
  bool dropsOthers = false;

  /// What it holds when it was told to play another track, in place of what it
  /// held: nothing at first, since it reads the film again for that.
  Track Function(Track held) thenHolds = (held) =>
      {...held, 'cache-duration': 0.0}
        ..remove('cache-end')
        ..remove('seekable-ranges');

  /// Every subtitle it was given, and what it was told right before each.
  final List<Given> given = [];

  List<Track> _rows = const [];

  /// The number of what plays of [type], or null.
  int? playing(String type) => _selected(type, isSecond: false);

  /// That of the second subtitle.
  int? get second => _selected('sub', isSecond: true);

  /// The facts of a film with [rows]. The first of each type play, or those that
  /// mpv guesses.
  Map<String, Object?> film(
    List<Track> rows, {
    int? vid,
    int? sid,
    int? aid,
    String? gamma,
  }) {
    _rows = [for (final row in rows) row];
    int? first(String type) => _rows
        .where((row) => row['type'] == type)
        .map((row) => row['id']! as int)
        .firstOrNull;
    _select('video', vid ?? first('video'));
    _select('audio', aid ?? first('audio'));
    _select('sub', sid);
    return {
      'track-list': _rows,
      'video-params/gamma': gamma,
      'aid': aid ?? first('audio'),
      'sid': sid ?? 'no',
      'secondary-sid': 'no',
    };
  }

  /// Plays another one of [type]. The engine is told with whatever comes next.
  void playSecretly(String type, int id) {
    _select(type, id);
    fake.properties['track-list'] = _rows;
  }

  int? _selected(String type, {required bool isSecond}) => _rows
      .where(
        (row) =>
            row['type'] == type &&
            row['selected'] == true &&
            (row['main-selection'] == 1) == isSecond,
      )
      .map((row) => row['id']! as int)
      .firstOrNull;

  void _pick(String type, Object value, {bool isSecond = false}) {
    const held = 'demuxer-cache-state';
    if (fake.properties[held] case final Track before when value != 'no') {
      fake.properties[held] = thenHolds(before);
    }
    if (value == 'auto') return;
    _select(type, value is int ? value : null, isSecond: isSecond);
    fake.change('track-list', _rows);
  }

  void _select(String type, int? id, {bool isSecond = false}) => _rows = [
    for (final row in _rows)
      if (row['type'] != type ||
          row['selected'] == true && (row['main-selection'] == 1) != isSecond)
        row
      else
        {
          ...row,
          'selected': row['id'] == id,
          'main-selection': row['id'] == id ? (isSecond ? 1 : 0) : null,
        },
  ];

  Object? _addSubtitle(List<Object?> command) {
    final [_, path, flag, label, language] = command.cast<String>();
    final content = utf8.decode(
      _disk.files[path] ?? (throw StateError('$path is not there')),
    );
    given.add((
      text: content,
      flag: flag,
      label: label,
      language: language,
      encoding: fake.properties['sub-codepage'],
    ));
    if (content.startsWith('?')) {
      throw const MpvException(MpvError.command, 'command sub-add');
    }
    final id = _rows
        .where((row) => row['type'] == 'sub')
        .fold(
          0,
          (most, row) => row['id']! as int > most ? row['id']! as int : most,
        );
    _rows = [
      ..._rows,
      {
        'id': id + 1,
        'type': 'sub',
        'external': true,
        'external-filename': path,
        'codec': content.startsWith('[Script Info]') ? 'ass' : 'subrip',
      },
    ];
    if (flag == 'select') _select('sub', id + 1);
    fake.change('track-list', _rows);
    return null;
  }

  Object? _remove(List<Object?> command) {
    _rows = [
      for (final row in _rows)
        if (row['type'] != 'sub' || row['id'] != command[1]) row,
    ];
    fake.change('track-list', _rows);
    return null;
  }
}
