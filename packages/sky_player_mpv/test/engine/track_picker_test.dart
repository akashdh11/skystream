import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_tracks.dart';
import 'package:sky_player_mpv/src/engine/track_picker.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'track_lists.dart';

void main() {
  const isDefault = TrackFlag.isDefault, forced = TrackFlag.forced;
  const commentary = TrackFlag.commentary, external = TrackFlag.external;

  TrackInfo sound(
    String id, {
    String? language,
    String label = '',
    Set<TrackFlag> flags = const {},
    bool selected = false,
  }) => TrackInfo(
    ref: TrackRef(TrackType.audio, id),
    label: label,
    language: language,
    flags: flags,
    selected: selected,
  );
  TrackInfo subtitle(
    String id, {
    String? language,
    String label = '',
    Set<TrackFlag> flags = const {},
    bool selected = false,
  }) => TrackInfo(
    ref: TrackRef(TrackType.text, id),
    label: label,
    language: language,
    flags: flags,
    selected: selected,
  );
  const picture = TrackInfo(
    ref: TrackRef(TrackType.video, 'v:1'),
    label: '1080p',
    language: 'en',
    flags: {isDefault},
    selected: true,
  );

  group('sound', () {
    String? pick(
      List<TrackInfo> tracks, {
      List<String> languages = const [],
      bool avoidCommentary = true,
    }) => pickAudio(
      [picture, ...tracks],
      TrackPreferences(
        audioLanguages: languages,
        avoidCommentary: avoidCommentary,
      ),
    )?.ref.id;

    test('is in the best language there is', () {
      final tracks = [
        sound('a:1', language: 'eng', flags: {isDefault}, selected: true),
        sound('a:2', language: 'hin'),
        sound('a:3', language: 'ta-IN'),
      ];
      expect(pick(tracks, languages: ['ta', 'hi']), 'a:3');
      expect(pick(tracks, languages: ['ja', 'hi', 'ta']), 'a:2');
      expect(pick(tracks, languages: ['ja']), 'a:1');
      expect(pick(tracks), 'a:1');
    });

    test('the exact tag goes before another of its language', () {
      final tracks = [
        sound('a:1', language: 'pt-PT', flags: {isDefault}, selected: true),
        sound('a:2', language: 'pt-BR'),
        sound('a:3', language: 'por'),
      ];
      expect(pick(tracks, languages: ['pt-BR']), 'a:2');
      expect(pick(tracks, languages: ['pt']), 'a:3');
      expect(pick(tracks, languages: ['pt-AO']), 'a:1');
    });

    test('commentary is passed over', () {
      final tracks = [
        sound('a:1', language: 'eng', flags: {commentary, isDefault}),
        sound('a:2', language: 'jpn'),
        sound('a:3', language: 'eng', flags: {commentary}, selected: true),
      ];
      expect(pick(tracks), 'a:2');
      expect(pick(tracks, languages: ['en']), 'a:2');
      expect(pick(tracks, languages: ['en'], avoidCommentary: false), 'a:3');
      // Unless there is nothing else.
      expect(pick([tracks.first]), 'a:1');
    });

    test('of equal ones the one that plays stays', () {
      final tracks = [
        sound('a:1', language: 'eng', flags: {isDefault}),
        sound('a:2', language: 'eng', selected: true),
        sound('a:3', language: 'hin', flags: {isDefault}),
        sound('a:4', language: 'hin'),
      ];
      expect(pick(tracks, languages: ['en']), 'a:2');
      expect(pick(tracks, languages: ['hi']), 'a:3');
    });

    test('without a wish the one that plays stays, else it is the default', () {
      final eng = sound('a:1', language: 'eng');
      final jpn = sound('a:2', language: 'jpn', selected: true);
      final hin = sound('a:3', language: 'hin', flags: {isDefault});
      // mpv plays another than the default where it can't decode that one.
      expect(pick([eng, jpn, hin]), 'a:2');
      expect(pick([eng, jpn, hin], languages: ['ta']), 'a:2');
      expect(pick([eng, hin]), 'a:3');
      expect(pick([eng, sound('a:4')]), 'a:1');
      expect(pick([]), isNull);
    });

    test('a language that only its name tells counts', () {
      final tracks = [
        sound('a:1', label: 'English 5.1', flags: {isDefault}, selected: true),
        sound('a:2', label: 'Hindi DD 5.1'),
        sound('a:3', label: 'Hindi', language: 'ta'),
      ];
      expect(pick(tracks, languages: ['hi']), 'a:2');
      expect(pick(tracks, languages: ['ta']), 'a:3');
    });
  });

  group('subtitles', () {
    String? pick(
      List<TrackInfo> tracks, {
      SubtitleSelection mode = SubtitleSelection.auto,
      List<String> languages = const [],
      bool avoidCommentary = true,
      TrackInfo? sound,
    }) => pickSubtitle(
      [picture, ...tracks],
      TrackPreferences(
        subtitles: mode,
        subtitleLanguages: languages,
        avoidCommentary: avoidCommentary,
      ),
      sound: sound,
    )?.ref.id;

    test('a full subtitle goes before a forced one', () {
      final tracks = [
        subtitle('s:1', language: 'eng', flags: {forced, isDefault}),
        subtitle('s:2', language: 'eng'),
        subtitle('s:3', language: 'ger'),
      ];
      expect(pick(tracks, languages: ['en']), 's:2');
      expect(pick(tracks.take(1).toList(), languages: ['en']), 's:1');
      expect(
        pick(
          [
            subtitle('s:1', language: 'ger'),
            subtitle('s:2', language: 'eng', flags: {forced}),
          ],
          languages: ['en'],
        ),
        's:2',
      );
      // Someone who reads both gets a full one.
      expect(pick([tracks[0], tracks[2]], languages: ['en', 'de']), 's:3');
    });

    test('are in the best language there is, the exact tag first', () {
      final tracks = [
        subtitle('s:1', language: 'spa'),
        subtitle('s:2', language: 'por'),
        subtitle('s:3', language: 'pt-BR'),
        subtitle('x:1', language: 'pt-BR', flags: {external}),
        subtitle('x:2', language: 'sv', flags: {external}),
      ];
      expect(pick(tracks, languages: ['pt-BR', 'es']), 's:3');
      expect(pick(tracks, languages: ['pt']), 's:2');
      expect(pick(tracks, languages: ['fr', 'es']), 's:1');
      expect(pick(tracks, languages: ['sv']), 'x:2');
    });

    test('in none of the languages, only the default shows', () {
      final tracks = [
        subtitle('s:1', language: 'ger', selected: true),
        subtitle('s:2', language: 'fre', flags: {isDefault}),
      ];
      expect(pick(tracks, languages: ['en']), 's:2');
      expect(pick(tracks), 's:2');
      expect(pick([tracks.first], languages: ['en']), isNull);
      expect(pick([], languages: ['en']), isNull);
    });

    test('forced only follows the language of the sound', () {
      final tracks = [
        subtitle('s:1', language: 'eng', flags: {forced, isDefault}),
        subtitle('s:2', language: 'hin'),
        subtitle('s:3', language: 'hin', flags: {forced}),
        subtitle('s:4', language: 'pt-PT', flags: {forced}),
        subtitle('s:5', language: 'pt-BR', flags: {forced}),
      ];
      String? forcedFor(TrackInfo? sound) => pick(
        tracks,
        mode: SubtitleSelection.forcedOnly,
        languages: ['en'],
        sound: sound,
      );

      expect(forcedFor(sound('a:1', language: 'hi')), 's:3');
      expect(forcedFor(sound('a:1', language: 'pt-BR')), 's:5');
      expect(forcedFor(sound('a:1', language: 'ja')), isNull);
      expect(forcedFor(sound('a:1', language: 'und')), isNull);
      expect(forcedFor(null), isNull);
    });

    test('a subtitle for the commentary is passed over', () {
      final tracks = [
        subtitle('s:1', language: 'eng', flags: {commentary, isDefault}),
        subtitle('s:2', language: 'eng'),
      ];
      expect(pick(tracks, languages: ['en']), 's:2');
      expect(pick(tracks), isNull);
      expect(pick(tracks, languages: ['en'], avoidCommentary: false), 's:1');
    });

    test('off is none', () {
      final tracks = [
        subtitle('s:1', language: 'eng', flags: {isDefault, forced}),
      ];
      expect(
        pick(
          tracks,
          mode: SubtitleSelection.off,
          languages: ['en'],
          sound: sound('a:1', language: 'eng'),
        ),
        isNull,
      );
    });
  });

  test("a film's own tracks are told apart", () {
    final tracks = MpvTracks.read(film()).infos;
    const wishes = TrackPreferences(
      audioLanguages: ['ja'],
      subtitleLanguages: ['en-US'],
    );
    final sound = pickAudio(tracks, wishes);
    expect(sound?.ref.id, 'a:3');
    expect(pickSubtitle(tracks, wishes, sound: sound)?.ref.id, 's:1');
  });
}
