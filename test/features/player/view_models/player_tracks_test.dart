// What the tracks of a film are called in the panel.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/presentation/view_models/player_tracks.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

TrackInfo _track({
  TrackType type = TrackType.audio,
  String label = '',
  String? language,
  String? codec,
  int? channels,
  int? bitrate,
  Set<TrackFlag> flags = const {},
}) => TrackInfo(
  ref: TrackRef(type, '1'),
  label: label,
  language: language,
  codec: codec,
  channels: channels,
  bitrate: bitrate,
  flags: flags,
);

void main() {
  test('a track is called by its name, else its language, else its place', () {
    for (final (track, title) in [
      (_track(label: 'English (Commentary)', language: 'en'), null),
      (_track(label: 'Track 2', language: 'hi'), 'Hindi'),
      (_track(language: 'ta'), 'Tamil'),
      (_track(label: 'Audio Track #4'), null),
      (_track(language: 'und'), 'Track 1'),
      (_track(language: 'xx'), 'XX'),
      (_track(language: 'Brazilian Portuguese'), 'Brazilian Portuguese'),
      // mpv's name of a track that has none is the code of its language.
      (_track(label: 'eng', language: 'eng'), 'English'),
      (_track(label: 'hi'), 'Hindi'),
    ]) {
      expect(trackTitles([track], _l10n), [title ?? track.label]);
    }
  });

  test('a name that tracks of different languages share says nothing to choose '
      'by: the language is the title, and the name goes under it', () {
    final tracks = [
      _track(label: 'Commentary', language: 'eng', codec: 'aac', channels: 2),
      _track(label: 'Film', language: 'eng', codec: 'aac', channels: 2),
      _track(label: 'film ', language: 'jpn', codec: 'aac', channels: 2),
      _track(label: 'Film', codec: 'aac', channels: 2),
    ];
    final titles = trackTitles(tracks, _l10n);
    expect(titles, ['Commentary', 'English', 'Japanese', 'Film']);
    expect(
      [
        for (final (i, track) in tracks.indexed)
          trackLine(track, _l10n, title: titles[i]),
      ],
      [
        'English · AAC · Stereo',
        'Film · AAC · Stereo',
        'film · AAC · Stereo',
        'AAC · Stereo',
      ],
    );
    // Of one language the name still tells them apart, or nothing does.
    expect(
      trackTitles([
        _track(label: 'Dolby Digital 5.1', language: 'eng'),
        _track(label: 'Dolby Digital 5.1', language: 'en-US'),
        _track(label: 'Dolby Digital 5.1'),
      ], _l10n),
      List.filled(3, 'Dolby Digital 5.1'),
    );
  });

  test('the address of a site is no name to choose by: the language is the '
      'title, and the address goes under it', () {
    for (final (label, language, title, line) in [
      ('Some-Site.example', 'eng', 'English', 'Some-Site.example · SRT'),
      ('www.site.example', 'eng', 'English', 'www.site.example · SRT'),
      ('https://site.example/', 'hi', 'Hindi', 'https://site.example/ · SRT'),
      (
        '[SDH] Some-Site.example',
        'eng',
        'English',
        '[SDH] Some-Site.example · SRT',
      ),
      // Nothing better is known.
      ('Some-Site.example', 'und', 'Some-Site.example', 'SRT'),
      // And these are names.
      ('Mr. Example', 'eng', 'Mr. Example', 'English · SRT'),
      ('Dolby 5.1', 'eng', 'Dolby 5.1', 'English · SRT'),
      ('Vol.2', 'eng', 'Vol.2', 'English · SRT'),
      ('The.Show.1.srt', 'eng', 'The.Show.1.srt', 'English · SRT'),
      ('Film.mkv', 'eng', 'Film.mkv', 'English · SRT'),
      ('Signs...', 'eng', 'Signs...', 'English · SRT'),
      ('[SDH]', 'eng', '[SDH]', 'English · SRT'),
    ]) {
      final track = _track(
        type: TrackType.text,
        label: label,
        language: language,
        codec: 'subrip',
      );
      expect(trackTitles([track], _l10n), [title], reason: label);
      expect(trackLine(track, _l10n, title: title), line, reason: label);
    }
    // Android has counted these.
    expect(
      trackTitles([
        _track(label: 'site.example', language: 'eng'),
        _track(label: 'site.example 2', language: 'en'),
      ], _l10n),
      ['English', 'English'],
    );
  });

  test('the line says the language, unless the title does', () {
    for (final (track, line) in [
      (_track(label: 'Signs & Songs', language: 'eng'), 'English'),
      (_track(label: 'Castellano', language: 'xx'), 'XX'),
      (
        _track(
          type: TrackType.text,
          label: 'Signs',
          language: 'en',
          codec: 'ass',
          flags: {TrackFlag.forced},
        ),
        'English · Forced · ASS',
      ),
      (_track(label: 'English 5.1', language: 'eng'), null),
      (_track(label: 'Portuguese (Brazil)', language: 'pt-BR'), null),
      (_track(label: 'Español', language: 'spa'), null),
      (_track(label: 'eng', language: 'eng'), null),
      (_track(label: 'Track 2', language: 'hi'), null),
      (_track(language: 'ta'), null),
      (_track(language: 'Brazilian Portuguese'), null),
      (_track(label: 'Film', language: 'und'), null),
      (_track(label: 'Film'), null),
    ]) {
      final [title] = trackTitles([track], _l10n);
      expect(
        trackLine(track, _l10n, title: title),
        line,
        reason: '${track.label}, ${track.language}',
      );
    }
  });

  test('names that Android has counted are the same name still', () {
    final tracks = [
      _track(label: 'Film', language: 'eng'),
      _track(label: 'Film 2', language: 'jpn'),
      // Their own numbers: nobody has this name without one.
      _track(label: 'Disc 2', language: 'jpn'),
      _track(label: 'Disc 3', language: 'eng'),
      // And these are of one language.
      _track(label: 'Cinema', language: 'eng'),
      _track(label: 'Cinema 2', language: 'eng'),
    ];
    final titles = trackTitles(tracks, _l10n);
    expect(titles, [
      'English',
      'Japanese',
      'Disc 2',
      'Disc 3',
      'Cinema',
      'Cinema 2',
    ]);
    expect(trackLine(tracks[1], _l10n, title: titles[1]), 'Film 2');
  });

  test('a row is known by its title, and by its number among those with the '
      'same one', () {
    expect(trackRows(['English', 'Hindi', 'English', 'English']), [
      'track.English',
      'track.Hindi',
      'track.English.2',
      'track.English.3',
    ]);
  });

  test(
    'under it its kind, codec, channels and bitrate, as far as they are known',
    () {
      for (final (track, line) in [
        (
          _track(codec: 'eac3', channels: 6, bitrate: 640000),
          'EAC3 · 5.1 · 640 kbps',
        ),
        (_track(channels: 2), 'Stereo'),
        (_track(channels: 4), '4 ch'),
        (_track(codec: ' ', channels: 0, bitrate: 0), null),
        (
          _track(
            type: TrackType.text,
            codec: 'subrip',
            flags: {TrackFlag.forced},
          ),
          'Forced · SRT',
        ),
        // Many a file marks each of its sounds so, and it says nothing of them.
        (_track(codec: 'aac', flags: {TrackFlag.forced}), 'AAC'),
        (_track(codec: 'HDMV_PGS_SUBTITLE'), 'PGS'),
        (
          _track(flags: {TrackFlag.commentary, TrackFlag.hearingImpaired}),
          'SDH · Commentary',
        ),
        (
          _track(
            label: "Director's commentary",
            codec: 'ac3',
            flags: {TrackFlag.commentary},
          ),
          'AC3',
        ),
        (_track(label: 'English', flags: {TrackFlag.commentary}), 'Commentary'),
        (_track(flags: {TrackFlag.external}), null),
      ]) {
        final [title] = trackTitles([track], _l10n);
        expect(trackLine(track, _l10n, title: title), line);
      }
    },
  );
}
