// What stands under a title's episodes on a TV (plan 4C, Task 4C-5; TVN-19): its
// cast, its trailers and what is like it, where every key goes from each, and
// that the page shows what is no stop as well. How each looks is
// title_extras_view_test.dart's. Every address is synthetic.
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFocusRing;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

final _l10n = AppLocalizationsEn();

const _screen = Rect.fromLTWH(0, 0, 960, 540);

List<Actor> _people(int count, {bool hasPictures = true}) => [
  for (var i = 0; i < count; i++)
    Actor(
      name: 'Person $i',
      role: 'Part $i',
      image: hasPictures ? 'https://img.test/face-$i.jpg' : null,
    ),
];

final _trailers = [
  for (var i = 0; i < 3; i++) Trailer(url: 'https://films.test/trailer-$i.mp4'),
];

final _alike = [
  for (var i = 0; i < 12; i++)
    MultimediaItem(
      title: 'Alike $i',
      url: 'https://site.test/alike/$i',
      posterUrl: 'https://img.test/alike-$i.jpg',
    ),
];

/// A film, or a series of [episodes].
LoadedTitle _title({
  int episodes = 0,
  List<Actor>? cast,
  List<Trailer>? trailers,
  List<MultimediaItem>? alike,
}) {
  final title = skyLoaded(
    title: 'Hollow Peak',
    type: episodes == 0
        ? MultimediaContentType.movie
        : MultimediaContentType.series,
    episodes: episodes == 0
        ? const []
        : episodesAt('https://site.test', episodes),
  );
  return LoadedTitle(
    title.item.copyWith(
      description: 'A rescue pilot climbs.',
      cast: cast,
      trailers: trailers,
      recommendations: alike,
    ),
    title.origin,
  );
}

Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle title, {
  Locale? locale,
  double textScale = 1,
}) async {
  final page = await openTitle(
    tester,
    title,
    preset: FormFactorPreset.tv,
    locale: locale,
    textScale: textScale,
  );
  await page.land();
  await tester.pumpAndSettle();
  expectFocus('title-play');
  return page;
}

Future<void> _go(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}

/// Presses [key] until the focus is on [stop].
Future<void> _until(WidgetTester tester, String key, String stop) async {
  for (var step = 0; step < 12 && focusedStopId() != stop; step++) {
    await _go(tester, key);
  }
  expectFocus(stop);
}

ScrollPosition _positionOf(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .firstWhere((it) => it.position.axis == Axis.vertical)
    .position;

/// Expects what has the focus on the screen, all of it.
void _expectSeen(WidgetTester tester) {
  final stop = focusedStopId();
  expect(stop, isNotNull);
  final place = tester.getRect(findStop(stop!));
  expect(
    _screen.top <= place.top &&
        _screen.left <= place.left &&
        place.right <= _screen.right &&
        place.bottom <= _screen.bottom,
    isTrue,
    reason: '$stop at $place',
  );
}

/// Expects the heading [text] where a band has its top.
void _expectOnKeyline(WidgetTester tester, String text) =>
    expect(tester.getRect(find.text(text)).top, closeTo(48, 6), reason: text);

void main() {
  setUpAll(loadAppTestFonts);
  tearDown(
    () => PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages(),
  );

  for (final locale in const [null, Locale('ar')]) {
    testWidgets('Down goes through every section, and Up back where each was '
        'left: ${locale ?? 'en'}', (tester) async {
      final on = locale == null ? 'R' : 'L', back = locale == null ? 'L' : 'R';
      await _open(
        tester,
        _title(
          episodes: 5,
          cast: _people(20),
          trailers: _trailers,
          alike: _alike,
        ),
        locale: locale,
      );
      await _until(tester, 'D', 'title-episode-1-4');
      await _go(tester, 'D');
      expectFocus('title-cast.0');
      _expectSeen(tester);
      await _go(tester, on);
      expectFocus('title-cast.1');
      await _go(tester, 'D');
      expectFocus('title-trailers.0');
      _expectSeen(tester);
      await _go(tester, '$on $on $on');
      expectFocus('title-trailers.2');
      await _go(tester, 'D');
      expectFocus('title-more.0');
      _expectSeen(tester);
      await _go(tester, 'D');
      expectFocus('title-more.0');

      await _go(tester, 'U');
      expectFocus('title-trailers.2');
      _expectSeen(tester);
      await _go(tester, 'U');
      expectFocus('title-cast.1');
      _expectSeen(tester);
      await _go(tester, '$back $back');
      expectFocus('title-cast.0');
      await _go(tester, 'U');
      expectFocus('title-episode-1-4');
      _expectSeen(tester);
    });
  }

  testWidgets('a section has its heading where every band has its top, unless '
      'the page ends before', (tester) async {
    await _open(
      tester,
      _title(cast: _people(20), trailers: _trailers, alike: _alike),
    );
    await _go(tester, 'D');
    expectFocus('title-cast.0');
    _expectOnKeyline(tester, 'Cast');
    await _go(tester, 'D');
    final position = _positionOf(tester);
    if (position.pixels < position.maxScrollExtent) {
      _expectOnKeyline(tester, _l10n.titleTrailers);
    }
    await _go(tester, 'D');
    _expectSeen(tester);
  });

  testWidgets('Down held gets to the last section, and Up held back to Play', (
    tester,
  ) async {
    await _open(
      tester,
      _title(
        episodes: 20,
        cast: _people(20),
        trailers: _trailers,
        alike: _alike,
      ),
    );
    await hold(
      tester,
      'D',
      repeats: 20,
      wait: (time) async {
        await tester.pump(time);
        expect(focusedStopId(), isNotNull);
      },
    );
    await tester.pumpAndSettle();
    expectFocus('title-more.0');
    _expectSeen(tester);
    await hold(
      tester,
      'U',
      repeats: 20,
      wait: (time) async {
        await tester.pump(time);
        expect(focusedStopId(), isNotNull);
      },
    );
    await tester.pumpAndSettle();
    expectFocus('title-play');
    expect(_positionOf(tester).pixels, 0);
  });

  group('the cast', () {
    testWidgets('is a stop only when it is longer than the page, and OK does '
        'nothing there', (tester) async {
      await _open(tester, _title(cast: _people(11), trailers: _trailers));
      expect(findStop('title-cast.0'), findsNothing);
      await _go(tester, 'D');
      expectFocus('title-trailers.0');

      final page = await _open(
        tester,
        _title(cast: _people(12), trailers: _trailers),
      );
      await _go(tester, 'D');
      expectFocus('title-cast.0');
      expect(
        tester
            .widgetList<NfFocusRing>(
              find.descendant(
                of: find.byType(TitleCast),
                matching: find.byType(NfFocusRing),
              ),
            )
            .where((ring) => ring.visible),
        hasLength(1),
      );
      await _go(tester, 'O');
      expectFocus('title-cast.0');
      expect(page.navigator.targets, isEmpty);
      for (var i = 0; i < 14; i++) {
        await _go(tester, 'R');
        _expectSeen(tester);
      }
      expectFocus('title-cast.11');
    });

    testWidgets('is heard as one name and part each, and offers no press', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, _title(cast: _people(12)));
      await _go(tester, 'D');
      final node = tester.getSemantics(findStop('title-cast.0'));
      final data = node.getSemanticsData();
      expect(data.label, 'Person 0, Part 0');
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      semantics.dispose();
    });

    testWidgets('one that is no stop is shown by one more Down, and Up shows '
        'the page from its top again', (tester) async {
      await _open(tester, _title(cast: _people(5)), textScale: 2);
      final position = _positionOf(tester);
      expect(position.maxScrollExtent, greaterThan(0));
      await _go(tester, 'D');
      expectFocus('title-play');
      _expectSeen(tester);
      expect(
        tester.getRect(find.text('Person 0')).bottom,
        lessThanOrEqualTo(_screen.bottom),
      );
      await _go(tester, 'U');
      expectFocus('title-play');
      expect(position.pixels, 0);
    });
  });

  testWidgets("OK on a trailer of YouTube's opens it in the app a TV has for "
      'it, and shows its address where there is none', (tester) async {
    final browser = BrowserProbe(tester);
    const address = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';
    await _open(tester, _title(trailers: [Trailer(url: address)]));
    await _go(tester, 'D O');
    expect(browser.opened, [Uri.parse(address)]);
    expect(find.textContaining('dQw4w9WgXcQ'), findsNothing);
    expectFocus('title-trailers.0');
    browser.answer = () async => false;
    await _go(tester, 'O');
    expect(find.textContaining('dQw4w9WgXcQ'), findsWidgets);
  });

  testWidgets('OK on a trailer shows its address, which a TV has no browser '
      'for, and Back is on the trailer again', (tester) async {
    BrowserProbe(tester).answer = () async => false;
    await _open(tester, _title(trailers: _trailers));
    await _go(tester, 'D R O');
    expect(find.textContaining('trailer-1.mp4'), findsWidgets);
    await _go(tester, 'B');
    expectFocus('title-trailers.1');
  });

  testWidgets('a poster opens its page by OK and its menu by Menu', (
    tester,
  ) async {
    final page = await _open(tester, _title(alike: _alike));
    await _go(tester, 'D R M');
    expect(find.text('View details'), findsOneWidget);
    await _go(tester, 'B');
    expectFocus('title-more.1');
    await _go(tester, 'O');
    expect(page.navigator.targets.single.name, 'Alike 1');
  });

  testWidgets('a title with nothing to play shows them under what it says', (
    tester,
  ) async {
    final title = _title(trailers: _trailers);
    final page = await openTitle(
      tester,
      LoadedTitle(
        title.item.copyWith(
          contentType: MultimediaContentType.series,
          episodes: const [],
        ),
        title.origin,
      ),
      preset: FormFactorPreset.tv,
    );
    await page.land();
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNotNull);
    await _go(tester, 'D');
    expectFocus('title-trailers.0');
    _expectSeen(tester);
  });

  testWidgets('at twice the text size every section can be got to and is seen '
      'whole', (tester) async {
    await _open(
      tester,
      _title(
        episodes: 4,
        cast: _people(20),
        trailers: _trailers,
        alike: _alike,
      ),
      textScale: 2,
    );
    for (final stop in ['title-cast.0', 'title-trailers.0', 'title-more.0']) {
      await _until(tester, 'D', stop);
      _expectSeen(tester);
    }
    expect(tester.takeException(), isNull);
  });
}
