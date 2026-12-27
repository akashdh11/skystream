/// What the viewer chose of the subtitles goes along to each next source of the
/// film, whatever it lists, and however late: a language, or none at all.
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/panel_finders.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _three = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mkv', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mkv', source: 'B 1080p'),
  StreamResult(url: 'https://c.test/film.mkv', source: 'C 1080p'),
];

/// The file the viewer picks on this device.
final class _Picked extends PlatformFile {
  @override
  Uri get uri => Uri.file('/subs/mine.srt');

  @override
  String get name => 'mine.srt';

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not needed: ${invocation.memberName}');
}

final class _Picker extends FilePickerPlatform {
  /// What its window was called.
  String? title;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    title = dialogTitle;
    return _Picked();
  }
}

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  const film = TrackInfo(
    ref: TrackRef(TrackType.audio, 'film'),
    label: '',
    language: 'ja',
    selected: true,
  );
  TrackInfo text(String id, String language, {bool on = false}) => TrackInfo(
    ref: TrackRef(TrackType.text, id),
    label: id,
    language: language,
    selected: on,
  );

  /// The subtitles the engine was asked for since the last look.
  List<String> asked() {
    final tracks = [
      for (final call in engine.calls)
        if (call.startsWith('track:text:')) call.substring(11),
    ];
    engine.calls.clear();
    return tracks;
  }

  /// The engine lists the film's sound and [subtitles], and plays on.
  Future<void> list(WidgetTester tester, List<TrackInfo> subtitles) async {
    engine.setTracks([film, ...subtitles]);
    await settle(tester);
    await report(tester, engine, position: const Duration(seconds: 2));
    await settle(tester);
  }

  /// The first source plays, with [subtitles].
  Future<void> play(WidgetTester tester, List<TrackInfo> subtitles) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      preloadedStreams: _three,
      overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
    );
    await firstFrame(tester, engine);
    await list(tester, subtitles);
    engine.calls.clear();
  }

  /// The source is gone, and the next one has its picture.
  Future<void> nextSource(WidgetTester tester) async {
    engine.calls.clear();
    engine.fail(FailureKind.source);
    await settle(tester);
    expect(opens(engine), hasLength(1));
    await firstFrame(tester, engine);
    engine.calls.clear();
  }

  Future<void> openSubtitles(WidgetTester tester) async {
    await revealPlayerControls(tester);
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    // The tests' letters are wide: the tab may lie beyond the panel's edge.
    await tester.ensureVisible(find.text(l10n.subtitles));
    await settle(tester);
    await tester.tap(find.text(l10n.subtitles));
    await settle(tester);
  }

  Future<void> closePanel(WidgetTester tester) async {
    await sendBack(tester);
    await settle(tester);
    expect(find.byKey(PlayerKeys.panel), findsNothing);
  }

  /// Presses the row that says [name] in the Subtitles tab.
  Future<void> pick(WidgetTester tester, String name) async {
    await openSubtitles(tester);
    await tester.tap(panelText(name));
    await settle(tester);
    await closePanel(tester);
  }

  /// A film whose viewer has picked French.
  Future<void> playFrench(WidgetTester tester) async {
    await play(tester, [text('french', 'fr')]);
    await pick(tester, 'french');
    await list(tester, [text('french', 'fr', on: true)]);
  }

  testWidgets(
    'none, picked by hand, is none on the next source too, also when Auto had '
    'put one on',
    variant: texturePlatform,
    (tester) async {
      await play(tester, [text('english', 'en')]);
      await list(tester, [text('english', 'en', on: true)]);
      await pick(tester, l10n.off);
      expect(asked(), ['off']);
      await list(tester, [text('english', 'en')]);

      await nextSource(tester);
      await list(tester, [text('eng', 'en')]);
      expect(asked(), isEmpty);
      await list(tester, [text('eng', 'en', on: true)]);
      expect(asked(), ['off'], reason: 'the engine had put it on by itself');
    },
  );

  testWidgets(
    'subtitles that the engine gives up go back, and the viewer reads why',
    variant: texturePlatform,
    (tester) async {
      await play(tester, [
        text('english', 'en', on: true),
        text('dutch', 'nl'),
      ]);
      await pick(tester, 'dutch');
      expect(asked(), ['dutch']);
      await list(tester, [
        text('english', 'en'),
        text('dutch', 'nl', on: true),
      ]);
      expect(find.text(l10n.playerSubtitlesNotLoaded), findsNothing);
      await list(tester, [
        text('english', 'en', on: true),
        text('dutch', 'nl'),
      ]);
      expect(find.text(l10n.playerSubtitlesNotLoaded), findsOneWidget);
      expect(asked(), isEmpty);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(find.text(l10n.playerSubtitlesNotLoaded), findsNothing);
    },
  );

  // The panel stays up over a change of the source.
  for (final up in [false, true]) {
    final since = up ? ', in a panel that was up as the source failed' : '';

    /// The source of a French film fails, and the next one lists [subtitles],
    /// but no French yet. The viewer presses the row that says [name].
    Future<void> pickOnTheNext(
      WidgetTester tester,
      List<TrackInfo> subtitles,
      String name,
    ) async {
      await playFrench(tester);
      if (up) await openSubtitles(tester);
      await nextSource(tester);
      await list(tester, subtitles);
      if (!up) await openSubtitles(tester);
      engine.calls.clear();
      await tester.tap(panelText(name));
      await settle(tester);
      await closePanel(tester);
    }

    testWidgets(
      'none, picked while the old language is still to come$since, stays none',
      variant: texturePlatform,
      (tester) async {
        await pickOnTheNext(tester, [text('german', 'de')], l10n.off);
        expect(asked(), ['off']);
        await list(tester, [text('german', 'de'), text('fr', 'fr')]);
        expect(asked(), isEmpty);
      },
    );

    testWidgets(
      'another one, picked while the old language is still to come$since, '
      'stays on',
      variant: texturePlatform,
      (tester) async {
        await pickOnTheNext(tester, [text('german', 'de')], 'german');
        expect(asked(), ['german']);
        await list(tester, [text('german', 'de', on: true), text('fr', 'fr')]);
        expect(asked(), isEmpty);

        await nextSource(tester);
        await list(tester, [text('fr', 'fr'), text('de', 'de')]);
        expect(asked(), ['de']);
      },
    );
  }

  testWidgets(
    'a language skips a source that failed before it had listed any',
    variant: texturePlatform,
    (tester) async {
      await playFrench(tester);
      await nextSource(tester);
      await list(tester, const []);
      await nextSource(tester);
      await list(tester, [text('en', 'en'), text('fr', 'fr')]);
      expect(asked(), ['fr']);
    },
  );

  testWidgets(
    'a language that nobody picked comes after the app\'s own',
    variant: texturePlatform,
    (tester) async {
      await play(tester, [text('french', 'fr', on: true)]);
      await nextSource(tester);
      await list(tester, [text('fr', 'fr'), text('en', 'en')]);
      expect(asked(), isEmpty, reason: 'the engine puts it on by itself');
      final wanted = engine.lastPreferences!.subtitleLanguages;
      expect(wanted, containsAllInOrder(['en', 'fr']));
    },
  );

  testWidgets(
    'a look into the panel takes no language away that is still to come',
    variant: texturePlatform,
    (tester) async {
      await playFrench(tester);
      await nextSource(tester);
      await list(tester, const []);
      await openSubtitles(tester);
      await closePanel(tester);
      await list(tester, [text('fr', 'fr')]);
      expect(asked(), ['fr']);
    },
  );

  for (final reads in [true, false]) {
    testWidgets(
      'a file from this device ${reads ? 'takes the place of the subtitle '
                'picked before, which is no loss' : "that can't be read is told"}',
      variant: texturePlatform,
      (tester) async {
        final before = FilePickerPlatform.instance;
        final picker = FilePickerPlatform.instance = _Picker();
        addTearDown(() => FilePickerPlatform.instance = before);
        await play(tester, [
          text('english', 'en', on: true),
          text('dutch', 'nl'),
        ]);
        await pick(tester, 'dutch');
        await list(tester, [
          text('english', 'en'),
          text('dutch', 'nl', on: true),
        ]);

        engine.canReadSubtitles = reads;
        await openSubtitles(tester);
        await tester.ensureVisible(panelRow(l10n.loadSubtitleFile));
        await tester.pump();
        await tester.tap(panelRow(l10n.loadSubtitleFile));
        await settle(tester);
        // Not the package's own name, which Linux shows without one.
        expect(picker.title, l10n.loadSubtitleFile);
        expect(engine.calls, contains('subtitle:file:///subs/mine.srt'));
        expect(
          engine.tracks.lastWhere((track) => track.selected).label,
          reads ? 'mine.srt' : 'dutch',
        );
        expect(
          find.text(l10n.playerSubtitlesNotLoaded),
          reads ? findsNothing : findsOneWidget,
        );
      },
    );
  }
}
