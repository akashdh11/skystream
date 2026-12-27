/// On Windows the folder for downloads can be on another machine. The app's own
/// copy plays from there; a file there that an extension names is never opened,
/// for Windows offers that machine the person's sign-in.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/playback_source_mapping.dart'
    show debugHasWindowsPaths;
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;

import '../../../support/fake_title_downloads.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _film = r'\\nas\films\one.mkv';
const _lines = r'\\nas\films\one.en.srt';
const _next = r'\\nas\films\two.mkv';

final _copy = [
  StreamResult(
    url: _film,
    source: 'Downloaded',
    subtitles: [SubtitleFile(url: _lines, label: 'English')],
  ),
];

final _one = Episode(
  name: 'One',
  url: 'https://site.test/1',
  season: 1,
  episode: 1,
);
final _two = Episode(
  name: 'Two',
  url: 'https://site.test/2',
  season: 1,
  episode: 2,
);
final _three = Episode(
  name: 'Three',
  url: 'https://site.test/3',
  season: 1,
  episode: 3,
);
final _show = MultimediaItem(
  title: 'Show',
  url: 'https://site.test/show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: [_one, _two, _three],
);

void main() {
  late FakePlayerEngine engine;
  late _Machines machines;
  late _Plugin plugin;
  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    plugin = _Plugin();
    debugHasWindowsPaths = true;
    IOOverrides.global = machines = _Machines();
  });
  tearDown(() {
    IOOverrides.global = null;
    debugHasWindowsPaths = null;
    removeEngineMocks();
  });

  Future<void> play(
    WidgetTester tester, {
    required bool isSavedCopy,
    FakeTitleDownloads? saved,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      item: _show,
      episode: _one,
      videoUrl: _one.url,
      preloadedStreams: _copy,
      isSavedCopy: isSavedCopy,
      overrides: [
        activeProviderProvider.overrideWithValue(plugin),
        titleDownloadsProvider.overrideWithValue(saved ?? FakeTitleDownloads()),
      ],
    );
    await settle(tester);
  }

  testWidgets("the app's own copy plays, with the subtitles beside it", (
    tester,
  ) async {
    await play(tester, isSavedCopy: true);
    final source = engine.lastSource! as LocalSource;
    expect(source.uri, Uri.parse('file://nas/films/one.mkv'));
    expect(
      source.subtitles.single.uri,
      Uri.parse('file://nas/films/one.en.srt'),
    );
    expect(plugin.asked, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the same file is not opened for an extension', (tester) async {
    await play(tester, isSavedCopy: false);
    expect(opens(engine), isEmpty);
    expect(machines.looked, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("the next episode's copy plays from there as well, and an "
      "extension's link after it does not", (tester) async {
    await play(
      tester,
      isSavedCopy: true,
      saved: FakeTitleDownloads()
        ..save(DownloadId.of(_show, _two), const DownloadedCopy(path: _next)),
    );
    Future<void> playOut() async {
      await firstFrame(tester, engine);
      await report(tester, engine, position: filmLength);
      engine.end();
      await settle(tester);
      await passSecond(tester);
    }

    await playOut();
    expect(
      (engine.lastSource! as LocalSource).uri,
      Uri.parse('file://nas/films/two.mkv'),
    );
    // The extension names what the app had saved of the first one.
    engine.calls.clear();
    await playOut();
    expect(plugin.asked, [_three.url]);
    expect(opens(engine), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  group('Retry after the copy would not play', () {
    Future<void> retry(WidgetTester tester) async {
      await play(tester, isSavedCopy: true);
      engine.fail(FailureKind.source);
      await settle(tester);
      engine.calls.clear();
      await tester.tap(find.text(AppLocalizationsEn().playerStartupTryAgain));
      await settle(tester);
    }

    testWidgets('opens it again while it is there', (tester) async {
      machines.answer = () async => true;
      await retry(tester);
      expect(machines.looked, [_film]);
      expect(opens(engine).single, startsWith('open:file://nas/films/one.mkv'));
      expect(plugin.asked, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('asks for links when its machine is off', (tester) async {
      machines.answer = () => Completer<bool>().future;
      await retry(tester);
      expect(opens(engine), isEmpty);
      expect(plugin.asked, isEmpty, reason: 'it may still answer');
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(plugin.asked, [_one.url]);
      // The extension names the same file: it is the app's no longer.
      expect(opens(engine), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('and says nothing once another episode was picked', (
      tester,
    ) async {
      final answer = Completer<bool>();
      machines.answer = () => answer.future;
      await retry(tester);
      unawaited(playerHooks(tester).debugSession.pickEpisode(_two));
      answer.complete(false);
      await settle(tester);
      expect(plugin.asked, [_two.url]);
      await tester.pumpWidget(const SizedBox());
    });
  });
}

/// An extension that names the app's own file.
class _Plugin extends SkyStreamProvider {
  final asked = <String>[];

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async {
    asked.add(url);
    return const [StreamResult(url: _film, source: 'Main')];
  }
}

/// The files on other machines, and which of them were looked for.
final class _Machines extends IOOverrides {
  Future<bool> Function() answer = () async => true;
  final looked = <String>[];

  @override
  File createFile(String path) {
    if (!path.startsWith(r'\\')) return super.createFile(path);
    looked.add(path);
    return _File(() => answer());
  }
}

final class _File extends Fake implements File {
  _File(this.answer);
  final Future<bool> Function() answer;

  @override
  Future<bool> exists() => answer();
}
