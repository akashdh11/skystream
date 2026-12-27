// The Subtitles tab of the options panel: what a press asks for, the tick
// between a track and a file, and where the focus is when a file is added.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        hold,
        press,
        skipGoldens;
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_row_tile.dart'
    show PanelOptionTile;
import 'package:skystream/features/player/presentation/view_models/player_subtitles.dart'
    show fileRow;

import '../../../support/app_golden.dart' show loadAppTestFonts;
import 'panel_tab_stage.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phoneLandscape;
const _subtitles = PlayerPanelTab.subtitles;

const _srt = '1\n00:00:01,000 --> 00:00:02,000\nHello\n';

String _row(String id) => 'player.panel.subtitles.$id';

TrackInfo _text(
  String id,
  String label, {
  bool on = false,
  Set<TrackFlag> flags = const {},
}) => TrackInfo(
  ref: TrackRef(TrackType.text, id),
  label: label,
  flags: flags,
  selected: on,
);

List<TrackInfo> _three({String on = '2', String made = ''}) => [
  _text('${made}1', 'English', on: on == '1'),
  _text('${made}2', 'Hindi', on: on == '2'),
  _text('${made}3', 'Tamil', on: on == '3'),
];

/// The files that the app draws, each of which arrives when it is told to.
class _Files {
  final Map<Uri, Completer<List<int>?>> _asked = {};
  late final SideCarSubtitles list = SideCarSubtitles(
    fetch: (url, _) => (_asked[url] = Completer()).future,
  );

  void arrives(String url) =>
      _asked.remove(Uri.parse(url))!.complete(utf8.encode(_srt));
  void fails(String url) => _asked.remove(Uri.parse(url))!.complete(null);
  bool isAskedFor(String url) => _asked.containsKey(Uri.parse(url));
}

/// The rows that are drawn with a tick.
Iterable<String> _ticked(WidgetTester tester) => tester
    .widgetList<PanelOptionTile>(find.byType(PanelOptionTile))
    .where((tile) => tile.row.isChosen)
    .map((tile) => tile.row.title);

/// What an engine is that leaves files to the app.
final _drawnByApp = FakePlayerEngine.everything.copyWith(
  externalSubtitles: false,
);

void main() {
  (PanelTabStage, _Files) stageOf(
    List<TrackInfo> tracks, {
    EngineCapabilities? capabilities,
    List<(String, String)> files = const [],
  }) {
    final stage = PanelTabStage(
      PanelData.empty,
      capabilities: capabilities ?? _drawnByApp,
    );
    final drawn = _Files();
    addTearDown(drawn.list.dispose);
    drawn.list.replaceSourceTracks([
      for (final (url, label) in files)
        (url: Uri.parse(url), label: label, language: null, headersFor: null),
    ]);
    stage
      ..sideCars = drawn.list
      ..actions = EngineTrackActions(stage.playback, sideCars: drawn.list);
    stage.engine.setTracks(tracks);
    return (stage, drawn);
  }

  Iterable<String> picks(PanelTabStage stage) =>
      stage.engine.calls.where((call) => call.startsWith('track:'));

  testWidgets('opens on the one that is on; a pick asks the engine and leaves '
      'the panel open', (tester) async {
    final (stage, _) = stageOf(_three());
    await stage.pump(tester, _tv, tab: _subtitles);
    expectFocus(_row('track.Hindi'));
    await pressAndSettle(tester, 'D O');
    expect(picks(stage), ['track:text:3']);
    expect(_ticked(tester), ['Hindi']);
    stage.engine.setTracks(_three(on: '3'));
    await tester.pumpAndSettle();
    expect(_ticked(tester), ['Tamil']);
    expect(stage.told, isEmpty);
  });

  testWidgets('a track that is made again at each segment keeps its row and '
      'the focus', (tester) async {
    final (stage, _) = stageOf(_three());
    await stage.pump(tester, _tv, tab: _subtitles);
    await pressAndSettle(tester, 'U');
    expectFocus(_row('track.English'));
    final at = tester.getRect(find.text('English'));
    for (final made in ['x', 'y']) {
      stage.engine.setTracks(_three(made: made));
      await tester.pumpAndSettle();
      expectFocus(_row('track.English'));
      expect(tester.getRect(find.text('English')), at);
    }
  });

  testWidgets('a file is on at once and says that it loads; Off takes it '
      'off', (tester) async {
    final (stage, files) = stageOf(
      _three(),
      files: [('https://a.test/ta.srt', 'Tamil file')],
    );
    await stage.pump(tester, _phone, tab: _subtitles);
    await tester.tap(find.text('Tamil file'));
    await tester.pump();
    await tester.pump();
    expect(_ticked(tester), ['Tamil file']);
    expect(find.text('Loading…'), findsOneWidget);
    files.arrives('https://a.test/ta.srt');
    await tester.pumpAndSettle();
    expect(find.text('Loading…'), findsNothing);
    expect(_ticked(tester), ['Tamil file']);

    stage.engine.setTracks(_three(on: ''));
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(files.list.active, isNull);
    expect(_ticked(tester), ['Off']);
  });

  testWidgets('one that could not be read says so on its row, and a press '
      'tries it again', (tester) async {
    const url = 'https://a.test/ta.srt';
    final (stage, files) = stageOf(const [], files: [(url, 'Tamil file')]);
    await stage.pump(tester, _tv, tab: _subtitles);
    await press(tester, 'D O');
    files.fails(url);
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load · Try again"), findsOneWidget);
    expect(_ticked(tester), ['Off']);
    expectFocus(_row('file.${files.list.tracks.single.id}'));
    await press(tester, 'O');
    expect(files.isAskedFor(url), isTrue);
    files.arrives(url);
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load · Try again"), findsNothing);
    expect(_ticked(tester), ['Tamil file']);
  });

  group('A file from this device', () {
    Future<void> goToLoad(WidgetTester tester) async {
      await pressAndSettle(tester, 'D D');
      expectFocus(_row('load'));
    }

    testWidgets('lands on a row of its own, and the focus goes there once', (
      tester,
    ) async {
      final (stage, files) = stageOf(_three());
      List<String>? kinds;
      stage.pickSubtitleFile = (asked, {required title}) async {
        kinds = asked;
        return (uri: Uri.file('/films/night.srt'), name: 'night.srt');
      };
      await stage.pump(tester, _tv, tab: _subtitles);
      await goToLoad(tester);
      await pressAndSettle(tester, 'O');
      expect(kinds, contains('srt'));
      final file = files.list.tracks.single;
      expectFocus(_row(fileRow(file)));
      expect(_ticked(tester), ['night.srt']);

      await pressAndSettle(tester, 'U');
      expectFocus(_row('track.Tamil'));
      files.arrives('file:///films/night.srt');
      await tester.pumpAndSettle();
      expectFocus(_row('track.Tamil'));
    });

    testWidgets('lands there too when the engine draws it and lists it '
        'later', (tester) async {
      final (stage, _) = stageOf(
        _three(),
        capabilities: FakePlayerEngine.everything,
      );
      stage.pickSubtitleFile = (_, {required title}) async =>
          (uri: Uri.file('/films/night.srt'), name: 'night.srt');
      await stage.pump(tester, _tv, tab: _subtitles);
      await goToLoad(tester);
      await pressAndSettle(tester, 'O');
      expectFocus(_row('track.night.srt'));
      expect(_ticked(tester), ['night.srt']);
    });

    testWidgets('that is not chosen, or can not be used, leaves the focus', (
      tester,
    ) async {
      final (stage, _) = stageOf(
        _three(),
        capabilities: FakePlayerEngine.everything,
      );
      await stage.pump(tester, _tv, tab: _subtitles);
      await goToLoad(tester);
      await pressAndSettle(tester, 'O');
      expectFocus(_row('load'));

      stage.engine.canReadSubtitles = false;
      stage.pickSubtitleFile = (_, {required title}) async =>
          (uri: Uri.file('/films/night.srt'), name: 'night.srt');
      await pressAndSettle(tester, 'O');
      expectFocus(_row('load'));
      stage.engine.setTracks(_three(on: '1'));
      await tester.pumpAndSettle();
      expectFocus(_row('load'));
    });

    testWidgets('is not taken for a change of the sound while it is on its '
        'way', (tester) async {
      final (stage, _) = stageOf(
        _three(),
        capabilities: FakePlayerEngine.everything,
      );
      final late = Completer<void>();
      stage
        ..actions = _Late(stage.playback, late.future)
        ..pickSubtitleFile = (_, {required title}) async =>
            (uri: Uri.file('/films/night.srt'), name: 'night.srt');
      await stage.pump(tester, _tv, tab: _subtitles);
      await goToLoad(tester);
      await pressAndSettle(tester, 'O');
      stage.engine.setTracks([
        const TrackInfo(
          ref: TrackRef(TrackType.audio, 'other'),
          label: 'Commentary',
          selected: true,
        ),
        ..._three(),
      ]);
      await tester.pumpAndSettle();
      expectFocus(_row('load'));
      late.complete();
      await tester.pumpAndSettle();
      expectFocus(_row('track.night.srt'));
    });

    testWidgets('a device with nothing to choose with says so, until it has', (
      tester,
    ) async {
      final (stage, _) = stageOf(_three());
      final said = find.text('This device has no app to choose files with');
      stage.pickSubtitleFile = (_, {required title}) =>
          Future.error(PlatformException(code: 'no_activity'));
      await stage.pump(tester, _tv, tab: _subtitles);
      expect(said, findsNothing);
      await goToLoad(tester);
      await pressAndSettle(tester, 'O');
      expect(said, findsOneWidget);
      expectFocus(_row('load'));
      stage.pickSubtitleFile = (_, {required title}) async => null;
      await pressAndSettle(tester, 'O');
      expect(said, findsNothing);
    });
  });

  testWidgets('a second subtitle is chosen on a page of its own', (
    tester,
  ) async {
    final (stage, _) = stageOf(_three());
    final second = stage.secondSubtitle = SecondSubtitle(stage.playback);
    addTearDown(second.dispose);
    await stage.pump(tester, _tv, tab: _subtitles);
    await pressAndSettle(tester, 'D D D D');
    expectFocus(_row('second'));
    await pressAndSettle(tester, 'O');
    expectFocus('player.panel.secondSubtitle.none');
    expect(_ticked(tester), ['None']);
    await pressAndSettle(tester, 'D D O');
    expect(stage.engine.calls.last, 'secondary:3');
    expect(_ticked(tester), ['Tamil']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus(_row('second'));
    expect(second.value?.label, 'Tamil');
  });

  testWidgets('without somebody to remember it there is no second one', (
    tester,
  ) async {
    final (stage, _) = stageOf(_three());
    await stage.pump(tester, _phone, tab: _subtitles);
    expect(find.text('Second subtitle'), findsNothing);
  });

  testWidgets('the delay goes and comes with what is on', (tester) async {
    final (stage, files) = stageOf(
      _three(),
      capabilities: const EngineCapabilities(
        name: 'plain',
        subtitleDelay: true,
      ),
      files: [('https://a.test/ta.srt', 'Tamil file')],
    );
    await stage.pump(tester, _phone, tab: _subtitles);
    final delay = find.text('Subtitle delay', skipOffstage: false);
    expect(delay, findsNothing, reason: "the engine can't move its own");
    await tester.tap(find.text('Tamil file'));
    await tester.pump();
    files.arrives('https://a.test/ta.srt');
    await tester.pumpAndSettle();
    expect(delay, findsOneWidget);
    await tester.ensureVisible(delay);
    await tester.pumpAndSettle();
    await tester.tap(find.byMaterialTooltip('Increase'));
    await tester.pumpAndSettle();
    expect(stage.playback.value.subtitleDelay, greaterThan(Duration.zero));
  });

  testWidgets('a remote moves the delay in its row, a held key further, and '
      'takes it back on its page', (tester) async {
    final (stage, _) = stageOf(_three());
    await stage.pump(tester, _tv, tab: _subtitles);
    // Past the tracks, the file and the search.
    await pressAndSettle(tester, 'D D D D');
    expectFocus(_row('delay'));
    Iterable<String> asked() =>
        stage.engine.calls.where((call) => call.startsWith('delays'));
    await pressAndSettle(tester, 'R R L');
    expect(asked(), ['delays:0:100', 'delays:0:200', 'delays:0:100']);
    expect(find.text('+100 ms'), findsOneWidget);
    await hold(tester, 'R', repeats: 2);
    await tester.pumpAndSettle();
    expect(asked().last, 'delays:0:1200');
    expectFocus(_row('delay'));

    await pressAndSettle(tester, 'O');
    expectFocus('player.panel.subtitleDelay.delay');
    expect(asked().last, 'delays:0:1200', reason: 'OK takes nothing back');
    await pressAndSettle(tester, 'D O');
    expect(asked().last, 'delays:0:0');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus(_row('delay'));
    expect(stage.told, isEmpty);
  });

  testWidgets('with none there is Retry, which stays under the focus until '
      'there are some', (tester) async {
    final (stage, _) = stageOf(const []);
    await stage.pump(tester, _tv, tab: _subtitles);
    expectFocus(_row('off'));
    await pressAndSettle(tester, 'D');
    expectFocus(_row('retry'));
    await pressAndSettle(tester, 'O');
    expectFocus(_row('retry'));
    stage.engine.setTracks(_three());
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsNothing);
    expectFocus(_row('track.Hindi'));
  });

  testWidgets('one that the engine refuses reads the list again', (
    tester,
  ) async {
    final (stage, _) = stageOf(_three());
    stage.actions = _Refusing(stage.playback);
    await stage.pump(tester, _phone, tab: _subtitles);
    await tester.tap(find.text('Tamil'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tamil'), findsOneWidget);
  });

  group('Pictures:', () {
    setUpAll(loadAppTestFonts);

    for (final (name, preset, locale, text) in [
      ('tv', _tv, null, 1.0),
      ('phone', _phone, null, 1.0),
      ('phone_upright', FormFactorPreset.phonePortrait, null, 1.3),
      ('desktop', FormFactorPreset.desktop, null, 1.0),
      ('phone_ar', _phone, const Locale('ar'), 1.0),
      ('tv_hi', _tv, const Locale('hi'), 1.0),
    ]) {
      testWidgets('golden: subtitles, $name', skip: skipGoldens, (
        tester,
      ) async {
        final (stage, _) = stageOf(
          [
            _text('1', 'English', on: true, flags: const {TrackFlag.forced}),
            _text('2', 'Hindi'),
          ],
          files: [('https://a.test/ta.srt', 'Tamil (from the source)')],
        );
        await stage.pump(
          tester,
          preset,
          tab: _subtitles,
          locale: locale,
          text: text,
        );
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/player_panel_subtitles_$name.png'),
        );
      });
    }
  });
}

/// An engine that lists an added file a while later.
class _Late extends EngineTrackActions {
  _Late(super.playback, this.until);

  final Future<void> until;

  @override
  Future<bool> addSubtitleFile(
    Uri file, {
    String? label,
    String? language,
  }) async {
    await until;
    return super.addSubtitleFile(file, label: label, language: language);
  }
}

/// An engine that has lost the track by the time it is asked.
class _Refusing extends EngineTrackActions {
  _Refusing(super.playback);

  @override
  Future<void> selectSubtitle(TrackInfo track) =>
      Future.error(StateError('no such track'));
}
