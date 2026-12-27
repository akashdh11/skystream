// What stands under Play on the title page with one column (plan 4B, Task
// 4B-5): when the next episode airs, the text with Read more, the tags, and "Coming
// soon" in Play's place; and how far the person is, inside Play. Which words the times have
// is title_words_test.dart's, and what makes a synopsis title_texts_test.dart's.
import 'package:clock/clock.dart' show clock;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/playback/external_players.dart';
import 'package:skystream/features/title/application/other_player.dart'
    show OtherPlayer;
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/title_airing.dart';
import 'package:skystream/features/title/presentation/title_synopsis.dart';
import 'package:skystream/features/title/title.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tablet = FormFactorPreset.tabletPortrait;

const _text = 'A rescue pilot and a disgraced mountain guide climb.';

/// A series of twelve episodes. The next one airs [airsIn] from now.
LoadedTitle _series({
  String? description = _text,
  List<String>? tags = const ['Drama', 'Mountains'],
  Duration? airsIn,
  bool comingSoon = false,
}) {
  final series = skyLoaded(
    title: 'Hollow Peak',
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 12),
  );
  return LoadedTitle(
    series.item.copyWith(
      description: description,
      tags: tags,
      comingSoon: comingSoon,
      nextAiring: airsIn == null
          ? null
          : NextAiring(
              episode: 13,
              season: 1,
              unixTime: clock.now().add(airsIn).millisecondsSinceEpoch ~/ 1000,
            ),
    ),
    series.origin,
  );
}

/// The history of [loaded], left in the first episode.
FakeHistory _begun(LoadedTitle loaded, {double at = .4}) => FakeHistory(
  row: rowOf(loaded.item.url, loaded.item.episodes!.first, at: at),
);

final _play = findStop('title-play');
final _bookmark = findStop('title-bookmark');
final _more = findStop('title-read-more');
final _heading = find.text('Synopsis');
final _card = find.byType(NfUpcoming);
final _ring = find.byKey(const ValueKey<String>('nf.button.progress'));

/// How much is left, in Play: an episode's row says it too.
Finder _left(String words) =>
    find.descendant(of: _play, matching: find.textContaining(words));

/// The text as it shows, and its box.
Text _shown(WidgetTester tester, String start) =>
    tester.widget<Text>(find.textContaining(start));

String _moreLabel(WidgetTester tester) => tester
    .widget<NfButton>(find.ancestor(of: _more, matching: find.byType(NfButton)))
    .label;

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// The widgets that [act] builds again, but for those in the card of the next
/// episode.
Future<List<Type>> _builtIn(Future<void> Function() act) async {
  final built = <Type>[];
  debugOnRebuildDirtyWidget = (element, _) {
    if (element.findAncestorWidgetOfExactType<TitleAiring>() == null) {
      built.add(element.widget.runtimeType);
    }
  };
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

Future<void> _minutes(WidgetTester tester, int minutes) async {
  for (var i = 0; i < minutes; i++) {
    await tester.pump(const Duration(minutes: 1));
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [_phone, _tablet]) {
    testWidgets('all of it comes in one frame: ${preset.name}', (tester) async {
      final loaded = _series(airsIn: const Duration(days: 2));
      final page = await openTitle(
        tester,
        loaded,
        preset: preset,
        history: _begun(loaded)..row.hold(),
        seed: seedOf(loaded),
      );
      expect(find.byType(SynopsisSkeleton), findsOneWidget);
      final parts = {
        'how far the person is': _left('36 min'),
        'the card': _card,
        'the heading': _heading,
        'the text': find.text(_text),
        'the tags': find.byType(NfTags),
        'the episodes': find.byType(EpisodeTools),
      };
      page.service.loads.single.answer(loaded);
      Map<String, bool> there() => {
        for (final MapEntry(:key, :value) in parts.entries)
          key: value.evaluate().isNotEmpty,
      };
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(Duration.zero);
        expect(there().values, everyElement(isFalse), reason: 'frame $frame');
      }
      page.history.row.letGo();
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(Duration.zero);
        expect(there().values.toSet(), hasLength(1), reason: '${there()}');
      }
      expect(there().values, everyElement(isTrue));
      expect(find.byType(SynopsisSkeleton), findsNothing);

      // From top to foot.
      final tops = [
        for (final part in parts.values) tester.getTopLeft(part.first).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(tops[1], greaterThan(tester.getRect(_play).bottom));
    });
  }

  group('the text', () {
    Future<OpenPage> open(
      WidgetTester tester,
      String? description, {
      FormFactorPreset preset = _phone,
      Size? window,
      double textScale = 1,
      List<String>? tags = const [],
    }) async {
      final page = await openTitle(
        tester,
        _series(description: description, tags: tags),
        preset: preset,
        window: window,
        textScale: textScale,
      );
      await page.land();
      return page;
    }

    testWidgets('has Read more when it is cut, and only then', (tester) async {
      for (final (preset, lines) in [(_phone, 4), (_tablet, 3)]) {
        final whole = List.filled(lines, 'One line.').join('\n');
        await open(tester, whole, preset: preset);
        expect(find.text(whole), findsOneWidget);
        expect(_more, findsNothing, reason: '$lines lines');
        await open(tester, '$whole\nMore', preset: preset);
        expect(_shown(tester, 'One line.').maxLines, lines);
        expect(_moreLabel(tester), 'Read more');
      }
      await open(tester, 'Five words and no more. ' * 5, textScale: 2);
      expect(_more, findsOneWidget);
    });

    testWidgets('opens in place and closes, by the button and by a tap on it', (
      tester,
    ) async {
      final long = 'The storm takes the last bridge with it. ' * 12;
      await open(tester, long);
      final top = tester.getRect(find.textContaining('The storm')).topLeft;
      final closed = tester.getSize(find.textContaining('The storm')).height;
      for (final press in [_more, find.textContaining('The storm')]) {
        await tester.tap(press);
        await tester.pump();
        expect(_moreLabel(tester), 'Show less');
        expect(
          tester.getSize(find.textContaining('The storm')).height,
          greaterThan(2 * closed),
        );
        expect(tester.getTopLeft(find.textContaining('The storm')), top);
        await tester.tap(find.textContaining('The storm'));
        await tester.pump();
        expect(_moreLabel(tester), 'Read more');
        expect(tester.getSize(find.textContaining('The storm')).height, closed);
      }
      // A short one has nothing to open.
      await open(tester, 'Short.');
      await tester.tap(find.text('Short.'));
      await tester.pump();
      expect(_more, findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('closed from far down, the page goes back to its heading, and '
        'the focus stays on the button', (tester) async {
      final long = 'The storm takes the last bridge with it. ' * 200;
      await open(tester, long, preset: FormFactorPreset.desktopNarrow);
      for (var i = 0; i < 8 && focusedStopId() != 'title-read-more'; i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      expect(focusedStopId(), 'title-read-more');
      await press(tester, 'O');
      expect(focusedStopId(), 'title-read-more');
      expect(_moreLabel(tester), 'Show less');
      final position = _position(tester);
      final text = tester.getRect(find.textContaining('The storm'));
      position.jumpTo(position.pixels + text.bottom - 300);
      await tester.pump();
      expect(tester.getRect(_heading).bottom, lessThan(0));
      await press(tester, 'O');
      await tester.pump();
      expect(_moreLabel(tester), 'Read more');
      expect(focusedStopId(), 'title-read-more');
      final header = tester.getRect(findStop('title-back')).bottom;
      expect(tester.getRect(_heading).top, greaterThanOrEqualTo(header));
      expect(tester.getRect(_heading).top, lessThan(header + 60));
      expect(tester.getRect(_more).bottom, lessThan(700));
    });

    testWidgets('in a window dragged wider until it is whole, the button goes, '
        'and the focus on it to the next stop', (tester) async {
      final text = 'The storm takes the last bridge with it. ' * 6;
      await open(tester, text, preset: FormFactorPreset.desktopNarrow);
      for (var i = 0; i < 8 && focusedStopId() != 'title-read-more'; i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      expect(focusedStopId(), 'title-read-more');
      await resizeTo(tester, const Size(1000, 700));
      await resizeTo(tester, const Size(599, 700));
      if (_more.evaluate().isNotEmpty) {
        fail('the text of this test is too long for its window');
      }
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNotNull);
      expect(focusedStopId(), isNot('title-back'));
      await resizeTo(tester, const Size(500, 700));
      expect(_moreLabel(tester), 'Read more');

      // Opened, and whole by itself: there is nothing to close.
      await tester.tap(_more);
      await tester.pump();
      expect(_moreLabel(tester), 'Show less');
      await resizeTo(tester, const Size(599, 700));
      expect(_more, findsNothing);
      await resizeTo(tester, const Size(500, 700));
      expect(_moreLabel(tester), 'Show less');
    });

    testWidgets('of a whole web page costs no more than its first lines', (
      tester,
    ) async {
      final page = 'The storm takes the last bridge with it. ' * 500;
      await open(tester, page);
      final shown = _shown(tester, 'The storm').data!;
      expect(shown.length, lessThanOrEqualTo(1200));
      expect(_more, findsOneWidget);
      await tester.tap(_more);
      await tester.pump();
      expect(_shown(tester, 'The storm').data, page.trim());
    });

    testWidgets('that was not sent is said, once that is known', (
      tester,
    ) async {
      final loaded = _series(description: ' ', tags: null);
      final page = await openTitle(tester, loaded, seed: seedOf(loaded));
      expect(find.text('No description available.'), findsNothing);
      await page.land();
      expect(find.text('No description available.'), findsOneWidget);
      expect(_heading, findsOneWidget);
      expect(_more, findsNothing);
      expect(find.byType(NfTags), findsNothing);
    });
  });

  group('the next episode', () {
    testWidgets('is counted down: a day and more by the hour, then by the '
        'minute, and the card alone is built', (tester) async {
      final loaded = _series(airsIn: const Duration(days: 1, hours: 3));
      final page = await openTitle(tester, loaded);
      await page.land();
      await tester.pumpAndSettle();
      expect(find.text('Episode 13 of Season 1 airs in'), findsOneWidget);
      expect(find.text('1 day 3 h'), findsOneWidget);
      var built = await _builtIn(() => _minutes(tester, 119));
      expect(built.where((type) => type == TitleAiring), hasLength(2));
      expect(built.toSet(), hasLength(1), reason: '$built');
      expect(find.text('1 day 1 h'), findsOneWidget);
      await _minutes(tester, 65);
      expect(find.textContaining(RegExp(r'^23 h 5\d min$')), findsOneWidget);
      built = await _builtIn(() => _minutes(tester, 10));
      expect(built, List.filled(10, TitleAiring));
    });

    testWidgets('has come: it airs now, for as long as the page is open, and '
        'asks for nothing more', (tester) async {
      final page = await openTitle(
        tester,
        _series(airsIn: const Duration(minutes: 3)),
      );
      await page.land();
      await tester.pumpAndSettle();
      await _minutes(tester, 4);
      expect(find.text('Airing now'), findsOneWidget);
      final built = await _builtIn(() => _minutes(tester, 90));
      expect(built, isEmpty);
      expect(find.text('Airing now'), findsOneWidget);
    });

    testWidgets('that has aired already, or never will, has no card and no '
        'gap', (tester) async {
      Future<double> headingAt(Duration? airsIn) async {
        final page = await openTitle(tester, _series(airsIn: airsIn));
        await page.land();
        return tester.getTopLeft(_heading).dy;
      }

      final without = await headingAt(null);
      for (final when in const [Duration(hours: -1), Duration(days: 9000)]) {
        expect(await headingAt(when), without, reason: '$when');
        expect(_card, findsNothing);
      }
    });

    /// Opens a page whose next episode airs in ninety minutes, has [hide] take
    /// it out of sight, and expects nothing drawn for an hour, and the right
    /// words in the first frame that shows it again.
    Future<void> rests(
      WidgetTester tester, {
      required Future<void> Function() hide,
      required Future<void> Function() show,
    }) async {
      final page = await openTitle(
        tester,
        _series(airsIn: const Duration(minutes: 90)),
      );
      await page.land();
      await tester.pumpAndSettle();
      expect(find.text('1 h 30 min'), findsOneWidget);
      await hide();
      await tester.pumpAndSettle();
      final built = await _builtIn(() => _minutes(tester, 60));
      expect(built, isEmpty);
      await show();
      expect(find.textContaining(RegExp(r'^(29|30) min$')), findsOneWidget);
      await _minutes(tester, 2);
      expect(find.textContaining(RegExp(r'^(27|28) min$')), findsOneWidget);
    }

    testWidgets('rests while another page is over this one', (tester) async {
      late NavigatorState navigator;
      await rests(
        tester,
        hide: () async {
          navigator = Navigator.of(tester.element(find.byType(TitleScreen)));
          navigator.push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          );
        },
        show: () async {
          navigator.pop();
          await tester.pump();
        },
      );
      await tester.pumpAndSettle();
    });

    testWidgets('rests while it is scrolled away', (tester) async {
      await rests(
        tester,
        hide: () async => _position(tester).jumpTo(700),
        show: () async {
          _position(tester).jumpTo(0);
          await tester.pump();
        },
      );
    });

    testWidgets('rests in the background, and not in a window that only has '
        'not the keyboard', (tester) async {
      void go(List<AppLifecycleState> states) =>
          states.forEach(tester.binding.handleAppLifecycleStateChanged);
      addTearDown(() => go([AppLifecycleState.resumed]));
      await rests(
        tester,
        hide: () async =>
            go([AppLifecycleState.inactive, AppLifecycleState.hidden]),
        show: () async {
          go([AppLifecycleState.inactive]);
          await tester.pump();
        },
      );
    });

    testWidgets('reads in the direction of its words in an Arabic page', (
      tester,
    ) async {
      final ar = lookupAppLocalizations(const Locale('ar'));
      final days = ar.titleDays(2), hours = ar.titleHours(14);
      final page = await openTitle(
        tester,
        _series(airsIn: const Duration(days: 2, hours: 14)),
        locale: const Locale('ar'),
      );
      await page.land();
      final time = tester.renderObject<RenderParagraph>(
        find.textContaining(hours),
      );
      final text = time.text.toPlainText();
      Rect boxOf(String part) => time
          .getBoxesForSelection(
            TextSelection(
              baseOffset: text.indexOf(part),
              extentOffset: text.indexOf(part) + part.length,
            ),
          )
          .first
          .toRect();
      expect(
        boxOf(days).left,
        Bidi.hasAnyRtl(days)
            ? greaterThan(boxOf(hours).left)
            : lessThan(boxOf(hours).left),
      );
    });
  });

  group('how far the person is', () {
    testWidgets(
      'stands in Resume, as a ring round its sign and the time left, and a '
      'screen reader hears it with the name',
      (tester) async {
        final semantics = tester.ensureSemantics();
        for (final (preset, size) in [
          (_phone, 28.0),
          (_tablet, 30.0),
          (FormFactorPreset.desktop, 30.0),
          (FormFactorPreset.tv, 24.0),
        ]) {
          final loaded = _series();
          final page = await openTitle(
            tester,
            loaded,
            preset: preset,
            history: _begun(loaded),
          );
          await page.land();
          final reason = preset.name;
          expect(tester.getSize(_ring), Size.square(size), reason: reason);
          expect(
            tester
                .widget<NfButton>(
                  find.ancestor(of: _play, matching: find.byType(NfButton)),
                )
                .progress!
                .value,
            .4,
          );
          // On a TV it has the focus, and is drawn larger than it lies.
          final play = tester.getRect(_play).inflate(preset.isTv ? 8 : 0);
          for (final part in [_ring, _left('36 min left')]) {
            expect(part, findsOneWidget, reason: reason);
            expect(play.contains(tester.getRect(part).topLeft), isTrue);
            expect(play.contains(tester.getRect(part).bottomRight), isTrue);
          }
          expect(
            tester.getSemantics(find.text('Resume E1')).label,
            'Resume E1, 40% watched, 36 minutes left',
            reason: reason,
          );
        }
        semantics.dispose();
      },
    );

    testWidgets('moves nothing as the title lands: the buttons beside Play '
        'stand where they stood', (tester) async {
      for (final (preset, window) in [
        (_phone, null),
        (_tablet, null),
        (FormFactorPreset.desktop, null),
        (FormFactorPreset.desktop, const Size(840, 700)),
        (FormFactorPreset.tv, null),
      ]) {
        final loaded = _series();
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          window: window,
          history: _begun(loaded),
          seed: seedOf(loaded),
        );
        await tester.pump();
        final play = tester.getRect(_play);
        final bookmark = tester.getRect(_bookmark);
        expect(_ring, findsNothing);
        await page.land();
        expect(_ring, findsOneWidget);
        expect(_left('36 min'), findsOneWidget);
        expect(tester.getRect(_play), play, reason: '${preset.name} $window');
        expect(tester.getRect(_bookmark), bookmark, reason: preset.name);
      }
    });

    testWidgets(
      'gives way to the name where the button is narrow: the words are '
      'shorter, and then they go, and the ring is always there',
      (tester) async {
        final forms = <String?>{};
        final loaded = _series();
        for (final width in [390.0, 360.0, 330.0, 320.0]) {
          for (final textScale in [1.0, 1.3, 1.5, 1.75, 2.0]) {
            final page = await openTitle(
              tester,
              loaded,
              window: Size(width, 900),
              textScale: textScale,
              history: _begun(loaded),
            );
            await page.land();
            final why = '$width x$textScale';
            final name = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.descendant(
                  of: _play,
                  matching: find.text('Resume E1'),
                ),
                matching: find.byType(RichText),
              ),
            );
            expect(name.didExceedMaxLines, isFalse, reason: why);
            expect(tester.getSize(_ring), const Size.square(28), reason: why);
            forms.add(
              [
                for (final left in ['36 min left', '36 min'])
                  if (_left(left).evaluate().isNotEmpty) left,
              ].firstOrNull,
            );
          }
        }
        expect(forms, {'36 min left', '36 min', null});
      },
    );

    testWidgets('is told on a phone 360 dp wide too, if only by the ring, and '
        'the name is whole', (tester) async {
      final semantics = tester.ensureSemantics();
      final film = skyLoaded(title: 'Hollow Peak');
      final series = skyLoaded(
        title: 'Hollow Peak',
        type: MultimediaContentType.series,
        episodes: [
          for (var season = 1; season <= 10; season++)
            for (var number = 1; number <= 12; number++)
              Episode(
                name: 'Episode $number',
                url: 'https://site.test/s${season}e$number',
                season: season,
                episode: number,
              ),
        ],
      );
      final episodes = series.item.episodes!;
      for (final (title, episode, name, words) in [
        (film, null, 'Resume', '36 min left'),
        (series, episodes[3], 'Resume S1 E4', '36 min'),
        (series, episodes.last, 'Resume S10 E12', null),
      ]) {
        for (final (width, textScale) in [
          (360.0, 1.0),
          (360.0, 2.0),
          (320.0, 2.0),
        ]) {
          final why = '$name at $width x$textScale';
          final page = await openTitle(
            tester,
            title,
            window: Size(width, 800),
            textScale: textScale,
            history: FakeHistory(row: rowOf(title.item.url, episode)),
          );
          await page.land();
          final said = find.descendant(of: _play, matching: find.text(name));
          final line = tester.renderObject<RenderParagraph>(
            find.descendant(of: said, matching: find.byType(RichText)),
          );
          expect(line.didExceedMaxLines, isFalse, reason: why);
          final play = tester.getRect(_play);
          expect(play.contains(tester.getTopLeft(said)), isTrue, reason: why);
          expect(play.contains(tester.getBottomRight(said)), isTrue);
          final ring = tester.getRect(_ring);
          expect(ring.size, const Size.square(28), reason: why);
          final room = ring.left - play.left;
          expect(room, greaterThanOrEqualTo(10), reason: why);
          expect(
            tester.getTopLeft(said).dx - ring.right,
            closeTo(8, .1),
            reason: why,
          );
          if (textScale == 1) {
            expect(
              [
                for (final left in ['36 min left', '36 min'])
                  if (_left(left).evaluate().isNotEmpty) left,
              ].firstOrNull,
              words,
              reason: why,
            );
          }
          final last = words == null || _left('36 min').evaluate().isEmpty
              ? said
              : _left('36 min');
          final end = play.right - tester.getBottomRight(last).dx;
          expect(end, greaterThanOrEqualTo(12.9), reason: why);
          // In the middle, but for the last few dp of a full button.
          expect(room, closeTo(end, 3), reason: why);
          expect(
            tester.getSemantics(said).label,
            '$name, 40% watched, 36 minutes left',
            reason: why,
          );
        }
      }
      semantics.dispose();
    });

    testWidgets('is not there while Play says Play: nothing begun, a player '
        'that takes no place, a live channel', (tester) async {
      final loaded = _series();
      final other = [
        for (final player in kExternalPlayers)
          for (final start in player.starts.values)
            if (!start.takesPlace) OtherPlayer(player, start),
      ].first;
      for (final (what, title, history, player) in [
        ('nothing begun', loaded, FakeHistory(), null),
        ('another player', loaded, _begun(loaded), other),
        (
          'live',
          skyLoaded(type: MultimediaContentType.livestream),
          FakeHistory(row: rowOf(skyLoaded().item.url, null)),
          null,
        ),
      ]) {
        final page = await openTitle(
          tester,
          title,
          history: history,
          otherPlayer: player,
        );
        await page.land();
        expect(_play, findsOneWidget, reason: what);
        expect(find.textContaining('Resume'), findsNothing, reason: what);
        expect(_ring, findsNothing, reason: what);
      }
    });
  });

  group('a title that is not out yet', () {
    testWidgets('says so in the place of Play, which goes and plays nothing; '
        'Bookmark stays where it is', (tester) async {
      for (final preset in [_phone, _tablet]) {
        final loaded = _series(comingSoon: true);
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          history: _begun(loaded),
          seed: seedOf(loaded),
        );
        final play = tester.getRect(_play);
        final bookmark = tester.getRect(_bookmark);
        await tester.tap(_play);
        await tester.pump();
        expect(find.text('Opening…'), findsOneWidget);
        await page.land();
        expect(find.text('Opening…'), findsNothing);
        expect(_play, findsNothing);
        expect(_ring, findsNothing);
        expect(find.text('Coming soon'), findsOneWidget);
        expect(tester.getRect(_card).topLeft, play.topLeft);
        expect(tester.getRect(_card).height, play.height);
        expect(tester.getRect(_bookmark), bookmark);
        expect(page.navigator.launches, isEmpty);
      }
    });

    testWidgets('gives a focus on Play to Bookmark', (tester) async {
      final loaded = _series(comingSoon: true);
      final page = await openTitle(
        tester,
        loaded,
        preset: FormFactorPreset.desktopNarrow,
        seed: seedOf(loaded),
      );
      for (var i = 0; i < 6 && focusedStopId() != 'title-play'; i++) {
        await press(tester, 'D');
      }
      expect(focusedStopId(), 'title-play');
      await page.land();
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'title-bookmark');
    });
  });

  for (final locale in const ['en', 'hi', 'kn', 'ar']) {
    testWidgets('nothing is cut or runs over: $locale', (tester) async {
      for (final (window, textScale) in const [
        (Size(320, 640), 2.0),
        (Size(360, 800), 1.0),
        (Size(600, 960), 2.0),
        (Size(834, 1194), 1.0),
      ]) {
        final loaded = _series(
          description: '$_text ' * 20,
          tags: const ['A tag that is longer than its line can ever be'],
          airsIn: const Duration(days: 300, hours: 14),
        );
        final page = await openTitle(
          tester,
          loaded,
          window: window,
          textScale: textScale,
          locale: Locale(locale),
          history: _begun(loaded),
        );
        await page.land();
        expect(tester.takeException(), isNull, reason: '$window x$textScale');
        for (final part in [_play, find.byType(TitleAiring)]) {
          final box = tester.getRect(part);
          for (final text in tester.renderObjectList<RenderParagraph>(
            find.descendant(of: part, matching: find.byType(RichText)),
          )) {
            // As drawn: in large text a button's name may be drawn smaller.
            final at = Rect.fromPoints(
              text.localToGlobal(Offset.zero),
              text.localToGlobal(text.size.bottomRight(Offset.zero)),
            );
            expect(text.didExceedMaxLines, isFalse);
            expect(at.left, greaterThanOrEqualTo(box.left));
            expect(at.right, lessThanOrEqualTo(box.right));
          }
        }
      }
    });
  }
}
