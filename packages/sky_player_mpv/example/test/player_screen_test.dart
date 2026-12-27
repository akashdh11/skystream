import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_player_mpv_example/log_view.dart';
import 'package:sky_player_mpv_example/parts.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support.dart';

void main() {
  // A press that hits nothing fails.
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);

  /// A film is up, with a track of each kind and a second subtitle.
  Future<void> play(WidgetTester tester, RecordingEngine engine) async {
    engine.fake
      ..becomeReady(duration: const Duration(minutes: 1))
      ..setTracks(const [
        TrackInfo(ref: TrackRef(TrackType.video, 'v1'), label: '1080p'),
        TrackInfo(ref: TrackRef(TrackType.audio, 'a1'), label: 'English'),
        TrackInfo(ref: TrackRef(TrackType.text, 's1'), label: 'English'),
        TrackInfo(ref: TrackRef(TrackType.text, 's2'), label: 'Spanish'),
      ]);
    await tester.settle();
  }

  testWidgets('every method of the port has a control', (tester) async {
    final methods = methodsOfPort('player_engine.dart', 'PlayerEngine');
    expect(methods, containsAll(['open', 'setVideoTransform', 'dispose']));

    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    // The screen itself shows it.
    expect(engine.called, contains(#buildSurface));
    await tester.type('address', 'https://example.org/film.mkv');
    await tester.type('subtitle', 'https://example.org/film.srt');

    // `dispose` comes last in the port, and has to here.
    expect(methods.last, 'dispose');
    for (final method in methods.where((it) => it != 'buildSurface')) {
      await play(tester, engine);
      engine.called.clear();
      await tester.use(method);
      expect(engine.called, contains(Symbol(method)), reason: method);
      expect(tester.log, contains(RegExp('call +$method\\(')));
    }
  });

  testWidgets('every method of the window has a control', (tester) async {
    final methods = methodsOfPort('window.dart', 'EngineWindow');
    expect(methods, containsAll(['place', 'hide', 'frame']));

    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    for (final method in methods) {
      await play(tester, engine);
      engine.called.clear();
      await tester.use('window.$method');
      expect(engine.called, contains(Symbol(method)), reason: method);
      expect(tester.log, contains(RegExp('call +window.$method\\(')));
    }
  });

  testWidgets('a refused call shows up in the log', (tester) async {
    final engine = RecordingEngine(const EngineCapabilities(name: 'poor'));
    await tester.showApp(() => engine);
    await tester.use('frameStep');
    expect(engine.called, isNot(contains(#frameStep)), reason: 'it is off');

    await tester.click('ask anyway');
    await tester.use('frameStep');
    expect(engine.called, contains(#frameStep));
    expect(
      tester.log,
      contains(RegExp('refused +frameStep: .*the poor engine has no support')),
    );
  });

  testWidgets('no header value reaches the log', (tester) async {
    const value = 'the-value-of-a-header';
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.type(
      'address',
      'https://someone:$value@example.org/$value/film.mkv?sig=$value#$value',
    );
    await tester.type('headers', 'X-Test: $value\nReferer: https://a.b/$value');
    await tester.click('more');
    await tester.type('ClearKey keys', '${'0' * 32}:${'a1' * 16}');
    for (final method in ['capabilitiesFor', 'preload', 'open']) {
      await tester.use(method);
    }
    final source = engine.fake.lastSource! as RemoteSource;
    expect(source.headers, {
      'X-Test': value,
      'Referer': 'https://a.b/$value',
    }, reason: 'the engine gets them');
    expect(tester.log, contains('X-Test'), reason: 'the names help');

    // An engine shouldn't name them either. This one does.
    engine.fake.send(
      const Failed(
        kind: FailureKind.expired,
        message: 'HTTP 403 for https://example.org/?sig=$value, sent $value',
      ),
    );
    // (An ArgumentError would only say "Instance of".)
    engine.error = StateError('sent ${source.headers} ${source.clearKeys}');
    expect('${engine.error}', allOf(contains(value), contains('a1a1')));
    await tester.use('open');
    engine.error = null;

    final report = await tester.copyWith('copy all');
    expect(report, contains('refused'));
    expect(report, contains('expired'));
    for (final text in [tester.log, report]) {
      expect(text, isNot(contains(value)));
      expect(text, isNot(contains('a1a1')));
    }
  });

  testWidgets('a header value that is an address stays out, too', (
    tester,
  ) async {
    const value = 'https://a.b/two words';
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.type('address', 'https://example.org/film.mkv');
    await tester.type('headers', 'X-Test: $value');
    await tester.use('open');
    engine.fake.send(
      const Failed(
        kind: FailureKind.unknown,
        message: 'sent X-Test: $value',
        recoverable: true,
      ),
    );
    await tester.settle();
    expect(tester.log, contains('sent X-Test: '));
    expect(tester.log, isNot(contains('words')));
  });

  testWidgets('the clock moves between two snapshots', (tester) async {
    debugMonotonicMicros = 0;
    addTearDown(() => debugMonotonicMicros = null);
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await play(tester, engine);
    var snapshots = 0;
    engine.snapshots.listen((_) => snapshots++);

    expect(tester.fact('clock'), '0:00.000');
    debugMonotonicMicros = 1500 * 1000;
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.fact('clock'), '0:01.500');
    expect(tester.fact('position'), '0:00.000, as last told');
    expect(snapshots, 0);
  });

  testWidgets('dispose and a new engine', (tester) async {
    final engines = <RecordingEngine>[];
    await tester.showApp(() {
      engines.add(RecordingEngine());
      return engines.last;
    });
    await tester.use('setVideoFit');
    await tester.use('dispose');
    expect(engines.single.fake.isDisposed, isTrue);

    await tester.click('ask anyway');
    await tester.use('play');
    expect(tester.log, contains(RegExp('refused +play: .*disposed')));

    await tester.click('a new engine');
    expect(engines, hasLength(2));
    await tester.use('play');
    expect(engines.last.fake.calls, ['play'], reason: 'nothing of the old one');
    engines.last.fake.fail(FailureKind.decoder);
    await tester.settle();
    expect(tester.log, contains('Failed decoder'));
  });

  testWidgets('two quick clicks make one new engine, and dispose the old', (
    tester,
  ) async {
    final engines = <RecordingEngine>[];
    await tester.showApp(() {
      engines.add(RecordingEngine());
      return engines.last;
    });
    final button = find.ancestor(
      of: find.text('a new engine'),
      matching: find.byType(Press),
    );
    final click = tester.widget<Press>(button).onPressed!;
    click();
    click();
    await tester.settle();
    expect(engines, hasLength(2));
    expect(engines.first.fake.isDisposed, isTrue);
    expect(engines.last.fake.isDisposed, isFalse);
  });

  testWidgets('a click on a film of the test server opens it', (tester) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.click('hls/master.m3u8');
    final source = engine.fake.lastSource! as RemoteSource;
    expect('${source.uri}', 'http://127.0.0.1:18981/hls/master.m3u8');
    expect(source.mediaType, MediaType.hls);
  });

  testWidgets('a typed address has nothing of the film clicked before', (
    tester,
  ) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.click('live.ts');
    expect((engine.fake.lastSource! as RemoteSource).isLiveHint, isTrue);
    await tester.type('address', 'https://example.org/film.mkv');
    await tester.use('open');
    expect((engine.fake.lastSource! as RemoteSource).isLiveHint, isNull);
  });

  testWidgets('the log says what the test server refuses', (tester) async {
    await tester.showApp(RecordingEngine.new);
    await tester.click('accept/dash_ck1/manifest.mpd');
    // A widget test gets a 400 from every server.
    expect(
      tester.log,
      endsWith(
        'The test server at http://127.0.0.1:18981: '
        'HTTP 400 for /accept/keys.json',
      ),
    );
  });

  testWidgets(
    'a film opens with its keys, unless another was clicked by then',
    (tester) async {
      final (id, key) = ('0a' * 16, '1b' * 16);
      final server = FakeTestServer('{"dash_ck1": {"$id": "$key"}}');
      final before = HttpOverrides.current;
      HttpOverrides.global = server;
      addTearDown(() => HttpOverrides.global = before);
      final engine = RecordingEngine();
      await tester.showApp(() => engine);
      RemoteSource opened() => engine.fake.lastSource! as RemoteSource;

      await tester.click('accept/dash_ck1/manifest.mpd');
      await tester.click('prog.mp4');
      server.up.complete();
      await tester.settle();
      expect(RegExp(r'call +open\(').allMatches(tester.log), hasLength(1));
      expect('${opened().uri}', endsWith('/prog.mp4'));
      expect(opened().clearKeys, isEmpty);

      await tester.click('accept/dash_ck1/manifest.mpd');
      expect(opened().clearKeys, {id: key});
      expect(opened().drm, DrmScheme.clearKey);
    },
  );

  testWidgets('a file of this computer opens by its path', (tester) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.type('address', '/films/a film.mkv');
    await tester.use('open');
    expect(engine.fake.lastSource, LocalSource(Uri.file('/films/a film.mkv')));
  });

  testWidgets('what is wrong in the form is said, and nothing opens', (
    tester,
  ) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    Future<void> refuses(String label, String text, String why) async {
      await tester.type(label, text);
      await tester.use('open');
      expect(engine.called, isNot(contains(#open)), reason: label);
      expect(tester.log.split('\n').first, contains(why));
      await tester.type(label, '');
    }

    await refuses('address', '', 'no address');
    await tester.type('address', 'https://example.org/film.mkv');
    await refuses('headers', 'Cookie: a=b\nBearer abcd', 'line 2');
    await refuses('start, seconds', 'soon', 'start');
    expect(tester.log, isNot(contains('abcd')));
  });

  testWidgets('a failure stays on the screen, and in the copied text', (
    tester,
  ) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.type('address', 'https://example.org/film.mkv');
    await tester.use('open');
    engine.fake.fail(FailureKind.network, httpStatus: 404);
    await tester.settle();
    for (var i = 0; i < 300; i++) {
      engine.fake.send(VideoSizeChanged(i, i));
    }
    await tester.settle();
    const failure = 'Failed network, HTTP 404, given up: HTTP 404';
    expect(tester.log, isNot(contains(failure)), reason: 'the log is full');
    expect(tester.log.split('\n'), hasLength(200));
    expect(find.text(failure), findsOneWidget);
    expect(
      await tester.copyWith('copy all'),
      allOf(contains(failure), contains('https://example.org/film.mkv')),
    );
  });

  testWidgets('the log stands still while something in it is selected', (
    tester,
  ) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await tester.use('play');
    final log = find.byType(LogView);
    final shown = find.descendant(
      of: log,
      matching: find.byType(SelectableText),
    );
    String text() => tester.widget<SelectableText>(shown).data!;
    final before = text();

    // The kind of the line, in a font as wide as it is high.
    final place = tester.getTopLeft(shown) + const Offset(9.5 * 11, 8);
    await tester.tapAt(place);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(place);
    await tester.settle();
    engine.fake.end();
    await tester.settle();
    expect(tester.log, contains('Ended'));
    expect(text(), before, reason: 'a word of it is selected');

    await tester.type('address', 'x');
    await tester.settle();
    expect(text(), contains('Ended'));
  });

  testWidgets('every label can be read', (tester) async {
    final semantics = tester.ensureSemantics();
    final engine = RecordingEngine();
    await tester.showApp(() => engine, size: const Size(1280, 4000));
    await play(tester, engine);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });

  for (final size in const [Size(900, 600), Size(800, 600), Size(480, 320)]) {
    testWidgets('fits a window of ${size.width} × ${size.height}', (
      tester,
    ) async {
      final engine = RecordingEngine();
      await tester.showApp(() => engine, size: size);
      await play(tester, engine);
      engine.fake.fail(FailureKind.network, httpStatus: 404);
      await tester.settle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Failed network, HTTP 404, given up: HTTP 404'),
        findsOneWidget,
      );
    });
  }

  testWidgets('says so when there is no engine', (tester) async {
    await tester.showApp(SkyPlayerPlatform.create);
    expect(
      find.textContaining('No player engine is registered'),
      findsOneWidget,
    );
  });

  testWidgets('the log says what the engine can do now, and could not', (
    tester,
  ) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    engine.fake.changeCapabilities(
      desktop.copyWith(frameStep: false, maxRate: 2),
    );
    await tester.settle();
    expect(
      tester.log,
      endsWith("CapabilitiesChanged: maxRate: 2.0, can't: frameStep"),
    );
  });

  testWidgets('the close button of the window hides it', (tester) async {
    final engine = RecordingEngine();
    await tester.showApp(() => engine);
    await play(tester, engine);
    expect(engine.fake.window!.isVisible, isTrue);
    engine.fake.window!.requestClose();
    await tester.settle();
    expect(engine.fake.window!.isVisible, isFalse);
    expect(tester.log, contains('WindowCloseRequested'));
  });
}
