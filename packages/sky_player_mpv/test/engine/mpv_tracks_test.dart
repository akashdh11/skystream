import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_tracks.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'track_lists.dart';

void main() {
  const video = TrackType.video, audio = TrackType.audio, text = TrackType.text;

  TrackInfo track(MpvTracks tracks, String id) =>
      tracks.infos.singleWhere((info) => info.ref.id == id);

  List<String> ids(
    MpvTracks tracks, {
    TrackType? type,
    bool selected = false,
  }) => [
    for (final info in tracks.infos)
      if (type == null || info.ref.type == type)
        if (!selected || info.selected) info.ref.id,
  ];

  test('track-list maps to ids like a:2 and s:3', () {
    final tracks = MpvTracks.read(film());

    expect(ids(tracks), [
      'v:1',
      ...['a:1', 'a:2', 'a:3', 'a:4'],
      ...['s:1', 's:2', 's:3', 's:4', 's:5'],
    ]);
    expect(
      track(tracks, 'a:1'),
      const TrackInfo(
        ref: TrackRef(audio, 'a:1'),
        label: 'Surround 5.1',
        language: 'eng',
        codec: 'ac3',
        channels: 6,
        flags: {TrackFlag.isDefault},
        selected: true,
      ),
    );
    expect(
      track(tracks, 's:4'),
      const TrackInfo(
        ref: TrackRef(text, 's:4'),
        label: 'SDH',
        language: 'eng',
        codec: 'subrip',
        flags: {TrackFlag.hearingImpaired},
      ),
    );
    expect(track(tracks, 'a:2').flags, {TrackFlag.commentary});
    expect(track(tracks, 's:2').flags, {TrackFlag.forced});
    expect(track(tracks, 's:5').flags, {TrackFlag.isDefault});
  });

  test('a second subtitle shown beside the first does not count', () {
    expect(ids(MpvTracks.read(film()), type: text, selected: true), ['s:2']);
  });

  test('a track without a name has its language, else nothing, as label', () {
    final tracks = MpvTracks.read(film());
    expect(track(tracks, 'a:3').label, 'jpn');
    expect(track(tracks, 'a:4').label, '');
    expect(track(tracks, 'a:4').language, isNull);

    final unknown = MpvTracks.read(const [
      {'id': 1, 'type': 'audio', 'title': ' ', 'lang': 'und'},
      {'id': 1, 'type': 'video'},
    ]);
    expect(track(unknown, 'a:1').label, '');
    expect(track(unknown, 'a:1').language, isNull);
    expect(track(unknown, 'v:1').label, '');
  });

  test('video tracks with a bitrate become the qualities', () {
    for (final (list, bitrates) in [
      (hlsWithSoundBeside(), [6400000, 3600000, 1700000]),
      (dash(), [4202909, 2382872, 1053094]),
    ]) {
      final qualities = [
        for (final info in MpvTracks.read(list).infos)
          if (info.ref.type == video) info,
      ];
      expect(qualities.map((info) => info.bitrate), bitrates);
      expect(qualities.map((info) => info.label), ['1080p', '720p', '480p']);
      expect(qualities.map((info) => info.selected), [true, false, false]);
      expect(
        (qualities[2].width, qualities[2].height, qualities[2].frameRate),
        (854, 480, 24.0),
      );
    }
  });

  test('a quality without a size is named by its bitrate', () {
    final tracks = MpvTracks.read(const [
      {
        'id': 1,
        'type': 'video',
        'hls-bitrate': 1700400,
        'demux-bitrate': 1600000,
      },
      {'id': 2, 'type': 'video', 'demux-bitrate': 900000},
    ]);
    expect(track(tracks, 'v:1').label, '1700 kbps');
    expect(track(tracks, 'v:2').label, '900 kbps');
  });

  test('sound that is inside each quality is listed once and follows the '
      'picture', () {
    final list = hlsWithSoundInside();
    final first = MpvTracks.read(list);
    expect(ids(first), ['v:1', 'v:2', 'a:1']);
    expect(ids(first, selected: true), ['v:1', 'a:1']);

    // The other quality takes its own sound along, and in this order.
    final change = first.settingsFor(const TrackRef(video, 'v:2'));
    expect(change.entries.map((entry) => (entry.key, entry.value)), [
      ('vid', 2),
      ('aid', 2),
    ]);

    // mpv has done it. The sound is still the one the viewer knows.
    list[0]['selected'] = list[1]['selected'] = false;
    list[2]['selected'] = list[3]['selected'] = true;
    final second = MpvTracks.read(list);
    expect(ids(second), ['v:1', 'v:2', 'a:1']);
    expect(ids(second, selected: true), ['v:2', 'a:1']);
    expect(second.settingsFor(const TrackRef(audio, 'a:1')), {'aid': 2});
    expect(second.settingsFor(const TrackRef(video, 'v:1')), {
      'vid': 1,
      'aid': 1,
    });
  });

  test('it is known whether all that plays comes in the parts of the '
      'picture', () {
    bool isInOneList(List<Track> list) => MpvTracks.read(list).isInOneList;
    Track subtitle({required List<int> programs, String? title}) => {
      'id': 1,
      'type': 'sub',
      'title': ?title,
      'selected': true,
      'program-ids': programs,
    };

    final inside = hlsWithSoundInside();
    expect(isInOneList(inside), isTrue);
    expect(isInOneList(hlsWithSoundBeside()), isFalse);
    // It is for one quality alone, as if it were inside. But it has a name.
    expect(isInOneList(hlsWithSoundsPerQuality()), isFalse);

    final beside = subtitle(programs: [0, 1], title: 'English');
    expect(isInOneList([...inside, beside]), isFalse);
    expect(isInOneList([...inside, beside..remove('selected')]), isTrue);
    expect(
      isInOneList([
        ...inside,
        subtitle(programs: [0]),
      ]),
      isTrue,
    );
    // Its group is named by no quality, so FFmpeg gives it no program.
    expect(isInOneList([...inside, subtitle(programs: [])]), isFalse);
    // A file of its own.
    expect(isInOneList([...inside, beside..['external'] = true]), isTrue);
    // Nothing waits for a sound that is off, nor where there is no picture.
    final silent = hlsWithSoundBeside();
    silent.first['selected'] = false;
    expect(isInOneList(silent), isTrue);
    expect(isInOneList([]), isTrue);
  });

  test('while the sound is off, a quality does not bring it back', () {
    final list = hlsWithSoundInside();
    list[1]['selected'] = false;
    final tracks = MpvTracks.read(list);
    expect(tracks.settingsFor(const TrackRef(video, 'v:2')), {'vid': 2});
  });

  test('sounds of their own beside each quality are listed once each', () {
    final list = hlsWithSoundsPerQuality();
    list[0]['selected'] = false;
    list[1]['selected'] = true;
    final tracks = MpvTracks.read(list);
    expect(ids(tracks, type: audio), ['a:1', 'a:2']);
    expect(ids(tracks, type: audio, selected: true), ['a:2']);
    expect(tracks.settingsFor(const TrackRef(video, 'v:2')), {
      'vid': 2,
      'aid': 4,
    });
  });

  test('sounds of two qualities are one only when they are alike', () {
    const alike = {'title': 'Main', 'lang': 'en'};
    int sounds(Map<String, Object> other) => ids(
      MpvTracks.read([
        for (final (program, sound) in [alike, other].indexed) ...[
          {
            'id': program + 1,
            'type': 'video',
            'program-ids': [program],
          },
          {
            'id': program + 1,
            'type': 'audio',
            ...sound,
            'program-ids': [program],
          },
        ],
      ]),
      type: audio,
    ).length;

    expect(sounds(alike), 1);
    // The other quality may have it better, or as its default.
    expect(sounds({...alike, 'codec': 'eac3', 'default': true}), 1);
    for (final difference in [
      {'title': 'Extended'},
      {'lang': 'hi'},
      {'commentary': true},
      {'hearing-impaired': true},
      {'visual-impaired': true},
    ]) {
      expect(sounds({...alike, ...difference}), 2, reason: '$difference');
    }
  });

  test('sounds one picture can have both of stay apart', () {
    // Beside all qualities, and in one program with everything.
    expect(ids(MpvTracks.read(hlsWithSoundBeside()), type: audio), [
      'a:1',
      'a:2',
    ]);
    final alike = dash();
    alike.last.remove('lang');
    expect(ids(MpvTracks.read(alike), type: audio), ['a:1', 'a:2']);

    // Two of one name in one quality, and as many in the next.
    Track sound(int id, int program) => {
      'id': id,
      'type': 'audio',
      'program-ids': [program],
    };
    Track picture(int id, List<int> programs) => {
      'id': id,
      'type': 'video',
      'selected': id == 1,
      'program-ids': programs,
    };
    final pairs = MpvTracks.read([
      ...[
        picture(1, [0]),
        sound(1, 0),
        sound(2, 0),
      ],
      ...[
        picture(2, [1]),
        sound(3, 1),
        sound(4, 1),
      ],
    ]);
    expect(ids(pairs, type: audio), ['a:1', 'a:2']);

    // One picture, listed once with stereo and once with surround.
    final choice = MpvTracks.read([
      ...[
        picture(1, [0, 1]),
        sound(1, 0),
        sound(2, 1),
      ],
    ]);
    expect(ids(choice, type: audio), ['a:1', 'a:2']);

    // Sound alone, in several bitrates.
    final radio = MpvTracks.read([sound(1, 0), sound(2, 0)]);
    expect(ids(radio), ['a:1', 'a:2']);

    // Files without programs.
    final film = MpvTracks.read(const [
      {'id': 1, 'type': 'audio', 'lang': 'eng'},
      {'id': 2, 'type': 'audio', 'lang': 'eng'},
    ]);
    expect(ids(film), ['a:1', 'a:2']);
  });

  test('the bitrate of a sound is its own, not that of the whole quality', () {
    expect(track(MpvTracks.read(hlsWithSoundInside()), 'a:1').bitrate, isNull);
    expect(
      track(MpvTracks.read(hlsWithSoundsPerQuality()), 'a:1').bitrate,
      124452,
    );
    expect(track(MpvTracks.read(dash()), 'a:1').bitrate, 129747);
  });

  test('HDR shows once the picture has played, Dolby Vision before', () {
    final list = hlsWithSoundBeside();
    String? hdr(String id, Map<int, String> gammas) =>
        track(MpvTracks.read(list, gammas: gammas), id).hdr;

    expect(hdr('v:1', {}), isNull);
    expect(hdr('v:1', {1: 'pq'}), 'hdr10');
    expect(hdr('v:2', {1: 'pq'}), isNull);
    expect(hdr('v:1', {1: 'hlg'}), 'hlg');
    expect(hdr('v:1', {1: 'bt.1886'}), isNull);
    list.last['dolby-vision-profile'] = 8;
    expect(hdr('v:3', {}), 'dv');
    expect(hdr('v:3', {3: 'pq'}), 'dv');
  });

  test(
    'a title tells of a commentary or a forced subtitle without the flag',
    () {
      Set<TrackFlag> flags(String type, String title) => MpvTracks.read([
        {'id': 1, 'type': type, 'title': title},
      ]).infos.single.flags;

      for (final title in [
        'Commentary by the director',
        'Kommentar',
        'Comentários',
        'Commentaires du réalisateur',
        'Комментарии',
      ]) {
        expect(flags('audio', title), {TrackFlag.commentary}, reason: title);
      }
      expect(flags('sub', 'English (Forced)'), {TrackFlag.forced});
      expect(flags('sub', 'Signs & Songs'), {TrackFlag.forced});
      expect(flags('sub', 'Signs (no dialogue)'), {TrackFlag.forced});
      expect(flags('sub', 'Full film, forced only'), {TrackFlag.forced});
      for (final title in [
        ...['Stereo', 'Documentary', 'Reinforced', 'Designs'],
        // All of the dialogue is in these.
        ...['English (Non-Forced)', 'English [not forced]', 'Unforced'],
        ...['Full Subtitles [Dialogue + Signs]', 'Dialog & Signs'],
      ]) {
        expect(flags('sub', title), isEmpty, reason: title);
      }
      expect(flags('audio', 'Signs (2002)'), isEmpty);
    },
  );

  group('external subtitles', () {
    final polish = ExternalSubtitle(
      uri: Uri.parse('https://subs.example/1.srt'),
      language: 'pl',
      label: 'Polski',
    );
    final nameless = ExternalSubtitle(
      uri: Uri.parse('https://subs.example/2.srt'),
      language: 'sv',
    );

    test('the source\'s subtitles are listed before anything is fetched', () {
      final tracks = MpvTracks.read(
        film(),
        external: [
          MpvExternalSubtitle(1, polish),
          MpvExternalSubtitle(2, nameless),
        ],
      );
      expect(ids(tracks).skip(9), ['s:5', 'x:1', 'x:2']);
      expect(
        track(tracks, 'x:1'),
        const TrackInfo(
          ref: TrackRef(text, 'x:1'),
          label: 'Polski',
          language: 'pl',
          flags: {TrackFlag.external},
        ),
      );
      expect(track(tracks, 'x:2').label, 'sv');
      // mpv has no such track yet.
      expect(tracks.settingsFor(const TrackRef(text, 'x:1')), isEmpty);
    });

    test('the one mpv was given shows under its own id', () {
      final tracks = MpvTracks.read(
        [
          for (final track in film()) {...track, 'main-selection': 1},
          // mpv spells the path its own way.
          addedSubtitle(6, '/private/tmp/ours/a1b2.srt'),
          addedSubtitle(7, '/tmp/ours/c3d4.srt', selected: false),
        ],
        external: [
          MpvExternalSubtitle(1, polish),
          MpvExternalSubtitle(2, nameless, file: '/tmp/ours/a1b2.srt'),
        ],
      );
      expect(ids(tracks, type: text), [
        ...['s:1', 's:2', 's:3', 's:4', 's:5'],
        ...['x:1', 'x:2'],
      ]);
      expect(ids(tracks, type: text, selected: true), ['x:2']);
      expect(track(tracks, 'x:2').label, 'sv');
      expect(tracks.settingsFor(const TrackRef(text, 'x:2')), {'sid': 6});
    });

    test('of a file that holds a film too, only the subtitle is listed', () {
      const path = '/tmp/ours/a1b2.mkv';
      final tracks = MpvTracks.read(
        [
          ...film(),
          {...addedSubtitle(2, path, selected: false), 'type': 'video'},
          {...addedSubtitle(3, path, selected: false), 'type': 'audio'},
          addedSubtitle(6, path),
        ],
        external: [MpvExternalSubtitle(1, polish, file: path)],
        picked: const TrackRef(text, 'x:1'),
      );
      expect(ids(tracks), [...ids(MpvTracks.read(film())), 'x:1']);
      expect(tracks.settingsFor(const TrackRef(text, 'x:1')), {'sid': 6});
    });

    test('a picked one shows as selected at once', () {
      final external = [MpvExternalSubtitle(1, polish)];
      final tracks = MpvTracks.read(
        film(),
        external: external,
        picked: const TrackRef(text, 'x:1'),
      );
      expect(ids(tracks, selected: true), ['v:1', 'a:1', 'x:1']);
      expect(ids(MpvTracks.read(film(), external: external), selected: true), [
        'v:1',
        'a:1',
        's:2',
      ]);
    });
  });

  test('a track goes back to the number mpv knows', () {
    final tracks = MpvTracks.read(film());
    expect(tracks.settingsFor(const TrackRef(audio, 'a:3')), {'aid': 3});
    expect(tracks.settingsFor(const TrackRef(text, 's:5')), {'sid': 5});
    expect(tracks.settingsFor(const TrackRef(video, 'v:1')), {'vid': 1});
    expect(tracks.settingsFor(const TrackRef.off(text)), {'sid': 'no'});
    expect(tracks.settingsFor(const TrackRef.off(audio)), {'aid': 'no'});
    expect(tracks.settingsFor(const TrackRef(text, 's:9')), isEmpty);
    // The cover is no picture of the film.
    expect(tracks.settingsFor(const TrackRef(video, 'v:2')), isEmpty);
    expect(tracks.settingsFor(const TrackRef.auto(text)), isEmpty);
  });

  test('what plays beside a new quality or subtitle is left alone', () {
    final beside = MpvTracks.read(hlsWithSoundBeside());
    expect(beside.settingsFor(const TrackRef(video, 'v:2')), {'vid': 2});
    final inside = MpvTracks.read([
      ...hlsWithSoundInside(),
      const {
        'id': 1,
        'type': 'sub',
        'program-ids': [0, 1],
      },
    ]);
    expect(inside.settingsFor(const TrackRef(text, 's:1')), {'sid': 1});
  });

  group('of a stream on several servers', () {
    Map<String, Object?> row(
      int id,
      String type, {
      int? server,
      List<int> programs = const [0],
      Map<String, Object?> more = const {},
    }) => {
      'id': id,
      'type': type,
      'program-ids': programs,
      if (server != null) 'metadata': {'variant_server': '$server'},
      ...more,
    };
    const selected = {'selected': true};
    const english = {'lang': 'en'};
    TrackRef sound(int id) => TrackRef(audio, 'a:$id');

    test('it is known which one a picture and a sound come from', () {
      final tracks = MpvTracks.read([
        row(1, 'video', server: 0, programs: [0], more: selected),
        row(2, 'video', server: 1, programs: [1]),
        row(3, 'video', programs: [2]),
        row(1, 'audio', server: 0, programs: [0], more: selected),
        row(2, 'audio', server: 1, programs: [1]),
      ]);

      expect(tracks.serverOf(const TrackRef(video, 'v:1')), 0);
      expect(tracks.serverOf(const TrackRef(video, 'v:2')), 1);
      expect(tracks.serverOf(const TrackRef(video, 'v:3')), isNull);
      expect(tracks.serverOf(const TrackRef(video, 'v:9')), isNull);
      expect(tracks.serverOf(const TrackRef.off(audio)), isNull);
      // Once in the list, with a part on each: that of the picture counts.
      expect(ids(tracks, type: audio), ['a:1']);
      expect(tracks.serverOf(sound(1)), 0);
    });

    test('a lost sound has the same one from elsewhere in its place', () {
      final tracks = MpvTracks.read([
        row(1, 'video', server: 0, more: selected),
        row(1, 'audio', server: 0, more: {...english, ...selected}),
        row(2, 'audio', server: 0, more: english),
        row(3, 'audio', server: 1, more: {...english, 'title': 'Surround'}),
        row(4, 'audio', server: 1, more: english),
      ]);

      expect(tracks.insteadOf(sound(1), elsewhere: true), sound(4));
      expect(tracks.insteadOf(sound(1)), sound(2));
      TrackRef? without(int gone) => tracks.insteadOf(
        sound(1),
        elsewhere: true,
        isGone: (server) => server == gone,
      );
      expect(without(0), sound(4));
      expect(without(1), isNull);
    });

    test('else another one in its language, which says the same', () {
      final tracks = MpvTracks.read([
        row(1, 'video', server: 0, more: selected),
        row(1, 'audio', server: 0, more: {...english, ...selected}),
        row(2, 'audio', server: 1, more: const {'lang': 'de'}),
        row(3, 'audio', server: 1, more: {...english, 'title': 'Commentary'}),
        row(4, 'audio', server: 1, more: {...english, 'title': 'Stereo'}),
        row(5, 'audio', more: {...english, 'title': 'Surround'}),
      ]);

      expect(tracks.insteadOf(sound(1), elsewhere: true), sound(4));
      expect(tracks.insteadOf(sound(3)), isNull);
      expect(tracks.insteadOf(sound(2)), isNull);
      expect(tracks.insteadOf(const TrackRef.off(audio)), isNull);
    });
  });

  test('without a list there are no tracks', () {
    for (final nothing in [null, <Object?>[]]) {
      expect(MpvTracks.read(nothing).infos, isEmpty);
    }
  });
}
