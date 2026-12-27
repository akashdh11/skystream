// What the tests of the title page with one column share (plan 4B, Task 4B-4):
// a page opened by a card over the fakes, its window and its pictures by the
// test, and where everything on it stands. Every address is synthetic.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show
        BaseCacheManager,
        FileInfo,
        FileResponse,
        FileSource,
        MemoryCacheSystem;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show EpisodeWatchStore, HistoryStore;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider;
import 'package:skystream/features/title/application/other_player.dart'
    show OtherPlayer;
import 'package:skystream/features/title/application/title_tints.dart';
import 'package:skystream/features/title/presentation/download_press.dart';
import 'package:skystream/features/title/title.dart';

import '../../../support/app_golden.dart';
import '../../../support/search_fakes.dart'
    show FakeSearchHostChecks, FakeSearchSources;
import '../../developer/support/fakes.dart' show FakeNavigator;
import 'bookmark_fakes.dart';
import 'network_fakes.dart';
import 'sources_fakes.dart';
import 'title_fakes.dart';
import 'watch_fakes.dart';

/// Pictures that come when the test says so: [give] and [refuse].
final class PagePictures extends Fake implements BaseCacheManager {
  final _asked = <String, StreamController<FileResponse>>{};

  /// The address of every picture asked for.
  Iterable<String> get asked => _asked.keys;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => (_asked[url] ??= StreamController<FileResponse>.broadcast()).stream;

  @override
  Future<void> removeFile(String key) async {}

  /// Answers [url] with a picture [size] pixels large, all [color], and waits
  /// until the page has drawn it.
  Future<void> give(
    WidgetTester tester,
    String url, {
    ui.Size size = const ui.Size(400, 200),
    Color color = const Color(0xFFFFFFFF),
  }) async {
    final answer = await tester.runAsync(() => _answerOf(url, size, color));
    _asked[url]!.add(answer!);
    await _settle(tester);
  }

  /// Answers [url] with nothing.
  Future<void> refuse(WidgetTester tester, String url) async {
    _asked[url]!.addError(StateError('no such picture'));
    await _settle(tester);
  }

  /// A picture is read and decoded in real time, each step after a frame.
  static Future<void> _settle(WidgetTester tester) async {
    for (var round = 0; round < 8; round++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  static Future<FileInfo> _answerOf(
    String url,
    ui.Size size,
    Color color,
  ) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(Offset.zero & size, Paint()..color = color);
    final drawn = recorder.endRecording();
    final picture = await drawn.toImage(
      size.width.round(),
      size.height.round(),
    );
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    drawn.dispose();
    picture.dispose();
    final file = await MemoryCacheSystem().createFile('picture.png');
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    return FileInfo(file, FileSource.Cache, DateTime.utc(2100), url);
  }
}

/// What colour each picture has, by its address: [colors], and none for any other.
final class PageTints {
  final colors = <String, Color>{};

  /// What was asked for, in turn.
  final asked =
      <
        ({
          String url,
          ArtworkKind kind,
          Size size,
          Map<String, String>? headers,
        })
      >[];

  /// What the answers wait for, or null when they come at once.
  Completer<void>? held;

  Future<Color?> read(
    BuildContext context, {
    required String url,
    required ArtworkKind kind,
    required Size size,
    Map<String, String>? headers,
  }) async {
    asked.add((url: url, kind: kind, size: size, headers: headers));
    await held?.future;
    return colors[url];
  }
}

/// A title page on the screen, and what is under it.
final class OpenPage {
  OpenPage(this.tester, this.loaded);

  final WidgetTester tester;

  /// What the page's load answers.
  final LoadedTitle loaded;

  final service = FakeTitleService();
  final pictures = PagePictures();
  final tints = PageTints();
  final calls = FakeSourcesCalls(nuvioActive: false);

  /// What a Stremio title's own add-on has, and how many add-ons there are.
  final own = FakeOwnLinks();
  final navigator = FakeNavigator();
  final checks = FakeSearchHostChecks();

  /// Whom its Available Sources ask, and what they answer.
  final sources = FakeSearchSources();
  final network = FakeNetwork();

  /// What was opened outside the app, and whether anything takes it.
  final outside = <Uri>[];
  bool opensOutside = true;
  late final FakeHistory history;
  late final FakeBookmarks bookmarks;

  /// False once the page has gone, while what is over it, its toasts, stays.
  final isOpen = ValueNotifier(true);

  /// The title lands, and all that the page reads of it.
  Future<void> land([LoadedTitle? title]) async {
    service.loads.single.answer(title ?? loaded);
    await letLand(tester);
    await tester.pump(const Duration(milliseconds: 200));
  }

  /// The load that runs ends with [failure], and the page shows what it says.
  Future<void> fail(Object failure) async {
    service.loads.last.fail(failure);
    await letLand(tester);
  }
}

/// Opens the page of [loaded], which waits for the test to answer its load. The
/// card that opened it knew [seed], and its address is [opens], else the title's
/// own. [window] is the window's size, else
/// [preset]'s. The extensions are those of [views], else the title's own is
/// there and ready. With [autoPlay] the card asked the page to play. What was
/// watched is in [stores], else in [history], with no episode marked. [prepare]
/// is called before the page is there, as to switch a system on. The app has
/// [downloads] to offer, none for null, and [onDownload] hears each press on one.
/// Whether its extension is for adults is [adultCheck]'s to say, else it is not.
Future<OpenPage> openTitle(
  WidgetTester tester,
  LoadedTitle loaded, {
  TitleTarget? opens,
  TitleSeed? seed,
  FakeHistory? history,
  ({HistoryStore history, EpisodeWatchStore marks})? stores,
  FakeBookmarks? bookmarks,
  OtherPlayer? otherPlayer,
  FormFactorPreset? preset,
  Size? window,
  double textScale = 1,
  bool reduceMotion = false,
  Locale? locale,
  Stream<SearchableProviders>? views,
  bool autoPlay = false,
  SafeStartDecision decision = SafeStartDecision.normal,
  void Function(OpenPage page)? prepare,
  TitleDownloads? downloads,
  void Function(BuildContext context, DownloadPress press)? onDownload,
  AdultCheck? adultCheck,
  List<Override> more = const [],
}) async {
  if (find.byType(TitleScreen).evaluate().isNotEmpty) {
    // One that the test opened before, with all that it held.
    await tester.pumpWidget(const SizedBox());
  }
  final page = OpenPage(tester, loaded)
    ..history = history ?? FakeHistory()
    ..bookmarks = bookmarks ?? FakeBookmarks();
  prepare?.call(page);
  final (:target, :view) = targetOf(loaded);
  final seeds = TitleSeeds();
  if (seed != null) seeds.put(seed);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: page.pictures,
      child: ValueListenableBuilder(
        valueListenable: page.isOpen,
        builder: (context, isOpen, _) => isOpen
            ? TitleScreen(target: opens ?? target, autoPlay: autoPlay)
            : const SizedBox.expand(),
      ),
    ),
    // Over the panels and the dialogs too, as the app has it.
    around: (navigator) =>
        NfToastHost(suppressed: ValueNotifier(false), child: navigator),
    // The theme is the device's, with its gutters and type: a window of a
    // tablet's size is a tablet's, as the app has it.
    preset:
        preset ??
        (window != null && window.shortestSide >= 600
            ? FormFactorPreset.tabletPortrait
            : FormFactorPreset.phonePortrait),
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...titleOverrides(
        service: page.service,
        views: views ?? Stream.value(view),
        otherPlayer: otherPlayer,
        history: stores?.history ?? page.history,
        marks: stores?.marks,
        bookmarks: page.bookmarks,
        sources: page.sources,
        decision: decision,
        adultCheck: adultCheck,
      ),
      ...sourcesOverrides(page.calls, checks: page.checks, own: page.own),
      deviceNetworkProvider.overrideWithValue(page.network),
      titleSeedsProvider.overrideWithValue(seeds),
      titleTintsProvider.overrideWithValue(TitleTints(page.tints.read)),
      appNavigatorProvider.overrideWithValue(page.navigator),
      titleDownloadsProvider.overrideWithValue(downloads),
      if (onDownload != null)
        downloadPressedProvider.overrideWithValue(onDownload),
      ...more,
    ],
  );
  if (window != null) await resizeTo(tester, window);
  await tester.pump();
  return page;
}

/// Somebody is on who looks for direct links: `prepare` of [openTitle].
void findsLinks(OpenPage page) => page.calls.switchOn(scrapers: 1);

/// Drags the page's window to [size].
Future<void> resizeTo(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pump();
  await tester.pump();
}

/// What a card knew of [loaded]: its name, and what is given.
TitleSeed seedOf(
  LoadedTitle loaded, {
  String? title,
  String? posterUrl,
  String? backdropUrl,
  String? logoUrl,
  MultimediaContentType? type,
  int? year,
  double? score,
  bool landscape = false,
  ({int season, int episode})? episode,
  bool isAsked = false,
}) => TitleSeed(
  BrowseItem(
    title: title ?? loaded.item.title,
    target: targetOf(loaded).target,
    posterUrl: posterUrl,
    backdropUrl: backdropUrl,
    logoUrl: logoUrl,
    type: type,
    year: year,
    score: score,
    landscape: landscape,
  ),
  episode: episode,
  isAsked: isAsked,
);

/// Where all that shows stands: every text but the buttons' labels, by what it
/// says, every picture by its address, every button by its stop. A grey bar, and
/// a picture whose address isn't known, aren't in it: they stand for what isn't
/// known.
Map<String, Rect> standing(WidgetTester tester) {
  bool isLabel(Element element) {
    var isIt = false;
    element.visitAncestorElements((above) {
      isIt = above.widget is NfButton;
      return !isIt;
    });
    return isIt;
  }

  Rect of(Element element) {
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  return {
    for (final element in find.byType(Text).evaluate())
      if (!isLabel(element))
        'text ${_wordsOf(element.widget as Text)}': of(element),
    for (final element in find.byType(NfArtwork).evaluate())
      if ((element.widget as NfArtwork).url case final url?)
        'picture $url': of(element),
    for (final element in find.byType(NfButton).evaluate())
      'button ${(element.widget as NfButton).stopId}': of(element),
    for (final element in find.byType(NfIconButton).evaluate())
      'button ${(element.widget as NfIconButton).stopId}': of(element),
  };
}

/// What [text] says, and of one in several styles its first part alone: the
/// episodes' heading says how many there are after it.
String? _wordsOf(Text text) => text.data ?? (text.textSpan as TextSpan?)?.text;

/// Expects all of [before] still there, in its place.
void expectStill(WidgetTester tester, Map<String, Rect> before, String when) {
  final now = standing(tester);
  for (final MapEntry(key: what, value: place) in before.entries) {
    expect(now[what], place, reason: '$what, $when');
  }
}

/// What is drawn on the screen, a pixel a dp.
final class PagePixels {
  PagePixels(this._bytes, this._width);

  final ByteData _bytes;
  final int _width;

  Color _at(int x, int y) {
    final i = (y * _width + x) * 4;
    return Color.fromARGB(
      255,
      _bytes.getUint8(i),
      _bytes.getUint8(i + 1),
      _bytes.getUint8(i + 2),
    );
  }

  /// The least contrast of [text] with the pixels 1 dp above and 2 dp below
  /// [box], all along it.
  double least(Rect box, Color text) {
    var least = double.infinity;
    // A `g` of the largest type reaches a dp under its line.
    for (final y in [box.top.floor() - 1, box.bottom.ceil() + 1]) {
      for (var x = box.left.floor(); x < box.right.ceil(); x++) {
        final behind = _at(x, y).computeLuminance();
        final ink = text.computeLuminance();
        least = math.min(
          least,
          (math.max(ink, behind) + .05) / (math.min(ink, behind) + .05),
        );
      }
    }
    return least;
  }

  /// How bright, of 255, the brightest pixel of [row] is.
  int brightest({required int row}) =>
      [for (var x = 0; x < _width; x++) _bytes.getUint8((row * _width + x) * 4)]
          .reduce(math.max);
}

/// What the page's screen shows now.
Future<PagePixels> pixelsOf(WidgetTester tester) async {
  final box = tester
      .element(find.byType(TitleScreen))
      .findAncestorRenderObjectOfType<RenderRepaintBoundary>()!;
  final bytes = await tester.runAsync(() async {
    final picture = await box.toImage();
    final data = await picture.toByteData(format: ui.ImageByteFormat.rawRgba);
    picture.dispose();
    return data!;
  });
  return PagePixels(bytes!, box.size.width.round());
}
