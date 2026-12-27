// Plan 7C, R1: a desktop's screen reader hears live text and the names of pages,
// though Flutter's engines there drop both marks. What is announced goes over
// `flutter/accessibility` (`takeAnnouncements`).
//
// On Windows and Linux a message waits until the one before should be read
// (line 1): the last two groups. The rule itself is the kit's
// (`nf_live_test.dart`); here is what becomes of words that wait, for Narrator
// reads only the second of two that come close together, and Orca the first.
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/desktop/spoken_marks.dart';
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState, searchLastChoiceProvider;
import 'package:skystream/features/search/search.dart' show SearchScreen;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../features/extensions/support/hub_fakes.dart';
import '../../features/extensions/support/hub_pump.dart';
import '../../features/extensions/support/hub_showcase.dart' show showcase;
import '../../features/search/support/held_screen.dart';
import '../../features/search/support/held_search.dart';
import '../../features/title/support/page_view_support.dart';
import '../../features/title/support/sources_fakes.dart' show tmdbLoaded;
import '../../features/title/support/title_fakes.dart' show letLand;
import '../../support/page_names.dart' show announced;
import '../../support/search_fakes.dart';

const TargetPlatformVariant _desktops = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
  TargetPlatform.linux,
});

/// The words of a live text, and whether they are news, as a page has them.
typedef _News = ({String text, bool live});

Widget _live(ValueNotifier<_News> news) => ValueListenableBuilder(
  valueListenable: news,
  builder: (_, now, _) =>
      Semantics(liveRegion: now.live, child: Text(now.text)),
);

ValueNotifier<_News> _news(String text, {bool live = true}) {
  final news = ValueNotifier<_News>((text: text, live: live));
  addTearDown(news.dispose);
  return news;
}

/// A page with a name, as the app's have it: its heading, or a node round it.
Route<void> _page(String name, {Widget child = const SizedBox(height: 40)}) =>
    MaterialPageRoute<void>(
      builder: (_) => Column(
        children: [
          Semantics(
            container: true,
            namesRoute: true,
            header: true,
            headingLevel: 1,
            child: Text(name),
          ),
          child,
        ],
      ),
    );

/// How long a text that has spoken waits for its next words to stand still.
const Duration _rest = Duration(milliseconds: 500);

/// Where a message waits for the one before.
const TargetPlatformVariant _oneOfTwo = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

const Duration _soon = Duration(milliseconds: 50);

/// How long a message of so many words is taken to be read.
Duration _reads(int words) => Duration(milliseconds: 500 + 400 * words);

/// Lets what was said last be read to its end where the next one waits for that:
/// up to four words. On a Mac nothing waits, and no time passes.
Future<void> _readOut(WidgetTester tester) async {
  if (_oneOfTwo.values.contains(defaultTargetPlatform)) {
    await tester.pump(_reads(4));
  }
}

/// Has a reader busy until [_busy] from now, and takes that message.
Future<void> _keepBusy(WidgetTester tester) async {
  NfLive.sayIn(tester.view, _sentence, TextDirection.ltr);
  await tester.idle();
  expect(announced(tester), [_sentence]);
}

const _sentence = 'Could not save it: the disk is full, free some space';
final Duration _busy = _reads(11);

void main() {
  /// [child] in the app's frame. The semantics tree is there from the start, as
  /// `testWidgets` has it unless it is told otherwise.
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Widget Function(Widget navigator)? around,
  }) async {
    await pumpNf(
      tester,
      Material(child: child),
      preset: FormFactorPreset.desktop,
      theme: NfTheme.build(device: DeviceClass.desktop),
      above: (app) => SpokenMarks(child: app),
      around: around,
    );
    await tester.pump();
  }

  NavigatorState navigator(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first);

  testWidgets(
    'live text is said as it comes, as its words change and as it turns live, and never again for a build with the same words',
    (tester) async {
      final news = _news('Loading');
      await pump(tester, _live(news));
      expect(announced(tester), ['Loading']);

      tester.element(find.text('Loading')).markNeedsBuild();
      news.value = (text: 'Loading', live: true);
      await tester.pump();
      expect(announced(tester), isEmpty, reason: 'the same words');

      await tester.pump(_rest);
      await _readOut(tester);
      news.value = (text: '3 results', live: true);
      await tester.pump();
      expect(announced(tester), ['3 results']);

      news.value = (text: 'Sorted by year', live: false);
      await tester.pump();
      expect(announced(tester), isEmpty, reason: 'it only stands there');

      await _readOut(tester);
      news.value = (text: 'Sorted by year', live: true);
      await tester.pump();
      expect(announced(tester), ['Sorted by year']);
    },
    variant: _desktops,
  );

  testWidgets(
    'words that go on changing are said once they stand still, the last ones alone',
    (tester) async {
      final news = _news('Volume, 50%');
      await pump(tester, _live(news));
      expect(announced(tester), ['Volume, 50%']);
      for (var volume = 55; volume <= 100; volume += 5) {
        news.value = (text: 'Volume, $volume%', live: true);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(announced(tester), isEmpty);
      await tester.pump(_rest);
      expect(announced(tester), ['Volume, 100%']);
      await tester.pump(_rest);
      await _readOut(tester);
      news.value = (text: 'Volume, 95%', live: true);
      await tester.pump();
      expect(announced(tester), [
        'Volume, 95%',
      ], reason: 'at once after a rest');

      // There and back again within the rest is no news.
      news.value = (text: 'Volume, 90%', live: true);
      await tester.pump();
      news.value = (text: 'Volume, 95%', live: true);
      await tester.pump();
      await tester.pump(_rest * 2);
      expect(announced(tester), isEmpty);
    },
    variant: _desktops,
  );

  testWidgets(
    'what waits to be said is not said under a cover, but once it shows again',
    (tester) async {
      final news = _news('1 of 9');
      await pump(tester, _live(news));
      news.value = (text: '2 of 9', live: true);
      await tester.pump();
      announced(tester);
      unawaited(navigator(tester).push(_page('Dune')));
      await tester.pumpAndSettle();
      await tester.pump(_rest);
      await _readOut(tester);
      expect(announced(tester), ['Dune']);
      await _readOut(tester);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(announced(tester), ['2 of 9']);
    },
    variant: _desktops,
  );

  testWidgets('what is out of view says nothing until it is scrolled into it', (
    tester,
  ) async {
    final news = _news('Loading');
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pump(
      tester,
      LayoutBuilder(
        builder: (_, box) => ListView(
          controller: scroll,
          children: [
            SizedBox(height: box.maxHeight + 50),
            _live(news),
            SizedBox(height: box.maxHeight),
          ],
        ),
      ),
    );
    expect(find.text('Loading', skipOffstage: false), findsOneWidget);
    expect(announced(tester), isEmpty);
    for (final offset in [200.0, 0.0, 200.0]) {
      scroll.jumpTo(offset);
      await tester.pump();
    }
    expect(announced(tester), ['Loading'], reason: 'once');

    // It changes, and is out of view again before it has rested.
    news.value = (text: '3 results', live: true);
    await tester.pump();
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump(_rest);
    await _readOut(tester);
    expect(announced(tester), isEmpty);
    scroll.jumpTo(200);
    await tester.pump();
    expect(announced(tester), ['3 results']);
  }, variant: _desktops);

  testWidgets('work that ended under a cover is said when it begins again', (
    tester,
  ) async {
    final news = _news('Updating');
    await pump(tester, _live(news));
    expect(announced(tester), ['Updating']);
    await _readOut(tester);
    unawaited(navigator(tester).push(_page('Dune')));
    await tester.pumpAndSettle();
    announced(tester);
    news.value = (text: 'Updating', live: false);
    await tester.pump();
    navigator(tester).pop();
    await tester.pumpAndSettle();
    await _readOut(tester);
    expect(announced(tester), isEmpty);
    news.value = (text: 'Updating', live: true);
    await tester.pump();
    expect(announced(tester), ['Updating']);
  }, variant: _desktops);

  testWidgets(
    'live text inside a row that is read as one is said with the row',
    (tester) async {
      final news = _news('2 of 5');
      await pump(
        tester,
        MergeSemantics(
          child: Row(children: [const Text('Downloads'), _live(news)]),
        ),
      );
      expect(announced(tester), ['Downloads\n2 of 5']);
      await tester.pump(_rest);
      await _readOut(tester);
      news.value = (text: '3 of 5', live: true);
      await tester.pump();
      expect(announced(tester), ['Downloads\n3 of 5']);
      news.value = (text: '4 of 5', live: false);
      await tester.pump();
      expect(announced(tester), isEmpty);
    },
    variant: _desktops,
  );

  testWidgets(
    'a page under another says nothing, and what came meanwhile once it shows again',
    (tester) async {
      final news = _news('Loading');
      await pump(tester, _live(news));
      announced(tester);
      await tester.pump(_rest);
      await _readOut(tester);
      Future<void> cover() async {
        unawaited(navigator(tester).push(_page('Dune')));
        await tester.pumpAndSettle();
      }

      await cover();
      expect(announced(tester), ['Dune']);
      news.value = (text: '3 results', live: true);
      await tester.pump();
      news.value = (text: '4 results', live: true);
      await tester.pump();
      await _readOut(tester);
      expect(announced(tester), isEmpty);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(announced(tester), ['4 results'], reason: 'the last, once');

      await _readOut(tester);
      await cover();
      announced(tester);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(announced(tester), isEmpty, reason: 'it was said before');
    },
    variant: _desktops,
  );

  testWidgets(
    'a page says its name as it opens, and not as it shows again or takes another name',
    (tester) async {
      await pump(tester, const SizedBox.expand());
      final wide = ValueNotifier(false);
      addTearDown(wide.dispose);
      unawaited(
        navigator(tester).push(
          MaterialPageRoute<void>(
            builder: (_) => ValueListenableBuilder(
              valueListenable: wide,
              builder: (_, isWide, _) => Semantics(
                key: ValueKey(isWide),
                container: true,
                namesRoute: true,
                child: Text(isWide ? 'Popular, 24 films' : 'Popular'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(announced(tester), ['Popular']);
      wide.value = true;
      await tester.pump();
      expect(announced(tester), isEmpty, reason: 'the same page');

      for (var i = 0; i < 2; i++) {
        await _readOut(tester);
        unawaited(navigator(tester).push(_page('Dune')));
        await tester.pumpAndSettle();
        expect(announced(tester), ['Dune'], reason: 'a page of its own');
        navigator(tester).pop();
        await tester.pumpAndSettle();
        expect(announced(tester), isEmpty, reason: 'it was open already');
      }
    },
    variant: _desktops,
  );

  testWidgets(
    "an alert of the kit says its name, over a tab's page that is silent meanwhile",
    (tester) async {
      final news = _news('Loading');
      await pump(
        tester,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => Material(child: _live(news)),
          ),
        ),
      );
      announced(tester);
      await tester.pump(_rest);
      await _readOut(tester);
      unawaited(
        confirmNf(
          tester.element(find.text('Loading')),
          title: 'Delete it?',
          body: 'It is gone for good.',
          confirmLabel: 'Delete',
          cancelLabel: 'Cancel',
        ),
      );
      await tester.pumpAndSettle();
      expect(announced(tester).join('\n'), contains('Delete it?'));
      news.value = (text: '3 results', live: true);
      await tester.pump();
      await _readOut(tester);
      expect(announced(tester), isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(announced(tester), ['3 results']);
    },
    variant: _desktops,
  );

  testWidgets(
    'a toast is said once, over an open alert too, and not as it is replaced or goes',
    (tester) async {
      final toasts = NfToastController();
      addTearDown(toasts.dispose);
      await pump(
        tester,
        const Text('Page'),
        around: (navigator) => NfToastHost(
          suppressed: ValueNotifier(false),
          controller: toasts,
          child: navigator,
        ),
      );
      Future<List<String>> after(void Function() step) async {
        await _readOut(tester);
        step();
        await tester.pump();
        await tester.pump(_rest);
        return announced(tester);
      }

      const first = NfToast('Cache cleared', title: 'Storage');
      const second = NfToast('Added to bookmarks');
      expect(await after(() => toasts.show(first)), ['Storage, Cache cleared']);
      expect(await after(() => toasts.show(second, instead: first)), [
        'Added to bookmarks',
      ]);
      expect(await after(toasts.dismissCurrent), isEmpty);
      await tester.pumpAndSettle();
      expect(announced(tester), isEmpty);

      unawaited(
        confirmNf(
          tester.element(find.text('Page')),
          title: 'Delete it?',
          body: 'It is gone for good.',
          confirmLabel: 'Delete',
          cancelLabel: 'Cancel',
        ),
      );
      await tester.pumpAndSettle();
      announced(tester);
      expect(await after(() => toasts.show(second)), ['Added to bookmarks']);
      await tester.pumpAndSettle();
    },
    variant: _desktops,
  );

  testWidgets('a text field that takes the focus says its name on a Mac, whose '
      'engine leaves it out, and nowhere else', (tester) async {
    final first = FocusNode(), second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await pump(
      tester,
      Column(
        children: [
          for (final (name, node) in [('Search', first), ('Address', second)])
            Semantics(
              label: name,
              child: TextField(focusNode: node),
            ),
        ],
      ),
    );
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    expect(announced(tester), isEmpty);
    for (final (node, name) in [
      (first, 'Search'),
      (second, 'Address'),
      (first, 'Search'),
    ]) {
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(announced(tester), isMac ? [name] : isEmpty, reason: name);
      // What is written in it is the engine's to say.
      await tester.enterText(find.byType(TextField).first, 'a$name');
      await tester.pump();
      if (node == first) expect(announced(tester), isEmpty);
    }
  }, variant: _desktops);

  testWidgets('a name and live text of one frame are one message, the name '
      'first: Windows has room for one', (tester) async {
    await pump(tester, const SizedBox.expand());
    announced(tester);
    unawaited(
      navigator(tester).push(
        MaterialPageRoute<void>(
          builder: (_) => Column(
            children: [
              _live(_news('Loading')),
              Semantics(
                container: true,
                namesRoute: true,
                child: const Text('Dune'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(announced(tester), ['Dune\nLoading']);
  }, variant: _desktops);

  testWidgets(
    'a reader that is switched on while the app runs is told what stands there, and one that comes back hears what is new',
    (tester) async {
      final news = _news('Loading');
      await pump(tester, _live(news));
      expect(announced(tester), isEmpty);
      var reader = tester.ensureSemantics();
      await tester.pumpAndSettle();
      expect(announced(tester), ['Loading']);
      reader.dispose();
      await tester.pumpAndSettle();
      news.value = (text: '3 results', live: true);
      await tester.pump();
      await _readOut(tester);
      expect(announced(tester), isEmpty);
      reader = tester.ensureSemantics();
      await tester.pumpAndSettle();
      expect(announced(tester), ['3 results']);
      reader.dispose();
    },
    variant: _desktops,
    semanticsEnabled: false,
  );

  testWidgets("the kit's field has its name with text in it too, on a Mac "
      'aloud', (tester) async {
    final typed = TextEditingController(text: 'lanterns');
    addTearDown(typed.dispose);
    final node = FocusNode();
    addTearDown(node.dispose);
    await pump(
      tester,
      NfTextField(controller: typed, focusNode: node, hint: 'Search films'),
    );
    expect(announced(tester), isEmpty);
    node.requestFocus();
    await tester.pumpAndSettle();
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    expect(announced(tester), [if (isMac) 'Search films']);
    // Its hint is its name while it is empty: once, not twice.
    for (final text in ['', 'l']) {
      typed.text = text;
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byType(EditableText)).label,
        'Search films',
        reason: '"$text"',
      );
    }
    expect(announced(tester), isEmpty);
  }, variant: _desktops);

  testWidgets('a dialog whose field has its very name says it once', (
    tester,
  ) async {
    final typed = TextEditingController();
    addTearDown(typed.dispose);
    final field = FocusNode(), other = FocusNode();
    addTearDown(field.dispose);
    addTearDown(other.dispose);
    await pump(tester, const SizedBox.expand());
    announced(tester);
    unawaited(
      navigator(tester).push(
        _page(
          'Search settings',
          child: Material(
            child: Column(
              children: [
                NfTextField(
                  controller: typed,
                  focusNode: field,
                  autofocus: true,
                  hint: 'Search settings',
                ),
                Focus(
                  focusNode: other,
                  child: const SizedBox.square(dimension: 9),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(field.hasFocus, isTrue);
    expect(announced(tester), ['Search settings']);
    // Come back to later, the field says it.
    other.requestFocus();
    await tester.pumpAndSettle();
    field.requestFocus();
    await tester.pumpAndSettle();
    expect(announced(tester), [
      if (defaultTargetPlatform == TargetPlatform.macOS) 'Search settings',
    ]);
  }, variant: _desktops);

  group('what waits for a message to be read', () {
    testWidgets('is said with it over, whoever says it, as one message', (
      tester,
    ) async {
      final sources = _news('Loading'), sorting = _news('');
      await pump(tester, Column(children: [_live(sources), _live(sorting)]));
      expect(announced(tester), ['Loading']);
      await tester.pump(_soon);
      NfLive.say(tester.element(find.text('Loading')), 'Copied');
      await tester.pump(_soon);
      sorting.value = (text: 'Sorted by size', live: true);
      await tester.pump();
      expect(announced(tester), isEmpty);
      await tester.pump(_reads(1) - _soon * 2);
      expect(announced(tester), ['Copied\nSorted by size']);

      // And the other way about: live text after what a page says itself.
      await tester.pump(_reads(4));
      await _keepBusy(tester);
      sources.value = (text: '3 results', live: true);
      await tester.pump();
      expect(announced(tester), isEmpty);
      await tester.pump(_busy);
      expect(announced(tester), ['3 results']);
    }, variant: _oneOfTwo);

    testWidgets('of a text that changes meanwhile only the newest is said', (
      tester,
    ) async {
      final news = _news('');
      await pump(tester, _live(news));
      await _keepBusy(tester);
      for (final text in ['Sorted by size', 'Sorted by year']) {
        news.value = (text: text, live: true);
        await tester.pump();
        await tester.pump(_rest);
      }
      await tester.pump(_busy);
      expect(announced(tester), ['Sorted by year']);

      // It changes right before it is due, and is said as it has stood still.
      await tester.pump(_reads(3));
      await _keepBusy(tester);
      await tester.pump(_busy - _soon * 4);
      news.value = (text: 'Sorted by size', live: true);
      await tester.pump();
      await tester.pump(_soon * 2);
      news.value = (text: 'Sorted by name', live: true);
      await tester.pump();
      await tester.pump(_soon * 4);
      expect(announced(tester), isEmpty, reason: 'the older holds no more');
      await tester.pump(_rest);
      expect(announced(tester), ['Sorted by name']);
    }, variant: _oneOfTwo);

    testWidgets('words that go back to what was heard are no news, and those '
        'in between are once they come again', (tester) async {
      final news = _news('Loading');
      await pump(tester, _live(news));
      await tester.pump(_reads(1));
      announced(tester);
      await _keepBusy(tester);
      for (final text in ['3 results', 'Loading']) {
        news.value = (text: text, live: true);
        await tester.pump();
        await tester.pump(_rest);
      }
      await tester.pump(_busy * 2);
      expect(announced(tester), isEmpty);
      news.value = (text: '3 results', live: true);
      await tester.pump();
      expect(announced(tester), ['3 results']);
    }, variant: _oneOfTwo);

    testWidgets('text that is covered as it is due is said once it shows '
        'again', (tester) async {
      final news = _news('');
      await pump(tester, _live(news));
      await _keepBusy(tester);
      news.value = (text: '2 of 9', live: true);
      await tester.pump();
      unawaited(navigator(tester).push(_page('Dune')));
      await tester.pumpAndSettle();
      await tester.pump(_busy);
      expect(announced(tester), ['Dune']);
      await tester.pump(_reads(1));
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(announced(tester), ['2 of 9']);
      await tester.pump(_busy);
      expect(announced(tester), isEmpty, reason: 'once');
    }, variant: _oneOfTwo);

    testWidgets('text that is out of view as it is due is said once it is '
        'scrolled into it', (tester) async {
      final news = _news('');
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pump(
        tester,
        LayoutBuilder(
          builder: (_, box) => ListView(
            controller: scroll,
            children: [
              SizedBox(height: box.maxHeight - 100),
              _live(news),
              SizedBox(height: box.maxHeight),
            ],
          ),
        ),
      );
      await _keepBusy(tester);
      news.value = (text: '3 results', live: true);
      await tester.pump();
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      await tester.pump(_busy);
      expect(announced(tester), isEmpty);
      scroll.jumpTo(0);
      await tester.pump();
      expect(announced(tester), ['3 results']);
    }, variant: _oneOfTwo);

    testWidgets('work that has ended meanwhile is not said, and is once it '
        'begins again', (tester) async {
      final news = _news('Updating', live: false);
      await pump(tester, _live(news));
      await _keepBusy(tester);
      for (final live in [true, false]) {
        news.value = (text: 'Updating', live: live);
        await tester.pump();
      }
      await tester.pump(_busy);
      expect(announced(tester), isEmpty);
      news.value = (text: 'Updating', live: true);
      await tester.pump();
      expect(announced(tester), ['Updating']);
    }, variant: _oneOfTwo);

    testWidgets('live text inside a row that is read as one still holds', (
      tester,
    ) async {
      final news = _news('', live: false);
      await pump(
        tester,
        MergeSemantics(
          child: Row(children: [const Text('Downloads'), _live(news)]),
        ),
      );
      await _keepBusy(tester);
      news.value = (text: '3 of 5', live: true);
      await tester.pump();
      await tester.pump(_busy);
      expect(announced(tester), ['Downloads\n3 of 5']);
    }, variant: _oneOfTwo);

    testWidgets('of pages that one goes through quickly only the one on show '
        'says its name, and another as one comes back to it', (tester) async {
      await pump(tester, const SizedBox.expand());
      await _keepBusy(tester);
      unawaited(navigator(tester).push(_page('Dune')));
      await tester.pumpAndSettle();
      navigator(tester).pop();
      await tester.pumpAndSettle();
      for (final name in ['Heat', 'Ran']) {
        unawaited(navigator(tester).push(_page(name)));
        await tester.pumpAndSettle();
      }
      expect(announced(tester), isEmpty);
      await tester.pump(_busy);
      expect(announced(tester), ['Ran']);
      await tester.pump(_reads(1));
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(announced(tester), ['Heat'], reason: 'nobody has heard it yet');
      await tester.pump(_reads(1));
      unawaited(navigator(tester).push(_page('Ran')));
      await tester.pumpAndSettle();
      announced(tester);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(announced(tester), isEmpty, reason: 'it was heard');
    }, variant: _oneOfTwo);

    // The two belong together, in this order: the second begins well within the
    // time that the last message of the first takes to be read. The first ends
    // with a message that waits, which would leave a timer behind.
    for (final name in [
      'goes with the app',
      'and the next app says its first message at once',
    ]) {
      testWidgets(name, (tester) async {
        final news = _news('Loading');
        await pump(tester, _live(news));
        expect(announced(tester), ['Loading']);
        NfLive.sayIn(tester.view, 'Copied', TextDirection.ltr);
        await tester.idle();
        expect(announced(tester), isEmpty, reason: 'it waits');
      }, variant: _oneOfTwo);
    }
  });

  group('what a page says itself', () {
    /// As under [SpokenMarks], which stands over the whole app. These pages
    /// stand alone here.
    void takeTurns(WidgetTester tester) =>
        addTearDown(NfLive.takeTurnsIn(tester.view));

    testWidgets('that a check began, and what came of it: both are heard, and '
        'the beginning not when it is over before a reader gets to it', (
      tester,
    ) async {
      takeTurns(tester);
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage);
      await tester.pump(_reads(1));
      announced(tester);
      Future<void> check() async {
        unawaited(hubControllerOf(tester).check());
        await tester.pump(_soon);
        stage.pass.end(checked: 3);
        await tester.pump(_soon);
      }

      await check();
      final began = AppLocalizationsEn().extHubChecking;
      expect(announced(tester), [began]);
      await tester.pump(_busy);
      expect(announced(tester), [statusSays(tester)]);

      await tester.pump(_busy);
      await _keepBusy(tester);
      await check();
      await tester.pump(_busy);
      expect(announced(tester), [statusSays(tester)]);
    }, variant: _oneOfTwo);

    testWidgets('how many have a title: the last count alone', (tester) async {
      takeTurns(tester);
      final providers = [
        for (final name in ['Alpha', 'Gamma'])
          skyEntry(name.toLowerCase(), name: name),
      ];
      final page = await openTitle(
        tester,
        tmdbLoaded(id: 7, title: 'Glass Harbor', imdbId: 'tt900000007'),
        prepare: (page) => page.calls.switchOn(),
        views: Stream.value(viewOf(providers)),
      );
      await page.land();
      await letLand(tester);
      await tester.pumpAndSettle();
      await tester.pump(_busy);
      announced(tester);
      await _keepBusy(tester);
      for (final one in providers) {
        page.sources.searchOf(one).answer(['Glass Harbor']);
        await letLand(tester);
        await tester.pumpAndSettle();
      }
      await tester.pump(_busy);
      expect(announced(tester), [
        '${AppLocalizationsEn().availableSources}, 2 of 2 providers',
      ]);
    }, variant: _oneOfTwo);

    for (final (where, only) in [
      ('all providers', false),
      ('one provider', true),
    ]) {
      testWidgets('how a search of $where ended: not once another has begun', (
        tester,
      ) async {
        takeTurns(tester);
        final one = skyEntry('com.nimbus', name: 'Nimbus');
        Future<void> hold(SearchSectionStatus status, {int hits = 0}) =>
            holdSearch(
              tester,
              heldQuery([
                heldSection(one, status, hits: hits),
              ], only: only ? one : null),
            );
        await pumpHeldSearch(
          tester,
          providers: [one],
          query: const SearchResultsState(),
        );
        if (only) {
          ProviderScope.containerOf(
            tester.element(find.byType(SearchScreen)),
            listen: false,
          ).read(searchLastChoiceProvider.notifier).keep(onlyOf(one));
        }
        await hold(SearchSectionStatus.searching);
        await tester.pump(_busy);
        announced(tester);
        await _keepBusy(tester);
        await hold(SearchSectionStatus.results, hits: 3);
        await hold(SearchSectionStatus.searching);
        await tester.pump(_busy);
        expect(announced(tester), isEmpty);
        await hold(SearchSectionStatus.results, hits: 5);
        expect(announced(tester), hasLength(1));
      }, variant: _oneOfTwo);
    }
  });
}
