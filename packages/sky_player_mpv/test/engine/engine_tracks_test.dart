import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';
import 'made_up_disk.dart';
import 'mpv_with_tracks.dart';

const film = 'https://host.example/film.mkv';
const next = 'https://host.example/next.mkv';
const references = 'file-local-options/access-references';
const noSound = TrackRef.off(TrackType.audio);
const noText = TrackRef.off(TrackType.text);

void main() {
  group('a slow mpv:', () => trackTests(isQuick: false));
  group('a quick mpv:', () => trackTests(isQuick: true));
}

TrackRef sounds(int id) => TrackRef(TrackType.audio, 'a:$id');
TrackRef texts(int id) => TrackRef(TrackType.text, 's:$id');
TrackRef external(int number) => TrackRef(TrackType.text, 'x:$number');
TrackRef pictures(int id) => TrackRef(TrackType.video, 'v:$id');

/// A subtitle that lies on the made-up disk, under its label.
ExternalSubtitle subtitle(String label, {String? language, String? charset}) =>
    ExternalSubtitle(
      uri: Uri.file('/subs/$label.srt'),
      label: label,
      language: language,
      charset: charset,
    );

/// Two sounds and two subtitles.
List<Track> get rows => [
  picture(1),
  sound(1, language: 'en', isDefault: true),
  sound(2, language: 'hi'),
  text(1, language: 'en'),
  text(2, language: 'hi'),
];

/// Two qualities with their sound inside.
List<Track> get qualities => [
  picture(1, height: 480, programs: [0]),
  sound(1, programs: [0]),
  picture(2, height: 1080, programs: [1]),
  sound(2, programs: [1]),
  text(1, language: 'en'),
];

/// Two qualities whose sound is beside them.
List<Track> get alone => [
  for (final id in [1, 2])
    {...picture(id, height: 540 * id), 'hls-bitrate': 1000000 * id},
];

/// An engine, and what its newest mpv plays.
final class _Room {
  _Room(this.it, this.disk, this._mpvs);

  final EngineUnderTest it;
  final MadeUpDisk disk;
  final List<MpvWithTracks> _mpvs;
  MpvWithTracks get mpv => _mpvs.last;

  /// The names of mpv's commands since the last [forget].
  Iterable<String> get commands => it.fake.commandNames.skip(_known);
  int _known = 0;

  /// The writes since then, but for `pause`.
  List<(String, Object)> get sets => [
    for (final set in it.fake.sets)
      if (set.$1 != 'pause') set,
  ];

  /// The tracks among them.
  List<(String, Object)> get picked => [
    for (final set in sets)
      if (set.$1.endsWith('id')) set,
  ];
  Iterable<TracksChanged> get changes => it.events.whereType();
  List<TrackInfo> get tracks => it.engine.tracks;

  /// The tracks of a type that show as selected.
  List<TrackRef> selected(TrackType type) => [
    for (final track in tracks)
      if (track.ref.type == type && track.selected) track.ref,
  ];
  List<TrackRef> get shown => selected(TrackType.text);
  List<TrackRef> get heard => selected(TrackType.audio);

  void forget() {
    it.fake.sets.clear();
    _known = it.fake.commands.length;
    it.told.clear();
    mpv.given.clear();
    disk.read.clear();
  }

  /// Puts one of [subtitle] on the disk. One that begins with "?" is there, but
  /// mpv can't read it.
  void write(String label, [String? text]) =>
      disk.files['/subs/$label.srt'] = utf8.encode(text ?? 'Text of $label');

  /// Has its host take its time. What this returns ends that.
  void Function() holdUp(String label) {
    final gate = disk.gates['/subs/$label.srt'] = Completer();
    return () {
      disk.gates.remove('/subs/$label.srt');
      gate.complete();
      it.clock.settle();
    };
  }

  void open({
    String address = film,
    List<ExternalSubtitle> subtitles = const [],
    TrackPreferences preferences = const TrackPreferences(
      subtitles: SubtitleSelection.off,
    ),
    BufferBudget budget = BufferBudget.test,
  }) => it.ask(
    (engine) => engine.open(
      RemoteSource(
        uri: Uri.parse(address),
        mediaType: MediaType.progressive,
        subtitles: subtitles,
      ),
      budget: budget,
      preferences: preferences,
    ),
  );

  void load({
    List<Track>? of,
    int? sid,
    int? aid,
    String? gamma,
    String? format,
  }) => it.load({
    ...mpv.film(of ?? rows, sid: sid, aid: aid, gamma: gamma),
    'file-format': ?format,
  });

  /// Opens a film up to its first picture.
  void play({
    List<ExternalSubtitle> subtitles = const [],
    TrackPreferences preferences = const TrackPreferences(
      subtitles: SubtitleSelection.off,
    ),
    List<Track>? of,
    int? sid,
    String? format,
  }) {
    open(subtitles: subtitles, preferences: preferences);
    load(of: of, sid: sid, format: format);
    it.show(0);
    expect(it.state, PlaybackState.ready);
  }

  void reopen({List<Track>? of, int? sid, String? format}) {
    it.ask((engine) => engine.playback.reopen(seconds(50)));
    load(of: of, sid: sid, format: format);
    it.show(50);
    expect(it.state, PlaybackState.ready);
  }

  void select(TrackRef ref) => it.ask((engine) => engine.selectTrack(ref));

  /// Leaves the picture to the engine, which has the best one play at once.
  void leaveQuality() => select(const TrackRef.auto(TrackType.video));
  void selectSecond(TrackRef? ref) =>
      it.ask((engine) => engine.selectSecondarySubtitle(ref));

  /// What `addSubtitle` has answered so far: null for not yet.
  bool? Function() add(ExternalSubtitle subtitle) {
    bool? answer;
    it.ask(
      (engine) =>
          engine.addSubtitle(subtitle).then((isThere) => answer = isThere),
    );
    return () => answer;
  }
}

void trackTests({required bool isQuick}) {
  void inRoom(
    void Function(_Room room) body, {
    MpvPlatform platform = MpvPlatform.macos,
    Map<String, int> refused = goesOverAtOnce,
  }) {
    final disk = MadeUpDisk();
    IOOverrides.runWithIOOverrides(() {
      final mpvs = <MpvWithTracks>[];
      EngineUnderTest.run(
        isQuick: isQuick,
        platform: platform,
        setUp: (fake) =>
            mpvs.add(MpvWithTracks(fake..refusedOptions = refused, disk)),
        (it) => body(_Room(it, disk, mpvs)),
      );
    }, disk);
    expect(disk.temporary, isEmpty, reason: 'No subtitle stays behind.');
  }

  group('the tracks', () {
    test(
      'are told once the film is loaded, and again only when they differ',
      () {
        inRoom((room) {
          room.open();
          expect(room.changes, isEmpty);
          room.load();
          expect(room.changes, hasLength(1));
          expect(room.changes.single.tracks, room.tracks);
          expect(room.tracks.map((it) => it.ref), [
            ...[pictures(1), sounds(1), sounds(2), texts(1), texts(2)],
          ]);
          expect(room.heard, [sounds(1)]);
          room.it
            ..show(0)
            ..tell(
              (fake) => fake.change('track-list', [
                for (final row in fake.properties['track-list']! as List<Track>)
                  {...row, 'decoder': 'any'},
              ]),
            )
            ..pass(seconds(1));
          expect(room.changes, hasLength(1));
          room.select(sounds(2));
          expect(room.changes, hasLength(2));
          expect(room.heard, [sounds(2)]);
        });
      },
    );

    test('come behind the picks, without what mpv guessed', () {
      inRoom((room) {
        room
          ..open(
            preferences: const TrackPreferences(
              audioLanguages: ['hi'],
              subtitleLanguages: ['hi'],
            ),
          )
          ..load(sid: 1);
        expect(room.changes, hasLength(1));
        expect(room.heard, [sounds(2)]);
        expect(room.shown, [texts(2)]);
        expect(room.picked, [('aid', 2), ('sid', 2)]);
      });
    });

    test('are left alone where mpv has guessed right', () {
      inRoom((room) {
        room
          ..open(
            preferences: const TrackPreferences(
              audioLanguages: ['hi'],
              subtitleLanguages: ['en'],
            ),
          )
          ..load(aid: 2, sid: 1);
        expect(room.sets, isEmpty);
        expect(room.shown, [texts(1)]);
      });
    });

    test('have no subtitle where none is wished for', () {
      inRoom((room) {
        room
          ..open()
          ..load(sid: 1);
        expect(room.sets, [('sid', 'no')]);
        expect(room.shown, isEmpty);
      });
    });

    test('keep the HDR of a quality that has played', () {
      inRoom((room) {
        String? hdr(int id) =>
            room.tracks.firstWhere((it) => it.ref == pictures(id)).hdr;
        room.play(of: qualities);
        room.it.tell((fake) => fake.change('video-params/gamma', 'pq'));
        expect(hdr(1), 'hdr10');
        room.select(pictures(2));
        expect((hdr(1), hdr(2)), ('hdr10', null));
        room.it.tell((fake) => fake.change('video-params/gamma', 'bt.1886'));
        expect((hdr(1), hdr(2)), ('hdr10', null));
        // Never was the one's HDR the other's.
        for (final TracksChanged(:tracks) in room.changes) {
          expect(tracks.firstWhere((it) => it.ref == pictures(2)).hdr, isNull);
        }
      });
    });
  });

  group('a track that is picked', () {
    test('plays, and one that is not there changes nothing', () {
      inRoom((room) {
        room
          ..play()
          ..forget()
          ..select(sounds(2))
          ..select(texts(2))
          ..select(texts(7))
          ..select(const TrackRef(TrackType.audio, 'a:7'))
          ..select(external(1))
          ..select(noText)
          ..select(noSound);
        expect(room.picked, [
          ('aid', 2),
          ('sid', 2),
          ('sid', 'no'),
          ('aid', 'no'),
        ]);
        expect(room.heard, isEmpty);
        expect(room.shown, isEmpty);
      });
    });

    test('goes by what mpv plays now, not by what it told last', () {
      inRoom((room) {
        room
          ..play()
          ..select(texts(1))
          ..forget()
          ..mpv.playSecretly('sub', 2)
          ..select(texts(1));
        expect(room.picked, [('sid', 1)]);
      });
    });

    /// A film that has played for so long that a stall may take longer.
    void playOn(_Room room) => room
      ..write('one')
      ..open(
        subtitles: [subtitle('one')],
        budget: BufferBudget.test.copyWith(
          startBuffer: seconds(3),
          afterRebuffer: seconds(5),
        ),
      )
      ..load()
      ..it.show(0)
      ..it.pass(seconds(2.5));
    const short = ('cache-pause-wait', '3.000000');
    const long = ('cache-pause-wait', '5.000000');

    test('is read from where a film in one file is, and soon plays on', () {
      inRoom((room) {
        playOn(room);
        expect(room.sets.last, long);
        room
          ..forget()
          ..select(texts(2));
        expect(room.sets, [
          // What mpv has loaded is gone, as after a seek.
          short,
          // And it goes no further back.
          ('sub-delay', -10.0),
          ('sid', 2),
          ('sub-delay', 0.0),
        ]);
        // It takes mpv a moment to notice that it has nothing to show.
        room
          ..forget()
          ..it.pass(seconds(1.5));
        expect(room.sets, isEmpty);
        room.it.pass(seconds(1));
        expect(room.sets, [long]);
        room
          ..forget()
          ..select(sounds(2));
        expect(room.sets, [short, ('aid', 2)]);
        // Nothing is read again for these.
        room
          ..it.pass(seconds(3))
          ..forget()
          ..select(external(1))
          ..select(noText);
        expect(room.sets, everyElement(isNot(short)));
        expect(room.sets, everyElement(isNot(('sub-delay', -10.0))));
      });
    });

    test(
      'is waited for as briefly when mpv takes long, or another follows',
      () {
        inRoom((room) {
          playOn(room);
          final letGo = room.it.fake.hold('aid');
          room
            ..forget()
            ..select(sounds(2))
            ..it.pass(seconds(3));
          letGo();
          room.it.pass(seconds(1.5));
          expect(room.sets, [short, ('aid', 2)]);
          room.it.pass(seconds(1));
          expect(room.sets.last, long);

          room
            ..forget()
            ..select(sounds(1))
            ..it.pass(seconds(1.5))
            ..select(sounds(2))
            ..it.pass(seconds(1.5));
          expect(room.sets, [short, ('aid', 1), ('aid', 2)]);
          room.it.pass(seconds(1));
          expect(room.sets.last, long);
        });
      },
    );

    test('in a pause is read by mpv as it likes, since nobody waits', () {
      inRoom((room) {
        playOn(room);
        room
          ..it.ask((engine) => engine.pause())
          ..forget()
          ..select(texts(2));
        expect(room.sets, [short, ('sid', 2)]);
        room
          ..it.ask((engine) => engine.play())
          ..forget()
          ..select(texts(1));
        expect(room.sets, contains(('sub-delay', -10.0)));
      });
    });

    test('while the source opens wins over the preferences', () {
      inRoom((room) {
        room
          ..open(preferences: const TrackPreferences(audioLanguages: ['en']))
          ..select(sounds(1))
          ..select(sounds(2))
          ..select(texts(2))
          ..selectSecond(texts(1));
        room.it.start();
        expect(room.sets, isEmpty);
        room.load();
        expect(room.picked, [('aid', 2), ('sid', 2), ('secondary-sid', 1)]);
        expect(room.heard, [sounds(2)]);
        expect(room.shown, [texts(2)]);
      });
    });

    test('as auto is what the preferences say', () {
      inRoom((room) {
        room
          ..play(preferences: const TrackPreferences(subtitleLanguages: ['hi']))
          ..select(sounds(2))
          ..select(texts(1))
          ..forget()
          ..select(const TrackRef.auto(TrackType.audio))
          ..select(const TrackRef.auto(TrackType.text));
        // Not the one that plays, but the default.
        expect(room.picked, [('aid', 1), ('sid', 2)]);
        room.reopen(sid: 1);
        expect((room.mpv.playing('audio'), room.mpv.playing('sub')), (1, 2));
      });
    });

    test('and has no decoder gives the sound before it back', () {
      inRoom((room) {
        room
          ..mpv.undecodable.add(2)
          ..play()
          ..forget()
          ..select(sounds(2));
        expect(room.sets, [('aid', 2), ('aid', 1)]);
        expect(room.changes, isEmpty);
        // Nor is it tried again.
        room
          ..forget()
          ..reopen();
        expect(room.sets, isEmpty);
        // Behind silence there is nothing to give back.
        room
          ..select(noSound)
          ..forget()
          ..select(sounds(2));
        expect(room.sets, [('aid', 2)]);
      });
    });

    test('as sound takes the forced subtitle along, unless one was picked', () {
      final forced = [
        ...[picture(1), sound(1, language: 'en'), sound(2, language: 'hi')],
        text(1, language: 'en', isForced: true),
        text(2, language: 'hi', isForced: true),
        text(3, language: 'en'),
      ];
      inRoom((room) {
        room.play(
          of: forced,
          preferences: const TrackPreferences(
            subtitles: SubtitleSelection.forcedOnly,
          ),
        );
        expect(room.shown, [texts(1)]);
        room.select(sounds(2));
        expect(room.shown, [texts(2)]);
        room
          ..select(texts(3))
          ..select(sounds(1));
        expect(room.shown, [texts(3)]);
        room
          ..select(noText)
          ..select(sounds(2));
        expect(room.shown, isEmpty);
      });
    });
  });

  test('a forced subtitle on its way does not come behind another sound', () {
    inRoom((room) {
      room
        ..write('Forced')
        ..open(
          subtitles: [subtitle('Forced', language: 'en')],
          preferences: const TrackPreferences(
            subtitles: SubtitleSelection.forcedOnly,
          ),
        );
      final letGo = room.holdUp('Forced');
      room.load(
        of: [
          ...rows.take(3),
          text(1, language: 'hi', isForced: true),
        ],
      );
      expect(room.shown, [external(1)]);
      room.select(sounds(2));
      expect(room.shown, [texts(1)]);
      letGo();
      expect(room.shown, [texts(1)]);
      expect(room.mpv.playing('sub'), 1);
      room.select(sounds(1));
      expect(room.shown, [external(1)]);
      expect(room.mpv.given, hasLength(1));
    });
  });

  group('an external subtitle', () {
    test("of the source is listed before anything is fetched", () {
      inRoom((room) {
        room
          ..open(
            subtitles: [
              subtitle('One', language: 'en'),
              subtitle('Two', language: 'hi'),
            ],
          )
          ..load();
        final listed = room.tracks.skip(5).toList();
        expect(listed.map((it) => (it.ref, it.label, it.language)), [
          (external(1), 'One', 'en'),
          (external(2), 'Two', 'hi'),
        ]);
        expect(listed.first.flags, {TrackFlag.external});
        expect(room.disk.read, isEmpty);
        expect(room.sets, isEmpty);
      });
    });

    test('shows as selected at once, and comes when it is there', () {
      inRoom((room) {
        room
          ..write('Two')
          ..play(
            subtitles: [
              subtitle('One'),
              subtitle('Two', language: 'ru', charset: 'cp1251'),
            ],
          )
          ..select(texts(1));
        final letGo = room.holdUp('Two');
        room
          ..forget()
          ..select(external(2));
        expect(room.shown, [external(2)]);
        expect(room.changes, hasLength(1));
        // The one before stays on the screen until then, and nothing waits.
        expect(room.mpv.playing('sub'), 1);
        room.it.ask((engine) => engine.pause());
        expect(room.it.current.paused, isTrue);

        letGo();
        expect(room.mpv.given, [
          (
            text: 'Text of Two',
            flag: 'select',
            label: 'Two',
            language: 'ru',
            encoding: 'cp1251',
          ),
        ]);
        expect(room.sets, [(references, 'no'), ('sub-codepage', 'cp1251')]);
        expect(room.mpv.playing('sub'), 3);
        expect(room.disk.temporary, isEmpty);
        expect(room.shown, [external(2)]);
        // mpv's own entry for it is not listed.
        expect(room.changes, hasLength(1));
        expect(room.tracks, hasLength(7));

        // mpv keeps it, so back and forth is quick.
        room
          ..forget()
          ..select(texts(1))
          ..select(external(2));
        expect(room.picked, [('sid', 1), ('sid', 3)]);
        expect(room.mpv.given, isEmpty);
      });
    });

    test(
      'closes the references before the first one, once the film is open',
      () {
        inRoom((room) {
          room
            ..write('One')
            ..write('Two')
            ..open(subtitles: [subtitle('One'), subtitle('Two')])
            ..select(external(1));
          room.it.start();
          expect(room.sets, isEmpty);
          expect(room.mpv.given, isEmpty);
          room.load();
          expect(room.sets.first, (references, 'no'));
          expect(room.mpv.given, hasLength(1));
          room.select(external(2));
          expect(room.mpv.given, hasLength(2));
          expect(room.sets.where((it) => it.$1 == references), hasLength(1));
        });
      },
    );

    test('is not given to an mpv that leaves the references open', () {
      inRoom((room) {
        room
          ..it.fake.errors[references] = MpvError.optionNotFound
          ..write('One')
          ..play(subtitles: [subtitle('One')])
          ..select(external(1));
        expect(room.mpv.given, isEmpty);
        expect(room.shown, isEmpty);
      });
    });

    for (final (what, spoil) in <(String, void Function(_Room))>[
      ('be had', (_) {}),
      ('be read', (room) => room.write('One', '? no subtitle')),
      (
        'be written down',
        (room) => room
          ..write('One')
          ..disk.isFull = true,
      ),
    ]) {
      test('that cannot $what gives the old one back', () {
        inRoom((room) {
          spoil(room);
          room
            ..play(subtitles: [subtitle('One')])
            ..select(texts(2));
          final letGo = room.holdUp('One');
          room
            ..forget()
            ..select(external(1));
          expect(room.shown, [external(1)]);
          letGo();
          expect(room.shown, [texts(2)]);
          expect(room.changes, hasLength(2));
          expect(room.mpv.playing('sub'), 2);
          expect(room.sets.where((it) => it.$1 == 'sid'), isEmpty);
        });
      });
    }

    test('stays off when off is chosen while it loads', () {
      inRoom((room) {
        room
          ..write('One')
          ..play(subtitles: [subtitle('One')])
          ..select(texts(1));
        final letGo = room.holdUp('One');
        room
          ..select(external(1))
          ..select(noText);
        expect(room.shown, isEmpty);
        letGo();
        expect(room.mpv.given, isEmpty);
        expect(room.mpv.playing('sub'), isNull);
        expect(room.shown, isEmpty);
      });
    });

    test('of two the one that was picked last counts, not the slower one', () {
      inRoom((room) {
        room
          ..write('One')
          ..write('Two')
          ..play(subtitles: [subtitle('One'), subtitle('Two')]);
        final letGo = room.holdUp('One');
        room
          ..select(external(1))
          ..select(external(2));
        letGo();
        expect(room.mpv.given.map((it) => it.label), ['Two']);
        expect(room.shown, [external(2)]);
      });
    });

    test('that the preferences pick takes the place of what mpv guessed', () {
      inRoom((room) {
        room
          ..write('Two')
          ..open(
            subtitles: [
              subtitle('One', language: 'kn'),
              subtitle('Two', language: 'kn'),
            ],
            preferences: const TrackPreferences(subtitleLanguages: ['kn']),
          );
        final letGo = room.holdUp('One');
        room.load(sid: 2);
        // Nobody asked for that one.
        expect(room.mpv.playing('sub'), isNull);
        expect(room.shown, [external(1)]);
        // Not to be had. Then the next best.
        letGo();
        expect(room.shown, [external(2)]);
        expect(room.mpv.given.single.label, 'Two');
      });
    });

    test('that nobody has gives way to what the film brings', () {
      inRoom((room) {
        room.play(
          of: [
            picture(1),
            text(1, language: 'fr', isDefault: true),
          ],
          subtitles: [subtitle('One', language: 'kn')],
          preferences: const TrackPreferences(subtitleLanguages: ['kn']),
        );
        expect(room.disk.read, hasLength(1));
        expect(room.shown, [texts(1)]);
      });
    });
  });

  group('an added subtitle', () {
    test('is selected, and answers true once it is in the tracks', () {
      inRoom((room) {
        room
          ..write('Mine')
          ..play(subtitles: [subtitle('One')]);
        final letGo = room.holdUp('Mine');
        room.forget();
        final answer = room.add(subtitle('Mine', language: 'en'));
        expect(answer(), isNull);
        expect(room.changes, isEmpty);
        letGo();
        expect(answer(), isTrue);
        expect(room.shown, [external(2)]);
        expect(room.tracks.last.label, 'Mine');
        expect(room.changes, hasLength(1));
      });
    });

    test('that cannot be read answers false and changes nothing', () {
      inRoom((room) {
        room
          ..write('Bad', '? no subtitle')
          ..write('Good')
          ..play()
          ..select(texts(1))
          ..forget();
        expect(room.add(subtitle('Bad'))(), isFalse);
        expect(room.add(subtitle('Gone'))(), isFalse);
        expect(room.changes, isEmpty);
        expect(room.mpv.playing('sub'), 1);
        // No number twice.
        expect(room.add(subtitle('Good'))(), isTrue);
        expect(room.shown, [external(3)]);
      });
    });

    test('that another pick overtakes is there, but not selected', () {
      inRoom((room) {
        room
          ..write('Slow')
          ..write('Quick')
          ..play();
        final letGo = room.holdUp('Slow');
        final slow = room.add(subtitle('Slow'));
        expect(room.add(subtitle('Quick'))(), isTrue);
        expect(room.shown, [external(2)]);
        room.select(noText);
        letGo();
        expect(slow(), isTrue);
        expect(room.mpv.given.last.flag, 'auto');
        expect(room.shown, isEmpty);
        expect(room.tracks.map((it) => it.ref), contains(external(1)));
        room.select(external(1));
        expect(room.shown, [external(1)]);
        expect(room.mpv.given, hasLength(2));
      });
    });

    for (final (what, end) in <(String, void Function(_Room))>[
      ('open', (room) => room.open(address: next)),
      ('stop', (room) => room.it.ask((engine) => engine.stop())),
      ('dispose', (room) => room.it.dispose()),
      (
        'the end of the film by a failure',
        (room) => room.it.leave(
          MpvEndFileReason.error,
          error: MpvError.loadingFailed,
        ),
      ),
    ]) {
      test('answers false when $what comes first', () {
        inRoom((room) {
          room
            ..write('One')
            ..write('Mine')
            ..play(subtitles: [subtitle('One')]);
          final letGo = [room.holdUp('One'), room.holdUp('Mine')];
          room.select(external(1));
          final answer = room.add(subtitle('Mine'));
          expect(answer(), isNull);
          end(room);
          if (what.contains('failure')) room.it.pass(seconds(20));
          expect(answer(), isFalse);
          for (final go in letGo) {
            go();
          }
          expect(room.mpv.given, isEmpty);
        });
      });
    }

    test('answers false when the film cannot be opened', () {
      inRoom((room) {
        room
          ..write('Mine')
          ..open();
        final answer = room.add(subtitle('Mine'));
        expect(answer(), isNull);
        room.it
          ..start()
          ..leave(MpvEndFileReason.error, error: MpvError.nothingToPlay);
        expect(room.it.state, PlaybackState.failed);
        expect(answer(), isFalse);
      });
    });

    test('to a source that still opens comes with its tracks', () {
      inRoom((room) {
        room
          ..write('Mine')
          ..open();
        final answer = room.add(subtitle('Mine'));
        expect(answer(), isNull);
        room.load();
        expect(answer(), isTrue);
        expect(room.shown, [external(1)]);
      });
    });

    test('to nothing answers false', () {
      inRoom((room) {
        room.write('Mine');
        expect(room.add(subtitle('Mine'))(), isFalse);
        expect(room.disk.read, isEmpty);
      });
    });
  });

  group('a subtitle that is added again', () {
    test('takes the place of what was there, and nothing blinks', () {
      inRoom((room) {
        room
          ..write('Mine', 'The first ten minutes')
          ..play();
        expect(room.add(subtitle('Mine', language: 'en'))(), isTrue);
        final letGo = room.holdUp('Mine');
        room
          ..write('Mine', 'All of it')
          ..forget();
        final answer = room.add(subtitle('Mine', language: 'en'));
        // What is there shows until then.
        expect(answer(), isNull);
        expect(room.mpv.playing('sub'), 3);
        letGo();
        expect(answer(), isTrue);
        expect(room.mpv.given, [
          (
            text: 'All of it',
            flag: 'select',
            label: 'Mine',
            language: 'en',
            encoding: 'auto',
          ),
        ]);
        expect(room.commands, ['sub-add', 'sub-remove']);
        expect(room.sets.where((it) => it.$1 == 'sid'), isEmpty);
        expect(room.mpv.playing('sub'), 4);
        // It is the same track to the app, which hears nothing of all that.
        expect(room.changes, isEmpty);
        expect(room.shown, [external(1)]);
        expect(room.tracks, hasLength(6));

        // The film gets the newest when it is opened again.
        room
          ..forget()
          ..reopen();
        expect(room.mpv.given.single.text, 'All of it');
        expect(room.shown, [external(1)]);
      });
    });

    test('is so for one of the source, too', () {
      inRoom((room) {
        room
          ..write('One', 'Old')
          ..play(subtitles: [subtitle('One')])
          ..select(external(1))
          ..write('One', 'New');
        expect(room.add(subtitle('One'))(), isTrue);
        expect(room.mpv.given.map((it) => it.text), ['Old', 'New']);
        expect(room.shown, [external(1)]);
        expect(room.tracks, hasLength(6));
      });
    });

    for (final (what, pick) in [('Off', noText), ('another pick', texts(1))]) {
      test('leaves $what alone that comes meanwhile', () {
        inRoom((room) {
          room
            ..write('Mine', 'Old')
            ..play()
            ..add(subtitle('Mine'))
            ..write('Mine', 'New');
          final letGo = room.holdUp('Mine');
          final answer = room.add(subtitle('Mine'));
          room.select(pick);
          final shown = room.shown;
          letGo();
          expect(answer(), isTrue);
          expect(room.mpv.given.last.flag, 'auto');
          expect(room.shown, shown);
          expect(shown, pick.isOff ? isEmpty : [pick]);
          // Picked again, it is the new one at once.
          room
            ..forget()
            ..select(external(1));
          expect(room.mpv.given, isEmpty);
          expect(room.shown, [external(1)]);
        });
      });
    }

    test('stays off when it was', () {
      inRoom((room) {
        room
          ..write('Mine', 'Old')
          ..play()
          ..add(subtitle('Mine'))
          ..select(noText)
          ..write('Mine', 'New')
          ..forget();
        expect(room.add(subtitle('Mine'))(), isTrue);
        expect(room.mpv.given.single.flag, 'auto');
        expect(room.commands, ['sub-add', 'sub-remove']);
        expect(room.shown, isEmpty);
        expect(room.changes, isEmpty);
        room.select(external(1));
        expect(room.mpv.given.single.text, 'New');
        expect(room.shown, [external(1)]);
      });
    });

    test('stays the second one', () {
      inRoom((room) {
        room
          ..write('Mine', 'Old')
          ..play()
          ..add(subtitle('Mine'))
          ..select(texts(1))
          ..selectSecond(external(1))
          ..write('Mine', 'New')
          ..forget();
        expect(room.mpv.second, 3);
        expect(room.add(subtitle('Mine'))(), isTrue);
        expect(room.mpv.given.single.flag, 'auto');
        // The new one shows before the old one goes.
        expect(room.commands, ['sub-add', 'sub-remove']);
        expect(room.sets, contains(('secondary-sid', 4)));
        expect((room.mpv.playing('sub'), room.mpv.second), (1, 4));
        expect(room.shown, [texts(1)]);
        expect(room.changes, isEmpty);
      });
    });

    for (final (what, spoil) in <(String, void Function(_Room))>[
      ('be had', (room) => room.disk.files.remove('/subs/Mine.srt')),
      ('be read', (room) => room.write('Mine', '? no subtitle')),
    ]) {
      test('and cannot $what answers false, and the old one stays', () {
        inRoom((room) {
          room
            ..write('Mine', 'Old')
            ..play()
            ..add(subtitle('Mine'));
          spoil(room);
          room.forget();
          expect(room.add(subtitle('Mine'))(), isFalse);
          expect(room.commands, isNot(contains('sub-remove')));
          expect(room.mpv.playing('sub'), 3);
          expect(room.shown, [external(1)]);
          expect(room.changes, isEmpty);
          room
            ..forget()
            ..reopen();
          expect(room.mpv.given.single.text, 'Old');
          expect(room.shown, [external(1)]);
        });
      });
    }

    test('while it is still on its way is one track', () {
      inRoom((room) {
        room
          ..write('Mine', 'Old')
          ..play();
        final letGo = room.holdUp('Mine');
        final first = room.add(subtitle('Mine'));
        final again = room.add(subtitle('Mine'));
        expect((first(), again()), (null, null));
        room.write('Mine', 'New');
        letGo();
        expect((first(), again()), (true, true));
        expect(room.mpv.given.last.text, 'New');
        expect(room.shown, [external(1)]);
        expect(room.tracks, hasLength(6));
      });
    });

    test('before the film is open is one track', () {
      inRoom((room) {
        room
          ..write('Mine', 'Old')
          ..open();
        // It is here, and waits for the film.
        final first = room.add(subtitle('Mine'));
        room.write('Mine', 'New');
        final again = room.add(subtitle('Mine'));
        expect((first(), again()), (null, null));
        room.load();
        expect((first(), again()), (true, true));
        expect(room.mpv.given.last.text, 'New');
        expect(room.shown, [external(1)]);
        expect(room.tracks, hasLength(6));
      });
    });

    for (final (what, isLate) in [('before', false), ('once', true)]) {
      test(
        'and never comes, $what the film is there again, leaves the old one',
        () {
          inRoom((room) {
            room
              ..write('Mine', 'Old')
              ..play()
              ..add(subtitle('Mine'));
            final letGo = room.holdUp('Mine');
            final answer = room.add(subtitle('Mine'));
            room
              ..disk.files.remove('/subs/Mine.srt')
              ..forget()
              ..it.ask((engine) => engine.playback.reopen(seconds(50)));
            if (!isLate) letGo();
            room.load();
            if (isLate) letGo();
            expect(answer(), isFalse);
            expect(room.mpv.given.single.text, 'Old');
            expect(room.shown, [external(1)]);
          });
        },
      );
    }
  });

  group('another encoding', () {
    test('adds the same bytes again under the same title', () {
      inRoom((room) {
        room
          ..write('One')
          ..write('Two')
          ..play(
            subtitles: [
              subtitle('One', language: 'ru', charset: 'koi8-r'),
              subtitle('Two', charset: 'koi8-r'),
            ],
          )
          ..select(external(2))
          ..select(external(1))
          ..forget()
          ..it.ask((engine) => engine.setSubtitleEncoding('cp1251'));
        // In this order no line goes for a moment.
        expect(room.commands, ['sub-add', 'sub-remove']);
        expect(room.disk.read, isEmpty);
        expect(room.mpv.given, [
          (
            text: 'Text of One',
            flag: 'select',
            label: 'One',
            language: 'ru',
            encoding: 'cp1251',
          ),
        ]);
        expect(room.shown, [external(1)]);
        expect(room.changes, isEmpty);

        // The other one follows when it is wanted, and null means what its
        // source says.
        room.select(external(2));
        expect(room.mpv.given.last.encoding, 'cp1251');
        room.it.ask((engine) => engine.setSubtitleEncoding(null));
        expect(room.mpv.given.last.encoding, 'koi8-r');
        expect(room.mpv.given.last.label, 'Two');
        expect(room.tracks, hasLength(7));
      });
    });

    test('is that of the next film too', () {
      inRoom((room) {
        room
          ..write('One')
          ..it.ask((engine) => engine.setSubtitleEncoding('cp1251'))
          ..play(subtitles: [subtitle('One', charset: 'koi8-r')])
          ..select(external(1));
        expect(room.mpv.given.single.encoding, 'cp1251');
      });
    });
  });

  group('a second subtitle', () {
    test('shows beside the first, until it is hidden', () {
      inRoom((room) {
        room
          ..write('One')
          ..play(subtitles: [subtitle('One')])
          ..select(texts(1))
          ..forget()
          ..selectSecond(texts(2));
        expect(room.mpv.second, 2);
        expect(room.shown, [texts(1)]);
        room.selectSecond(external(1));
        expect(room.mpv.given.single.flag, 'auto');
        expect((room.mpv.playing('sub'), room.mpv.second), (1, 3));
        room
          ..selectSecond(texts(9))
          ..selectSecond(null);
        expect((room.mpv.playing('sub'), room.mpv.second), (1, null));
        expect(room.changes, isEmpty);
      });
    });

    test('gives way where both would be one track', () {
      inRoom((room) {
        room
          ..play()
          ..select(texts(1))
          ..selectSecond(texts(2))
          ..forget()
          ..select(texts(2));
        expect(room.picked, [('secondary-sid', 'no'), ('sid', 2)]);
        expect((room.mpv.playing('sub'), room.mpv.second), (2, null));
        expect(room.shown, [texts(2)]);
        room.selectSecond(texts(2));
        expect((room.mpv.playing('sub'), room.mpv.second), (2, null));
      });
    });

    for (final again in [false, true]) {
      final when = again ? ', though the film is opened again' : '';
      test('takes the track that the first one gives up$when', () {
        inRoom((room) {
          room
            ..write('One')
            ..play(subtitles: [subtitle('One')])
            ..select(texts(1));
          final letGo = room.holdUp('One');
          room
            ..select(external(1))
            ..selectSecond(texts(1));
          if (again) room.reopen(sid: 2);
          // It is the first one until the other has come.
          expect((room.mpv.playing('sub'), room.mpv.second), (1, null));
          letGo();
          expect((room.mpv.playing('sub'), room.mpv.second), (3, 1));
          expect(room.shown, [external(1)]);
        });
      });
    }

    test('is none where the first one keeps the track', () {
      inRoom((room) {
        room
          ..write('Two')
          ..play(subtitles: [subtitle('One'), subtitle('Two')])
          ..select(texts(1))
          ..forget()
          // This one can't be had.
          ..select(external(1))
          ..selectSecond(texts(1));
        expect((room.mpv.playing('sub'), room.mpv.second), (1, null));
        room.select(texts(2));
        expect((room.mpv.playing('sub'), room.mpv.second), (2, null));

        // And here the viewer goes back to it.
        room.holdUp('Two');
        room
          ..select(external(2))
          ..selectSecond(texts(2))
          ..select(texts(2))
          ..select(texts(1));
        expect((room.mpv.playing('sub'), room.mpv.second), (1, null));
      });
    });
  });

  group('a film that is opened again', () {
    test('keeps the picks and the added subtitles', () {
      inRoom((room) {
        room
          ..write('One')
          ..write('Mine')
          ..play(subtitles: [subtitle('One')])
          ..select(sounds(2))
          ..selectSecond(texts(2));
        expect(room.add(subtitle('Mine'))(), isTrue);
        final before = room.tracks;
        room
          ..forget()
          ..reopen(sid: 1);
        expect(room.mpv.playing('audio'), 2);
        expect(room.mpv.second, 2);
        // From the bytes that are here. It is another file to mpv.
        expect(room.disk.read, isEmpty);
        expect(room.mpv.given.single.label, 'Mine');
        expect(room.sets, contains((references, 'no')));
        expect(room.mpv.playing('sub'), 3);
        expect(room.tracks, before);
        expect(room.changes, isEmpty);
        // The number of the one that came with the source is still its own.
        room.select(external(1));
        expect(room.mpv.given.last.label, 'One');
      });
    });

    test('takes what is still on its way', () {
      inRoom((room) {
        room
          ..write('One')
          ..write('Mine')
          ..play(subtitles: [subtitle('One')]);
        final letGo = [room.holdUp('One'), room.holdUp('Mine')];
        final answer = room.add(subtitle('Mine'));
        room
          ..select(external(1))
          ..forget()
          ..it.ask((engine) => engine.playback.reopen(seconds(50)));
        for (final go in letGo) {
          go();
        }
        // mpv is between two files.
        expect(room.mpv.given, isEmpty);
        expect(answer(), isNull);
        room.load(sid: 1);
        expect(answer(), isTrue);
        expect(room.mpv.given.map((it) => it.label).toSet(), {'One', 'Mine'});
        expect(room.shown, [external(1)]);
        expect(room.mpv.given, hasLength(2));
      });
    });

    test('waits for the newest pick, not for the one before', () {
      inRoom((room) {
        const all = ['One', 'Two', 'Three', 'Four'];
        all.forEach(room.write);
        room
          ..play(subtitles: [for (final label in all) subtitle(label)])
          ..select(external(1))
          ..selectSecond(external(3));
        final letGo = [room.holdUp('Two'), room.holdUp('Four')];
        room
          ..select(external(2))
          ..selectSecond(external(4))
          ..reopen();
        expect(room.shown, [external(2)]);
        for (final go in letGo) {
          go();
        }
        expect(room.shown, [external(2)]);
        expect(room.mpv.given.skip(2).map((it) => (it.label, it.flag)), [
          ('Two', 'select'),
          ('Four', 'auto'),
        ]);
        expect((room.mpv.playing('sub'), room.mpv.second), (3, 4));
      });
    });

    test('gets the ones before back when the newest picks never come', () {
      inRoom((room) {
        room
          ..write('One')
          ..write('Three')
          ..play(
            subtitles: [
              for (final label in ['One', 'Two', 'Three', 'Four'])
                subtitle(label),
            ],
          )
          ..select(external(1))
          ..selectSecond(external(3));
        final letGo = [room.holdUp('Two'), room.holdUp('Four')];
        room
          ..select(external(2))
          ..selectSecond(external(4))
          ..reopen();
        for (final go in letGo) {
          go();
        }
        expect(room.shown, [external(1)]);
        expect(room.mpv.given.skip(2).map((it) => (it.label, it.flag)), [
          ('One', 'select'),
          ('Three', 'auto'),
        ]);
        expect((room.mpv.playing('sub'), room.mpv.second), (3, 4));
      });
    });

    test('right behind a pick keeps that, before mpv has said a word', () {
      final all = [...alone, ...rows.skip(1)];
      final picks = <(void Function(_Room), int?, int? Function(_Room))>[
        ((room) => room.select(texts(2)), 2, (room) => room.mpv.playing('sub')),
        (
          (room) => room.select(sounds(2)),
          2,
          (room) => room.mpv.playing('audio'),
        ),
        // The engine itself would take the other one.
        (
          (room) => room.select(pictures(1)),
          1,
          (room) => room.mpv.playing('video'),
        ),
        ((room) => room.selectSecond(texts(2)), 2, (room) => room.mpv.second),
        (
          (room) => room.select(noText),
          null,
          (room) => room.mpv.playing('sub'),
        ),
      ];
      for (final (pick, picked, playing) in picks) {
        inRoom((room) {
          room
            ..play(of: all, format: 'hls')
            ..select(texts(1));
          expect(playing(room), isNot(picked));
          final letGo = room.it.fake.hold('track-list');
          pick(room);
          room.it.ask((engine) => engine.playback.reopen(seconds(50)));
          letGo();
          room.load(of: all, format: 'hls', sid: 1);
          expect(playing(room), picked);
        });
      }
    });

    test('in the middle of a pick keeps that', () {
      inRoom((room) {
        room
          ..write('One')
          ..play(subtitles: [subtitle('One')]);
        for (final (name, ref) in [
          ('aid', sounds(2)),
          ('sub-add', external(1)),
        ]) {
          final letGo = room.it.fake.hold(name);
          room.select(ref);
          room.it.ask((engine) => engine.playback.reopen(seconds(50)));
          letGo();
          room.load();
        }
        expect(room.mpv.playing('audio'), 2);
        expect(room.shown, [external(1)]);
        expect(room.mpv.playing('sub'), isNotNull);
      });
    });
  });

  test('what a dead film left picked does not reach the next one', () {
    inRoom((room) {
      room
        ..write('One')
        ..play(subtitles: [subtitle('One')])
        ..select(sounds(2))
        ..selectSecond(texts(2));
      final letGo = room.holdUp('One');
      room
        ..select(external(1))
        ..it.leave(MpvEndFileReason.error, error: MpvError.loadingFailed)
        ..it.pass(seconds(60));
      expect(room.it.state, PlaybackState.failed);
      room
        ..forget()
        ..select(sounds(1))
        ..select(texts(1))
        ..open(address: next);
      letGo();
      expect(room.tracks, isEmpty);
      room.load();
      expect(room.sets, isEmpty);
      expect(room.mpv.given, isEmpty);
      expect(room.heard, [sounds(1)]);
      expect(room.tracks, hasLength(5));
      // And mpv itself was told to begin anew.
      expect(room.it.fake.commands.last, [
        'loadfile',
        containsPair(
          'options',
          allOf(
            containsPair('aid', 'auto'),
            containsPair('sid', 'no'),
            containsPair('secondary-sid', 'no'),
          ),
        ),
      ]);
    });
  });

  group('a change of quality', () {
    test('sound inside a quality changes with it', () {
      inRoom((room) {
        room
          ..play(of: qualities)
          ..forget()
          ..select(pictures(2));
        expect(room.sets, [('vid', 2), ('aid', 2)]);
        expect(room.heard, [sounds(1)]);
        expect(room.changes, hasLength(1));
        // It is the viewer's, and stays theirs.
        room
          ..forget()
          ..reopen(of: qualities);
        expect(room.sets, [('vid', 2), ('aid', 2)]);
      });
    });

    test('our own mpv goes over to it, and nothing steps aside', () {
      inRoom(refused: const {}, (room) {
        const ahead = 'track-change-ahead';
        room
          ..play(of: [...alone, ...rows.skip(1)], format: 'hls')
          ..mpv.thenHolds = ((held) => {...held, 'changes-ahead': 1})
          ..select(texts(2))
          ..forget()
          ..select(pictures(1));
        expect(room.sets, [(ahead, 4.0), ('vid', 1), (ahead, 0.0)]);
        expect(room.shown, [texts(2)]);
        expect(room.changes, hasLength(1));
        // Another sound has to be heard at once.
        room
          ..forget()
          ..select(sounds(2));
        expect(room.sets.map((it) => it.$1), isNot(contains(ahead)));
        expect(room.sets, contains(('aid', 2)));
      });
    });

    test('the sound and subtitle survive a change', () {
      inRoom((room) {
        room
          ..write('One')
          ..play(
            of: [...alone, ...rows.skip(1)],
            subtitles: [subtitle('One')],
            format: 'hls',
          )
          ..select(sounds(2))
          ..select(external(1))
          ..select(pictures(1))
          ..mpv.dropsOthers = true
          ..forget()
          ..leaveQuality();
        expect(room.mpv.playing('video'), 2);
        expect(room.heard, [sounds(2)]);
        expect(room.shown, [external(1)]);
        expect(room.changes, hasLength(1));
        // It isn't a pick: a file that has only one is left alone.
        room
          ..forget()
          ..mpv.dropsOthers = false
          ..reopen();
        expect(room.sets.where((it) => it.$1 == 'vid'), isEmpty);
      });
    });

    test("the stream's own subtitles step aside for it, and for a sound", () {
      inRoom((room) {
        room
          ..play(of: [...alone, ...rows.skip(1)], format: 'hls')
          ..select(texts(2))
          ..selectSecond(texts(1))
          ..forget()
          ..select(pictures(1));
        const off = [('sid', 'no'), ('secondary-sid', 'no')];
        // And mpv goes no further back for them.
        const back = [
          ('sub-delay', -10.0),
          ('sid', 2),
          ('sub-delay', 0.0),
          ('secondary-sub-delay', -10.0),
          ('secondary-sid', 1),
          ('secondary-sub-delay', 0.0),
        ];
        expect(room.sets, [...off, ('vid', 1), ...back]);
        expect(room.shown, [texts(2)]);
        expect(room.changes, hasLength(1));
        room
          ..forget()
          ..select(sounds(2));
        expect(room.sets, [...off, ('aid', 2), ...back]);
        // A second one that is picked goes out together with the first: once one
        // of them is read, its lines would hold up the other.
        room
          ..selectSecond(null)
          ..forget();
        final letGo = room.it.fake.hold('secondary-sid');
        room.selectSecond(texts(1));
        expect(room.sets, [
          ('sid', 'no'),
          ('secondary-sub-delay', -10.0),
          ('secondary-sid', 1),
          ('secondary-sub-delay', 0.0),
          ('sub-delay', -10.0),
          ('sid', 2),
          ('sub-delay', 0.0),
        ]);
        letGo();
        expect(room.shown, [texts(2)]);
        expect(room.mpv.second, 1);
        // Another first one has nothing in its way, and the viewer's delay stays.
        room
          ..selectSecond(null)
          ..it.ask(
            (engine) =>
                engine.setDelays(subtitles: const Duration(milliseconds: 1500)),
          )
          ..forget()
          ..select(texts(1));
        expect(room.sets, [
          ('sub-delay', -8.5),
          ('sid', 1),
          ('sub-delay', 1.5),
        ]);
      });
    });

    test('that mpv begins minutes later is brought to where the film is', () {
      inRoom((room) {
        final sent = room.it.fake.commands;
        void holds(double end) =>
            room.it.fake.properties['demuxer-cache-state'] = {
              ...cacheOf(end),
              'cache-duration': end - 7,
              'debug-low-level-seeks': 1,
            };
        room
          ..play(of: [...alone, ...rows.skip(1)], format: 'hls')
          ..mpv.thenHolds = ((held) => {...held, 'cache-end': 179.9});
        for (final track in [pictures(1), sounds(2), texts(1)]) {
          room.it.show(7);
          holds(180);
          sent.clear();
          room.select(track);
          // It holds that place too, but nothing of the track.
          expect(sent, [
            ['drop-buffers'],
            ['seek', 7.0, 'absolute+exact'],
          ]);
        }
        room.it.show(7);
        sent.clear();
        // Nothing of the stream begins with these, and the last one is there soon.
        room
          ..select(noText)
          ..select(noSound);
        holds(7.9);
        room.select(sounds(1));
        expect(sent, isEmpty);
        // The viewer goes elsewhere meanwhile. That does it if mpv reads the film
        // again there, and nothing takes them back.
        holds(180);
        final letGo = room.it.fake.hold('vid');
        room
          ..select(pictures(2))
          ..it.seek(100);
        letGo();
        room.it.tell((_) {});
        expect(sent, [
          ['drop-buffers'],
          ['seek', 100.0, 'absolute+exact'],
        ]);
        // Once is enough.
        sent.clear();
        room.it.seek(200);
        expect(sent, [
          ['seek', 200.0, 'absolute+exact'],
        ]);
      });
    });

    test('is no matter any more in a file that was opened anew', () {
      inRoom((room) {
        final streams = [...alone, ...rows.skip(1)];
        room
          ..play(of: streams, format: 'hls')
          ..it.show(7)
          ..it.fake.properties['demuxer-cache-state'] = {
            ...cacheOf(180),
            'cache-duration': 173.0,
          };
        // The change goes through, and the engine has yet to send mpv back.
        late void Function() letGo;
        room
          ..mpv.thenHolds = (held) {
            letGo = room.it.fake.hold('track-list');
            return held;
          }
          ..select(sounds(2))
          ..mpv.thenHolds = ((held) => held)
          ..it.ask((engine) => engine.playback.reopen(seconds(7)));
        letGo();
        room
          ..load(of: streams, format: 'hls')
          ..it.show(7)
          ..forget()
          ..it.seek(100);
        expect(room.commands, ['seek']);
      });
    });

    test('is left alone in a live stream, where mpv can not go back', () {
      inRoom((room) {
        room
          ..it.ask(
            (engine) => engine.open(
              RemoteSource(
                uri: Uri.parse('https://host.example/channel.m3u8'),
                mediaType: MediaType.hls,
                isLiveHint: true,
              ),
              budget: BufferBudget.test,
              preferences: const TrackPreferences(
                subtitles: SubtitleSelection.off,
              ),
            ),
          )
          ..load(of: [...alone, ...rows.skip(1)], format: 'hls')
          ..it.show(7)
          ..select(texts(1))
          ..it.fake.properties['demuxer-cache-state'] = {
            ...cacheOf(30),
            'cache-duration': 23.0,
          }
          ..mpv.thenHolds = ((held) => held)
          ..forget()
          ..select(sounds(2))
          ..select(texts(2));
        expect(room.sets, [('aid', 2), ('sid', 2)]);
        expect(room.commands, isEmpty);
      });
    });

    test('is left alone when mpv has read the stream again', () {
      inRoom((room) {
        room
          ..play(of: [...alone, ...rows.skip(1)], format: 'hls')
          ..it.show(7);
        for (final after in <Map<String, Object?>>[
          // It is about to, or has the first part already, or all of them.
          {'debug-low-level-seeks': 1},
          {...cacheOf(12), 'debug-low-level-seeks': 1},
          {...cacheOf(180), 'debug-low-level-seeks': 2},
        ]) {
          room.it.fake.properties['demuxer-cache-state'] = {
            ...cacheOf(180),
            'cache-duration': 173.0,
            'debug-low-level-seeks': 1,
          };
          room.mpv.thenHolds = (_) => after;
          room.select(room.heard.single == sounds(1) ? sounds(2) : sounds(1));
        }
        expect(room.commands, isNot(contains('seek')));
      });
    });

    test('other subtitles, and those of other films, stay where they are', () {
      inRoom((room) {
        final both = [...alone, ...rows.skip(1)];
        room
          ..write('One')
          ..play(of: both, subtitles: [subtitle('One')], format: 'hls')
          ..select(external(1))
          ..forget()
          ..select(pictures(1));
        expect(room.sets, [('vid', 1)]);
        // Nor does one of the stream make way for one from outside: mpv reads
        // nothing again for that, and keeps what is loaded.
        room
          ..select(texts(1))
          ..forget()
          ..selectSecond(external(1));
        expect(room.sets, [('secondary-sid', 3)]);
        room
          ..selectSecond(null)
          ..select(external(1))
          ..selectSecond(texts(1))
          ..forget()
          ..select(noText)
          ..select(external(1));
        expect(room.sets, [('sid', 'no'), ('sid', 3)]);
        expect(room.commands, isEmpty);
        room
          ..play(of: both, format: 'matroska')
          ..select(texts(1))
          ..forget()
          ..select(pictures(2));
        expect(room.sets, [('vid', 2)]);
      });
    });

    test('the engine leaves the one that the viewer has picked', () {
      inRoom((room) {
        room
          ..play(of: qualities, format: 'hls')
          ..select(pictures(1))
          ..forget()
          ..it.seek(300)
          ..it.land(300)
          ..it.pass(seconds(60));
        expect(room.sets, isEmpty);
        room.leaveQuality();
        expect(room.sets, [('vid', 2), ('aid', 2)]);
      });
    });
  });

  group('for every film from now on', () {
    test('goes how subtitles look, their delay and place, and the fit', () {
      inRoom((room) {
        final it = room.it
          ..ask(
            (engine) => engine.setSubtitleStyle(
              const SubtitleStyle(fontScale: 1.5, bold: true),
            ),
          )
          ..ask((engine) => engine.setSubtitleInsets(bottomFraction: 0.25))
          ..ask(
            (engine) => engine.setDelays(
              audio: const Duration(milliseconds: -250),
              subtitles: const Duration(seconds: 2),
            ),
          )
          ..ask((engine) => engine.setVideoFit(VideoFit.crop))
          ..ask((engine) => engine.setVideoTransform(scale: 2));
        void expectAll() {
          for (final (name, value) in <(String, Object)>[
            ('sub-scale', 1.5),
            ('sub-bold', true),
            ('sub-pos', closeTo(100 * (1 - .25 / .92), 1e-9)),
            ('audio-delay', -0.25),
            ('sub-delay', 2.0),
            ('secondary-sub-delay', 2.0),
            ('panscan', 1.0),
            ('video-zoom', 1.0),
          ]) {
            expect(it.fake.properties[name], value, reason: name);
          }
        }

        expectAll();
        // Another mpv gets it as well.
        room.play();
        it
          ..tell((fake) => fake.emit(const MpvShutdown()))
          ..open(next);
        expect(it.fakes, hasLength(2));
        expectAll();
      });
    });

    test('the picture stays where it was moved, whatever changes', () {
      inRoom(platform: MpvPlatform.linux, (room) {
        double? at(String axis) =>
            room.it.fake.properties['video-pan-$axis'] as double?;
        void picture(int width, int height, [int rotate = 0]) => room.it
          ..tell(
            (fake) => fake
              ..change('video-params/dw', width)
              ..change('video-params/dh', height)
              ..change('video-params/rotate', rotate),
          )
          ..pass(seconds(0.3));
        room
          ..play()
          ..it.ask(
            (engine) => engine.setVideoTransform(panX: 0.25, panY: 0.25),
          );
        // The window has 1280 x 720. mpv counts in the size of the picture.
        picture(640, 360);
        expect((at('x'), at('y')), (0.25, 0.25));
        picture(720, 720);
        expect((at('x'), at('y')), (0.25 * 1280 / 720, 0.25));
        picture(1440, 720, 90);
        expect((at('x'), at('y')), (0.25 * 1280 / 360, 0.25));
        picture(720, 720);
        room.it.tell((_) => room.it.window.resize(720, 1440));
        expect((at('x'), at('y')), (0.25, 0.5));
        room.it.ask((engine) => engine.setVideoFit(VideoFit.crop));
        expect((at('x'), at('y')), (0.125, 0.25));
        room.it.ask((engine) => engine.setVideoTransform());
        expect((at('x'), at('y')), (0, 0));
        // Nothing is asked for in vain.
        room.forget();
        room.it.tell((_) => room.it.window.resize(1000, 1000));
        expect(room.sets, isEmpty);
      });
    });

    test('its lines stay as far off the sides, whatever changes', () {
      inRoom(platform: MpvPlatform.linux, (room) {
        Object? margin() => room.it.fake.properties['sub-margin-right'];
        void picture(int width, int height) => room.it
          ..tell(
            (fake) => fake
              ..change('video-params/dw', width)
              ..change('video-params/dh', height),
          )
          ..pass(seconds(0.3));
        room
          ..play()
          ..it.ask((engine) => engine.setSubtitleInsets(rightFraction: 0.375));
        // The window has 1280 x 720. mpv counts in the width of the picture.
        picture(1920, 1080);
        expect(margin(), 19 + 360);
        picture(960, 720);
        expect(margin(), 19 + 480);
        room.it.ask((engine) => engine.setVideoFit(VideoFit.stretch));
        expect(margin(), 19 + 360);
        room.it.ask((engine) => engine.setVideoFit(VideoFit.fit));
        expect(margin(), 19 + 480);
        room.it.tell((_) => room.it.window.resize(960, 720));
        expect(margin(), 19 + 360);
        room.it.ask((engine) => engine.setSubtitleInsets());
        expect(margin(), 19);
        room.forget();
        room.it.tell((_) => room.it.window.resize(1000, 1000));
        expect(room.sets, isEmpty);
        // Another mpv gets it as well.
        room.it
          ..ask((engine) => engine.setSubtitleInsets(rightFraction: 0.25))
          ..tell((fake) => fake.emit(const MpvShutdown()))
          ..open(next);
        expect(room.it.fakes, hasLength(2));
        expect(margin(), 19 + 240);
        expect(room.it.fake.properties['sub-margin-x'], 19);
      });
    });

    test('the picture leaves free what the app asks for', () {
      inRoom(platform: MpvPlatform.linux, (room) {
        Object? of(String name) => room.it.fake.properties[name];
        void insets({double left = 0, double right = 0}) => room.it.ask(
          (engine) => engine.osd!.setPictureInsets(
            leftFraction: left,
            rightFraction: right,
          ),
        );
        room
          ..play()
          ..it.tell(
            (fake) => fake
              ..change('video-params/dw', 1920)
              ..change('video-params/dh', 1080),
          )
          ..it.pass(seconds(0.3));
        // The window has 1280 x 720.
        insets(right: 0.25);
        expect(of('video-margin-ratio-left'), 0.0);
        expect(of('video-margin-ratio-right'), 0.25);
        expect(of('keepaspect'), true);
        // The lines are in the middle of what it has, or clear of more.
        expect((of('sub-margin-x'), of('sub-margin-right')), (19, 19 + 240));
        room.it.ask((engine) => engine.setSubtitleInsets(rightFraction: 0.1));
        expect(of('sub-margin-right'), 19 + 240);
        room.it.ask((engine) => engine.setSubtitleInsets(rightFraction: 0.375));
        expect(of('sub-margin-right'), 19 + 360);
        room.it.ask((engine) => engine.setSubtitleInsets(leftFraction: 0.5));
        expect(
          (of('sub-margin-x'), of('sub-margin-right')),
          (19 + 480, 19 + 240),
        );
        room.it.ask((engine) => engine.setSubtitleInsets());

        // How far it was moved goes by its own room.
        room.it.ask((engine) => engine.setVideoTransform(panX: 0.25));
        expect(of('video-pan-x'), 0.25);
        insets();
        expect(of('video-pan-x'), 0.25);
        room.it.ask((engine) => engine.setVideoFit(VideoFit.crop));
        insets(right: 0.5);
        expect(of('video-pan-x'), 0.25 * 640 / 1280);
        room.it.ask((engine) => engine.setVideoTransform());

        // mpv itself would stretch it over all of the window. It hears of the
        // new shape first, so that the picture shows in no other between.
        insets();
        room.it.ask((engine) => engine.setVideoFit(VideoFit.stretch));
        room.forget();
        insets(right: 0.5);
        final names = [for (final (name, _) in room.sets) name];
        expect(
          names.indexOf('video-scale-y'),
          lessThan(names.indexOf('keepaspect')),
        );
        expect(of('keepaspect'), true);
        expect(of('video-scale-x'), 1.0);
        expect(of('video-scale-y'), 720 / 360);
        room.it.tell((_) => room.it.window.resize(1280, 360));
        expect(of('video-scale-y'), 1.0);
        room.it.tell((_) => room.it.window.resize(1280, 720));

        // Another mpv gets it as well.
        room.it.tell((fake) => fake.emit(const MpvShutdown()));
        room.play();
        expect(room.it.fakes, hasLength(2));
        expect(of('video-margin-ratio-right'), 0.5);
        expect(of('sub-margin-right'), 19 + 960);

        insets();
        expect(of('video-margin-ratio-right'), 0.0);
        expect(of('keepaspect'), false);
        expect(of('video-scale-y'), 1.0);
        expect((of('sub-margin-x'), of('sub-margin-right')), (19, 19));
        room.forget();
        room.it.tell((_) => room.it.window.resize(1000, 1000));
        expect(room.sets, isEmpty);
      });
    });

    test(
      'lines go up by all of it, and what has its own place as mpv has it',
      () {
        inRoom(platform: MpvPlatform.linux, (room) {
          double up() =>
              100 - (room.it.fake.properties['sub-pos']! as num).toDouble();
          room
            ..play(
              of: [
                picture(1),
                sound(1),
                text(1),
                {...text(2), 'codec': 'ass'},
                {...text(3), 'codec': 'hdmv_pgs_subtitle'},
              ],
            )
            ..select(texts(1))
            ..it.ask(
              (engine) => engine.setSubtitleInsets(bottomFraction: 0.23),
            );
          expect(up(), closeTo(25, 1e-9));
          room.select(texts(2));
          expect(up(), closeTo(23, 1e-9));
          room.select(texts(1));
          expect(up(), closeTo(25, 1e-9));
          room.select(texts(3));
          expect(up(), closeTo(23, 1e-9));
          room
            ..select(texts(1))
            ..it.ask(
              (engine) => engine.setSubtitleStyle(
                const SubtitleStyle(bottomOffsetFraction: 0.31),
              ),
            );
          expect(up(), closeTo(100 * 0.23 / 0.69, 1e-9));
          // Nobody lifts them, so nothing is told of it.
          room.it.ask((engine) => engine.setSubtitleInsets());
          expect(up(), 0);
          room
            ..forget()
            ..select(texts(2));
          expect(room.sets.where((it) => it.$1 == 'sub-pos'), isEmpty);
        });
      },
    );

    test('one from outside has its own places too, where it has styles', () {
      inRoom(platform: MpvPlatform.linux, (room) {
        Object? of(String name) => room.it.fake.properties[name];
        double up() => 100 - (of('sub-pos')! as num).toDouble();
        room
          ..write('Plain')
          ..write('Styled', '[Script Info]\n')
          ..play(subtitles: [subtitle('Plain'), subtitle('Styled')])
          ..it.ask((engine) => engine.setSubtitleInsets(bottomFraction: 0.23))
          ..it.ask(
            (engine) => engine.osd!.setPictureInsets(rightFraction: 0.25),
          )
          ..select(external(1));
        expect(up(), closeTo(25, 1e-9));
        expect(of('sub-use-margins'), true);
        final letGo = room.holdUp('Styled');
        room.select(external(2));
        // The one before is on the screen until the other one is there.
        expect(room.shown, [external(2)]);
        expect(up(), closeTo(25, 1e-9));
        letGo();
        expect(up(), closeTo(23, 1e-9));
        expect(of('sub-use-margins'), false);
        room.select(external(1));
        expect(up(), closeTo(25, 1e-9));
        expect(of('sub-use-margins'), true);
      });
    });

    test('lines with styles of their own stay on the picture then', () {
      inRoom(platform: MpvPlatform.linux, (room) {
        Object? isFree() => room.it.fake.properties['sub-use-margins'];
        room.play(
          of: [
            picture(1),
            sound(1),
            text(1),
            {...text(2), 'codec': 'ass'},
          ],
        );
        void insets(double right) => room.it.ask(
          (engine) => engine.osd!.setPictureInsets(rightFraction: right),
        );
        Object? margin() => room.it.fake.properties['sub-margin-right'];
        room.select(texts(2));
        expect(room.shown, [texts(2)]);
        // mpv's own way, as long as the picture has the whole window.
        expect(isFree(), isNot(false));
        insets(0.25);
        expect(isFree(), false);
        // Those of a text file that shows beside it are on the picture as well,
        // and off more of the window only where the app asks for that.
        expect(margin(), 19);
        room.it.ask((engine) => engine.setSubtitleInsets(rightFraction: 0.375));
        expect(margin(), 19 + 120);
        room.it.ask((engine) => engine.setSubtitleInsets());
        room.select(texts(1));
        expect(isFree(), true);
        expect(margin(), 19 + 240);
        room.select(texts(2));
        expect(isFree(), false);
        insets(0);
        expect(isFree(), true);
      });
    });

    test('subtitles with a place of their own have the room beside what covers '
        'a side', () {
      inRoom(platform: MpvPlatform.linux, (room) {
        Object? of(String name) => room.it.fake.properties[name];
        (Object?, Object?) covered() =>
            (of('sub-room-left'), of('sub-room-right'));
        void beside({double left = 0, double right = 0}) => room.it.ask(
          (engine) => engine.setSubtitleInsets(
            leftFraction: left,
            rightFraction: right,
          ),
        );
        room.play();
        beside(right: 0.375);
        expect(covered(), (0.0, 0.375));
        beside(left: 0.25);
        expect(covered(), (0.25, 0.0));
        // The larger of the two counts: the panel stands over the party's room.
        room.it.ask(
          (engine) => engine.osd!.setPictureInsets(rightFraction: 0.25),
        );
        expect(covered(), (0.25, 0.25));
        beside(right: 0.375);
        expect(covered(), (0.0, 0.375));
        beside(right: 0.95);
        expect(covered(), (0.0, 0.9), reason: 'mpv would refuse it');
        beside();
        expect(covered(), (0.0, 0.25));
        room.it.ask((engine) => engine.osd!.setPictureInsets());
        expect(covered(), (0.0, 0.0));
      });
    });

    test("they do so with another's mpv, which has one margin for both", () {
      inRoom(
        platform: MpvPlatform.linux,
        refused: {
          ...goesOverAtOnce,
          'sub-margin-right': MpvError.optionNotFound,
          'sub-room-right': MpvError.optionNotFound,
        },
        (room) {
          Object? margin() => room.it.fake.properties['sub-margin-x'];
          // Before anybody can know which mpv it is, and after that.
          room
            ..it.ask((engine) => engine.setSubtitleInsets(rightFraction: 0.375))
            ..play()
            ..it.tell(
              (fake) => fake
                ..change('video-params/dw', 1920)
                ..change('video-params/dh', 1080),
            )
            ..it.pass(seconds(0.3));
          expect(margin(), 19 + 360);
          room.it.ask((engine) => engine.setSubtitleInsets(leftFraction: 0.25));
          expect(margin(), 19 + 240);
          room.it.ask((engine) => engine.setSubtitleInsets());
          expect(margin(), 19);
          // With one for both the lines would be in the middle of the window.
          Object? isFree() => room.it.fake.properties['sub-use-margins'];
          void insets(double right) => room.it.ask(
            (engine) => engine.osd!.setPictureInsets(rightFraction: right),
          );
          insets(0.25);
          expect((isFree(), margin()), (false, 19));
          insets(0);
          expect((isFree(), margin()), (true, 19));
          // The next one is no other, and nobody has to find that out anew.
          room.it
            ..tell((fake) => fake.emit(const MpvShutdown()))
            ..ask((engine) => engine.setSubtitleInsets(rightFraction: 0.25))
            ..open(next);
          expect(room.it.fakes, hasLength(2));
          expect(margin(), 19 + 240);
          expect(room.it.fake.properties, isNot(contains('sub-margin-right')));
          expect(room.it.fake.properties, isNot(contains('sub-room-right')));
        },
      );
    });
  });

  group('a step', () {
    test('goes to the next picture, or the one before', () {
      inRoom((room) {
        room
          ..play()
          ..forget()
          ..it.ask((engine) => engine.frameStep())
          ..it.ask((engine) => engine.frameStep(backward: true));
        expect(room.commands, ['frame-step', 'frame-back-step']);
      });
    });

    test('stands still for the app, though mpv plays for one picture', () {
      inRoom((room) {
        room
          ..play()
          ..it.ask((engine) => engine.pause())
          ..forget()
          ..it.ask((engine) => engine.frameStep());
        void plays(bool isPlaying) => room.it.tell(
          (fake) => fake
            ..change('pause', !isPlaying)
            ..change('core-idle', !isPlaying),
        );
        plays(true);
        room.it.pass(seconds(0.3));
        plays(false);
        room.it.pass(seconds(0.3));
        expect(
          room.it.snapshots.map((it) => (it.paused, it.clock.playing)).toSet(),
          anyOf(isEmpty, {(true, false)}),
        );
        // Play right behind a step is no step.
        room.it
          ..ask((engine) => engine.frameStep())
          ..ask((engine) => engine.play());
        expect(room.it.current.paused, isFalse);
        // Nor is what somebody else has mpv do later.
        room.it
          ..ask((engine) => engine.pause())
          ..ask((engine) => engine.frameStep())
          ..pass(seconds(1.1))
          ..tell((fake) => fake.change('pause', false));
        expect(room.it.current.paused, isFalse);
      });
    });

    test('goes nowhere where there is no picture yet, or none any more', () {
      inRoom((room) {
        void step() => room.it.ask((engine) => engine.frameStep());
        step();
        room.open();
        step();
        room.load();
        step();
        room.it.show(599);
        room.it.playOut();
        step();
        expect(room.it.fake.commandNames, ['loadfile']);
      });
    });
  });

  test('the numbers come from mpv, and the pictures are counted', () {
    inRoom((room) {
      PlaybackStats read() {
        late PlaybackStats stats;
        room.it.ask(
          (engine) => engine.stats().then((answer) => stats = answer),
        );
        return stats;
      }

      void draw(List<int> times) => room.it.fake.properties['vo-passes'] = {
        'fresh': [
          {'desc': 'main', 'samples': times},
        ],
      };

      expect(read().renderedFrames, isNull);
      room.play();
      room.it.fake.properties.addAll({
        'video-bitrate': 5000000.0,
        'frame-drop-count': 3,
        'hwdec-current': 'd3d11va',
      });
      draw([1, 2]);
      final stats = read();
      expect(stats.videoBitrate, 5000000);
      expect(stats.droppedFrames, 3);
      expect(stats.hardwareVideo, isTrue);
      expect(stats.route, 'mpv');
      expect(stats.renderedFrames, 2);
      draw([1, 2, 3, 4]);
      // The screen has no time for every second one.
      room.it.fake.properties.addAll({
        'frame-drop-count': 5,
        'estimated-vf-fps': 60.0,
        'display-fps': 30.0,
      });
      expect(read().renderedFrames, 4);
      expect(read().droppedFrames, 3);
      room.it
        ..tell(
          (fake) => fake.change('demuxer-cache-state', {
            ...cacheOf(700),
            'raw-input-rate': 3000000,
          }),
        )
        ..pass(seconds(8));
      expect(read().extra['networkBytesPerSecond'], '3000000');
      // What is drawn over a picture that stands is none.
      room.it.ask((engine) => engine.pause());
      draw([1, 2, 3, 4, 5]);
      expect(read().renderedFrames, 4);
    });
  });

  group('whatever comes,', () {
    for (var number = 1; number <= 40; number++) {
      test('storm $number leaves nothing behind', () {
        inRoom((room) => _storm(room, Random(number)));
      });
    }
  });
}

/// The app picks and adds anything at any time, hosts and mpv are slow, and the
/// film is opened again, or another one is. What was picked last has to play, and
/// every question be answered.
void _storm(_Room room, Random random) {
  final it = room.it;
  final holds = <void Function()>[];
  final mpvHolds = <void Function()>[];
  final answers = <bool? Function()>[];
  const labels = ['One', 'Two', 'Three', 'Four'];
  for (final label in labels) {
    if (random.nextInt(4) > 0) {
      room.write(label, random.nextInt(4) == 0 ? '? $label' : null);
    }
  }
  if (random.nextBool()) room.mpv.undecodable.add(2);
  final source = [subtitle('One'), subtitle('Two', language: 'kn')];
  final wishes = [
    const TrackPreferences(),
    const TrackPreferences(subtitles: SubtitleSelection.forcedOnly),
    const TrackPreferences(subtitleLanguages: ['kn'], audioLanguages: ['hi']),
  ];
  TrackRef anyText() => switch (random.nextInt(7)) {
    0 => noText,
    1 => const TrackRef.auto(TrackType.text),
    < 4 => texts(1 + random.nextInt(2)),
    _ => external(1 + random.nextInt(4)),
  };
  var isLoaded = false;
  void open() {
    room.open(
      address: random.nextBool() ? film : next,
      subtitles: source,
      preferences: wishes[random.nextInt(3)],
    );
    isLoaded = false;
  }

  void load() {
    // By then mpv is through with what it was told for the last file.
    for (final letGo in mpvHolds) {
      letGo();
    }
    mpvHolds.clear();
    it.clock.settle();
    room.load(sid: random.nextBool() ? 1 : null);
    isLoaded = true;
  }

  open();
  for (var i = 0; i < 60; i++) {
    switch (random.nextInt(16)) {
      case 0:
        open();
      case 1:
        it.ask((engine) => engine.playback.reopen(seconds(5)));
        isLoaded = false;
      case 2 || 3 || 4 || 5 when !isLoaded:
        load();
        if (random.nextBool()) it.show(5);
      case 2 || 3:
        room.select(anyText());
      case 4:
        room.selectSecond(random.nextInt(4) == 0 ? null : anyText());
      case 5:
        room.select(
          random.nextInt(4) == 0 ? noSound : sounds(random.nextInt(3)),
        );
      case 6 || 7:
        answers.add(room.add(subtitle(labels[random.nextInt(4)])));
      case 8:
        const charsets = [null, 'cp1251', 'koi8-r'];
        final charset = charsets[random.nextInt(3)];
        it.ask((engine) => engine.setSubtitleEncoding(charset));
      case 9 || 10:
        final label = labels[random.nextInt(4)];
        if (!room.disk.gates.containsKey('/subs/$label.srt')) {
          holds.add(room.holdUp(label));
        }
      case 11:
        const slow = ['sub-add', 'aid', 'sid', 'track-list', 'sub-remove'];
        mpvHolds.add(it.fake.hold(slow[random.nextInt(slow.length)]));
      case 12 when mpvHolds.isNotEmpty:
        mpvHolds.removeAt(random.nextInt(mpvHolds.length))();
        it.clock.settle();
      case 13 || 14 when holds.isNotEmpty:
        holds.removeAt(random.nextInt(holds.length))();
      default:
        it.pass(Duration(milliseconds: 50 * random.nextInt(8)));
    }
  }
  for (final letGo in [...holds, ...mpvHolds]) {
    letGo();
  }
  mpvHolds.clear();
  it.clock.settle();
  if (!isLoaded) load();
  it.show(5);
  expect(it.state, PlaybackState.ready);
  expect([for (final answer in answers) answer()], everyElement(isNotNull));

  // The app sees what mpv plays.
  it.pass(seconds(1));
  final playing = room.mpv.playing('sub');
  expect(room.shown, hasLength(playing == null ? 0 : 1));
  expect(room.mpv.playing('audio'), room.heard.isEmpty ? isNull : isNotNull);
  final refs = [for (final track in room.tracks) track.ref];
  expect(refs.toSet(), hasLength(refs.length));

  // And what is picked now plays.
  room
    ..write('Last')
    ..select(texts(2));
  expect(room.mpv.playing('sub'), 2);
  expect(room.add(subtitle('Last'))(), isTrue);
  expect(room.tracks.last.label, 'Last');
  expect(room.shown, [room.tracks.last.ref]);
  expect(room.mpv.given.last.text, 'Text of Last');
}
