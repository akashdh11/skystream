// What the Subtitles tab and its pages show, as values.
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/features/player/presentation/view_models/player_subtitles.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();
const _ms = Duration(milliseconds: 1);

TrackInfo _track(String id, String label, {Set<TrackFlag> flags = const {}}) =>
    TrackInfo(ref: TrackRef(TrackType.text, id), label: label, flags: flags);

final _two = [_track('a', 'English'), _track('b', 'Hindi')];

/// Files with these addresses and names.
List<SideCarTrack> _files(List<(String, String?)> named) {
  final files = SideCarSubtitles(fetch: (_, _) => SynchronousFuture(null));
  addTearDown(files.dispose);
  return files.replaceSourceTracks([
    for (final (url, label) in named)
      (url: Uri.parse(url), label: label, language: null, headersFor: null),
  ]);
}

PanelContent<SubtitleAsk> _content(
  SubtitleFacts facts, {
  bool television = false,
}) => subtitlesContent(facts, television: television, l10n: _l10n);

List<String> _ids(PanelContent<SubtitleAsk> content) => [
  for (final row in content.rows) row.id,
];

/// The row [id], one with a title and a line.
PanelOption<SubtitleAsk> _option(
  PanelContent<SubtitleAsk> content,
  String id,
) => content.rows.whereType<PanelOption<SubtitleAsk>>().singleWhere(
  (row) => row.id == id,
);

/// The id of the one row with a tick.
String _ticked(PanelContent<SubtitleAsk> content) =>
    content.rows.where((row) => row.isChosen).single.id;

void main() {
  test("Off, the film's own, the files, then what can be done", () {
    final files = _files([('https://a.test/x.srt', 'Tamil')]);
    final content = _content(
      SubtitleFacts(
        tracks: [
          const TrackInfo(ref: TrackRef.off(TrackType.text), label: 'Disable'),
          ..._two,
        ],
        files: [(files.single, SideCarStatus.idle)],
        delay: Duration.zero,
        style: '28 · White',
        hasSecond: true,
      ),
    );
    expect(_ids(content), [
      'off',
      'track.English',
      'track.Hindi',
      fileRow(files.single),
      'load',
      'search',
      'second',
      'delay',
      'style',
    ]);
    expect(content.sections.last.caption, 'Options');
    expect(_option(content, 'style').title, 'Subtitle style');
  });

  test("the tick is the file's while one is on, else the engine's, else at "
      'Off', () {
    final file = _files([('https://a.test/x.srt', 'Tamil')]).single;
    String ticked({String? active, SideCarTrack? on}) => _ticked(
      _content(
        SubtitleFacts(
          tracks: _two,
          active: active,
          files: [(file, SideCarStatus.ready)],
          activeFile: on,
        ),
      ),
    );
    expect(ticked(), 'off');
    expect(ticked(active: 'b'), 'track.Hindi');
    expect(ticked(on: file), fileRow(file));
    expect(ticked(active: 'b', on: file), fileRow(file));
  });

  test('a file says how far it is, and one that failed can be pressed '
      'again', () {
    final file = _files([('https://a.test/x.srt', 'Tamil')]).single;
    for (final (status, line) in [
      (SideCarStatus.idle, null),
      (SideCarStatus.loading, 'Loading…'),
      (SideCarStatus.ready, null),
      (SideCarStatus.failed, "Couldn't load · Try again"),
    ]) {
      final row =
          _content(SubtitleFacts(tracks: const [], files: [(file, status)]))
                  .rows
                  .singleWhere((row) => row.id == fileRow(file))
              as PanelOption<SubtitleAsk>;
      expect(row.line, line, reason: status.name);
      expect(row.failed, status == SideCarStatus.failed);
      expect(row.does, PickSubtitleFile(file));
    }
  });

  test('a file is called by its name, its language, its address or its '
      'place', () {
    final files = _files([
      ('https://a.test/1', ' English '),
      ('https://a.test/dir/My%20film.srt', null),
      ('https://a.test', ''),
      ('https://a.test/caf%C3%A9.srt', null),
      ('https://a.test/100%25.srt', null),
      ('https://a.test/caf%E9.srt', null),
    ]);
    expect(
      [for (final (i, file) in files.indexed) fileTitle(file, i, _l10n)],
      [
        'English',
        'My film.srt',
        'Track 3',
        'café.srt',
        '100%.srt',
        'caf%E9.srt',
      ],
    );
  });

  test('being read, unread and empty', () {
    PanelBlank? blankOf(SubtitleFacts facts) =>
        _content(facts).sections
            .map((section) => section.blank)
            .nonNulls
            .firstOrNull;
    bool canRetry(SubtitleFacts facts) =>
        _ids(_content(facts)).contains('retry');

    const reading = SubtitleFacts(tracks: null);
    expect(blankOf(reading), const PanelBlank.reading());
    expect(canRetry(reading), isFalse);

    const failed = SubtitleFacts(tracks: null, failed: true);
    expect(blankOf(failed)!.failed, isTrue);
    expect(canRetry(failed), isTrue);

    const none = SubtitleFacts(tracks: []);
    expect(blankOf(none)!.text, _l10n.noSubtitlesFound);
    expect(canRetry(none), isTrue);

    final some = SubtitleFacts(tracks: _two);
    expect(blankOf(some), isNull);
    expect(canRetry(some), isFalse);

    final file = _files([('https://a.test/x.srt', 'Tamil')]).single;
    final onlyFile = SubtitleFacts(
      tracks: const [],
      files: [(file, SideCarStatus.idle)],
    );
    expect(blankOf(onlyFile), isNull);
    for (final facts in [reading, failed, none]) {
      expect(_ids(_content(facts)), containsAll(['off', 'load', 'search']));
    }
  });

  test('says on its row that there is nothing to choose a file with', () {
    PanelOption<SubtitleAsk> load({required bool noPicker}) => _option(
      _content(SubtitleFacts(tracks: const [], noPicker: noPicker)),
      'load',
    );
    expect(load(noPicker: false).line, isNull);
    expect(load(noPicker: true).line, _l10n.playerPanelSubtitleNoPicker);
    expect(load(noPicker: true).does, SubtitleStep.loadFile);
  });

  test('a second one needs an engine that shows two, and a track for it', () {
    bool offers(SubtitleFacts facts) =>
        _ids(_content(facts)).contains('second');
    expect(offers(SubtitleFacts(tracks: _two)), isFalse);
    expect(offers(SubtitleFacts(tracks: _two, hasSecond: true)), isTrue);
    expect(
      offers(SubtitleFacts(tracks: [_two.first], hasSecond: true)),
      isFalse,
    );
    final row = _option(
      _content(SubtitleFacts(tracks: _two, hasSecond: true, second: _two.last)),
      'second',
    );
    expect(row.line, 'Hindi');
  });

  test("the second one's page leaves out the one that is on", () {
    final content = secondSubtitleContent(
      SubtitleFacts(tracks: _two, active: 'a', second: _two.last),
      _l10n,
    );
    expect(_ids(content), ['none', 'track.Hindi']);
    expect(_ticked(content), 'track.Hindi');
    expect(
      _ticked(secondSubtitleContent(SubtitleFacts(tracks: _two), _l10n)),
      'none',
    );
  });

  test('a TV opens a page with OK on the delay, which can take it back', () {
    PanelRow<SubtitleAsk> delay({required bool television}) => _content(
      SubtitleFacts(tracks: _two, delay: _ms * 200),
      television: television,
    ).rows.singleWhere((row) => row.id == 'delay');
    expect(delay(television: false).does, isNull);
    expect(delay(television: true).does, SubtitleStep.delay);
    Object? reset(Duration delay) =>
        subtitleDelayContent(delay, _l10n).rows.last.does;
    expect(reset(_ms * 200), SubtitleStep.resetDelay);
    expect(reset(Duration.zero), isNull);
  });

  test('a delay is there where it moves the one that is on', () {
    const none = EngineCapabilities(name: 'none');
    const files = EngineCapabilities(name: 'files', subtitleDelay: true);
    const all = EngineCapabilities(
      name: 'all',
      subtitleDelay: true,
      embeddedSubtitleDelay: true,
    );
    final tracks = [
      _track('in', 'English'),
      _track('out', 'Hindi', flags: {TrackFlag.external}),
    ];
    for (final (can, active, fileIsOn, moves) in [
      (none, null, false, false),
      (none, 'in', true, false),
      (files, null, false, true),
      (files, 'in', false, false),
      (files, 'in', true, true),
      (files, 'out', false, true),
      (all, 'in', false, true),
    ]) {
      expect(
        movesSubtitles(can, tracks: tracks, active: active, fileIsOn: fileIsOn),
        moves,
        reason: '${can.name}, $active, file: $fileIsOn',
      );
    }
  });
}
