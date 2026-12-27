import 'dart:async' show Completer;
import 'dart:convert' show base64Decode;
import 'dart:ui' as ui;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import 'fake_cache_manager.dart';
import 'kit_harness.dart';

/// A GIF of two frames, each one pixel square and 100 ms long, that loops for
/// ever: an animated source.
const String twoFrameGifBase64 =
    'R0lGODlhAQABAIAAAAAAAP///yH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAAAQABAAACAkQBACH5BAAKAAAALAAAAAABAAEAAAICRAEAOw==';

/// The folder of this test's files: made by the first [writeTemp] of the test,
/// and deleted, with everything in it, when the test ends.
Directory? _testFolder;

/// How many files [writeTemp] has written, to give each a name of its own.
int _written = 0;

/// Writes [bytes] to a new file in this test's temporary folder and returns it.
///
/// The folder is made on the first call of a test and deleted when the test
/// ends, so a test leaves nothing in the system's temporary folder.
///
/// This is real file I/O. The write is synchronous, so it completes under a
/// widget test's fake clock as well, but reading the file back (`readAsBytes`,
/// as an image provider does) does not: that, and the engine's decode, have to
/// run inside `WidgetTester.runAsync`.
Future<File> writeTemp(List<int> bytes) async {
  var folder = _testFolder;
  if (folder == null) {
    final made = folder = _testFolder = const LocalFileSystem()
        .systemTempDirectory
        .createTempSync('nf_artwork_');
    addTearDown(() {
      _testFolder = null;
      made.deleteSync(recursive: true);
    });
  }
  final file = folder.childFile('${_written++}.img');
  file.writeAsBytesSync(bytes);
  return file;
}

/// The two-frame GIF, [twoFrameGifBase64], as a file in this test's temporary
/// folder (see [writeTemp]).
///
/// It takes the tester as [pngFile] does, so that a test reads alike, but needs
/// no `runAsync`: [writeTemp] writes synchronously.
Future<File> gifFile(WidgetTester t) =>
    writeTemp(base64Decode(twoFrameGifBase64));

/// A PNG file [width] by [height] pixels of one [color], in this test's
/// temporary folder (see [writeTemp]).
///
/// It draws and encodes the picture and writes the file inside
/// [WidgetTester.runAsync], because the engine's work, and file I/O in general,
/// never completes under a widget test's fake clock.
Future<File> pngFile(
  WidgetTester t,
  int width,
  int height, {
  Color color = const Color(0xFF000000),
}) async {
  final file = await t.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..color = color,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return await writeTemp(
        data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  });
  return file!;
}

/// The URL the artwork tests show: the one URL [scoped] gives a file.
const String u = 'https://img.example/p.png';

/// The [ResizeImage] that the artwork on screen shows, which is the decode it
/// asks for: its width, height, policy and `allowUpscaling` are what the test
/// reads. A test of more than one artwork finds each by a finder of its own.
ResizeImage provider(WidgetTester t) =>
    t
            .widget<Image>(
              find.descendant(
                of: find.byType(NfArtwork),
                matching: find.byType(Image),
              ),
            )
            .image
        as ResizeImage;

/// The artwork that most tests show: a poster of the URL [u], 112 by 168 dp.
const NfArtwork posterArtwork = NfArtwork(
  url: u,
  kind: ArtworkKind.poster,
  width: 112,
  height: 168,
);

/// A logo of the URL [u], contained in the box a hero gives one, 300 by 140 dp.
const NfArtwork logoArtwork = NfArtwork(
  url: u,
  kind: ArtworkKind.logo,
  width: 300,
  height: 140,
  fit: BoxFit.contain,
);

/// The `Image` that the artwork on screen builds, and the `RawImage` that draws
/// its picture: what a test reads of the opacity, the gapless flag and the
/// decoded size. A test of more than one artwork finds each by a finder of its
/// own.
Image shownImage(WidgetTester t) => t.widget<Image>(find.byType(Image));

/// See [shownImage].
RawImage shownRaw(WidgetTester t) => t.widget<RawImage>(find.byType(RawImage));

/// Turns the decode audit on and empties it, and turns it off when the test
/// ends.
void recordDecodes() {
  ArtworkDecodeAudit.recording = true;
  ArtworkDecodeAudit.clear();
  addTearDown(() => ArtworkDecodeAudit.recording = false);
}

/// A slot that [width] sizes, round an expanding poster: a box as wide as the
/// notifier says and, when [height] is null, 1.5 times as high, which is a
/// poster's shape. A test moves the artwork's box by setting the notifier, as
/// the width of a window moves a fluid grid.
Widget growingSlot(ValueNotifier<double> width, {double? height}) =>
    ValueListenableBuilder<double>(
      valueListenable: width,
      builder: (context, w, _) => SizedBox(
        width: w,
        height: height ?? w * 1.5,
        child: const NfArtwork.expand(url: u, kind: ArtworkKind.poster),
      ),
    );

/// The URL that a test shows as a second picture: [cacheFor] gives it a file.
const String otherUrl = 'https://img.example/q.png';

/// A URL that no cache manager of a test has a file for: the fake answers it with
/// a 404, and an artwork of it fails.
const String missingUrl = 'https://img.example/404.png';

/// A fake cache manager that has a PNG, [w] by [h] pixels, for each of [urls]:
/// for a test of more than one picture, which [scoped] takes as its `reuse`.
Future<FakeArtworkCacheManager> cacheFor(
  WidgetTester t,
  Iterable<String> urls, {
  int w = 780,
  int h = 1170,
}) async => FakeArtworkCacheManager(
  files: {
    for (final url in urls) url: [await pngFile(t, w, h)],
  },
);

/// The `Image` of the artwork, the one under a route that covers the page too.
///
/// All three finders look offstage. A finder inside another keeps its own
/// `skipOffstage`, which is true, so `skipOffstage: false` on the outer one alone
/// finds nothing under a route that covers the page, and a count of zero would
/// hold whether or not the image had been let go (1F Ruling 20).
Finder artworkImage() => find.descendant(
  of: find.byType(NfArtwork, skipOffstage: false),
  matching: find.byType(Image, skipOffstage: false),
  skipOffstage: false,
);

/// The `Image` of the [index]th artwork on screen, for a test of more than one.
Finder artworkImageAt(int index) => find.descendant(
  of: find.byType(NfArtwork).at(index),
  matching: find.byType(Image),
);

/// The key of the image cache that the [index]th artwork on screen decoded for:
/// the one its `Image` resolves.
Future<Object> artworkKey(WidgetTester t, [int index = 0]) => t
    .widget<Image>(artworkImageAt(index))
    .image
    .obtainKey(ImageConfiguration.empty);

/// [child], in a `TickerMode` that [shown] turns on and off: the way a covered
/// route or a tab that is not showing is hidden.
Widget hideable(ValueListenable<bool> shown, Widget child) =>
    ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, _) => TickerMode(enabled: on, child: child),
    );

/// A page with [artwork] on it and a button, `cover`, that covers it with an
/// opaque route: for a test of what happens to artwork that a route covers.
Widget coverablePage(Widget artwork) => Builder(
  builder: (context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      artwork,
      TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
        child: const Text('cover'),
      ),
    ],
  ),
);

/// The navigator of the app that [scoped] pumps.
NavigatorState navigatorOf(WidgetTester t) =>
    t.state<NavigatorState>(find.byType(Navigator));

/// Presses the `cover` button of [coverablePage] and waits until the route has
/// covered the page for [after]: by default the second after which artwork lets
/// go.
Future<void> coverFor(
  WidgetTester t, {
  Duration after = const Duration(seconds: 1),
}) async {
  await t.tap(find.text('cover'));
  await t.pumpAndSettle();
  await t.pump(after);
  await t.pump();
}

/// The render object of the artwork on screen, which a `paints` matcher reads
/// what the artwork paints from (1F Ruling 16).
RenderObject artworkRender(WidgetTester t) =>
    t.renderObject(find.byType(NfArtwork));

/// For `paints..something`: the surface under a picture, which is a `drawRect`
/// of `#141414` at [alpha].
PaintPatternPredicate surfaceAt(double alpha) => (method, arguments) {
  if (method != #drawRect) return false;
  final color = (arguments[1] as Paint).color;
  return color.toARGB32() & 0x00FFFFFF == 0x141414 &&
      (color.a - alpha).abs() < .02;
};

/// For `paints..something`: the picture, which is a `drawImageRect` at [alpha],
/// what `paintImage` gives its paint.
PaintPatternPredicate pictureAt(double alpha) =>
    (method, arguments) =>
        method == #drawImageRect &&
        ((arguments[3] as Paint).color.a - alpha).abs() < .02;

/// A resolver that records the physical width of each request and hands every
/// URL back as it was given, so that a test reads what the artwork asked for
/// and still finds the file the fake cache manager holds under [u].
class RecordingArtworkResolver implements ArtworkUrlResolver {
  /// The `physicalWidth` of every call of [resolve], in order.
  final List<int> widths = <int>[];

  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) {
    widths.add(physicalWidth);
    return url;
  }
}

/// A recording resolver that tags the URL it gives with what it was asked, as a
/// query: `?w=<physical width>`, and `?k=<kind>&w=<physical width>` when
/// [withKind] is set.
///
/// A test then reads the width, and the kind, that the artwork asked for from
/// the URL: in the cache manager's requests and in the key of the image cache.
/// A fake that holds files for the tagged URLs gives a file only to the artwork
/// that asked as the test expects.
class TaggingArtworkResolver extends RecordingArtworkResolver {
  /// A resolver that tags the width, and the kind too when [withKind] is true.
  TaggingArtworkResolver({this.withKind = false});

  /// Whether the kind's name is part of the tag, so that another kind of the
  /// same width is another URL.
  final bool withKind;

  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) {
    final given = super.resolve(url, kind: kind, physicalWidth: physicalWidth);
    return withKind
        ? '$given?k=${kind.name}&w=$physicalWidth'
        : '$given?w=$physicalWidth';
  }
}

/// What the kit's barrel exports: for each library, its path as the `export`
/// writes it, and the names of its `show` list, or null when it has none, a
/// `hide` list included: the library is then exported whole, less what it hides.
///
/// It reads `lib/nightfall.dart` of the package that the tests run in, which is
/// the working folder of `flutter test`, or [source] when a test gives a text of
/// its own. A library that the barrel does not export is not a key. It takes an
/// export in any form: either quote, a package path, a list over several lines,
/// and a comment anywhere, which exports nothing (f13).
Map<String, Set<String>?> barrelExports({String? source}) {
  final text = _withoutComments(
    source ??
        const LocalFileSystem().file('lib/nightfall.dart').readAsStringSync(),
  );
  return {
    for (final m in RegExp(
      r'''\bexport\s+(['"])([^'"]+)\1(?:\s+(show|hide)\s+([^;]+?))?\s*;''',
    ).allMatches(text))
      m[2]!: m[3] == 'show'
          ? m[4]!.split(',').map((name) => name.trim()).toSet()
          : null,
  };
}

/// [source] with its line and block comments blanked out, so that an `export`
/// that a comment holds is not read. A comment marker inside a string is not one:
/// the barrel has none in a path or a name.
String _withoutComments(String source) => source
    .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), ' ')
    .replaceAll(RegExp(r'//[^\n]*'), ' ');

/// Pumps [child] as `pumpKit` does, centred, with an [NfArtworkScope] above the
/// navigator, as the app has it, and returns the fake cache manager the scope
/// holds.
///
/// `pumpKit` lays its child out at the whole window, as tight constraints, and a
/// `SizedBox` under tight constraints has no size of its own. The `Center` gives
/// the child loose ones, so a test's box is the box it says (1F Ruling 15).
///
/// The manager has one file, the PNG [w] by [h] pixels under [u]; its key is
/// part of an image's identity, so a test that mounts artwork again, after the
/// decoded image went into the memory cache, passes the same manager as
/// [reuse] to find it there. [resolver] is the scope's, and a new
/// [RecordingArtworkResolver] when it is null. [preset], [direction] and
/// [reduceMotion] are `pumpKit`'s.
Future<FakeArtworkCacheManager> scoped(
  WidgetTester t,
  Widget child, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  RecordingArtworkResolver? resolver,
  TextDirection direction = TextDirection.ltr,
  bool reduceMotion = false,
  int w = 780,
  int h = 1170,
  FakeArtworkCacheManager? reuse,
}) async {
  final cache =
      reuse ??
      FakeArtworkCacheManager(
        files: {
          u: [await pngFile(t, w, h)],
        },
      );
  await pumpKit(
    t,
    // pumpKit lays its child out at the whole window; the Center keeps a test's
    // box (1F Ruling 15).
    Center(child: child),
    preset: preset,
    direction: direction,
    reduceMotion: reduceMotion,
    around: (navigator) => NfArtworkScope(
      resolver: resolver ?? RecordingArtworkResolver(),
      cacheManager: cache,
      child: navigator,
    ),
  );
  return cache;
}

/// How long [settle] waits, in real time, for the artwork on screen to show
/// something.
const Duration _settleLimit = Duration(seconds: 2);

/// How long each round of [settle] lets real time pass.
const Duration _settleRound = Duration(milliseconds: 50);

/// Lets the artwork on screen load: real time for the file and the decoder,
/// then a frame, round after round, until every [NfArtwork] that has a URL and
/// a box has painted its image or shown its failed placeholder, or two seconds
/// have gone.
///
/// Reading a file and decoding it happen in real time, which a widget test's
/// fake clock never advances, and each step of the load goes on only when a
/// frame has flushed the one before, so a load takes a few rounds. A round is
/// 50 ms of real time inside `runAsync` and a `pump()`, which draws a frame and
/// advances no fake time: an image that just arrived is drawn, and its fade
/// has not begun.
///
/// What it waits for is what is on screen, and never the decode audit, which
/// records nothing while `ArtworkDecodeAudit.recording` is off (1F Ruling 4).
/// An artwork with no URL, or with an empty box, shows no image and is not
/// waited for. After two seconds it returns, and the test's own expectations
/// say what did not load.
///
/// An artwork that builds no `Image`, whatever the reason, is not waited for
/// either. A hidden one (its `TickerMode` is off) has let its picture go after a
/// second, or was mounted hidden and fetches nothing until it shows (1F-4), and
/// shows its surface, with nothing on its way; a failed one shows its failed
/// placeholder itself (1F Ruling 22). A hidden one that has not let go yet still
/// builds its `Image`, and is waited for as a visible one is.
///
/// An artwork whose box changes keeps its old picture on screen until the new
/// decode arrives, so it shows an image all the while, and a wait for the new
/// one is a wait for something that [until] names: the rounds go on until it
/// holds as well.
Future<void> settle(WidgetTester tester, {bool Function()? until}) async {
  final clock = Stopwatch()..start();
  do {
    await tester.runAsync(() => Future<void>.delayed(_settleRound));
    await tester.pump();
  } while (!(_artworkShows(tester) && (until?.call() ?? true)) &&
      clock.elapsed < _settleLimit);
}

/// How long a wait of the tests' own in real time lasts before it gives up: a
/// wait inside `runAsync` for something that never comes would otherwise last
/// for the test binding's own timeout, which is ten minutes.
const Duration realTimeGuard = Duration(seconds: 5);

/// A [Completer] of the real zone.
///
/// One made in a test body belongs to the fake-async zone, and real-time code
/// inside `runAsync` that completes it is never heard: its completion is a fake
/// microtask, which the runner flushes only when the `runAsync` call ends.
Future<Completer<T>> realCompleter<T>(WidgetTester tester) async =>
    (await tester.runAsync(() async => Completer<T>()))!;

/// Waits in real time, for at most [limit], until [done] holds, and says whether
/// it does. For the end of a load that has no frame to tell it by.
Future<bool> untilReal(
  WidgetTester tester,
  bool Function() done, {
  Duration limit = realTimeGuard,
}) async {
  await tester.runAsync(() async {
    for (var i = 0; i < limit.inMilliseconds ~/ 10 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  return done();
}

/// Whether every [NfArtwork] on screen that has a URL and a box shows an image
/// or its failed placeholder, or builds no `Image` to wait for.
bool _artworkShows(WidgetTester tester) {
  for (final element in find.byType(NfArtwork).evaluate()) {
    final url = (element.widget as NfArtwork).url;
    if (url == null || url.isEmpty) continue;
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) continue;
    // Its surface, and nothing on its way: a hidden artwork, released or
    // mounted hidden.
    if (!_buildsImage(element)) continue;
    if (!_shows(element)) return false;
  }
  return true;
}

/// Whether the subtree of [root] holds an `Image`: what an artwork builds while
/// its picture is on its way, and once it has failed, and does not build while
/// it shows its surface in the picture's place.
bool _buildsImage(Element root) {
  var builds = false;
  void visit(Element element) {
    if (builds) return;
    if (element.widget is Image) {
      builds = true;
      return;
    }
    element.visitChildren(visit);
  }

  root.visitChildren(visit);
  return builds;
}

/// Whether the subtree of [root] holds a painted image or the failed
/// placeholder's glyph.
bool _shows(Element root) {
  var shows = false;
  void visit(Element element) {
    if (shows) return;
    final widget = element.widget;
    if ((widget is RawImage && widget.image != null) ||
        (widget is Icon && widget.icon == NfIcons.imageOff)) {
      shows = true;
      return;
    }
    element.visitChildren(visit);
  }

  root.visitChildren(visit);
  return shows;
}
