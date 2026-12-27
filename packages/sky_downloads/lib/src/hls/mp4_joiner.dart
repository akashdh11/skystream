import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../plain.dart';
import 'byte_work.dart';
import 'joiner.dart';
import 'mp4_boxes.dart';

/// Joins the parts of a fragmented mp4 to one `.mp4`.
///
/// The file keeps the header of its first part, with a track more for each list
/// of sound. In front it says how long it is and where its parts lie, or no
/// player could seek: the room for that is kept until [finish].
///
/// Apple's own reader (QuickTime, Files) takes no time from a fragment: it adds
/// up how long the samples stand, from 0 on. So each track is written without a
/// gap ([_inRow]), and its list of edits says what its first moment is.
final class Mp4Joiner implements Joiner {
  Mp4Joiner._(this._parts, this._tracks, this._sounds, this._scale);

  /// For a film of [parts] picture parts with the header [head], and of sound
  /// lists with [soundHeads] in the [languages], in three letters.
  factory Mp4Joiner({
    required Uint8List head,
    required List<Uint8List> soundHeads,
    required List<String?> languages,
    required int parts,
  }) => onBytes(() {
    final own = Mp4Head(head);
    final picture =
        own.tracks.where((track) => track.isPicture).firstOrNull ??
        (throw JoinFault.noPicture);
    var last = own.tracks.map((track) => track.id).reduce(math.max);
    final beside = [
      for (final head in soundHeads)
        Mp4Head(head).tracks.where((track) => track.isSound).firstOrNull ??
            (throw JoinFault.broken),
    ];
    final tracks = [
      for (final track in own.tracks) _Track.of(track, list: 0, id: track.id),
      for (final (k, track) in beside.indexed)
        _Track.of(track, list: k + 1, id: ++last),
    ];
    final joiner = Mp4Joiner._(parts, tracks, [
      for (final _ in beside) _Sound(),
    ], picture.scale);
    return joiner
      .._begin = joiner._headOf(own, beside, languages, next: last + 1);
  });

  /// Goes on where [plain] stands ([toPlain]).
  factory Mp4Joiner.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return Mp4Joiner._(
        from.read('parts'),
        [
          for (final track in from.read<List<Object?>>('tracks'))
            _Track.fromPlain(track),
        ],
        [
          for (final sound in from.read<List<Object?>>('sounds'))
            _Sound.fromPlain(sound),
        ],
        from.read('scale'),
      )
      .._lengthAt = from.read('lengthAt')
      .._movieScale = from.read('movieScale')
      .._roomAt = from.read('roomAt')
      .._number = from.read('number')
      .._stretch = from.maybe('stretch')
      .._from = from.read('from')
      .._shift = from.read('shift')
      .._end = from.maybe('end')
      .._begun = from.read('begun')
      .._at = from.read('at');
  }

  /// How many picture parts there are, for the room of the index.
  final int _parts;

  /// All tracks of the file.
  final List<_Track> _tracks;
  final List<_Sound> _sounds;

  /// How many units a second has for the picture. All times here are in these,
  /// but for those of a sound.
  final int _scale;

  Uint8List _begin = Uint8List(0);
  int _lengthAt = 0;
  int _movieScale = 1;
  int _roomAt = 0;

  /// The number of the last fragment.
  int _number = 0;

  /// The stretch of the picture's last part, what its times are moved by, and
  /// when its next frame is due by that stretch's own clock.
  int? _stretch;
  int _shift = 0;
  int? _end;

  /// When the last part began, by that clock, and by its list in microseconds.
  int _begun = 0;
  int _at = 0;

  /// The first stretch before that whose times are moved as much: over some
  /// breaks the clock simply goes on.
  int _from = 0;

  /// The header that each list had last, and what its parts need of it.
  final Map<int, (Uint8List, Map<int, _Own>)> _heads = {};

  @override
  Uint8List begin() => _begin;

  /// What the lists of edits say and the film's length, which lie in the header,
  /// and the index behind that.
  @override
  List<({int from, int to})> get room => [
    for (final at in [
      _lengthAt,
      for (final track in _tracks) track.editAt,
    ]..sort())
      (from: at, to: at + 8),
    (from: _roomAt, to: _roomAt + _room),
  ];

  @override
  int soundFrom(int track) => _sounds[track].part;

  @override
  Map<String, Object?> toPlain() => {
    'parts': _parts,
    'tracks': [for (final track in _tracks) track.toPlain()],
    'sounds': [for (final sound in _sounds) sound.toPlain()],
    'scale': _scale,
    'lengthAt': _lengthAt,
    'movieScale': _movieScale,
    'roomAt': _roomAt,
    'number': _number,
    'stretch': ?_stretch,
    'from': _from,
    'shift': _shift,
    'end': ?_end,
    'begun': _begun,
    'at': _at,
  };

  // -- The header ------------------------------------------------------------

  Uint8List _headOf(
    Mp4Head own,
    List<Mp4Track> beside,
    List<String?> languages, {
    required int next,
  }) {
    final movie = <Uint8List>[];
    for (final box in own.movie.inside) {
      switch (box.type) {
        case 'trak':
          movie.add(_trackOf(box));
        case 'mvhd' when beside.isNotEmpty:
          final bytes = Uint8List.fromList(box.whole);
          movie.add(bytes..put32(bytes.length - 4, next));
        case 'mvex':
          for (final (k, track) in beside.indexed) {
            movie.add(
              _trackOf(
                track.box,
                id: _tracks[own.tracks.length + k].id,
                language: languages[k],
              ),
            );
          }
          movie.add(
            mp4Box('mvex', [
              // How long the film is, filled in at the end.
              mp4Box('mehd', [
                mp4Numbers(const [1 << 24, 0, 0]),
              ]),
              for (final inner in box.inside)
                if (inner.type != 'mehd') inner.whole,
              for (final (k, track) in beside.indexed)
                mp4Box('trex', [
                  Uint8List.fromList(track.usual)
                    ..put32(4, _tracks[own.tracks.length + k].id),
                ]),
            ]),
          );
        default:
          movie.add(box.whole);
      }
    }
    final kind = own.kind?.whole ?? _usualKind;
    final box = mp4Box('moov', movie);
    // Found from its boxes, so no other four bytes are taken for it.
    final length = mp4Boxes(box).single.at(const ['mvex', 'mehd']);
    _lengthAt = kind.length + length.body + 4;
    for (final track in Mp4Head(box).tracks) {
      final edits = track.box.at(const ['edts', 'elst']);
      _tracks.firstWhere((it) => it.id == track.id).editAt =
          kind.length + edits.body + 16;
    }
    _movieScale = own.scale;
    _roomAt = kind.length + box.length;
    return (BytesBuilder(copy: false)
          ..add(kind)
          ..add(box)
          ..add(mp4Box('free', [Uint8List(_room - 8)])))
        .takeBytes();
  }

  /// An index of all parts, and an empty box behind it. That box is always there:
  /// FFmpeg takes an index that ends where the film begins for a list of all
  /// fragments, and passes over those it doesn't name.
  int get _room => 40 + 12 * _parts + 8;

  static final Uint8List _usualKind = mp4Box('ftyp', [
    Uint8List.fromList('iso6\x00\x00\x00\x00iso6mp41'.codeUnits),
  ]);

  /// The track [box] with a list of edits of its own: the parts' times have what
  /// its own says. One from another file gets the number [id] and its
  /// [language].
  static Uint8List _trackOf(Mp4Box box, {int? id, String? language}) =>
      mp4Box('trak', [
        for (final inner in box.inside)
          if (inner.type == 'tkhd') ...[
            if (id == null)
              inner.whole
            else
              _with32(inner, at: inner.bytes[0] == 0 ? 12 : 20, value: id),
            _edits,
          ] else if (inner.type == 'mdia')
            mp4Box('mdia', [
              for (final media in inner.inside)
                if (media.type == 'mdhd' && language?.length == 3)
                  _withLanguage(media, language!)
                else if (media.type == 'minf')
                  _withLead(media)
                else
                  media.whole,
            ])
          else if (inner.type != 'edts')
            inner.whole,
      ]);

  /// "All of the track, from its moment 0 on": the 0 is filled in at the end.
  static final Uint8List _edits = mp4Box('edts', [
    mp4Box('elst', [
      mp4Numbers(const [1 << 24, 1, 0, 0, 0, 0, 1 << 16]),
    ]),
  ]);

  /// The tables [box] of a track. For AAC they say that a player has to read one
  /// sample ahead, and with that, that the list of edits is all there is to know
  /// of the beginning. Apple's reader leaves out 44 ms more otherwise.
  static Uint8List _withLead(Mp4Box box) => mp4Box('minf', [
    for (final inner in box.inside)
      if (inner.type == 'stbl' && _isAac(inner))
        mp4Box('stbl', [
          for (final table in inner.inside)
            if (table.type != 'sgpd' && table.type != 'sbgp') table.whole,
          _lead,
        ])
      else
        inner.whole,
  ]);

  static bool _isAac(Mp4Box tables) =>
      tables.at(const ['stsd']).bytes.has(_aac, 12);

  static final Uint8List _aac = Uint8List.fromList('mp4a'.codeUnits);

  /// A group of the kind "roll" by one sample, that no sample has to be in.
  static final Uint8List _lead =
      (BytesBuilder(copy: false)
            ..add(
              mp4Box('sgpd', [
                mp4Numbers([1 << 24, _roll, 2, 1]),
                Uint8List(2)..put16(0, 0xFFFF),
              ]),
            )
            ..add(
              mp4Box('sbgp', [
                mp4Numbers([0, _roll, 0]),
              ]),
            ))
          .takeBytes();
  static const int _roll = 0x726F6C6C;

  static Uint8List _with32(Mp4Box box, {required int at, required int value}) =>
      Uint8List.fromList(box.whole)..put32(box.body - box.start + at, value);

  static Uint8List _withLanguage(Mp4Box box, String language) =>
      Uint8List.fromList(box.whole)..put16(
        box.body - box.start + (box.bytes[0] == 0 ? 20 : 32),
        language.codeUnits.fold(0, (sum, letter) => sum << 5 | letter - 96),
      );

  /// What the parts of [list] need of their header [head]. It can be another one
  /// behind each break, with other numbers for the same tracks.
  Map<int, _Own> _ownOf(int list, Uint8List? head) {
    if (head == null) throw JoinFault.broken;
    if (_heads[list] case (final last, final own)
        when identical(last, head) ||
            last.length == head.length && last.has(head, 0)) {
      return own;
    }
    final left = [
      for (final track in _tracks)
        if (track.list == list) track,
    ];
    final own = <int, _Own>{};
    final others = Mp4Head(head).tracks.toList();
    void pair(bool Function(_Track one, Mp4Track other) isSame) =>
        others.removeWhere((track) {
          final same = left
              .where((it) => it.isLike(track) && isSame(it, track))
              .firstOrNull;
          if (same == null) return false;
          left.remove(same);
          own[track.id] = _Own(same, track);
          return true;
        });
    pair((a, b) => a.language == b.language);
    pair((a, b) => true);
    // One that the file doesn't have is left out, but not all of the sound: the
    // film would be silent, although there is some from here on.
    for (final track in others) {
      if (left.any((it) => it.kind == track.kind) ||
          track.isSound && !_tracks.any((it) => it.kind == track.kind)) {
        throw JoinFault.anotherFormat;
      }
      own[track.id] = _Own(null, track);
    }
    _heads[list] = (head, own);
    return own;
  }

  // -- The parts -------------------------------------------------------------

  @override
  bool addSound(int track, int index, StreamPart part) => onBytes(() {
    final sound = _sounds[track];
    if (sound.bytes > 0 && sound.bytes + part.bytes.length > waitingMost) {
      throw JoinFault.lostSound;
    }
    final runs = [
      for (final fragment in _fragmentsOf(part, _ownOf(track + 1, part.head)))
        ...fragment.where((run) => run.own.track != null),
    ];
    if (runs.isEmpty) throw JoinFault.broken;
    var last = sound.coming ?? sound.stretch;
    var end = sound.comingEnd;
    final begun = sound.comingBegun;
    for (final (k, run) in runs.indexed) {
      last = stretchOf(
        part.stretch,
        last: last,
        isAfterJump:
            end != null &&
            _isJump(
              run.time,
              end,
              byList: k == 0 && begun != null
                  ? begun.time +
                        _units(part.at - begun.at, _soundTrack(track).scale)
                  : null,
              scale: _soundTrack(track).scale,
            ),
      );
      var time = run.time;
      for (final sample in run.samples) {
        if (sound.isNew(last, time)) {
          sound.add((
            part: index,
            stretch: last,
            time: time,
            sample: sample,
          ), of: part.bytes.length);
        }
        time += sample.time;
      }
      end = time;
    }
    sound
      ..coming = last
      ..comingEnd = end
      ..comingBegun = (time: runs.first.time, at: part.at);
    return true;
  });

  @override
  JoinedPart addPicture(StreamPart part) => onBytes(() {
    final fragments = _fragmentsOf(part, _ownOf(0, part.head));
    final pictures = <(List<_Run>, _Run)>[];
    // Some give each track fragments of its own. No player finds that sound
    // after a jump, so it goes to the picture it is heard with.
    final apart = <_Run>[];
    for (final fragment in fragments) {
      final runs = [
        for (final run in fragment)
          if (run.own.track != null && run.samples.isNotEmpty) run,
      ];
      final picture = runs
          .where((run) => run.own.track!.kind == 'vide')
          .firstOrNull;
      picture == null ? apart.addAll(runs) : pictures.add((runs, picture));
    }
    final before = _end == null ? 0 : _end! + _shift;
    if (pictures.isEmpty) {
      // Behind the first one a part may have sound alone, as the last one often
      // does.
      if (_end == null) throw JoinFault.noPicture;
      if (fragments.isEmpty) throw JoinFault.broken;
      if (apart.isEmpty) {
        return (bytes: Uint8List(0), place: (length: 0, time: 0, isKey: false));
      }
    }
    if (_tracks.any((it) => it.isCut) ||
        _end != null && _sounds.any((it) => it.isLost(before, _scale))) {
      throw JoinFault.lostSound;
    }
    // From here on nothing goes wrong any more.
    final waiting = _Waiting(apart);
    final out = BytesBuilder(copy: false);
    if (pictures.isEmpty) _putSoundAlone(out, part, apart, waiting);
    for (final (k, (runs, picture)) in pictures.indexed) {
      _setClock(part, picture.time, [
        ...runs,
        if (k == 0) ...apart,
      ], isFirst: k == 0);
      final end = _end = picture.time + picture.length;
      _putFragments(out, [
        for (final run in runs) _moved(run),
        ...waiting
            .until(k == pictures.length - 1 ? null : end, _scale)
            .map(_moved),
        ..._soundUntil(end),
      ]);
    }
    final after = _end! + _shift;
    for (final (k, sound) in _sounds.indexed) {
      sound.look(after, _soundTrack(k).scale);
    }
    return (
      place: (
        length: out.length,
        // How far the film has gone on, with what is missing in between.
        time: math.max(0, after - before),
        isKey: pictures.firstOrNull?.$2.samples.first.isKey ?? false,
      ),
      bytes: out.takeBytes(),
    );
  });

  /// Writes a part that has no picture, but the sound [runs].
  void _putSoundAlone(
    BytesBuilder out,
    StreamPart part,
    List<_Run> runs,
    _Waiting waiting,
  ) {
    int inPicture(int time, _Run run) =>
        inScale(time, from: run.own.track!.scale, to: _scale);
    final before = _stretch;
    _setClock(
      part,
      [for (final run in runs) inPicture(run.time, run)].reduce(math.min),
      runs,
      isFirst: true,
    );
    final end = [for (final run in runs) inPicture(run.time + run.length, run)]
        .reduce(math.max);
    // It can end before the picture did.
    if (_stretch != before || end > _end!) _end = end;
    _putFragments(out, [
      ...waiting.until(null, _scale).map(_moved),
      ..._soundUntil(_end!),
    ]);
  }

  /// Whether what begins at [time] isn't by the clock of what has ended at [end]
  /// and would begin at [byList].
  static bool _isJump(
    int time,
    int end, {
    required int? byList,
    required int scale,
  }) =>
      (time - end).abs() > jumpSeconds * scale &&
      (byList == null || (time - byList).abs() > jumpSeconds * scale);

  static int _units(Duration time, int scale) =>
      inScale(time.inMicroseconds, from: 1000000, to: scale);

  /// Puts the times on the file's clock for a fragment of [part], the first one
  /// or a later one, whose picture begins at [time]. The film begins with
  /// whatever comes first of [runs], so that no time falls below 0.
  void _setClock(
    StreamPart part,
    int time,
    List<_Run> runs, {
    required bool isFirst,
  }) {
    final end = _end;
    final at = Duration(microseconds: _at);
    final stretch = stretchOf(
      part.stretch,
      last: _stretch,
      isAfterJump:
          end != null &&
          _isJump(
            time,
            end,
            byList: isFirst ? _begun + _units(part.at - at, _scale) : null,
            scale: _scale,
          ),
    );
    if (isFirst) {
      _begun = time;
      _at = part.at.inMicroseconds;
    }
    if (end == null) {
      var first = time;
      for (final run in runs) {
        first = math.min(
          first,
          inScale(run.time, from: run.own.track!.scale, to: _scale),
        );
      }
      for (final (k, sound) in _sounds.indexed) {
        if (sound.waiting.firstOrNull case final it?) {
          first = math.min(
            first,
            inScale(it.time, from: _soundTrack(k).scale, to: _scale),
          );
        }
      }
      _shift = -first;
      _from = stretch;
    } else if (stretch != _stretch) {
      final gap = isFirst ? _units(part.gap, _scale) : 0;
      final by = end + gap - time;
      // By less than half a second the clock may miss and still goes on.
      if (by.abs() * 2 > _scale) _from = stretch;
      _shift += by;
    }
    _stretch = stretch;
  }

  _Track _soundTrack(int k) => _tracks.firstWhere((it) => it.list == k + 1);

  _Put _moved(_Run run) => _Put(
    run.own.track!,
    run.time + inScale(_shift, from: _scale, to: run.own.track!.scale),
    run.samples,
  );

  /// All sound of the lists that begins before the picture's [end] in its
  /// stretch.
  Iterable<_Put> _soundUntil(int end) sync* {
    for (final (k, sound) in _sounds.indexed) {
      final track = _soundTrack(k);
      final waiting = sound.waiting;
      sound.dropBefore(_from);
      final until = _upTo(end, from: _scale, to: track.scale);
      final shift = inScale(_shift, from: _scale, to: track.scale);
      var samples = <_Sample>[];
      int? time;
      var due = 0;
      while (waiting.isNotEmpty &&
          waiting.first.stretch <= _stretch! &&
          waiting.first.time < until) {
        final it = sound.take();
        // A break can cut the sound a little before the picture.
        if (it.time + shift < 0) continue;
        if (time != null && it.time - due > _longestMoment) {
          yield _Put(track, time, samples);
          samples = [];
          time = null;
        }
        if (time == null) {
          time = it.time + shift;
        } else if (it.time > due) {
          // Only the first of a run says when it is heard. Where something is
          // missing the one before stands longer.
          samples.last = samples.last.longer(it.time - due);
        }
        due = it.time + it.sample.time;
        samples.add(it.sample);
      }
      if (time != null) yield _Put(track, time, samples);
    }
  }

  /// The first moment that isn't before [value], in another scale.
  static int _upTo(int value, {required int from, required int to}) =>
      -inScale(-value, from: from, to: to);

  /// Each fragment of [part]: what it has of each track.
  static List<List<_Run>> _fragmentsOf(StreamPart part, Map<int, _Own> own) {
    final bytes = mp4Start(part.bytes);
    final room = _Room(bytes.length);
    return [
      for (final box in mp4Boxes(bytes))
        if (box.type == 'moof') _runsOf(box, own, room),
    ];
  }

  static List<_Run> _runsOf(Mp4Box fragment, Map<int, _Own> own, _Room room) {
    final runs = <_Run>[];
    var end = fragment.start;
    int? moved;
    for (final box in fragment.inside) {
      if (box.type != 'traf') continue;
      final head = box.at(const ['tfhd']).bytes;
      final says = head.u32(0) & 0xFFFFFF;
      final mine = own[head.u32(4)] ?? (throw JoinFault.broken);
      var at = 8;
      int next() => head.u32((at += 4) - 4);
      var base = says & 0x20000 != 0 || runs.isEmpty ? fragment.start : end;
      if (says & 1 != 0) {
        // Some count from the beginning of a file that the part was cut out of.
        final said = head.u64((at += 8) - 8);
        final own = _baseOf(fragment, box);
        // The data's box can have a longer head.
        moved ??= (said - own).abs() <= 8 ? 0 : said - own;
        base = said - moved;
      }
      if (says & 2 != 0) at += 4;
      final usual = mine.usual;
      final length = says & 0x08 != 0 ? next() : usual.u32(12);
      final size = says & 0x10 != 0 ? next() : usual.u32(16);
      final flags = says & 0x20 != 0 ? next() : usual.u32(20);
      final clock = box.at(const ['tfdt']).bytes;
      final samples = <_Sample>[];
      var from = base;
      for (final run in box.inside) {
        if (run.type != 'trun') continue;
        from = _addSamples(
          samples,
          run.bytes,
          of: fragment.of,
          room: room,
          base: base,
          from: from,
          time: length,
          size: size,
          flags: flags,
        );
      }
      end = from;
      runs.add(
        _Run(
          mine,
          (clock[0] == 0 ? clock.u32(4) : clock.u64(4)) + mine.late,
          samples,
        ),
      );
    }
    return runs;
  }

  /// From where the first [track] of a [fragment] counts: from the fragment, or
  /// from the bytes behind it when its data would lie inside of that.
  static int _baseOf(Mp4Box fragment, Mp4Box track) {
    final run = track.maybe('trun')?.bytes;
    final isInside =
        run != null &&
        (run.u32(0) & 1 == 0 || run.i32(8) < fragment.end - fragment.start);
    return isInside ? fragment.end + 8 : fragment.start;
  }

  /// Reads the samples of the run [run], and answers where the next one begins.
  static int _addSamples(
    List<_Sample> samples,
    Uint8List run, {
    required Uint8List of,
    required _Room room,
    required int base,
    required int from,
    required int time,
    required int size,
    required int flags,
  }) {
    final says = run.u32(0) & 0xFFFFFF;
    final count = run.u32(4);
    room.take(samples: count);
    var at = 8;
    int next() => run.u32((at += 4) - 4);
    var begins = says & 0x01 != 0 ? base + next().toSigned(32) : from;
    final first = says & 0x04 != 0 ? next() : null;
    for (var k = 0; k < count; k++) {
      final ownTime = says & 0x100 != 0 ? next() : time;
      final ownSize = says & 0x200 != 0 ? next() : size;
      var ownFlags = says & 0x400 != 0 ? next() : flags;
      if (k == 0 && first != null) ownFlags = first;
      final shift = says & 0x800 != 0 ? next().toSigned(32) : 0;
      final end = begins + ownSize;
      if (begins < 0 || end > of.length) throw JoinFault.broken;
      room.take(bytes: ownSize);
      samples.add(_Sample(ownTime, ownFlags, shift, of.cut(begins, end)));
      begins = end;
    }
    return begins;
  }

  /// Says when the film begins, as its first fragment [puts] has it: with its
  /// first picture, or with the sound when that is earlier.
  void _begins(List<_Put> puts) {
    int inPicture(int time, _Put put) =>
        inScale(time, from: put.track.scale, to: _scale);
    int? first;
    for (final put in puts) {
      var time = put.time;
      if (put.track.kind == 'vide') {
        // Most films keep some time free for the pictures that come out of turn.
        var due = put.time;
        time = due + put.samples.first.shift;
        for (final sample in put.samples) {
          time = math.min(time, due + sample.shift);
          due += sample.time;
        }
      }
      first = math.min(first ?? inPicture(time, put), inPicture(time, put));
    }
    for (final track in _tracks) {
      track.begin = math.max(0, inScale(first!, from: _scale, to: track.scale));
    }
  }

  /// The same samples, right behind the last ones of their track. Where time is
  /// missing in between, the first one stands longer: a picture is still shown
  /// when it was, a moment of sound is heard early. Null when nothing is left.
  /// Text keeps its gaps, as a line that stands longer would be read too long.
  static _Put? _inRow(_Put put) {
    final track = put.track;
    final samples = [...put.samples];
    var due = track.due ??= math.min(put.time, track.begin);
    var time = put.time;
    final isPicture = track.kind == 'vide';
    if (time - due > _longestMoment || !isPicture && track.kind != 'soun') {
      // The gap stays, and only a reader that adds up is out of step.
      due = math.max(time, track.base);
    }
    if (isPicture) {
      var at = due;
      for (final (k, it) in samples.indexed) {
        if (at == time) break;
        final next = math.max(at + 1, time + it.time);
        samples[k] = _Sample(
          next - at,
          it.flags,
          // One that comes too late for its time isn't shown before its turn:
          // for that FFmpeg would move all pictures of the film.
          math.max(it.shift + time - at, math.min(it.shift, 0)),
          it.bytes,
        );
        at = next;
        time += it.time;
      }
    } else {
      // Sound can't be moved by less than a sample, and half a one isn't heard.
      var skip = 0;
      while (skip < samples.length && (due - time) * 2 > samples[skip].time) {
        time += samples[skip++].time;
      }
      samples.removeRange(0, skip);
      track.cut += time - put.time;
      if (samples.isEmpty) return null;
      if (!track.isCut) track.cut = 0;
      if ((time - due) * 2 > samples.first.time) {
        samples.first = samples.first.longer(time - due);
      }
    }
    final row = _Put(track, due - track.base, samples);
    track.due = due + samples.fold(0, (sum, it) => sum + it.time);
    return row;
  }

  /// The longest that one moment is made: up to the double of it is a number to
  /// every reader. By a clock of 90,000 that is over three hours.
  static const int _longestMoment = 1 << 30;

  /// The [rows] of one track, those that follow each other as one.
  static List<_Put> _asOne(Iterable<_Put> rows) {
    final all = <_Put>[];
    var end = 0;
    for (final row in rows) {
      if (all.isNotEmpty && row.time == end) {
        all.last.samples.addAll(row.samples);
      } else {
        all.add(row);
        end = row.time;
      }
      end += row.samples.fold(0, (sum, it) => sum + it.time);
    }
    return all;
  }

  /// Writes a fragment with all [puts], and more of them where a track has a gap
  /// in the middle: of two `traf` of one track in the same fragment Media3 plays
  /// the last one only.
  void _putFragments(BytesBuilder out, List<_Put> puts) {
    if (_number == 0) _begins(puts);
    // Of one track there can be sound that waited, and more behind it.
    final inOrder = <_Track, List<_Put>>{};
    for (final put in puts) {
      if (put.samples.isNotEmpty) (inOrder[put.track] ??= []).add(put);
    }
    final rows = [
      for (final ofOne in inOrder.values)
        _asOne([
          for (final put in ofOne..sort((a, b) => a.time.compareTo(b.time)))
            ?_inRow(put),
        ]),
    ];
    for (var k = 0; rows.any((ofOne) => ofOne.length > k); k++) {
      _putFragment(
        out,
        _pieces([for (final ofOne in rows) ?ofOne.elementAtOrNull(k)]),
      );
    }
  }

  /// How much the pictures of one piece take, about.
  static const int _picturesMost = 4 << 20;

  /// [tracks] in pieces of a few pictures with the sound to them.
  ///
  /// With all pictures of a part in front of its sound, a player that reads the
  /// file from front to back holds them all before it hears anything. Ten
  /// seconds in 4K are more than a small TV may hold.
  static Iterable<List<_Put>> _pieces(List<_Put> tracks) sync* {
    final film = tracks.where((it) => it.track.kind == 'vide').firstOrNull;
    // Where the pieces but the first begin, by the file's clock in the picture's
    // units.
    final cuts = <int>[];
    if (film != null && film.size > _picturesMost) {
      var at = film.track.base + film.time;
      var bytes = 0;
      for (final sample in film.samples) {
        if (bytes >= _picturesMost) {
          cuts.add(at);
          bytes = 0;
        }
        at += sample.time;
        bytes += sample.bytes.length;
      }
    }
    if (cuts.isEmpty) {
      yield tracks;
      return;
    }
    final next = List.filled(tracks.length, 0);
    final times = [for (final put in tracks) put.time];
    for (final cut in [...cuts, null]) {
      final piece = <_Put>[];
      for (final (k, _Put(:track, :samples)) in tracks.indexed) {
        final until = cut == null
            ? null
            : _upTo(cut, from: film!.track.scale, to: track.scale) - track.base;
        final (from, time) = (next[k], times[k]);
        while (next[k] < samples.length &&
            (until == null || times[k] < until)) {
          times[k] += samples[next[k]++].time;
        }
        if (next[k] > from) {
          piece.add(_Put(track, time, samples.sublist(from, next[k])));
        }
      }
      yield piece;
    }
  }

  /// Writes one fragment with [pieces], one behind the other. Each track has its
  /// place in the fragment's head once, with a run for each piece.
  void _putFragment(BytesBuilder out, Iterable<List<_Put>> pieces) {
    _number++;
    final inOrder = [for (final piece in pieces) ...piece];
    Uint8List head(int dataAt) {
      final runs = <_Track, List<(int, _Put)>>{};
      var at = dataAt;
      for (final put in inOrder) {
        (runs[put.track] ??= []).add((at, put));
        at += put.size;
      }
      return mp4Box('moof', [
        mp4Box('mfhd', [
          mp4Numbers([0, _number]),
        ]),
        for (final MapEntry(key: track, value: ofOne) in runs.entries)
          _trackBox(track, ofOne),
      ]);
    }

    // The same length, whatever stands in it.
    out
      ..add(head(head(0).length + 8))
      ..add(mp4Numbers([inOrder.fold(8, (sum, put) => sum + put.size), _data]));
    for (final put in inOrder) {
      for (final sample in put.samples) {
        out.add(sample.bytes);
      }
    }
  }

  /// `mdat`.
  static const int _data = 0x6D646174;

  /// What a fragment's head says of [track]: its [runs], each with the place of
  /// its bytes. One follows the other in time.
  static Uint8List _trackBox(_Track track, List<(int, _Put)> runs) {
    final (_, first) = runs.first;
    final time = first.samples.first.time;
    final all = runs.expand((it) => it.$2.samples);
    final isEven = all.every((it) => it.time == time);
    final isShifted = all.any((it) => it.shift != 0);
    return mp4Box('traf', [
      mp4Box('tfhd', [
        mp4Numbers([0x20000 | (isEven ? 8 : 0), track.id, if (isEven) time]),
      ]),
      mp4Box('tfdt', [
        Uint8List(12)
          ..[0] = 1
          ..put64(4, first.time),
      ]),
      for (final (at, _Put(:samples)) in runs)
        mp4Box('trun', [
          mp4Numbers([
            1 << 24 | 0x601 | (isEven ? 0 : 0x100) | (isShifted ? 0x800 : 0),
            samples.length,
            at,
            for (final sample in samples) ...[
              if (!isEven) sample.time,
              sample.bytes.length,
              sample.flags,
              if (isShifted) sample.shift,
            ],
          ]),
        ]),
    ]);
  }

  // -- The end ---------------------------------------------------------------

  @override
  JoinedEnd finish(Iterable<JoinedPlace> parts) {
    if (_tracks.any((it) => it.isCut)) throw JoinFault.lostSound;
    if (_stretch case final last?) {
      for (final (k, sound) in _sounds.indexed) {
        if (sound.isLostAtEnd(last, _soundTrack(k).scale)) {
          throw JoinFault.lostSound;
        }
      }
    }
    final rows = <({int length, int time, bool isKey})>[];
    var time = 0;
    for (final part in parts) {
      time += part.time;
      final last = rows.lastOrNull;
      // A row can only name a place that a player can begin at.
      if (last != null &&
          !part.isKey &&
          last.length + part.length < _longestRow &&
          last.time + part.time < _latestRow) {
        rows.last = (
          length: last.length + part.length,
          time: last.time + part.time,
          isKey: last.isKey,
        );
      } else {
        rows.add(part);
      }
    }
    final index = mp4Box('sidx', [
      Uint8List(32)
        ..[0] = 1
        ..put32(4, 1)
        ..put32(8, _scale)
        ..put64(20, _room - 40 - 12 * rows.length)
        ..put16(30, rows.length),
      mp4Numbers([
        for (final row in rows) ...[
          row.length,
          row.time,
          row.isKey ? 0x90000000 : 0,
        ],
      ]),
    ]);
    return (
      tail: Uint8List(0),
      fill: [
        (
          at: _roomAt,
          bytes:
              (BytesBuilder(copy: false)
                    ..add(index)
                    ..add(
                      mp4Box('free', [Uint8List(_room - index.length - 8)]),
                    ))
                  .takeBytes(),
        ),
        (
          at: _lengthAt,
          bytes: Uint8List(8)
            ..put64(0, inScale(time, from: _scale, to: _movieScale)),
        ),
        for (final track in _tracks)
          (
            at: track.editAt,
            bytes: Uint8List(8)..put64(0, track.begin - track.base),
          ),
      ],
    );
  }

  /// What a row has room for: 31 bits for its length, 32 for its time.
  static const int _longestRow = 1 << 31;
  static const int _latestRow = 1 << 32;
}

/// A track of the file.
final class _Track {
  _Track({
    required this.list,
    required this.id,
    required this.kind,
    required this.scale,
    required this.format,
    required this.language,
  });

  _Track.of(Mp4Track track, {required this.list, required this.id})
    : kind = track.kind,
      scale = track.scale,
      format = track.format,
      language = track.language;

  factory _Track.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return _Track(
        list: from.read('list'),
        id: from.read('id'),
        kind: from.read('kind'),
        scale: from.read('scale'),
        format: from.read('format'),
        language: from.maybe('language'),
      )
      ..editAt = from.read('editAt')
      ..begin = from.read('begin')
      ..cut = from.maybe('cut') ?? 0
      ..due = from.maybe('due')
      .._base = from.maybe('base');
  }

  /// Whose parts bring it: 0 is the picture's list, and then the sounds'.
  final int list;
  final int id;
  final String kind;
  final int scale;
  final String format;

  /// What its own header says, which a list can know better.
  final String? language;

  /// Where the file says at which of its moments the film begins.
  int editAt = 0;

  /// That moment, and when the track's next sample is due, by the file's clock.
  int begin = 0;
  int? get due => _due;
  int? _due;
  set due(int? value) {
    _base ??= value;
    _due = value;
  }

  /// How much of its sound was left out in a row, because the sound before it
  /// wasn't over yet.
  int cut = 0;
  bool get isCut => cut > droppedMost.inSeconds * scale;

  /// The first moment it has. The file counts it as 0.
  int get base => _base ?? begin;
  int? _base;

  /// Whether one decoder can read both.
  bool isLike(Mp4Track other) =>
      kind == other.kind && scale == other.scale && format == other.format;

  Map<String, Object?> toPlain() => {
    'list': list,
    'id': id,
    'kind': kind,
    'scale': scale,
    'format': format,
    'language': ?language,
    'editAt': editAt,
    'begin': begin,
    if (cut > 0) 'cut': cut,
    'due': ?_due,
    'base': ?_base,
  };
}

/// What a header says of a track, and which one that is in the file, if any.
final class _Own {
  _Own(this.track, Mp4Track own) : late = own.late, usual = own.usual;

  final _Track? track;
  final int late;
  final Uint8List usual;
}

/// What the samples of one part may take. A part can claim any number of them,
/// and point at the same bytes again and again.
final class _Room {
  _Room(this._bytes);

  /// No byte belongs to two samples.
  int _bytes;
  int _samples = samplesMost;

  void take({int samples = 0, int bytes = 0}) {
    _samples -= samples;
    _bytes -= bytes;
    if (_samples < 0 || _bytes < 0) throw JoinFault.broken;
  }
}

/// One picture, or a moment of sound.
final class _Sample {
  const _Sample(this.time, this.flags, this.shift, this.bytes);

  /// How long it stands.
  final int time;
  final int flags;

  /// How much later than its turn it is shown.
  final int shift;
  final Uint8List bytes;

  /// Whether a player can begin with it.
  bool get isKey => flags & 0x10000 == 0;

  /// The same one, that stands longer [by] so much.
  _Sample longer(int by) => _Sample(time + by, flags, shift, bytes);
}

/// Samples of one track in a row, by the part's own clock.
final class _Run {
  _Run(this.own, this.time, this.samples);

  final _Own own;
  final int time;
  final List<_Sample> samples;

  late final int length = samples.fold(0, (sum, it) => sum + it.time);
}

/// The same by the file's clock.
final class _Put {
  _Put(this.track, this.time, this.samples);

  final _Track track;
  final int time;
  final List<_Sample> samples;

  late final int size = samples.fold(0, (sum, it) => sum + it.bytes.length);
}

/// Sound of a picture part that lies in fragments of its own.
final class _Waiting {
  _Waiting(List<_Run> runs) {
    for (final run in runs) {
      (_byTrack[run.own] ??= Queue()).add(_Rest(run));
    }
  }

  final Map<_Own, Queue<_Rest>> _byTrack = {};

  /// All that begins before [end], or all there is.
  Iterable<_Run> until(int? end, int scale) sync* {
    for (final MapEntry(key: own, value: rests) in _byTrack.entries) {
      final until = end == null
          ? null
          : Mp4Joiner._upTo(end, from: scale, to: own.track!.scale);
      final samples = <_Sample>[];
      int? begins;
      var due = 0;
      while (rests.isNotEmpty) {
        final rest = rests.first;
        final all = rest.run.samples;
        while (rest.next < all.length && (until == null || rest.time < until)) {
          if (begins == null) {
            begins = rest.time;
          } else if (rest.time > due) {
            samples.last = samples.last.longer(rest.time - due);
          }
          final sample = all[rest.next++];
          samples.add(sample);
          due = rest.time += sample.time;
        }
        if (rest.next < all.length) break;
        rests.removeFirst();
      }
      if (begins != null) yield _Run(own, begins, samples);
    }
  }
}

/// What is left of a [run]: from its sample [next] on, which begins at [time].
final class _Rest {
  _Rest(this.run) : time = run.time;

  final _Run run;
  int next = 0;
  int time;
}

/// A moment of sound that waits for its picture.
typedef _Piece = ({int part, int stretch, int time, _Sample sample});

/// What a piece takes beside the bytes of its sound, about. A site can send many
/// that have none.
const int _pieceBytes = 128;

/// A part of which something waits.
final class _HeldPart {
  _HeldPart(this.part, this.bytes);

  final int part;
  final int bytes;
  int pieces = 0;
}

/// One list of sound: what of it is in the file, and what waits for its picture.
final class _Sound {
  _Sound();

  _Sound.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    part = from.read('part');
    stretch = from.maybe('stretch');
    time = from.maybe('time');
  }

  /// The last sample that was written: of which part, and when it began.
  int part = 0;
  int? stretch;
  int? time;

  /// The same of the last one that came. After a kill it comes again.
  int? coming;
  int? comingEnd;
  ({int time, Duration at})? comingBegun;

  final Queue<_Piece> waiting = Queue();

  /// How much memory that takes. A sample is a view of its part, so all of the
  /// part stays until the last of its samples has gone, however small they are.
  int bytes = 0;

  /// Of each part that something waits of: how large it is, and how many
  /// samples wait.
  final Queue<_HeldPart> _held = Queue();

  /// How long that was which was dropped since something was written, by the
  /// sound's clock.
  int _dropped = 0;

  /// Since when, on the file's clock, the first that waits does so.
  int? _stuckSince;
  _Sample? _first;
  int _scale = 1;

  /// Whether what begins at [time] isn't written yet.
  bool isNew(int stretch, int time) {
    final last = this.stretch;
    return last == null ||
        stretch > last ||
        stretch == last && time > this.time!;
  }

  /// Adds [piece], of a part [of] that many bytes.
  void add(_Piece piece, {required int of}) {
    waiting.add(piece);
    if (_held.lastOrNull?.part != piece.part) {
      _held.add(_HeldPart(piece.part, of));
      bytes += of;
    }
    _held.last.pieces++;
    bytes += _pieceBytes;
  }

  _Piece _remove() {
    final piece = waiting.removeFirst();
    bytes -= _pieceBytes;
    if (--_held.first.pieces == 0) bytes -= _held.removeFirst().bytes;
    return piece;
  }

  /// The next one, to be written.
  _Piece take() {
    final piece = _remove();
    part = piece.part;
    stretch = piece.stretch;
    time = piece.time;
    _dropped = 0;
    return piece;
  }

  /// Drops what the stretches before [from] had too much of.
  void dropBefore(int from) {
    while (waiting.isNotEmpty && waiting.first.stretch < from) {
      _dropped += _remove().sample.time;
    }
  }

  /// Notes what waits when the picture is at [end]. The sound's own clock has
  /// [scale] units a second.
  void look(int end, int scale) {
    final first = waiting.firstOrNull?.sample;
    if (!identical(first, _first)) _stuckSince = first == null ? null : end;
    _first = first;
    _scale = scale;
  }

  /// Whether the film goes on in silence at [end], in units of [scale], though
  /// there is sound.
  bool isLost(int end, int scale) =>
      _dropped > droppedMost.inSeconds * _scale ||
      _stuckSince != null && end - _stuckSince! > stuckMost.inSeconds * scale;

  /// The same when nothing comes behind the stretch [last].
  bool isLostAtEnd(int last, int scale) =>
      waiting
          .where((it) => it.stretch > last)
          .fold(_dropped, (sum, it) => sum + it.sample.time) >
      droppedMost.inSeconds * scale;

  Map<String, Object?> toPlain() => {
    'part': part,
    'stretch': ?stretch,
    'time': ?time,
  };
}
