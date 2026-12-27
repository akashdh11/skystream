import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// A subtitle that isn't inside the media, as the engine lists it.
@immutable
final class MpvExternalSubtitle {
  const MpvExternalSubtitle(this.number, this.subtitle, {this.file});

  /// What makes its id. It stays the same for one open.
  final int number;
  final ExternalSubtitle subtitle;

  /// The path mpv was given, once it has the subtitle.
  final String? file;

  TrackRef get ref => TrackRef(TrackType.text, 'x:$number');
}

/// What there is to play, in the port's words, and the way back to mpv's.
@immutable
final class MpvTracks {
  const MpvTracks._(
    this.infos,
    this._rows, {
    required this.isInOneList,
    this.secondSid,
    this.subtitleCodec,
  });

  /// Reads mpv's `track-list`.
  ///
  /// [gammas] are the `video-params/gamma` of the pictures that have played, by
  /// their `vid`: mpv knows them only from then on. [external] are the subtitles
  /// that aren't inside the media. While one of them is on its way, [picked]
  /// says so, and it shows as selected already.
  factory MpvTracks.read(
    Object? trackList, {
    Map<int, String> gammas = const {},
    List<MpvExternalSubtitle> external = const [],
    TrackRef? picked,
  }) {
    final all = [
      if (trackList is List<Object?>)
        for (final row in trackList.cast<Map<String, Object?>>()) _Row(row),
    ];
    // A subtitle's file may hold a film too. That one isn't for the viewer.
    final own = [
      for (final row in all)
        if (!row.has('external')) row,
    ];
    final pictures = [
      for (final row in own)
        if (row.isOf('video') && !row.has('albumart')) row,
    ];
    final playing = pictures.firstWhereOrNull((row) => row.isPlaying);
    final sounds = <List<_Row>>[];
    for (final row in own.where((row) => row.isOf('audio'))) {
      final same = sounds.firstWhereOrNull(
        (sound) => _isOnceMore(row, sound, pictures),
      );
      same == null ? sounds.add([row]) : same.add(row);
    }

    final infos = <TrackInfo>[];
    final rows = <TrackRef, List<_Row>>{};
    void add(TrackInfo info, List<_Row> itsRows) {
      infos.add(info);
      rows[info.ref] = itsRows;
    }

    for (final row in pictures) {
      add(_pictureInfo(row, gammas[row.id]), [row]);
    }
    for (final sound in sounds) {
      add(_soundInfo(sound, playing, pictures), sound);
    }
    bool isSelected(TrackRef ref, _Row? row) =>
        picked == null ? row?.isPlaying ?? false : ref == picked;
    for (final row in own.where((row) => row.isOf('sub'))) {
      final ref = TrackRef(TrackType.text, 's:${row.id}');
      final title = row.text('title');
      add(
        TrackInfo(
          ref: ref,
          label: title ?? row.language ?? '',
          language: row.language,
          codec: row.text('codec'),
          flags: {...row.flags, ..._flagsInTitle(title, isText: true)},
          selected: isSelected(ref, row),
        ),
        [row],
      );
    }
    for (final MpvExternalSubtitle(:ref, :subtitle, :file) in external) {
      final row = file == null
          ? null
          : all.firstWhereOrNull((row) => row.isOf('sub') && row.isFile(file));
      final title = _named(subtitle.label);
      final language = _languageTag(subtitle.language);
      add(
        TrackInfo(
          ref: ref,
          label: title ?? language ?? '',
          language: language,
          flags: {TrackFlag.external, ..._flagsInTitle(title, isText: true)},
          selected: isSelected(ref, row),
        ),
        [?row],
      );
    }
    return MpvTracks._(
      List.unmodifiable(infos),
      rows,
      isInOneList: own.every(
        (row) =>
            row.isOf('video') ||
            !row.has('selected') ||
            playing == null ||
            row.isInListOf(playing),
      ),
      secondSid: all.firstWhereOrNull((row) => row.isSecond)?.id,
      subtitleCodec: all
          .firstWhereOrNull((row) => row.isOf('sub') && row.isPlaying)
          ?.text('codec'),
    );
  }

  /// The pictures, the sounds and the subtitles, each in mpv's order, then the
  /// external subtitles.
  final List<TrackInfo> infos;

  /// The entries of `track-list` behind each track. A sound that is inside each
  /// quality has one per quality, and an external subtitle none until mpv has
  /// it.
  final Map<TrackRef, List<_Row>> _rows;

  /// Whether all that plays comes in the parts of the picture. On HLS a sound or
  /// a subtitle can have a list of its own, and while FFmpeg waits for the next
  /// part of one of them, it hands on nothing of the others.
  final bool isInOneList;

  /// The `sid` of the second subtitle that shows. Null for none.
  final int? secondSid;

  /// What kind of subtitle mpv shows, one from outside the media too, for which the
  /// list says nothing of it. Null for none. Not that of the second one.
  final String? subtitleCodec;

  /// What to set in mpv, in this order, so that [ref] plays. Nothing when mpv
  /// has no such track, nor for `auto`, which isn't one.
  ///
  /// Where the sound is inside each quality, a picture takes its own along: with
  /// that of another quality mpv would load both.
  Map<String, Object> settingsFor(TrackRef ref) {
    final property = switch (ref.type) {
      TrackType.video => 'vid',
      TrackType.audio => 'aid',
      TrackType.text => 'sid',
    };
    if (ref.isOff) return {property: 'no'};
    final rows = _rows[ref] ?? const [];
    if (rows.isEmpty) return const {};
    if (ref.type == TrackType.audio) {
      return {property: _partFor(_playing(TrackType.video)?.single, rows).id};
    }
    final row = rows.single;
    final sound = _playing(TrackType.audio) ?? const [];
    final itsSound = ref.type == TrackType.video && sound.length > 1
        ? sound.firstWhereOrNull(row.sharesProgramWith)
        : null;
    return {property: row.id, 'aid': ?itsSound?.id};
  }

  /// The number of the server that [ref] comes from, or its part for the picture
  /// that plays. Null if nobody knows.
  int? serverOf(TrackRef ref) => _rowOf(ref)?.server;

  /// The sound to play in place of [sound], which can't be had: the same once
  /// more, else another one in its language. Null if there is none.
  ///
  /// With [elsewhere] only one from another server counts. None counts that is
  /// [lost], or whose server [isGone].
  TrackRef? insteadOf(
    TrackRef sound, {
    bool elsewhere = false,
    Set<TrackRef> lost = const {},
    bool Function(int server)? isGone,
  }) {
    final own = _rowOf(sound);
    if (own == null) return null;
    final others = [
      for (final info in infos)
        if (info.ref.type == TrackType.audio &&
            info.ref != sound &&
            !lost.contains(info.ref))
          if (_rowOf(info.ref) case final row?)
            if (row.server case final server
                when (!elsewhere || server != null && server != own.server) &&
                    !(server != null && (isGone?.call(server) ?? false)))
              (info: info, row: row),
    ];
    final other =
        others.firstWhereOrNull((it) => it.row.isLike(own)) ??
        others.firstWhereOrNull(
          (it) =>
              own.language != null &&
              it.row.language == own.language &&
              it.info.flags.contains(TrackFlag.commentary) ==
                  _flagsOf(sound).contains(TrackFlag.commentary),
        );
    return other?.info.ref;
  }

  Set<TrackFlag> _flagsOf(TrackRef ref) =>
      infos.firstWhereOrNull((info) => info.ref == ref)?.flags ?? const {};

  /// The entry behind [ref], for a sound the one that goes with the picture.
  _Row? _rowOf(TrackRef ref) {
    final rows = _rows[ref] ?? const [];
    return rows.isEmpty
        ? null
        : _partFor(_playing(TrackType.video)?.single, rows);
  }

  /// The entries behind the track of [type] that plays.
  List<_Row>? _playing(TrackType type) => _rows.entries
      .firstWhereOrNull(
        (entry) =>
            entry.key.type == type && entry.value.any((row) => row.isPlaying),
      )
      ?.value;

  static TrackInfo _pictureInfo(_Row row, String? gamma) {
    final height = row.number('demux-h');
    final bitrate = row.number('hls-bitrate') ?? row.number('demux-bitrate');
    return TrackInfo(
      ref: TrackRef(TrackType.video, 'v:${row.id}'),
      label:
          row.text('title') ??
          (height != null ? '${height}p' : null) ??
          (bitrate != null ? '${(bitrate / 1000).round()} kbps' : null) ??
          row.language ??
          '',
      language: row.language,
      codec: row.text('codec'),
      width: row.number('demux-w'),
      height: height,
      frameRate: row.frameRate,
      bitrate: bitrate,
      hdr: row.isDolbyVision
          ? 'dv'
          : switch (gamma) {
              'pq' => 'hdr10',
              'hlg' => 'hlg',
              _ => null,
            },
      flags: row.flags,
      selected: row.isPlaying,
    );
  }

  static TrackInfo _soundInfo(
    List<_Row> sound,
    _Row? playing,
    List<_Row> pictures,
  ) {
    final row = _partFor(playing, sound);
    final title = row.text('title');
    return TrackInfo(
      ref: TrackRef(TrackType.audio, 'a:${sound.first.id}'),
      label: title ?? row.language ?? '',
      language: row.language,
      codec: row.text('codec'),
      bitrate: row.number('demux-bitrate') ?? _bitrateOf(row, pictures),
      channels: row.number('demux-channel-count'),
      flags: {...row.flags, ..._flagsInTitle(title, isText: false)},
      selected: sound.any((row) => row.isPlaying),
    );
  }

  /// Whether [row] is [sound] once more, for another quality: they are alike,
  /// and there is no picture that both belong to.
  static bool _isOnceMore(_Row row, List<_Row> sound, List<_Row> pictures) =>
      row.programs.isNotEmpty &&
      sound.every(
        (other) =>
            row.isLike(other) &&
            !row.sharesProgramWith(other) &&
            !pictures.any(
              (picture) =>
                  picture.sharesProgramWith(row) &&
                  picture.sharesProgramWith(other),
            ),
      );

  /// The part of [sound] that belongs to [picture], else its first.
  static _Row _partFor(_Row? picture, List<_Row> sound) =>
      sound.firstWhereOrNull(
        (row) => picture?.sharesProgramWith(row) ?? false,
      ) ??
      sound.first;

  /// The bitrate the playlist gives a sound. One that a quality has too is that
  /// of its picture and sound together, and says nothing of the sound.
  static int? _bitrateOf(_Row sound, List<_Row> pictures) {
    final bitrate = sound.number('hls-bitrate');
    final isOfBoth = pictures.any(
      (picture) => picture.number('hls-bitrate') == bitrate,
    );
    return isOfBoth ? null : bitrate;
  }
}

/// One entry of `track-list` (input.rst:3538). mpv leaves out what it doesn't
/// know, also a number that is zero ([mpv-src] command.c:2147).
extension type const _Row(Map<String, Object?> _fields) {
  int get id => _fields['id']! as int;

  bool isOf(String type) => _fields['type'] == type;

  bool has(String flag) => _fields[flag] == true;

  /// Not the second subtitle, which mpv selects too.
  bool get isPlaying => has('selected') && _fields['main-selection'] != 1;
  bool get isSecond => has('selected') && _fields['main-selection'] == 1;

  int? number(String field) => _fields[field] as int?;

  /// Of a stream in parts: our FFmpeg counts the servers that its tracks are on,
  /// the first one is 0.
  int? get server => switch (_fields['metadata']) {
    {'variant_server': final String number} => int.tryParse(number),
    _ => null,
  };

  double? get frameRate => _fields['demux-fps'] as double?;

  String? text(String field) => _named(_fields[field] as String?);

  String? get language => _languageTag(text('lang'));

  bool get isDolbyVision => _fields['dolby-vision-profile'] != null;

  Set<TrackFlag> get flags => {
    if (has('default')) TrackFlag.isDefault,
    if (has('forced')) TrackFlag.forced,
    if (has('commentary')) TrackFlag.commentary,
    if (has('hearing-impaired')) TrackFlag.hearingImpaired,
  };

  /// The programs it is in: on HLS the qualities, on DASH a single one.
  List<Object?> get programs =>
      _fields['program-ids'] as List<Object?>? ?? const [];

  /// Whether it is inside the parts of [picture]. What has a list of its own can
  /// be for a single quality too, but it always has a name.
  bool isInListOf(_Row picture) =>
      text('title') == null &&
      const SetEquality<Object?>().equals(
        programs.toSet(),
        picture.programs.toSet(),
      );

  bool sharesProgramWith(_Row other) => programs.any(other.programs.contains);

  bool isLike(_Row other) => const [
    'title',
    'lang',
    'commentary',
    'hearing-impaired',
    'visual-impaired',
  ].every((field) => _fields[field] == other._fields[field]);

  /// Whether mpv has it from [path]. It spells a path its own way, so only the
  /// file's name counts.
  bool isFile(String path) =>
      p.basename(text('external-filename') ?? '') == p.basename(path);
}

/// [text] without the space around it, or null when nothing is left.
String? _named(String? text) {
  final name = text?.trim() ?? '';
  return name.isEmpty ? null : name;
}

/// [tag] as the source gave it, or null when it names no language.
String? _languageTag(String? tag) {
  final language = _named(tag);
  return language?.toLowerCase() == 'und' ? null : language;
}

/// What a title says that the flags may not: many files have the words alone.
Set<TrackFlag> _flagsInTitle(String? title, {required bool isText}) => {
  if (title != null) ...{
    if (_commentary.hasMatch(title)) TrackFlag.commentary,
    if (isText && _isForced(title)) TrackFlag.forced,
  },
};

/// In English, German, Spanish, French, Portuguese, Polish, Russian and more.
final _commentary = RegExp('[ck]omm?ent|коммент', caseSensitive: false);

/// "Signs & Songs" is what a dubbed film leaves in its own language. With the
/// dialogue in it too, it is for those who don't hear the dub.
bool _isForced(String title) =>
    _forced.hasMatch(title) ||
    _signs.hasMatch(title) && !_dialogue.hasMatch(title);

final _forced = RegExp(r'(?<!\bno[nt]?[\s-]*)\bforced\b', caseSensitive: false);
final _signs = RegExp(r'\bsigns\b', caseSensitive: false);
final _dialogue = RegExp(
  r'(?<!\bno\s+)\b(full|dialog(ue)?s?)\b',
  caseSensitive: false,
);
