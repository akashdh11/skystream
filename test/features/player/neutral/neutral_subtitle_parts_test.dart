/// A subtitle playlist while its parts still come, where the engine draws the
/// controls in a window of its own: the app can't draw the lines over the film
/// there, so the engine gets what is here early.
library;

import 'dart:async' show Completer, unawaited;
import 'dart:convert';

import 'package:clock/clock.dart' show clock;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/subtitle_folder.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/subtitle_cues.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

/// Files in memory, by their addresses.
class _Folder implements SubtitleFolder {
  final Map<Uri, String> files = {};

  /// How often one was written.
  int writes = 0;

  @override
  Future<Uri> write(String text, {Uri? over}) async {
    writes++;
    final address = over ?? Uri.parse('file:///subtitles/${files.length}.vtt');
    files[address] = text;
    return address;
  }

  @override
  Future<void> delete() async => files.clear();
}

/// The film's ninety minutes in parts of ten seconds.
const _parts = 540;

/// A file of the viewer's own.
final _own = Uri.parse('file:///own.srt');
const _playlist = 'https://site.test/en/index.m3u8';
final _address = Uri.parse(_playlist);

/// The time at which part [number] begins, and so many seconds [later].
String _time(int number, {int later = 0}) {
  final time = Duration(seconds: number * 10 + later);
  String two(int value) => '${value % 60}'.padLeft(2, '0');
  return '${two(time.inHours)}:${two(time.inMinutes)}:${two(time.inSeconds)}.000';
}

void main() {
  late FilmSession film;
  late _Folder folder;

  /// How long the server takes for an answer, and the parts it hasn't got.
  late Duration takes;
  late Set<int> lost;

  /// How many there are.
  late int parts;

  /// The place in the film.
  late Duration at;

  /// Each part has a line of its own.
  Future<List<int>?> serve(Uri url, Map<String, String>? headers) async {
    await Future<void>.delayed(takes);
    if (url == _address) {
      return utf8.encode(
        '#EXTM3U\n#EXT-X-TARGETDURATION:10\n'
        '${[for (var i = 0; i < parts; i++) '#EXTINF:10,\n$i.vtt\n'].join()}'
        '#EXT-X-ENDLIST\n',
      );
    }
    final number = int.parse(url.pathSegments.last.split('.').first);
    if (lost.contains(number)) return null;
    return utf8.encode(
      'WEBVTT\n\n${_time(number)} --> ${_time(number, later: 5)}\n'
      'Part $number\n',
    );
  }

  setUp(() {
    installEngineMocks();
    folder = _Folder();
    takes = const Duration(milliseconds: 100);
    lost = {};
    parts = _parts;
    at = Duration.zero;
  });
  tearDown(removeEngineMocks);

  void make({
    bool ownWindow = true,
    PlayerSettings settings = const PlayerSettings(),
  }) => film = FilmSession(
    PlayerFormFactor.desktop,
    settings: settings,
    capabilities: FakePlayerEngine.everything.copyWith(
      ownsWindow: ownWindow,
      controlsDrawnByEngine: ownWindow,
    ),
    links: [
      for (final host in ['a', 'b'])
        StreamResult(
          url: 'https://$host.test/film.mp4',
          source: host,
          subtitles: [
            SubtitleFile(url: _playlist, label: 'English', lang: 'en'),
          ],
        ),
    ],
    served: serve,
    overrides: [subtitleFolderProvider.overrideWithValue(() => folder)],
  )..make();

  SideCarSubtitles files() => film.session.tracks.sideCars;

  /// How often the engine was given the subtitle.
  int given() => film.callsOf('subtitle').length;

  /// The numbers of the parts in the newest file, which the engine has.
  Set<int> has() => {
    for (final cue in parseSubtitles(folder.files.values.last)!)
      cue.start.inSeconds ~/ 10,
  };

  Iterable<TrackInfo> texts() =>
      film.engine.tracks.where((track) => track.ref.type == TrackType.text);
  bool isOn() => texts().any((track) => track.selected);

  /// The engine takes its time with the next subtitle. What this returns ends
  /// that.
  void Function({bool andNext}) holdUp() {
    final gate = Completer<void>();
    film.engine.onAddSubtitle = () => gate.future;
    return ({andNext = true}) {
      if (andNext) film.engine.onAddSubtitle = null;
      gate.complete();
    };
  }

  /// Picks the playlist by hand.
  void pick() =>
      unawaited(film.session.trackActions.selectSideCar(files().tracks.single));

  /// The film goes on for [time], with a report every second.
  Future<void> playOn(WidgetTester tester, Duration time) async {
    for (final end = at + time; at < end; at += const Duration(seconds: 1)) {
      await report(tester, film.engine, position: at);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Until the engine was given it so many [times]. Answers how long that took.
  Future<Duration> waitForLines(WidgetTester tester, {int times = 1}) async {
    final since = clock.now();
    while (given() < times) {
      await report(tester, film.engine, position: at);
      for (var i = 0; i < 20 && given() < times; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        at += const Duration(milliseconds: 50);
      }
      if (clock.now().difference(since) > const Duration(minutes: 5)) {
        fail('the engine was given it ${given()} times');
      }
    }
    return clock.now().difference(since);
  }

  /// Opens the film, whose subtitle Auto takes. Answers how long the engine
  /// waited for it.
  Future<Duration> begin(WidgetTester tester) async {
    film.session.start();
    await tester.pump(const Duration(milliseconds: 50));
    return waitForLines(tester);
  }

  /// Until nothing more is fetched.
  Future<void> waitForAll(WidgetTester tester) async {
    await playOn(tester, const Duration(seconds: 30));
    await settle(tester);
  }

  for (final ms in [60, 100]) {
    testWidgets('its lines are there within five seconds at $ms ms an answer, '
        'and all of them later', (tester) async {
      takes = Duration(milliseconds: ms);
      make();
      expect(await begin(tester), lessThan(const Duration(seconds: 5)));
      expect(has(), containsAll([for (var i = 0; i < 60; i++) i]));
      expect(has().length, lessThan(_parts ~/ 2));
      await settle(tester);
      // The engine lists it, and it is on.
      expect(texts().single.label, 'English');
      expect(isOn(), isTrue);
      expect(files().tracks, isEmpty);
      expect(files().active, isNull);
      // A next open takes only a whole one along.
      expect(film.session.tracks.joinedFor(_address), isNull);

      final before = film.engine.tracks;
      final listed = film.session.playback.value.trackRevision;
      await waitForAll(tester);
      expect(has(), hasLength(_parts));
      expect(given(), 2);
      expect(film.engine.tracks, before);
      expect(film.session.playback.value.trackRevision, listed);
      expect(film.session.tracks.joinedFor(_address), isNotNull);
      expect(files().lent, isEmpty);
      expect(film.engine.calls, isNot(contains('track:text:off')));
      expect(opens(film.engine), hasLength(1));
      await film.dispose(tester);
    });
  }

  testWidgets('picked in the middle it begins with the lines from there', (
    tester,
  ) async {
    make(settings: const PlayerSettings(subtitleDefault: SubtitleDefault.off));
    at = const Duration(minutes: 40);
    await film.play(tester, from: at);
    at += const Duration(seconds: 1);
    expect(given(), 0);
    pick();
    expect(await waitForLines(tester), lessThan(const Duration(seconds: 5)));
    expect(has(), containsAll([for (var i = 240; i < 300; i++) i]));
    expect(has(), isNot(contains(200)));
    await waitForAll(tester);
    expect((given(), has().length), (2, _parts));
    await film.dispose(tester);
  });

  testWidgets('another engine gets it only when it is whole', (tester) async {
    make(ownWindow: false);
    film.session.start();
    await settle(tester);
    await playOn(tester, const Duration(seconds: 6));
    expect(files().active, isNotNull);
    expect(files().timeline.cues, isNotEmpty);
    expect(given(), 0);
    await waitForAll(tester);
    expect(given(), 1);
    expect(has(), hasLength(_parts));
    await film.dispose(tester);
  });

  testWidgets('off stays off while the rest comes, and it is whole then', (
    tester,
  ) async {
    make();
    await begin(tester);
    await settle(tester);
    await film.session.trackActions.disableSubtitles();
    film.engine.setTracks([
      for (final track in film.engine.tracks) track.withSelected(false),
    ]);
    await waitForAll(tester);
    expect(isOn(), isFalse);
    expect(texts(), hasLength(1));
    expect(files().active, isNull);
    expect(has(), hasLength(_parts));
    await film.dispose(tester);
  });

  testWidgets('off before the engine has any of it leaves it with the app', (
    tester,
  ) async {
    make();
    film.session.start();
    await settle(tester);
    await film.session.trackActions.disableSubtitles();
    await waitForAll(tester);
    expect(given(), 0);
    pick();
    await waitForLines(tester);
    await waitForAll(tester);
    expect(has(), hasLength(_parts));
    expect(isOn(), isTrue);
    await film.dispose(tester);
  });

  testWidgets('a jump brings the lines of the new place next', (tester) async {
    make();
    await begin(tester);
    at = const Duration(minutes: 70);
    expect(
      await waitForLines(tester, times: 2),
      lessThan(const Duration(seconds: 5)),
    );
    expect(has(), containsAll([for (var i = 420; i < 480; i++) i]));
    expect(has(), hasLength(lessThan(_parts)));
    await waitForAll(tester);
    expect((given(), has().length), (3, _parts));
    await film.dispose(tester);
  });

  testWidgets('a jump inside what the engine has costs nothing', (
    tester,
  ) async {
    make();
    await begin(tester);
    at = const Duration(minutes: 5);
    await waitForAll(tester);
    expect((given(), has().length), (2, _parts));
    await film.dispose(tester);
  });

  testWidgets('a slow server fills it in steps that are worth it', (
    tester,
  ) async {
    takes = const Duration(seconds: 5);
    make();
    // The list and the first part.
    expect(await begin(tester), lessThan(const Duration(seconds: 11)));
    await playOn(tester, const Duration(minutes: 13));
    expect(has(), hasLength(_parts));
    // Four of them in the first half minute, while it hardly has a line ahead.
    expect(given(), lessThanOrEqualTo(7));
    await film.dispose(tester);
  });

  testWidgets('the engine gets it without a part that is lost, and with it '
      'once that has come', (tester) async {
    lost = {20};
    make();
    // It ends at the lost part, three minutes on.
    expect(await begin(tester), lessThan(const Duration(seconds: 5)));
    await playOn(tester, const Duration(seconds: 20));
    at = const Duration(seconds: 170);
    await playOn(tester, const Duration(seconds: 2));
    expect(has(), hasLength(_parts - 1));
    expect(isOn(), isTrue);
    expect(film.session.tracks.joinedFor(_address), isNull);
    lost = {};
    await playOn(tester, const Duration(seconds: 40));
    expect(has(), hasLength(_parts));
    expect(isOn(), isTrue);
    expect(texts(), hasLength(1));
    expect(film.session.tracks.joinedFor(_address), isNotNull);
    await film.dispose(tester);
  });

  testWidgets('without the first part, which may set the clock, it waits', (
    tester,
  ) async {
    lost = {0};
    make();
    film.session.start();
    await settle(tester);
    await playOn(tester, const Duration(seconds: 25));
    expect(files().timeline.cues, hasLength(_parts - 1));
    expect(given(), 0);
    lost = {};
    await playOn(tester, const Duration(seconds: 40));
    expect((given(), has().length), (1, _parts));
    await film.dispose(tester);
  });

  testWidgets('a short one is given once', (tester) async {
    parts = 20;
    make();
    await begin(tester);
    await waitForAll(tester);
    expect((given(), folder.writes, has().length), (1, 1, 20));
    expect(isOn(), isTrue);
    await film.dispose(tester);
  });

  testWidgets('a film that opens again meanwhile gets it again, and whole', (
    tester,
  ) async {
    make();
    await begin(tester);
    film.engine.fail(FailureKind.source);
    await settle(tester);
    expect(opens(film.engine), hasLength(2));
    expect(film.engine.lastSource!.subtitles, isEmpty);
    expect(files().lent, isEmpty);
    film.engine.setTracks(const [
      TrackInfo(
        ref: TrackRef(TrackType.audio, 'sound'),
        label: 'English',
        selected: true,
      ),
    ]);
    await waitForLines(tester, times: given() + 1);
    await waitForAll(tester);
    expect(isOn(), isTrue);
    expect(texts(), hasLength(1));
    expect(film.session.tracks.joinedFor(_address), isNotNull);
    await film.dispose(tester);
  });

  testWidgets('an engine that will not take a part of it gets the whole', (
    tester,
  ) async {
    make();
    film.engine.canReadSubtitles = false;
    await begin(tester);
    await playOn(tester, const Duration(seconds: 3));
    expect(files().active, isNotNull);
    expect(given(), 1);
    film.engine.canReadSubtitles = true;
    await waitForAll(tester);
    expect(given(), 2);
    expect(isOn(), isTrue);
    expect(files().tracks, isEmpty);
    await film.dispose(tester);
  });

  testWidgets('an engine that will not take the whole is asked once more when '
      'it runs short of lines', (tester) async {
    make();
    await begin(tester);
    await settle(tester);
    film.engine.canReadSubtitles = false;
    await waitForAll(tester);
    expect(given(), 2);
    expect(film.session.tracks.joinedFor(_address), isNull);
    film.engine.canReadSubtitles = true;
    at = const Duration(minutes: 80);
    await playOn(tester, const Duration(seconds: 5));
    expect((given(), has().length), (3, _parts));
    expect(isOn(), isTrue);
    expect(film.session.tracks.joinedFor(_address), isNotNull);
    expect(files().lent, isEmpty);
    await film.dispose(tester);
  });

  group('while the engine is about to take it,', () {
    testWidgets('off wins', (tester) async {
      make();
      final letGo = holdUp();
      await begin(tester);
      await film.session.trackActions.disableSubtitles();
      letGo();
      await waitForAll(tester);
      expect(texts(), hasLength(1));
      expect(isOn(), isFalse);
      expect(film.callsOf('track'), ['text:off']);
      expect(has(), hasLength(_parts));
      await film.dispose(tester);
    });

    for (final isOffFirst in [false, true]) {
      testWidgets(
        'picked ${isOffFirst ? 'again after off' : 'once more'} it is on',
        (tester) async {
          make();
          final letGo = holdUp();
          await begin(tester);
          if (isOffFirst) await film.session.trackActions.disableSubtitles();
          pick();
          await tester.pump();
          letGo();
          await settle(tester);
          expect(texts(), hasLength(1));
          expect(film.callsOf('track').last, 'text:${texts().single.ref.id}');
          await film.dispose(tester);
        },
      );
    }

    testWidgets('another pick wins', (tester) async {
      make();
      final letGo = holdUp();
      await begin(tester);
      const inside = TrackInfo(
        ref: TrackRef(TrackType.text, 'inside'),
        label: 'Kannada',
        language: 'kn',
      );
      film.engine.setTracks(const [inside]);
      await film.session.trackActions.selectSubtitle(inside);
      film.engine.setTracks([inside.withSelected(true)]);
      letGo();
      await waitForAll(tester);
      expect(texts().where((track) => track.selected).single.ref, inside.ref);
      expect(film.callsOf('track').last, 'text:inside');
      expect(texts(), hasLength(2));
      await film.dispose(tester);
    });

    testWidgets("a file of the viewer's that can't be read leaves it on", (
      tester,
    ) async {
      make();
      final letGo = holdUp();
      await begin(tester);
      final letGoOfOwn = holdUp();
      final own = film.session.trackActions.addSubtitleFile(_own);
      await tester.pump();
      letGo(andNext: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(texts().single.label, 'English');
      expect(isOn(), isFalse);
      film.engine.canReadSubtitles = false;
      letGoOfOwn();
      expect(await own, isFalse);
      expect(film.callsOf('track').last, 'text:${texts().single.ref.id}');
      await film.dispose(tester);
    });

    testWidgets('a jump gets its lines right after', (tester) async {
      make();
      final letGo = holdUp();
      await begin(tester);
      at = const Duration(minutes: 70);
      await playOn(tester, const Duration(seconds: 5));
      expect(given(), 1);
      letGo();
      await waitForLines(tester, times: 2);
      expect(has(), containsAll([for (var i = 421; i < 480; i++) i]));
      expect(isOn(), isTrue);
      await film.dispose(tester);
    });

    testWidgets('a source that fails leaves the next one with all of it', (
      tester,
    ) async {
      make();
      final letGo = holdUp();
      await begin(tester);
      film.engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(film.engine), hasLength(2));
      letGo();
      await waitForLines(tester, times: 2);
      await waitForAll(tester);
      expect(has(), hasLength(_parts));
      expect((texts().length, isOn()), (1, true));
      await film.dispose(tester);
    });
  });

  testWidgets('while the next source opens its engine gets nothing of the one '
      'before, and the pick stays', (tester) async {
    make(settings: const PlayerSettings(subtitleDefault: SubtitleDefault.off));
    await film.play(tester);
    pick();
    await tester.pump(const Duration(milliseconds: 500));
    final opened = Completer<void>();
    film.engine
      ..onOpen = (() => opened.future)
      ..fail(FailureKind.source);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(opens(film.engine), hasLength(1));
    expect(files().timeline.cues.length, greaterThan(60));
    expect(given(), 0);
    opened.complete();
    await settle(tester);
    await waitForLines(tester);
    await waitForAll(tester);
    expect((texts().length, isOn()), (1, true));
    expect(has(), hasLength(_parts));
    await film.dispose(tester);
  });

  group("the viewer's own file while the lines still come", () {
    setUp(() => takes = const Duration(seconds: 1));

    testWidgets('is what is on then', (tester) async {
      make();
      film.session.start();
      await settle(tester);
      expect(files().active, isNotNull);
      expect(await film.session.trackActions.addSubtitleFile(_own), isTrue);
      await waitForAll(tester);
      expect(given(), 1);
      expect(texts().single.ref.id, '$_own');
      expect(isOn(), isTrue);
      expect(film.callsOf('track'), isEmpty);
      await film.dispose(tester);
    });

    testWidgets('leaves it on when the engine cannot read that', (
      tester,
    ) async {
      make();
      film.engine.canReadSubtitles = false;
      film.session.start();
      await settle(tester);
      expect(await film.session.trackActions.addSubtitleFile(_own), isFalse);
      film.engine.canReadSubtitles = true;
      expect(files().active, isNotNull);
      await waitForLines(tester, times: 2);
      await settle(tester);
      expect(texts().single.label, 'English');
      expect(isOn(), isTrue);
      await film.dispose(tester);
    });
  });
}
