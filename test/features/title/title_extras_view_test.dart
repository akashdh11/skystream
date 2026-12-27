// What stands under a title's episodes on its page with one column (plan 4C,
// Task 4C-4): its cast, its trailers and what is like it. Which of those there
// are is title_extras_test.dart's, and how a row of them scrolls and is walked
// the kit's (nf_cell_row_test.dart). Every address is synthetic.
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/domain/title_extras.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/features/title/presentation/title_more.dart';
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/features/title/presentation/title_trailers.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/own_way.dart' show expectOwnWay;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

final _l10n = AppLocalizationsEn();

const _still = 'https://i.ytimg.com/vi/dQw4w9WgXcQ/mqdefault.jpg';
const _backdrop = 'https://img.test/backdrop.jpg';

String _face(int i) => 'https://img.test/face-$i.jpg';

/// [count] people, each with a picture and a part.
List<Actor> _people(int count) => [
  for (var i = 0; i < count; i++)
    Actor(name: 'Person $i', role: 'Part $i', image: _face(i)),
];

final _trailers = [
  Trailer(url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
  Trailer(url: 'https://films.test/two.mp4?token=made-up', raw: true),
];

final _alike = [
  for (var i = 0; i < 3; i++)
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
      bannerUrl: _backdrop,
      description: 'A rescue pilot climbs.',
      cast: cast,
      trailers: trailers,
      recommendations: alike,
    ),
    title.origin,
  );
}

final _castHeading = find.text('Cast');
final _trailersHeading = find.text(_l10n.titleTrailers);
final _alikeHeading = find.text(_l10n.titleMoreLikeThis);

final _faces = find.descendant(
  of: find.byType(TitleCast),
  matching: find.byType(ClipOval),
);

Finder _trailer(int i) => findStop('title-trailers.$i');
Finder _card(int i) => findStop('title-more.$i');

/// Scrolls the page on until [what] is there, and then so far that it is whole.
Future<void> _scrollTo(WidgetTester tester, Finder what) async {
  final page = tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;
  for (var step = 0; step < 40; step++) {
    if (what.evaluate().isNotEmpty) {
      final foot = tester.getRect(what.first).bottom;
      if (foot <=
          tester.view.physicalSize.height / tester.view.devicePixelRatio) {
        return;
      }
    }
    page.jumpTo((page.pixels + 100).clamp(0, page.maxScrollExtent));
    await tester.pump();
  }
  fail('the page has no $what');
}

/// Pumps [section] by itself.
Future<void> _pumpSection(
  WidgetTester tester,
  Widget Function(EdgeInsetsDirectional inset) section, {
  Locale? locale,
  double textScale = 1,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: PagePictures(),
      child: Align(
        alignment: Alignment.topCenter,
        child: section(EdgeInsetsDirectional.zero),
      ),
    ),
    preset: preset,
    locale: locale,
  );
  await tester.pump();
}

/// [text] as it is drawn: on an Arabic page between two marks that keep its
/// direction.
RenderParagraph _drawn(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.textContaining(text),
        matching: find.byType(RichText),
      ),
    );

void main() {
  setUpAll(loadAppTestFonts);
  tearDown(
    () => PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages(),
  );

  group('the page', () {
    testWidgets('has no section and no gap for what a title does not bring', (
      tester,
    ) async {
      final page = await openTitle(tester, _title());
      await page.land();
      expect(_castHeading, findsNothing);
      expect(_trailersHeading, findsNothing);
      expect(_alikeHeading, findsNothing);
      expect(find.byType(NfCellRow), findsNothing);
      expect(find.byType(TitleSection), findsNothing);
    });

    testWidgets(
      'has them after a film\'s text, in their order, 32 apart, and in '
      'the frame that brings the text',
      (tester) async {
        final page = await openTitle(
          tester,
          _title(cast: _people(3), trailers: _trailers, alike: _alike),
          // Room for all of it.
          window: const Size(390, 1600),
        );
        page.service.loads.single.answer(page.loaded);
        final text = find.text('A rescue pilot climbs.');
        for (var frame = 0; frame < 40 && text.evaluate().isEmpty; frame++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(text, findsOneWidget);
        final headings = [
          for (final heading in [_castHeading, _trailersHeading, _alikeHeading])
            tester.getRect(heading),
        ];
        final sections = [
          tester.getRect(find.byType(TitleCast)),
          tester.getRect(find.byType(TitleTrailerRow)),
          tester.getRect(find.byType(TitleMore)),
        ];
        expect(tester.getRect(text).bottom, lessThan(headings.first.top));
        expect(
          [
            sections[1].top - sections[0].bottom,
            sections[2].top - sections[1].bottom,
          ],
          [32, 32],
        );
        expect([for (final heading in headings) heading.left], [20, 20, 20]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('asks for no picture of theirs until the person comes near', (
      tester,
    ) async {
      final page = await openTitle(
        tester,
        _title(
          episodes: 12,
          cast: _people(200),
          trailers: _trailers,
          alike: _alike,
        ),
      );
      await page.land();
      List<String> theirs() => [
        for (final url in page.pictures.asked)
          if (url.contains('face') || url == _still || url.contains('alike'))
            url,
      ];
      expect(findStop('title-episode-1-1'), findsOneWidget);
      expect(theirs(), isEmpty);

      await _scrollTo(tester, _castHeading);
      await tester.pump();
      // Those in view and one more, of two hundred.
      expect(theirs().where((url) => url.contains('face')), [
        for (var i = 0; i < 5; i++) _face(i),
      ]);
      await _scrollTo(tester, _card(0));
      await tester.pump();
      expect(theirs(), contains(_still));
      expect(theirs(), contains('https://img.test/alike-0.jpg'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('has larger ones from 600 dp', (tester) async {
      final page = await openTitle(
        tester,
        _title(cast: _people(3), trailers: _trailers),
        preset: FormFactorPreset.tabletPortrait,
      );
      await page.land();
      await _scrollTo(tester, _trailer(0));
      expect(tester.getSize(_trailer(0)), const Size(240, 135));
      expect(
        tester.getTopLeft(_trailer(1)).dx - tester.getTopLeft(_trailer(0)).dx,
        240 + 16,
      );
      await _scrollTo(tester, _faces);
      expect(tester.getSize(_faces.first), const Size(80, 80));
    });
  });

  group('the cast', () {
    testWidgets('without pictures is a line of names, with the comma of the '
        'language between them', (tester) async {
      for (final (language, comma) in [('en', ', '), ('ja', '、')]) {
        await _pumpSection(
          tester,
          (inset) => TitleCastLine(
            people: const [CastPerson('Mara Sol'), CastPerson('Dev Kapoor')],
            inset: inset,
          ),
          locale: Locale(language),
        );
        expect(
          find.textContaining('Mara Sol${comma}Dev Kapoor'),
          findsOneWidget,
          reason: language,
        );
      }
    });

    testWidgets('is round pictures over names and parts, none of which is a '
        'stop, and each is heard as one', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpSection(
        tester,
        (inset) => TitleCast(
          people: const [
            CastPerson('Mara Sol', role: 'Ren', picture: 'https://img.test/a'),
            CastPerson('Dev Kapoor', voice: 'Aoi'),
            CastPerson('Mara Sol'),
          ],
          sizes: TitleRowSizes.narrow,
          inset: inset,
        ),
      );
      expect(tester.getSize(_faces.first), const Size(72, 72));
      final first = tester.getRect(find.text('Mara Sol').first);
      final second = tester.getRect(find.text('Dev Kapoor'));
      expect(second.center.dx - first.center.dx, closeTo(96 + 12, .5));
      expect(find.byType(FocusStop), findsNothing);
      expect(find.byIcon(NfIcons.mic), findsOneWidget);
      // Those without a picture.
      expect(find.byIcon(NfIcons.person), findsNWidgets(2));
      expect(find.bySemanticsLabel('Mara Sol, Ren'), findsOneWidget);
      expect(find.bySemanticsLabel('Dev Kapoor, Voice: Aoi'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('has a glyph for a picture that fails', (tester) async {
      final page = await openTitle(tester, _title(cast: _people(1)));
      await page.land();
      await _scrollTo(tester, _faces);
      expect(find.byIcon(NfIcons.person), findsNothing);
      await page.pictures.refuse(tester, _face(0));
      expect(find.byIcon(NfIcons.person), findsOneWidget);
    });

    testWidgets('is one text without a heading when the first has no picture', (
      tester,
    ) async {
      final page = await openTitle(
        tester,
        _title(
          cast: [
            Actor(name: 'Mara Sol'),
            Actor(name: 'Dev Kapoor', image: _face(1)),
            for (var i = 0; i < 200; i++) Actor(name: 'Person $i'),
          ],
        ),
      );
      await page.land();
      final line = find.textContaining('Cast: Mara Sol, Dev Kapoor, Person 0');
      await _scrollTo(tester, line);
      expect(tester.widget<Text>(line).maxLines, 3);
      expect(_castHeading, findsNothing);
      expect(find.byType(NfCellRow), findsNothing);
    });

    for (final (what, locale, textScale) in [
      ('in Hindi at 200 %', const Locale('hi'), 2.0),
      ('right to left at 200 %', const Locale('ar'), 2.0),
      ('at 130 %', const Locale('en'), 1.3),
    ]) {
      testWidgets('$what holds the longest of its cells', (tester) async {
        await _pumpSection(
          tester,
          (inset) => TitleCast(
            people: [
              CastPerson(
                List.filled(16, 'Name').join(' '),
                role: 'मुख्य पात्र और बहुत कुछ और',
                voice: 'A voice with a long name',
                picture: _face(0),
              ),
              const CastPerson('Rhea'),
              // In large text both have two lines at the page's own size.
              const CastPerson(
                'Ines Halvorsen',
                role: 'Harbour master',
                voice: 'Aiko',
              ),
            ],
            sizes: TitleRowSizes.narrow,
            inset: inset,
          ),
          locale: locale,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull);
        final row = tester.getRect(find.byType(NfCellRow));
        if (locale.languageCode == 'ar') {
          for (final text in ['Ines Halvorsen', 'Harbour master']) {
            expectOwnWay(tester, text, centred: true);
          }
        }
        if (textScale == 2) {
          for (final text in ['Ines Halvorsen', 'Harbour master']) {
            expect(_drawn(tester, text).textScaler.scale(10), 20, reason: text);
          }
          expect(
            tester.getRect(find.textContaining('Aiko')).bottom,
            closeTo(row.bottom, 1),
            reason: 'the row is as high as the longest cell, and no higher',
          );
        }
        // A text that is cut has room under its letters, which nothing counts.
        final texts = find.descendant(
          of: find.byType(NfCellRow),
          matching: find.byType(NfLettersFeet),
        );
        expect(texts, findsNWidgets(7));
        for (final text in texts.evaluate()) {
          final box = text.renderObject! as RenderBox;
          final foot = box.localToGlobal(Offset(0, box.size.height)).dy;
          expect(foot, lessThanOrEqualTo(row.bottom + .01));
        }
        final first = tester.getRect(_faces.first);
        expect(
          locale.languageCode == 'ar' ? 390 - first.right : first.left,
          // The cell of 96 grows with the text, up to half again.
          closeTo(20 + (96 * math.min(textScale, 1.5) - 72) / 2, .01),
        );
      });
    }
  });

  testWidgets('a name in the cast keeps its words whole at 200 %', (
    tester,
  ) async {
    // A word that has no room in the wider cell either.
    const name = 'Anil Krishnamurthy';
    await _pumpSection(
      tester,
      (inset) => TitleCast(
        people: [CastPerson(name, picture: _face(0))],
        sizes: TitleRowSizes.narrow,
        inset: inset,
      ),
      locale: const Locale('en'),
      textScale: 2,
    );
    final drawn = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(name), matching: find.byType(RichText)),
    );
    expect(drawn.didExceedMaxLines, isFalse);
    expect(
      drawn.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(drawn.size.width + .5),
    );
  });

  testWidgets(
    'a voice in the cast is drawn smaller at 200 % before it is cut, down to '
    'its size at 100 %',
    (tester) async {
      for (final (voice, cut) in const [
        ('Aiko Fujiwara', false),
        ('Maja Lindqvist-Oyelaran', true),
      ]) {
        await _pumpSection(
          tester,
          (inset) => TitleCast(
            people: [CastPerson('Ines', voice: voice, picture: _face(0))],
            sizes: TitleRowSizes.narrow,
            inset: inset,
          ),
          locale: const Locale('en'),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        final drawn = _drawn(tester, voice);
        expect(drawn.didExceedMaxLines, cut, reason: voice);
        expect(
          2 * drawn.getTransformTo(null).entry(0, 0),
          cut ? closeTo(1, .001) : inExclusiveRange(1, 2),
          reason: voice,
        );
      }
    },
  );

  testWidgets(
    'a part in the cast has two lines in large text, and is drawn smaller '
    'only as far as it takes to stand on them whole',
    (tester) async {
      Future<RenderParagraph> part(String role, double textScale) async {
        await _pumpSection(
          tester,
          (inset) => TitleCast(
            people: [CastPerson('Ines', role: role, picture: _face(0))],
            sizes: TitleRowSizes.narrow,
            inset: inset,
          ),
          locale: const Locale('en'),
          textScale: textScale,
        );
        expect(tester.takeException(), isNull);
        final drawn = _drawn(tester, role);
        final row = tester.getRect(find.byType(NfCellRow));
        final foot = tester.getRect(find.text(role)).bottom;
        expect(foot, lessThanOrEqualTo(row.bottom + .01), reason: role);
        return drawn;
      }

      double sizeOf(RenderParagraph drawn) =>
          drawn.textScaler.scale(10) /
          10 *
          drawn.getTransformTo(null).entry(0, 0);

      expect((await part('Harbour master', 2)).maxLines, 2);
      expect(sizeOf(await part('Harbour master', 2)), 2);
      for (final role in [
        'The lighthouse keeper’s daughter',
        'Superintendent of the harbour',
      ]) {
        for (final scale in [1.5, 2.0]) {
          final drawn = await part(role, scale);
          expect(drawn.didExceedMaxLines, isFalse, reason: '$role x$scale');
          expect(
            sizeOf(drawn),
            inInclusiveRange(1.2, scale),
            reason: '$role x$scale',
          );
        }
      }
      // Longer than two lines at its own size: it is cut there, not smaller.
      final long = await part('The keeper of the harbour ' * 4, 2);
      expect(long.didExceedMaxLines, isTrue);
      expect(sizeOf(long), closeTo(1, .001));
      // As it was where the text isn't large.
      expect((await part('Harbour master', 1)).maxLines, 1);
      expect((await part('Harbour master', 1.3)).maxLines, 1);
    },
  );

  testWidgets(
    'a name in the cast that has no room on two lines at 200 % is drawn '
    'smaller before it is cut',
    (tester) async {
      const name = 'Maja Lindqvist-Oyelaran';
      await _pumpSection(
        tester,
        (inset) => TitleCast(
          people: [CastPerson(name, picture: _face(0))],
          sizes: TitleRowSizes.narrow,
          inset: inset,
        ),
        locale: const Locale('en'),
        textScale: 2,
      );
      final drawn = _drawn(tester, name);
      expect(drawn.didExceedMaxLines, isFalse);
      expect(drawn.textScaler.scale(10) / 10, inExclusiveRange(1.2, 2));
    },
  );

  testWidgets(
    'people in the cast have more room in large text, so that a usual '
    'name is as large as the next',
    (tester) async {
      const names = ['Ines Halvorsen', 'Tomas Brandt', 'Maja Lindqvist'];
      Future<List<double>> gaps(double textScale) async {
        await _pumpSection(
          tester,
          (inset) => TitleCast(
            people: [
              for (final (i, name) in names.indexed)
                CastPerson(name, picture: _face(i)),
            ],
            sizes: TitleRowSizes.narrow,
            inset: inset,
          ),
          locale: const Locale('en'),
          textScale: textScale,
        );
        final middles = [
          for (final name in names) tester.getCenter(find.text(name)).dx,
        ];
        return [middles[1] - middles[0], middles[2] - middles[1]];
      }

      expect(await gaps(1), everyElement(108));
      expect(await gaps(1.25), everyElement(132));
      expect(await gaps(2), everyElement(156));
      final sizes = {
        for (final name in names)
          tester
              .renderObject<RenderParagraph>(
                find.descendant(
                  of: find.text(name),
                  matching: find.byType(RichText),
                ),
              )
              .textScaler
              .scale(10),
      };
      expect(sizes, {20.0});
    },
  );

  group('the trailers', () {
    testWidgets('show a YouTube still, else the backdrop, and the badge of one '
        'without a name', (tester) async {
      final page = await openTitle(tester, _title(trailers: _trailers));
      await page.land();
      await _scrollTo(tester, _trailer(0));
      expect(tester.getSize(_trailer(0)), const Size(200, 113));
      Iterable<String?> pictures() => tester
          .widgetList<NfArtwork>(
            find.descendant(
              of: find.byType(TitleTrailerRow),
              matching: find.byType(NfArtwork),
            ),
          )
          .map((picture) => picture.url);
      expect(pictures(), [_still, _backdrop]);
      expect(find.text('TRAILER'), findsNWidgets(2));
      // Its picture is seen through the badge, which has no shade under it.
      for (final badge in find.byType(NfCardBadge).evaluate()) {
        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byElementPredicate((it) => it == badge),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        expect((box.decoration as BoxDecoration).color, NfOverArt.ground);
      }

      await page.pictures.refuse(tester, _still);
      expect(pictures(), [_backdrop, _backdrop]);
      await page.pictures.refuse(tester, _backdrop);
      expect(pictures(), isEmpty);
      expect(
        find.descendant(
          of: find.byType(TitleTrailerRow),
          matching: find.byIcon(NfIcons.play),
        ),
        findsNWidgets(2),
      );
    });

    testWidgets('have their names under them when they were sent', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pumpSection(
        tester,
        (inset) => TitleTrailerRow(
          trailers: const [
            ShownTrailer('https://films.test/1', name: 'The first climb'),
            ShownTrailer('https://films.test/2'),
          ],
          backdrop: null,
          sizes: TitleRowSizes.narrow,
          inset: inset,
          onOpen: (_) {},
        ),
        textScale: 2,
      );
      expect(find.text('The first climb'), findsOneWidget);
      expect(find.text('TRAILER'), findsOneWidget);
      expect(find.bySemanticsLabel('The first climb'), findsOneWidget);
      expect(find.bySemanticsLabel('Trailer 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('have their names cut at the end where the page runs from '
        'right to left', (tester) async {
      await _pumpSection(
        tester,
        (inset) => TitleTrailerRow(
          trailers: const [
            ShownTrailer(
              'https://films.test/1',
              name: 'The first climb of a very long winter in the mountains',
            ),
          ],
          backdrop: null,
          sizes: TitleRowSizes.narrow,
          inset: inset,
          onOpen: (_) {},
        ),
        locale: const Locale('ar'),
      );
      expect(_drawn(tester, 'The first').didExceedMaxLines, isTrue);
      expectOwnWay(tester, 'The first');
    });

    testWidgets('open in the browser, once for two presses', (tester) async {
      const slow = Duration(milliseconds: 100);
      final browser = BrowserProbe(tester)
        ..answer = () => Future.delayed(slow, () => true);
      final page = await openTitle(tester, _title(trailers: _trailers));
      await page.land();
      await _scrollTo(tester, _trailer(0));
      await tester.tap(_trailer(0));
      await tester.tap(_trailer(0));
      await tester.pump();
      expect(browser.opened, [
        Uri.parse('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
      ]);
      await tester.pump(slow);
      await tester.tap(_trailer(1), warnIfMissed: false);
      await tester.pump(slow);
      expect(browser.opened.last.host, 'films.test');
      expect(page.navigator.launches, isEmpty);
    });

    testWidgets('show the address when nothing opens one, and have the focus '
        'again after it', (tester) async {
      BrowserProbe(tester).answer = () async => false;
      final page = await openTitle(
        tester,
        _title(cast: _people(3), trailers: _trailers),
        preset: FormFactorPreset.desktop,
        window: const Size(700, 900),
      );
      await page.land();
      // Tab goes past the cast.
      final passed = <String?>[];
      for (var i = 0; i < 12 && focusedStopId() != 'title-trailers.0'; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        passed.add(focusedStopId());
      }
      expect(passed.last, 'title-trailers.0');
      expect(passed.where((id) => id?.contains('cast') ?? false), isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open this address"), findsOneWidget);
      expect(focusedStopId(), 'link.close');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'title-trailers.0');
    });

    testWidgets('get arrows from a mouse', (tester) async {
      final page = await openTitle(
        tester,
        _title(
          trailers: [
            for (var i = 0; i < 6; i++)
              Trailer(url: 'https://films.test/trailer-$i.mp4', raw: true),
          ],
        ),
        preset: FormFactorPreset.desktop,
        window: const Size(700, 900),
      );
      await page.land();
      await _scrollTo(tester, _trailer(0));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(_trailer(0)));
      await tester.pump();
      final on = find.byKey(const ValueKey('nf.arrowEnd'));
      expect(
        tester.getCenter(on).dy,
        closeTo(tester.getCenter(_trailer(0)).dy, .5),
      );
      final before = tester.getTopLeft(_trailer(1)).dx;
      await tester.tap(on);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(findStop('title-trailers.2')).dx,
        lessThan(before + 256),
      );
    });
  });

  group('what is like it', () {
    testWidgets('opens with what its card showed', (tester) async {
      final page = await openTitle(tester, _title(alike: _alike));
      await page.land();
      await _scrollTo(tester, _card(1));
      await tester.tap(_card(1));
      await tester.pump();
      final target = page.navigator.targets.single;
      expect(
        target,
        const ProviderTitle(
          skyPlugin,
          'https://site.test/alike/1',
          name: 'Alike 1',
        ),
      );
      final seeds = ProviderScope.containerOf(
        tester.element(find.byType(TitleMore)),
      ).read(titleSeedsProvider);
      expect(
        seeds.take(target),
        TitleSeed(
          BrowseItem(
            title: 'Alike 1',
            target: target,
            posterUrl: 'https://img.test/alike-1.jpg',
            type: _alike[1].contentType,
          ),
        ),
      );
    });

    testWidgets('has the menu every poster has, which bookmarks it and says '
        'so', (tester) async {
      final page = await openTitle(tester, _title(alike: _alike));
      await page.land();
      await _scrollTo(tester, _card(0));
      await tester.longPress(_card(0));
      await tester.pumpAndSettle();
      expect(find.text('View details'), findsOneWidget);
      await tester.tap(find.text('Add to bookmarks'));
      await tester.pumpAndSettle();
      // At once, under its card's address.
      expect(page.bookmarks.rows.value.keys, ['https://site.test/alike/0']);
      expect(find.text('Added to bookmarks'), findsOneWidget);
      // Its key is its own page's to know.
      expect(page.service.loads, hasLength(2));
      page.service.loads.last.answer(_title());
      await tester.pump(const Duration(milliseconds: 100));
      expect(page.bookmarks.rows.value.keys, ['https://site.test/title/dune']);
      expect(page.navigator.targets, isEmpty);

      await tester.longPress(_card(0));
      await tester.pumpAndSettle();
      expect(find.text('Remove from bookmarks'), findsOneWidget);
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(page.navigator.targets.single.name, 'Alike 0');
    });
  });
}
