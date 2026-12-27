// A page that a card opened to play (plan 4B, Task 4B-9; HOME-04, TVN-13): it
// presses its own Play, once, and whoever begins to look around takes that back.
// How a press waits is title_press_test.dart's, and how the wish gets here
// test/app/router/title_route_test.dart's.
import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionTimedOut;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phonePortrait;
const _host = 'vega.test';

LoadedTitle _series() => skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: episodesAt('https://site.test', 4),
);

/// The page of [loaded], opened to play, left in its third episode when it is
/// [begun].
Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle loaded, {
  FormFactorPreset preset = _tv,
  bool begun = true,
}) async {
  final page = await openTitle(
    tester,
    loaded,
    preset: preset,
    seed: seedOf(loaded, type: MultimediaContentType.series),
    history: begun && (loaded.item.episodes?.length ?? 0) > 2
        ? FakeHistory(row: rowOf(loaded.item.url, loaded.item.episodes![2]))
        : null,
    autoPlay: true,
  );
  await tester.pump();
  return page;
}

final _opening = find.text('Opening…');
final _play = findStop('title-play');

NavigatorState _navigator(WidgetTester tester) =>
    Navigator.of(tester.element(find.byType(TitleScreen, skipOffstage: false)));

/// Opens a route over the page, over all of it or as a dialog.
Future<void> _cover(WidgetTester tester, {required bool all}) async {
  unawaited(
    _navigator(tester).push(
      PageRouteBuilder<void>(
        opaque: all,
        transitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => const SizedBox.expand(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _uncover(WidgetTester tester) async {
  _navigator(tester).pop();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}

Future<void> _meets(
  WidgetTester tester,
  OpenPage page, {
  HostCheckState state = HostCheckState.needsPerson,
}) async {
  final now = clock.now();
  page.checks
    ..put(
      HostCheck(
        host: _host,
        state: state,
        since: now,
        metAt: now,
        sources: page.checks.readSources.last!,
      ),
    )
    ..emit();
  await letLand(tester);
}

/// The app goes out of sight, and comes back.
Future<void> _leaveApp(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [_phone, _tv, FormFactorPreset.desktop]) {
    testWidgets('${preset.name}: it says "Opening…" and plays what Play would, '
        'once', (tester) async {
      final loaded = _series();
      final page = await _open(tester, loaded, preset: preset);
      expect(_opening, findsOneWidget);
      expect(page.navigator.launches, isEmpty);
      await page.land();
      expect(page.navigator.launches, hasLength(1));
      expect(
        page.navigator.launches.single.episode?.url,
        loaded.item.episodes![2].url,
      );
      await tester.pumpAndSettle();
      expect(_opening, findsNothing);
      expect(page.navigator.launches, hasLength(1));
    });
  }

  group('asked for from somewhere else', () {
    Future<(OpenPage, FakeHistory)> open(
      WidgetTester tester,
      LoadedTitle loaded,
      int? episode, {
      LeftPlace? left,
      HistoryEntry? here,
      FormFactorPreset preset = _tv,
    }) async {
      final history = FakeHistory(
        row:
            here ??
            rowOf(loaded.item.url, loaded.item.episodes?.elementAtOrNull(2)),
      );
      final page = await openTitle(
        tester,
        loaded,
        preset: preset,
        seed: seedOf(
          loaded,
          type: loaded.item.contentType,
          episode: episode == null ? null : (season: 1, episode: episode),
          isAsked: true,
        ).leftAt(left),
        history: history,
        autoPlay: true,
      );
      await tester.pump();
      await page.land();
      await tester.pumpAndSettle();
      return (page, history);
    }

    testWidgets('it plays that episode, whatever the history says, and goes by '
        'the history again once it has played', (tester) async {
      final loaded = _series();
      final (page, history) = await open(tester, loaded, 2);
      expect(
        page.navigator.launches.single.episode?.url,
        loaded.item.episodes![1].url,
      );
      // The player has gone on to the next one.
      history.row.say(
        rowOf(
          loaded.item.url,
          loaded.item.episodes![3],
          time: clock.now().millisecondsSinceEpoch + 60000,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resume E4'), findsOneWidget);
      expect(page.navigator.launches, hasLength(1));
    });

    testWidgets('it plays nothing else in its place, and the page stands as '
        'ever', (tester) async {
      for (final (loaded, episode) in [
        (_series(), 9),
        // Of a series where a film was asked for no episode is the film.
        (_series(), null),
        (skyLoaded(), 1),
      ]) {
        final (page, _) = await open(tester, loaded, episode);
        expect(page.navigator.launches, isEmpty);
        expect(_opening, findsNothing);
        expect(_play, findsOneWidget);
      }
    });

    testWidgets('a film plays', (tester) async {
      final (page, _) = await open(tester, skyLoaded(), null);
      expect(page.navigator.launches, hasLength(1));
      expect(page.navigator.launches.single.start, isNull);
    });

    const there = (place: Duration(minutes: 31), atMs: 5000);
    for (final (what, at, time, begins) in [
      ('not begun here', 0.0, 9000, there.place),
      ('left here before that', 0.4, 4999, there.place),
      ('left here since', 0.4, 5001, null),
    ]) {
      testWidgets('it begins where it was left on the phone, unless it was '
          'watched here since: a film $what', (tester) async {
        final loaded = skyLoaded();
        final (page, _) = await open(
          tester,
          loaded,
          null,
          left: there,
          here: rowOf(loaded.item.url, null, at: at, time: time),
        );
        expect(page.navigator.launches.single.start?.at, begins);
      });
    }

    testWidgets('the place is of that episode alone, and of no other that is '
        'pressed on the page', (tester) async {
      final loaded = _series();
      final (page, _) = await open(
        tester,
        loaded,
        2,
        left: there,
        preset: FormFactorPreset.desktop,
      );
      expect(page.navigator.launches.single.start?.at, there.place);
      final other = findStop('title-episode-1-4');
      await tester.ensureVisible(other);
      await tester.pumpAndSettle();
      await tester.tap(other);
      await tester.pumpAndSettle();
      expect(page.navigator.launches, hasLength(2));
      final last = page.navigator.launches.last;
      expect(last.episode?.url, loaded.item.episodes![3].url);
      expect(last.start, isNull);
    });
  });

  testWidgets('a film and a live channel play too', (tester) async {
    for (final type in [
      MultimediaContentType.movie,
      MultimediaContentType.livestream,
    ]) {
      final page = await _open(tester, skyLoaded(type: type));
      await page.land();
      expect(page.navigator.launches, hasLength(1), reason: type.name);
    }
  });

  testWidgets('nor does a press of Play that waits outlive the app, which goes '
      'out of sight', (tester) async {
    final loaded = _series();
    final page = await openTitle(tester, loaded);
    await tester.tap(findStop('title-play'));
    await tester.pump();
    expect(_opening, findsOneWidget);
    await _leaveApp(tester);
    expect(_opening, findsNothing);
    await page.land();
    await tester.pumpAndSettle();
    expect(page.navigator.launches, isEmpty);
    await tester.tap(findStop('title-play'));
    await tester.pump();
    expect(page.navigator.launches, hasLength(1));
  });

  testWidgets('a page that nobody asked to play plays nothing', (tester) async {
    final loaded = _series();
    final page = await openTitle(tester, loaded, preset: _tv);
    await page.land();
    await tester.pumpAndSettle();
    expect(page.navigator.launches, isEmpty);
  });

  group('it is taken back by', () {
    final ways = <String, Future<void> Function(WidgetTester tester)>{
      'an arrow key': (tester) => press(tester, 'R'),
      'Tab': (tester) => _key(tester, LogicalKeyboardKey.tab),
      'Page Down': (tester) => _key(tester, LogicalKeyboardKey.pageDown),
      'a letter': (tester) => _key(tester, LogicalKeyboardKey.keyF),
      'a touch beside Play': (tester) async {
        await tester.tapAt(const Offset(200, 60));
        await tester.pump();
      },
      'a turn of the wheel': (tester) async {
        final mouse = TestPointer(9, PointerDeviceKind.mouse)
          ..hover(const Offset(200, 200));
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
        await tester.pump();
      },
      'the app going out of sight': _leaveApp,
      'a page over it': (tester) async {
        await _cover(tester, all: true);
        await _uncover(tester);
      },
      'a dialog over it that is none of its own': (tester) async {
        await _cover(tester, all: false);
        await _uncover(tester);
      },
    };
    for (final MapEntry(key: way, value: go) in ways.entries) {
      testWidgets(way, (tester) async {
        final page = await _open(tester, _series());
        expect(_opening, findsOneWidget);
        await go(tester);
        expect(_opening, findsNothing);
        await page.land();
        await tester.pumpAndSettle();
        expect(page.navigator.launches, isEmpty);
        // Play itself is as it always was.
        expect(find.text('Resume E3'), findsOneWidget);
      });
    }
  });

  group('it is not taken back by', () {
    final ways = <String, Future<void> Function(WidgetTester tester)>{
      'OK on Play': (tester) => press(tester, 'O'),
      'a touch on Play': (tester) async {
        await tester.tap(_play);
        await tester.pump();
      },
      'the volume': (tester) => _key(tester, LogicalKeyboardKey.audioVolumeUp),
      'a mouse that moves': (tester) async {
        final mouse = TestPointer(9, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
        await tester.sendEventToBinding(mouse.hover(const Offset(300, 200)));
        await tester.pump();
      },
    };
    for (final MapEntry(key: way, value: go) in ways.entries) {
      testWidgets(way, (tester) async {
        final page = await _open(tester, _series());
        await go(tester);
        expect(_opening, findsOneWidget);
        await page.land();
        await tester.pumpAndSettle();
        expect(page.navigator.launches, hasLength(1));
      });
    }

    testWidgets('the key that opened the page, held and let go', (
      tester,
    ) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      final page = await _open(tester, _series());
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_opening, findsOneWidget);
      await page.land();
      await tester.pumpAndSettle();
      expect(page.navigator.launches, hasLength(1));
      expect(page.bookmarks.writes, isEmpty);
    });

    testWidgets("a site's check, and the person at it", (tester) async {
      final page = await _open(tester, _series());
      await _meets(tester, page);
      await _cover(tester, all: false);
      await press(tester, 'D O');
      expect(_opening, findsOneWidget);
      await _meets(tester, page, state: HostCheckState.cleared);
      await _uncover(tester);
      expect(page.navigator.launches, isEmpty);
      await page.land();
      await tester.pumpAndSettle();
      expect(page.navigator.launches, hasLength(1));
    });
  });

  testWidgets('it ends with the load, and Retry starts nothing by itself', (
    tester,
  ) async {
    for (final failure in <Object>[
      const ExtensionTimedOut(skyPlugin, Duration(seconds: 90)),
      const ExtensionNeedsPerson(skyPlugin, _host),
    ]) {
      final loaded = _series();
      final page = await _open(tester, loaded);
      await page.fail(failure);
      await tester.pumpAndSettle();
      await tester.tap(findStop('title-retry'));
      await tester.pump();
      expect(_opening, findsNothing);
      page.service.loads.last.answer(loaded);
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(page.navigator.launches, isEmpty);
    }
  });

  testWidgets('it ends when there is nothing to play', (tester) async {
    final page = await _open(tester, aniListLoaded(), begun: false);
    await page.land();
    await tester.pumpAndSettle();
    expect(_play, findsNothing);
    expect(page.navigator.launches, isEmpty);
  });

  testWidgets("a press of the person's own waits on through what takes the "
      "page's back", (tester) async {
    final loaded = _series();
    final page = await _open(tester, loaded);
    await press(tester, 'R L');
    expect(_opening, findsNothing);
    await press(tester, 'O R');
    expect(_opening, findsOneWidget);
    await page.land();
    await tester.pumpAndSettle();
    expect(page.navigator.launches, hasLength(1));
  });

  testWidgets('it plays once, however often its route builds it, and not again '
      'after the player', (tester) async {
    final loaded = _series();
    final page = await _open(tester, loaded);
    page.navigator.gate = Completer<void>();
    await page.land();
    expect(page.navigator.launches, hasLength(1));
    await _cover(tester, all: true);
    for (var time = 0; time < 3; time++) {
      final screen = tester.element(
        find.byType(TitleScreen, skipOffstage: false),
      )..markNeedsBuild();
      await tester.pump();
      expect((screen.widget as TitleScreen).autoPlay, isTrue);
    }
    await _uncover(tester);
    page.navigator.gate!.complete();
    await tester.pumpAndSettle();
    expect(page.navigator.launches, hasLength(1));
    expectFocus('title-play');
  });
}
