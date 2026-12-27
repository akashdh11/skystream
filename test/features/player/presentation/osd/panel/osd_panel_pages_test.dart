// The pages of the Subtitles tab on mpv's screen: the search with its line to type
// into, and the style. What is asked of the sources and when, where the focus is,
// and what a pick does.
//
// The app's own search runs here, over sources of the test.
import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo, TrackRef, TrackType;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/subtitle_search_target.dart';
import 'package:skystream/features/player/domain/subtitle_source_fault.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';

import 'osd_panel_stage.dart';

const _episode = SubtitleSearchTarget(
  title: 'The Show',
  imdbId: 'tt0903747',
  tmdbId: 1396,
  season: 2,
  episode: 5,
  isFilm: false,
);
const _next = SubtitleSearchTarget(
  title: 'The Show',
  imdbId: 'tt0903747',
  tmdbId: 1396,
  season: 2,
  episode: 6,
);
const _file = SubtitleSearchTarget(title: 'Home.Video.2019.mkv');

const _field = 'panel.field';
const _go = 'panel.go';
String _chip(String name) => 'panel.chip.$name';
String _result(String id, {String source = 'One'}) => 'panel.row.$source.$id';

OnlineSubtitle _found(String id, {String source = 'One'}) => OnlineSubtitle(
  id: id,
  name: 'The.Show.$id.srt',
  language: 'en',
  source: source,
  downloadUrl: 'https://a.test/$id',
);

typedef _Asked = ({
  String query,
  String? imdbId,
  int? season,
  int? episode,
  bool? isFilm,
  String? language,
});

/// A source that notes what it is asked, and answers by [answers].
class _Source extends SubtitleProvider {
  _Source(this.name, [FutureOr<List<OnlineSubtitle>> Function(int)? answers])
    : _answers = answers ?? ((n) => [_found('$n')]);

  @override
  final String name;
  final FutureOr<List<OnlineSubtitle>> Function(int count) _answers;
  final List<_Asked> asked = [];

  @override
  String get idPrefix => name;

  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    asked.add((
      query: query,
      imdbId: imdbId,
      season: season,
      episode: episode,
      isFilm: isFilm,
      language: language,
    ));
    return _answers(asked.length);
  }

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async => null;
}

void _test(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      await body(tester);
      // The app draws no frame while its window is hidden.
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    });

void main() {
  setUpAll(OsdTextMeasurer.load);

  /// Opens the page [row] the way a person does, from the Subtitles tab.
  Future<OsdPanelStage> open(
    WidgetTester tester,
    String row, {
    SubtitleSearchTarget? target,
    List<_Source> sources = const [],
    Future<String?> Function(OnlineSubtitle subtitle)? fetch,
    Map<String, Object> stored = const {},
    DeviceClass device = DeviceClass.desktop,
    Locale locale = const Locale('en'),
    bool moves = false,
  }) async {
    final stage =
        OsdPanelStage(
            PanelData(subtitleTarget: target),
            device: device,
            locale: locale,
            moves: moves,
          )
          ..stored = stored
          ..sources = sources
          ..fetch = fetch ?? (_) async => '/tmp/found.srt';
    await stage.show(tester, tab: PlayerPanelTab.subtitles, byKey: true);
    for (var i = 0; stage.focus != 'panel.row.$row'; i++) {
      expect(i, lessThan(8), reason: 'the row is within reach');
      await stage.keys(tester, 'DOWN');
    }
    await stage.keys(tester, 'ENTER');
    await stage.rest(tester);
    return stage;
  }

  _test('where only files of another title are found it says so over them, and '
      'one can be picked', (tester) async {
    OnlineSubtitle called(String name) => OnlineSubtitle(
      id: name,
      name: name,
      language: 'en',
      source: 'One',
      downloadUrl: 'https://a.test/file',
    );
    final other = called('Green.Lantern.Emerald.Knights.2011.DVDRip.XviD');
    final nameless = called('No release info');
    final asked = <OnlineSubtitle>[];
    final stage = await open(
      tester,
      'search',
      target: _episode,
      sources: [
        _Source('One', (n) => n < 3 ? [] : [other, nameless]),
      ],
      fetch: (subtitle) async {
        asked.add(subtitle);
        return null;
      },
    );
    expect(stage.texts, contains('No results for “The Show”'));
    expect(stage.texts, isNot(contains(contains('whole season'))));
    expect(stage.rows, ['One.${nameless.id}', 'One.${other.id}']);
    await stage.keys(tester, 'DOWN DOWN ENTER');
    await stage.rest(tester);
    expect(asked, [other]);
    await stage.close(tester);
  });

  group('What is searched for:', () {
    _test('with ids it searches as it opens, for this episode', (tester) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [source],
      );
      expect(source.asked.single, (
        query: 'The Show',
        imdbId: 'tt0903747',
        season: 2,
        episode: 5,
        isFilm: false,
        language: 'en',
      ));
      expect(stage.focus, _chip('en'));
      await stage.keys(tester, 'DOWN');
      expect(stage.focus, _result('1'));
      await stage.close(tester);
    });

    _test('a title alone waits for a person', (tester) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _file,
        sources: [source],
      );
      expect(source.asked, isEmpty);
      expect(
        stage.texts,
        contains('Search for a title to find subtitles for it.'),
      );
      expect(stage.focus, _go);
      await stage.keys(tester, 'ENTER');
      await stage.rest(tester);
      expect(source.asked.single.query, _file.title);
      expect(source.asked.single.imdbId, isNull);
      expect(stage.rows, ['One.1']);
      await stage.close(tester);
    });

    _test('with no title the focus is in the field, which takes any script, '
        'and what is pasted', (tester) async {
      final source = _Source('One');
      final stage = await open(tester, 'search', sources: [source]);
      expect(stage.focus, _field);
      expect(stage.field.focused, isTrue);
      expect(stage.osd.calls.last, 'text-input:true');
      await stage.type(tester, 'रात ');
      expect(stage.field.text, 'रात ');
      stage.osd.paste('夜行 قطار');
      await stage.rest(tester);
      expect(stage.field.text, 'रात 夜行 قطار');
      expect(source.asked, isEmpty);
      await stage.keys(tester, 'ENTER');
      await stage.rest(tester);
      expect(source.asked.single.query, 'रात 夜行 قطار');
      expect(stage.focus, _go);
      expect(stage.osd.calls.last, 'text-input:false');
      await stage.keys(tester, 'DOWN');
      expect(stage.focus, _chip('en'));
      await stage.close(tester);
    });

    _test('other words leave the ids out, and the title brings them back', (
      tester,
    ) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [source],
      );
      for (final (text, id) in [
        ('Another Show', null),
        ('  The Show ', 'tt0903747'),
      ]) {
        await stage.click(tester, 'panel.clear');
        expect(stage.field.text, isEmpty);
        expect(stage.field.focused, isTrue);
        await stage.type(tester, text);
        await stage.keys(tester, 'ENTER');
        await stage.rest(tester);
        expect(source.asked.last.query, text.trim());
        expect(source.asked.last.imdbId, id);
        expect(source.asked.last.episode, 5);
      }
      expect(source.asked, hasLength(3));
      await stage.close(tester);
    });

    _test('goes along into the next episode, and a file for the one before '
        'comes to nothing', (tester) async {
      final fetched = Completer<String?>();
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [source],
        fetch: (_) => fetched.future,
      );
      await stage.keys(tester, 'DOWN ENTER');
      // Nobody knows yet what comes.
      stage.data.value = const PanelData();
      await stage.rest(tester);
      expect(source.asked, hasLength(1));
      expect(stage.rows, ['One.1']);

      stage.data.value = const PanelData(subtitleTarget: _next);
      await stage.rest(tester);
      await stage.rest(tester);
      expect(source.asked, hasLength(2));
      expect(source.asked.last.episode, 6);
      expect(stage.field.text, 'The Show');
      expect(stage.rows, ['One.2']);
      // The row it was on is gone: it is with the languages, as in the app.
      expect(stage.focus, startsWith('panel.chip.'));
      fetched.complete('/tmp/found.srt');
      await stage.rest(tester);
      expect(stage.rows, ['One.2'], reason: 'the page is still there');
      expect(stage.waitsForFile, isFalse, reason: "it is the last episode's");
      await stage.close(tester);
    });

    _test('a file that comes turns in its row from the first picture on', (
      tester,
    ) async {
      final fetched = Completer<String?>();
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [_Source('One')],
        fetch: (_) => fetched.future,
        moves: true,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(stage.ring, isNull);
      final seen = <String>{};
      stage.osd.press('DOWN');
      stage.osd.press('ENTER');
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 17));
        if (stage.ring case final ring?) seen.add(ring);
      }
      expect(seen, hasLength(1), reason: 'it stands where it turns');
      fetched.complete(null);
      await stage.rest(tester);
      expect(stage.ring, isNull);
      await stage.close(tester);
      await tester.pump(const Duration(milliseconds: 300));
    });

    _test("of another film are its words, but not in place of a person's", (
      tester,
    ) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _file,
        sources: [source],
      );
      const other = SubtitleSearchTarget(title: 'Another.Video.mkv');
      stage.data.value = const PanelData(subtitleTarget: other);
      await stage.rest(tester);
      expect(stage.field.text, other.title);
      expect(source.asked, isEmpty, reason: 'nobody has searched yet');
      await stage.click(tester, 'panel.clear');
      await stage.type(tester, 'Mine');
      stage.data.value = const PanelData(subtitleTarget: _file);
      await stage.rest(tester);
      expect(stage.field.text, 'Mine');
      await stage.close(tester);
    });
  });

  group('The line to type into', () {
    _test('has every letter, and leaves the film the keys that play it', (
      tester,
    ) async {
      final stage = await open(tester, 'search', sources: [_Source('One')]);
      // M is the film's sound, and Space its pause, anywhere else.
      await stage.type(tester, 'm f');
      expect(stage.field.text, 'm f');
      expect(stage.told, isEmpty);
      await stage.keys(tester, 'PLAYPAUSE');
      expect(stage.told, ['playPause down', 'playPause up']);
      await stage.close(tester);
    });

    _test('lets the arrows out at its ends, over and under it', (tester) async {
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [_Source('One')],
      );
      await stage.keys(tester, 'UP');
      expect(stage.focus, _field);
      expect(stage.field.caret, 'The Show'.length);
      await stage.keys(tester, 'LEFT');
      expect(stage.field.caret, 'The Sho'.length);
      await stage.keys(tester, 'RIGHT');
      expect(stage.focus, _field);
      await stage.keys(tester, 'RIGHT');
      expect(stage.focus, _go);
      await stage.keys(tester, 'LEFT UP');
      expect(stage.focus, 'panel.back');
      await stage.keys(tester, 'DOWN');
      expect(stage.focus, _chip('en'));
      await stage.close(tester);
    });

    _test('is one of the stops of Tab, with its button', (tester) async {
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [_Source('One')],
      );
      final stops = <String?>[];
      for (var i = 0; i < 6; i++) {
        await stage.keys(tester, 'TAB');
        stops.add(stage.focus);
      }
      expect(stops, [
        _result('1'),
        'panel.back',
        'panel.close',
        _field,
        _go,
        _chip('en'),
      ]);
      await stage.keys(tester, 'Shift+TAB');
      expect(stage.focus, _go);
      await stage.close(tester);
    });

    _test('takes the caret where it is clicked, and its button searches', (
      tester,
    ) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _file,
        sources: [source],
      );
      final place = stage.placeOf(_field)!;
      await stage.clickAt(tester, place.centerLeft + const Offset(4, 0));
      expect(stage.field.focused, isTrue);
      expect(stage.field.caret, 0);
      await stage.type(tester, 'My ');
      expect(stage.field.text, 'My ${_file.title}');
      await stage.click(tester, _go);
      expect(source.asked.single.query, 'My ${_file.title}');
      expect(stage.field.focused, isFalse);
      await stage.close(tester);
    });

    _test('goes a page back with Esc, to the row that opened it', (
      tester,
    ) async {
      final stage = await open(tester, 'search', sources: [_Source('One')]);
      expect(stage.focus, _field);
      await stage.keys(tester, 'ESC');
      expect(stage.focus, 'panel.row.search');
      expect(stage.osd.calls.last, 'text-input:false');
      expect(stage.told, isEmpty);
      await stage.close(tester);
    });
  });

  group('The languages', () {
    _test("are the app's, English and those searched last; the last one is "
        'searched in', (tester) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [source],
        stored: {PrefKeys.playerSubtitleSearchLanguages.name: 'vi,ta'},
        locale: const Locale('hi'),
      );
      expect(source.asked.single.language, 'vi');
      expect(stage.focus, _chip('vi'));
      expect(
        stage.texts,
        containsAllInOrder(['English', 'Hindi', 'Vietnamese', 'Tamil']),
      );
      await stage.close(tester);
    });

    _test('search again at a chip, and it is kept', (tester) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [source],
        stored: {PrefKeys.playerSubtitleSearchLanguages.name: 'ta'},
      );
      expect(stage.focus, _chip('ta'));
      await stage.keys(tester, 'LEFT ENTER');
      expect(stage.focus, _chip('en'));
      expect([for (final asked in source.asked) asked.language], ['ta', 'en']);
      expect(
        stage.preferences.peek(PrefKeys.playerSubtitleSearchLanguages),
        'en,ta',
      );
      await stage.keys(tester, 'ENTER');
      expect(source.asked, hasLength(2), reason: 'it is searched in already');
      await stage.close(tester);
    });

    _test('are all in a list over the page, and the one picked gets a chip', (
      tester,
    ) async {
      final source = _Source('One');
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [source],
      );
      await stage.keys(tester, 'RIGHT ENTER');
      expect(stage.texts, contains('All languages'));
      expect(stage.focus, 'panel.row.en');
      // Back without one, and in again.
      await stage.keys(tester, 'ESC');
      expect(stage.focus, _chip('all'));
      expect(source.asked, hasLength(1));
      await stage.keys(tester, 'ENTER DOWN DOWN');
      expect(stage.focus, 'panel.row.bn');
      await stage.keys(tester, 'ENTER');
      await stage.rest(tester);
      expect(source.asked.last.language, 'bn');
      expect(stage.focus, _chip('all'));
      expect(
        stage.texts,
        containsAllInOrder(['English', 'Bengali', 'All languages']),
      );
      await stage.close(tester);
    });
  });

  _test('a source that is late adds its own below, and moves nothing', (
    tester,
  ) async {
    final late = Completer<List<OnlineSubtitle>>();
    final stage = await open(
      tester,
      'search',
      target: _episode,
      sources: [
        _Source('Two', (_) => late.future),
        _Source('One', (_) => [_found('1'), _found('2')]),
      ],
    );
    await stage.keys(tester, 'DOWN DOWN');
    expect(stage.focus, _result('2'));
    final at = stage.placeOf(_result('2'));
    late.complete([_found('3', source: 'Two')]);
    await stage.rest(tester);
    expect(stage.rows, ['One.1', 'One.2', 'Two.3']);
    expect(stage.focus, _result('2'));
    expect(stage.placeOf(_result('2')), at);
    await stage.close(tester);
  });

  // Not with the focus on a row: the list holds that one where it is anyway.
  _test('a source that is late and refuses its key says so below, and moves '
      'nothing', (tester) async {
    const noKey =
        "SubSource doesn't accept your key. "
        'Enter it again under Settings, Accounts.';
    final late = Completer<List<OnlineSubtitle>>();
    final stage = await open(
      tester,
      'search',
      target: _episode,
      sources: [
        _Source('One', (_) => [_found('1'), _found('2')]),
        _Source('SubSource', (_) => late.future),
      ],
    );
    final first = stage.placeOf(_result('1'));
    expect(first, isNotNull);
    await tester.pump(const Duration(milliseconds: 1100));
    late.completeError(
      const SubtitleSourceFault(
        'SubSource',
        ServiceRefused(ServiceRefusal.key),
      ),
    );
    await stage.rest(tester);
    expect(stage.placeOf(_result('1')), first);
    expect(stage.texts, containsAllInOrder(['The.Show.2.srt', noKey]));
    await stage.keys(tester, 'DOWN');
    expect(stage.focus, _result('1'));
    await stage.close(tester);
  });

  group('A pick', () {
    _test('goes back to the tab, with the file on and the focus on it', (
      tester,
    ) async {
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [_Source('One')],
      );
      await stage.keys(tester, 'DOWN ENTER');
      stage.arrives('file:///tmp/found.srt');
      await stage.rest(tester);
      expect(stage.files.active?.label, 'The.Show.1.srt');
      expect(stage.focus, 'panel.row.file.${stage.files.active!.id}');
      await stage.close(tester);
    });

    _test('that fails says so on its row, and can be pressed again', (
      tester,
    ) async {
      final fetched = <String>[];
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [
          _Source('One', (_) => [_found('1'), _found('2')]),
        ],
        fetch: (subtitle) async {
          fetched.add(subtitle.id);
          throw Exception('gone');
        },
      );
      stage.engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.video, 'v'),
          label: '1080p',
          frameRate: 25,
        ),
      ]);
      await stage.keys(tester, 'DOWN DOWN ENTER');
      expect(stage.texts, contains("Couldn't load · Try again"));
      expect(stage.focus, _result('2'));
      await stage.keys(tester, 'ENTER');
      expect(fetched, ['2', '2']);
      expect(stage.fetchedAt, [25, 25]);
      await stage.close(tester);
    });

    _test('that its source refuses for today says that, and so does a key that '
        'is refused, over what others found', (tester) async {
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [
          _Source('One', (_) => [_found('1')]),
          _Source(
            'SubSource',
            (_) => throw const SubtitleSourceFault(
              'SubSource',
              ServiceRefused(ServiceRefusal.key),
            ),
          ),
        ],
        fetch: (_) => throw const SubtitleSourceFault(
          'One',
          ServiceNotChecked(ServiceSilence.tooOften),
        ),
      );
      expect(
        stage.texts,
        contains(
          "SubSource doesn't accept your key. "
          'Enter it again under Settings, Accounts.',
        ),
      );
      await stage.keys(tester, 'DOWN');
      expect(stage.focus, _result('1'), reason: 'the note is no stop');
      await stage.keys(tester, 'ENTER');
      expect(stage.texts, contains('One asks for a pause. Try again later.'));
      await stage.close(tester);
    });

    _test('shows that it loads; another one pressed meanwhile is the one that '
        'counts', (tester) async {
      final slow = Completer<String?>();
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [
          _Source('One', (_) => [_found('1'), _found('2')]),
        ],
        fetch: (subtitle) =>
            subtitle.id == '1' ? slow.future : Future.value('/tmp/found.srt'),
      );
      await stage.keys(tester, 'DOWN ENTER');
      expect(stage.osd.layers, hasLength(2), reason: 'a spinner turns');
      await stage.keys(tester, 'DOWN ENTER');
      stage.arrives('file:///tmp/found.srt');
      await stage.rest(tester);
      expect(stage.files.active?.label, 'The.Show.2.srt');
      slow.complete('/tmp/slow.srt');
      await stage.rest(tester);
      expect(stage.files.tracks, hasLength(1));
      await stage.close(tester);
    });

    _test('the first of two that were pressed comes to nothing, also when it '
        'is there first', (tester) async {
      final files = {'1': Completer<String?>(), '2': Completer<String?>()};
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [
          _Source('One', (_) => [_found('1'), _found('2')]),
        ],
        fetch: (subtitle) => files[subtitle.id]!.future,
      );
      await stage.keys(tester, 'DOWN ENTER DOWN ENTER');
      files['1']!.complete('/tmp/first.srt');
      await stage.rest(tester);
      expect(stage.waitsForFile, isFalse);
      expect(stage.rows, hasLength(2), reason: 'the page is still there');
      files['2']!.complete('/tmp/second.srt');
      await stage.rest(tester);
      stage.arrives('file:///tmp/second.srt');
      await stage.rest(tester);
      expect(stage.files.active?.label, 'The.Show.2.srt');
      await stage.close(tester);
    });

    _test('comes to nothing once the page has been left', (tester) async {
      final slow = Completer<String?>();
      final stage = await open(
        tester,
        'search',
        target: _episode,
        sources: [_Source('One')],
        fetch: (_) => slow.future,
      );
      await stage.keys(tester, 'DOWN ENTER ESC');
      slow.complete('/tmp/slow.srt');
      await stage.rest(tester);
      expect(stage.files.tracks, isEmpty);
      expect(stage.focus, 'panel.row.search');
      await stage.close(tester);
    });
  });

  group('The style', () {
    _test('is changed where it stands, kept, and said in the tab', (
      tester,
    ) async {
      final stage = await open(tester, 'style');
      expect(stage.focus, 'panel.row.size');
      expect(stage.texts, containsAllInOrder(['Text size', '22']));
      await stage.keys(tester, 'RIGHT RIGHT');
      expect(stage.texts, containsAllInOrder(['Text size', '24']));
      expect(stage.preferences.peekRaw('player_sub_size'), 24.0);
      await stage.keys(tester, 'ESC');
      expect(stage.focus, 'panel.row.style');
      expect(stage.texts, contains('24 · White'));
      await stage.close(tester);
    });

    _test('goes faster while an arrow is held, and a click brings back what '
        'it was', (tester) async {
      final stage = await open(tester, 'style');
      stage.osd.down('RIGHT');
      for (var i = 0; i < 3; i++) {
        stage.osd.repeat('RIGHT');
      }
      stage.osd.up('RIGHT');
      await stage.rest(tester);
      expect(stage.texts, containsAllInOrder(['Text size', '35']));
      await stage.click(tester, 'panel.reset.size');
      expect(stage.texts, containsAllInOrder(['Text size', '22']));
      await stage.close(tester);
    });

    _test('takes the outline back to none chosen', (tester) async {
      final stage = await open(tester, 'style');
      for (var i = 0; stage.focus != 'panel.row.outline'; i++) {
        expect(i, lessThan(9));
        await stage.keys(tester, 'DOWN');
      }
      await stage.keys(tester, 'RIGHT');
      expect(stage.preferences.peekRaw('player_sub_outline'), 'thin');
      await stage.click(tester, 'panel.reset.outline');
      expect(stage.preferences.peekRaw('player_sub_outline'), isNull);
      expect(stage.texts, containsAllInOrder(['Outline', 'None']));
      await stage.close(tester);
    });

    _test('has a value beside its name, and one that would leave the name too '
        'little under it', (tester) async {
      final stage = await open(tester, 'style');
      final size = stage.textAt('Text size')!, now = stage.textAt('22')!;
      expect(now.dx, greaterThan(size.dx + 100));

      // In a narrow window the panel is as wide as that.
      stage.osd.resize(const Size(400, 700));
      await stage.rest(tester);
      for (var i = 0; i < 20 && stage.textAt('Encoding') == null; i++) {
        await stage.keys(tester, 'DOWN');
      }
      final name = stage.textAt('Encoding')!;
      final value = stage.textAt('Auto')!;
      expect(value.dx, closeTo(name.dx, 0.5));
      expect(value.dy, greaterThan(name.dy + 10));
      await stage.close(tester);
    });

    _test('has a switch among its rows', (tester) async {
      final stage = await open(tester, 'style');
      String said() => stage.texts[stage.texts.indexOf('Bold') + 1];
      expect(said(), 'Disabled');
      final bold = stage.rows.singleWhere((row) => row.contains('bold'));
      await stage.click(tester, 'panel.row.$bold');
      expect(said(), 'Enabled');
      expect(stage.preferences.peekRaw('player_sub_bold'), true);
      await stage.close(tester);
    });
  });
}
