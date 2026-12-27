/// A source's subtitle that is an HLS playlist: no engine joins its parts, so
/// the app does, and the engine gets one file.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' show Locale, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/application/subtitle_folder.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/subtitle_cues.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

/// Files in memory.
class _Folder implements SubtitleFolder {
  final List<String> written = [];
  bool deleted = false;

  @override
  Future<Uri> write(String text, {Uri? over}) async {
    written.add(text);
    return Uri.parse('file:///subtitles/${written.length}.vtt');
  }

  @override
  Future<void> delete() async => deleted = true;
}

const _joined = 'file:///subtitles/1.vtt';

SubtitleFile _playlist(String host, String language, String label) =>
    SubtitleFile(
      url: 'https://$host/$language/index.m3u8',
      label: label,
      lang: language,
    );

void main() {
  late FakePlayerEngine engine;
  late _Folder folder;

  /// The addresses that were asked for, and what holds an answer back.
  late List<Uri> fetched;
  Completer<void>? held;

  /// The second part doesn't arrive.
  late bool lost;

  /// No playlist answers.
  late bool gone;

  /// Holds back what [gone] answers.
  Completer<void>? later;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    folder = _Folder();
    fetched = [];
    held = null;
    lost = false;
    gone = false;
    later = null;
  });
  tearDown(removeEngineMocks);

  /// Two parts of ten seconds. The second counts from its own start, which its
  /// `X-TIMESTAMP-MAP` puts ten seconds into the film.
  Future<List<int>?> serve(Uri url, Map<String, String>? headers) async {
    fetched.add(url);
    if (gone) {
      await later?.future;
      return null;
    }
    final text = switch (url.pathSegments.last) {
      'index.m3u8' =>
        '#EXTM3U\n#EXT-X-TARGETDURATION:10\n'
            '#EXTINF:10,\n0.vtt\n#EXTINF:10,\n1.vtt\n#EXT-X-ENDLIST\n',
      '0.vtt' =>
        'WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:900000,LOCAL:00:00:00.000\n\n'
            '00:01.000 --> 00:02.000\nOne\n',
      '1.vtt' =>
        'WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:1800000,LOCAL:00:00:00.000\n\n'
            '00:01.000 --> 00:02.000\n<i>Two</i>\n',
      _ => null,
    };
    if (url.path.endsWith('1.vtt')) {
      await held?.future;
      if (lost) return null;
    }
    return text == null ? null : utf8.encode(text);
  }

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;
  SideCarSubtitles files(WidgetTester tester) =>
      session(tester).tracks.sideCars;

  List<String> added() => [
    for (final call in engine.calls)
      if (call.startsWith('subtitle:')) call,
  ];
  List<String> inSource() => [
    for (final file in engine.lastSource!.subtitles) '${file.uri}',
  ];

  Future<void> play(
    WidgetTester tester,
    List<List<SubtitleFile>> subtitles, {
    Future<CheckResult> Function(StreamResult) check = goneCheck,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: [
        for (final (index, files) in subtitles.indexed)
          StreamResult(
            url: 'https://${'abc'[index]}.test/film.mp4',
            source: 'ABC'[index],
            subtitles: files,
          ),
      ],
      overrides: [
        sourceCheckProvider.overrideWithValue(check),
        sideCarFetchProvider.overrideWithValue(serve),
        subtitleFolderProvider.overrideWithValue(() => folder),
      ],
    );
    await firstFrame(tester, engine);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets(
    'is listed by the app and not fetched before it is chosen, then the engine '
    'gets it as one file',
    variant: texturePlatform,
    (tester) async {
      await play(tester, [
        [_playlist('a.test', 'fr', 'French')],
      ]);
      // French isn't the viewer's language, but nothing else is there: Auto
      // takes it. The engine never hears of the playlist.
      expect(inSource(), isEmpty);
      expect(added(), ['subtitle:$_joined']);
      expect(parseSubtitles(folder.written.single), const [
        SubtitleCue(
          start: Duration(seconds: 1),
          end: Duration(seconds: 2),
          spans: [SubtitleSpan('One')],
        ),
        SubtitleCue(
          start: Duration(seconds: 11),
          end: Duration(seconds: 12),
          spans: [SubtitleSpan('Two', italic: true)],
        ),
      ]);
      expect(files(tester).tracks, isEmpty, reason: 'the engine lists it now');
      final track = engine.tracks.single;
      expect((track.label, track.language), ('French', 'fr'));
      expect(track.selected, isTrue);
      await leave(tester);
      expect(folder.deleted, isTrue);
    },
  );

  testWidgets(
    'is drawn by the app while its parts still come',
    variant: texturePlatform,
    (tester) async {
      held = Completer<void>();
      await play(tester, [
        [_playlist('a.test', 'en', 'English')],
      ]);
      expect(files(tester).active?.label, 'English');
      expect(files(tester).timeline.cues.single.text, 'One');
      expect(added(), isEmpty);
      held!.complete();
      await settle(tester);
      expect(added(), ['subtitle:$_joined']);
      expect(files(tester).active, isNull);
      await leave(tester);
    },
  );

  testWidgets(
    'is drawn by the app until a part that failed is there too',
    variant: texturePlatform,
    (tester) async {
      lost = true;
      await play(tester, [
        [_playlist('a.test', 'en', 'English')],
      ]);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(files(tester).timeline.cues.single.text, 'One');
      expect(added(), isEmpty, reason: 'the engine would keep the gap');

      lost = false;
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(added(), ['subtitle:$_joined']);
      expect(parseSubtitles(folder.written.single), hasLength(2));
      expect(files(tester).active, isNull);
      await leave(tester);
    },
  );

  testWidgets(
    'stays off when the viewer turns it off before it is complete',
    variant: texturePlatform,
    (tester) async {
      held = Completer<void>();
      await play(tester, [
        [_playlist('a.test', 'en', 'English')],
      ]);
      await session(tester).trackActions.disableSubtitles();
      held!.complete();
      await settle(tester);
      expect(added(), isEmpty);
      expect(files(tester).active, isNull);
      expect(files(tester).tracks, hasLength(1));
      await leave(tester);
    },
  );

  testWidgets(
    "says so when the one the viewer picked can't be had",
    variant: texturePlatform,
    (tester) async {
      gone = true;
      await play(tester, [
        [_playlist('a.test', 'fr', 'French')],
      ]);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final said = find.text(l10n.playerSubtitlesNotLoaded);
      expect(said, findsNothing, reason: 'Auto had asked for it, not they');
      final actions = session(tester).trackActions;
      final track = files(tester).tracks.single;

      expect(await actions.selectSideCar(track), isFalse);
      await settle(tester);
      expect(said, findsOneWidget);
      expect(files(tester).active, isNull);
      await leave(tester);
    },
  );

  for (final (other, goOn) in <(String, Future<void> Function(PlayerSession))>[
    ('none', (session) => session.trackActions.disableSubtitles()),
    (
      'one of the film',
      (session) =>
          session.trackActions.selectSubtitle(session.engine.tracks.last),
    ),
  ]) {
    testWidgets(
      'says nothing of one that cannot be had once the viewer has picked $other',
      variant: texturePlatform,
      (tester) async {
        gone = true;
        await play(tester, [
          [_playlist('a.test', 'fr', 'French')],
        ]);
        engine.setTracks([
          const TrackInfo(
            ref: TrackRef(TrackType.text, 'own'),
            label: 'Own',
            language: 'en',
          ),
        ]);
        await settle(tester);
        later = Completer<void>();
        final shown = session(tester).trackActions
            .selectSideCar(files(tester).tracks.single);
        await settle(tester);
        await goOn(session(tester));
        await settle(tester);
        later!.complete();
        expect(await shown, isFalse);
        await settle(tester);
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(find.text(l10n.playerSubtitlesNotLoaded), findsNothing);
        await leave(tester);
      },
    );
  }

  testWidgets(
    "stays the app's to draw when the engine does not take the file",
    variant: texturePlatform,
    (tester) async {
      engine.canReadSubtitles = false;
      await play(tester, [
        [_playlist('a.test', 'en', 'English')],
      ]);
      expect(added(), ['subtitle:$_joined']);
      expect(files(tester).active?.label, 'English');
      expect(files(tester).timeline.cues, hasLength(2));

      // What the film puts on by itself goes off under it, as ever.
      engine
        ..calls.clear()
        ..setTracks(const [
          TrackInfo(
            ref: TrackRef(TrackType.text, 'inside'),
            label: 'Spanish',
            language: 'es',
            selected: true,
          ),
        ]);
      await report(tester, engine);
      await settle(tester);
      expect(engine.calls, contains('track:text:off'));
      expect(added(), isEmpty, reason: 'it was asked once');
      await leave(tester);
    },
  );

  testWidgets(
    'goes along as a file when the source is opened again',
    variant: texturePlatform,
    (tester) async {
      await play(tester, [
        [
          _playlist('a.test', 'en', 'English'),
          _playlist('a.test', 'fr', 'French'),
        ],
      ], check: answeringCheck);
      expect(added(), ['subtitle:$_joined']);
      final asked = fetched.length;
      engine.fail(FailureKind.network);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine), hasLength(2));
      expect(inSource(), [_joined]);
      expect(files(tester).tracks.map((track) => track.label), ['French']);
      await firstFrame(tester, engine);
      expect(fetched, hasLength(asked), reason: 'nothing is read twice');
      expect(added(), hasLength(1));
      await leave(tester);
    },
  );

  testWidgets(
    "is chosen on the next source's copy when it was picked before",
    variant: texturePlatform,
    (tester) async {
      await play(tester, [
        [_playlist('a.test', 'fr', 'French')],
        [
          _playlist('b.test', 'en', 'English'),
          _playlist('b.test', 'fr', 'Français'),
        ],
      ]);
      expect(engine.tracks.last.label, 'French');
      await session(tester).trackActions.selectSubtitle(engine.tracks.last);
      await report(tester, engine);
      await settle(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, startsWith('open:https://b.test/film.mp4'));
      expect(inSource(), isEmpty, reason: 'the file is the other copy');
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.audio, 'sound'),
          label: 'English',
          selected: true,
        ),
      ]);
      await firstFrame(tester, engine);
      expect(added().last, 'subtitle:file:///subtitles/2.vtt');
      expect(engine.tracks.last.label, 'Français');
      await leave(tester);
    },
  );

  testWidgets(
    'leaves a language to the plain file that the engine has for it',
    variant: texturePlatform,
    (tester) async {
      await play(tester, [
        [
          _playlist('a.test', 'en', 'English'),
          SubtitleFile(
            url: 'https://a.test/en.srt',
            label: 'English',
            lang: 'en',
          ),
        ],
      ]);
      expect(inSource(), ['https://a.test/en.srt']);
      // The film plays, and the engine hasn't listed the file yet.
      expect(files(tester).active, isNull);
      expect(fetched, isEmpty);
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.text, 'file'),
          label: 'English',
          language: 'en',
          flags: {TrackFlag.external},
        ),
      ]);
      await report(tester, engine);
      await settle(tester);
      expect(engine.calls, contains('track:text:file'));
      expect(fetched, isEmpty);
      await leave(tester);
    },
  );
}
