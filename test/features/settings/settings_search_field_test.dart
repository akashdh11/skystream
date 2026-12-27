// The way through the search over Settings (plan 6F, Task 6F-12): the button
// and its key, the field, the list of what is found, and the row that a page
// stands on afterwards. What is found is settings_search_test.dart's.
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfFieldButton,
        NfIcons,
        NfInteractive,
        NfMenuRow,
        NfRow,
        NfRowCaption,
        NfTextField;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_search_field.dart';
import 'package:skystream/features/settings/presentation/settings_section_list.dart';
import 'package:skystream/features/settings/settings.dart';

import '../../support/app_golden.dart' show loadAppTestFonts, pumpAppScreen;
import '../../support/settings_fakes.dart';
import 'support/panes_host.dart';

/// How often the line of a row was read.
int _reads = 0;

SettingsTree _tree() => SettingsTree([
  [
    fakeSection('first', fakeRows('first', 3)),
    fakeSection('second', [
      ...fakeRows('second', 40),
      ActionRow(
        id: 'second.wanted',
        icon: NfIcons.key,
        title: (_) => 'wanted',
        line: (_, _) {
          _reads++;
          return 'far below';
        },
        onPressed: (_, _) async {},
      ),
      ...fakeRows('second', 5, from: 40),
      fakePageRow('second', fakePage('deeper', fakeRows('deeper', 3))),
    ]),
  ],
  [
    SettingsSection(
      id: 'drawn',
      title: (_) => 'drawn',
      line: (_, _) => 'by itself',
      icon: NfIcons.settings,
      page: SettingsPageSpec.body(
        id: 'drawn',
        title: (_) => 'drawn',
        body: (_) => const Text('a page of its own'),
      ),
    ),
  ],
]);

/// Settings in one pane, as the router shows it: the list, or a page.
class _OnePane extends StatefulWidget {
  const _OnePane(this.tree);

  final SettingsTree tree;

  @override
  State<_OnePane> createState() => _OnePaneState();
}

class _OnePaneState extends State<_OnePane> {
  final SettingsNote _note = SettingsNote();
  SettingsPlace? place;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _go(SettingsPlace to) => setState(() => place = to);

  @override
  Widget build(BuildContext context) => switch (place) {
    null => SettingsScreen(
      tree: widget.tree,
      twoPanes: false,
      onGo: _go,
      note: _note,
    ),
    final at => SettingsPlacePage(
      tree: widget.tree,
      place: at,
      onGo: _go,
      note: _note,
    ),
  };
}

Future<_OnePaneState> _pumpPhone(
  WidgetTester tester, {
  SettingsTree? tree,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
}) async {
  await pumpAppScreen(
    tester,
    _OnePane(tree ?? _tree()),
    preset: preset,
    locale: locale,
  );
  await tester.pumpAndSettle();
  return tester.state(find.byType(_OnePane));
}

final _button = find.byType(NfFieldButton);
final _field = find.byType(NfTextField);

Future<void> _type(WidgetTester tester, String words) async {
  await tester.enterText(_field, words);
  await tester.pumpAndSettle();
}

/// The rows of what was found, by their titles.
List<String> _found(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.label,
];

/// Ctrl+F or Cmd+F, and whether somebody took it.
Future<bool> _find(WidgetTester tester, LogicalKeyboardKey modifier) async {
  await tester.sendKeyDownEvent(modifier);
  final used = await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
  return used;
}

void main() {
  setUpAll(loadAppTestFonts);
  setUp(() => _reads = 0);

  final wanted = find.widgetWithText(NfRow, 'wanted');

  testWidgets('a phone finds a row far down a page and stands on it', (
    tester,
  ) async {
    final settings = await _pumpPhone(tester);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await _type(tester, 'want');
    expect(_found(tester), ['wanted']);
    await tester.tap(find.byType(NfMenuRow));
    await tester.pumpAndSettle();
    expect('${settings.place}', 'second');
    expect(_field, findsNothing);
    expect(wanted.hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(wanted).dy,
      lessThan(FormFactorPreset.phonePortrait.logicalSize.height / 2),
    );
    // Only for a frame was all of the page built.
    expect(find.widgetWithText(NfRow, 'second row 0'), findsNothing);
  });

  for (final from in ['first', 'second']) {
    testWidgets('two panes stand on the row, from the page of $from', (
      tester,
    ) async {
      await pumpPanes(tester, tree: _tree(), place: from);
      expect(wanted.hitTestable(), findsNothing, reason: from);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      await _type(tester, 'wanted');
      await tester.tap(find.byType(NfMenuRow));
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'second');
      expect(wanted.hitTestable(), findsOneWidget, reason: from);
    });
  }

  testWidgets('beside a page a first key goes to the chosen section, and the '
      'search is over the list', (tester) async {
    await pumpPanes(tester, tree: _tree(), place: 'second');
    await press(tester, 'D');
    expectFocus('settings-list.second');
    await press(tester, 'U');
    expectFocus('settings-list.first');
    await press(tester, 'U');
    expectFocus('settings-search');
    await press(tester, 'D');
    expect(focusedStopId(), startsWith('settings-list.'));
  });

  group('beside a page the search is no section:', () {
    /// Puts the focus on the search, over the page of `second`, which the keys
    /// have rested on, or over a page in it, which is the place.
    Future<(PanesHostState, String)> onSearch(
      WidgetTester tester, {
      required bool open,
    }) async {
      final page = open ? 'second/deeper' : 'second';
      final host = await pumpPanes(
        tester,
        tree: _tree(),
        place: open ? page : null,
      );
      await press(tester, open ? 'D' : 'DD');
      await restKeys(tester);
      expectFocus('settings-list.second');
      expect(shownPage(tester), page);
      await press(tester, 'UU');
      expectFocus('settings-search');
      return (host, page);
    }

    for (final open in [true, false]) {
      final over = open ? 'an open page' : 'a page that is only looked at';
      testWidgets('the focus rests there over $over', (tester) async {
        final (host, page) = await onSearch(tester, open: open);
        await restKeys(tester);
        expectFocus('settings-search');
        expect(shownPage(tester), page);
        expect(host.went, isEmpty);
      });

      testWidgets('Tab goes on to the list over $over', (tester) async {
        final (host, page) = await onSearch(tester, open: open);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await restKeys(tester);
        expect(focusedStopId(), 'settings-list.second');
        expect(shownPage(tester), page);
        expect(host.went, isEmpty);
      });

      testWidgets('→ goes into the page that shows, $over', (tester) async {
        final (host, page) = await onSearch(tester, open: open);
        await press(tester, 'R');
        await restKeys(tester);
        expect(
          focusedStopId(),
          startsWith('settings-${page.replaceAll('/', '-')}.'),
        );
        expect(shownPage(tester), page);
        expect(host.went, open ? isEmpty : ['second']);
      });
    }
  });

  testWidgets('with keys alone: Ctrl+F, the words, ↓ and OK', (tester) async {
    final host = await pumpPanes(tester, tree: _tree(), place: 'first');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(await _find(tester, LogicalKeyboardKey.control), isTrue);
    expect(_field, findsOneWidget);
    await _type(tester, 'wanted');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('settings-found.0');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(host.went, ['second']);
    expectFocus('settings-second.wanted');
    expect(wanted.hitTestable(), findsOneWidget);
  });

  testWidgets('Enter in the field takes the first on a desktop', (
    tester,
  ) async {
    final host = await pumpPanes(tester, tree: _tree(), place: 'first');
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await _type(tester, 'deeper');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(host.went, ['second/deeper']);
    expect(shownPage(tester), 'second/deeper');
  });

  testWidgets('a page that draws itself opens', (tester) async {
    final settings = await _pumpPhone(tester);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await _type(tester, 'itself');
    expect(_found(tester), ['drawn']);
    await tester.tap(find.byType(NfMenuRow));
    await tester.pumpAndSettle();
    expect('${settings.place}', 'drawn');
    expect(find.text('a page of its own'), findsOneWidget);
  });

  testWidgets('Back closes the search and leaves the page as it was', (
    tester,
  ) async {
    final host = await pumpPanes(tester, tree: _tree(), place: 'first');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    final before = focusedStopId();
    await _find(tester, LogicalKeyboardKey.control);
    await _type(tester, 'wanted');
    expect(await pressBack(tester), isTrue);
    expect(_field, findsNothing);
    expect(host.went, isEmpty);
    expect(shownPage(tester), 'first');
    expect(focusedStopId(), before);
  });

  testWidgets('Esc closes the search, with something typed too', (
    tester,
  ) async {
    final host = await pumpPanes(tester, tree: _tree(), place: 'first');
    for (final words in ['', 'wanted']) {
      await _find(tester, LogicalKeyboardKey.control);
      await _type(tester, words);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_field, findsNothing, reason: words);
      expect(host.went, isEmpty);
      expect(shownPage(tester), 'first');
    }
  });

  testWidgets('the key opens it from the end of a long list too', (
    tester,
  ) async {
    await _pumpPhone(
      tester,
      preset: FormFactorPreset.desktopNarrow,
      tree: SettingsTree([
        [
          for (var index = 0; index < 40; index++)
            fakeSection('s$index', fakeRows('s$index', 1)),
        ],
      ]),
    );
    await tester.fling(
      find.byType(Scrollable).first,
      const Offset(0, -4000),
      8000,
    );
    await tester.pumpAndSettle();
    expect(_button, findsNothing);
    expect(await _find(tester, LogicalKeyboardKey.control), isTrue);
    expect(_field, findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a phone on its side with the keyboard up scrolls the field '
        'away and shows what was found, at $scale times the text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetViewInsets);
      final settings = await _pumpPhone(
        tester,
        preset: FormFactorPreset.phoneLandscape,
      );
      await tester.tap(_button);
      await tester.pumpAndSettle();
      final typing = tester.state<EditableTextState>(find.byType(EditableText));
      tester.view.viewInsets = FakeViewPadding(
        bottom: 200 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      // The field that has the keyboard is still the same one.
      expect(tester.state(find.byType(EditableText)), same(typing));
      expect(typing.widget.focusNode.hasFocus, isTrue);

      await _type(tester, 'zebra');
      expect(tester.takeException(), isNull);
      await _type(tester, 'deeper');
      expect(tester.takeException(), isNull);
      final row = find.widgetWithText(NfMenuRow, 'deeper row 2');
      await tester.scrollUntilVisible(
        row,
        // More than a finger moves before a list follows it.
        50,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(row.hitTestable(), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect('${settings.place}', 'second/deeper');
    });
  }

  testWidgets('the key opens it once, and not over another window', (
    tester,
  ) async {
    await pumpPanes(tester, tree: _tree(), place: 'first');
    expect(await _find(tester, LogicalKeyboardKey.control), isTrue);
    await _find(tester, LogicalKeyboardKey.control);
    expect(_field, findsOneWidget);
    expect(find.byType(SettingsSearchButton), findsOneWidget);
    await pressBack(tester);
    expect(_field, findsNothing);
  });

  testWidgets('it has as much room under it as every heading has over it', (
    tester,
  ) async {
    await pumpPanes(tester, tree: _tree(), place: 'first');
    Finder inList(Finder it) =>
        find.descendant(of: find.byType(SettingsSectionList), matching: it);
    Rect heading(int at) =>
        tester.getRect(inList(find.byType(NfRowCaption)).at(at));
    // The sections of the first group are two.
    final before = tester.getRect(inList(find.byType(NfInteractive)).at(1));
    expect(
      heading(0).top - tester.getRect(find.byType(SettingsSearchButton)).bottom,
      heading(1).top - before.bottom,
    );
  });

  testWidgets('Cmd+F is the key on a Mac, and Ctrl+F is not', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await pumpPanes(tester, tree: _tree(), place: 'first');
    await _find(tester, LogicalKeyboardKey.control);
    expect(_field, findsNothing);
    await _find(tester, LogicalKeyboardKey.meta);
    expect(_field, findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('nothing is read before the first letter', (tester) async {
    await _pumpPhone(tester);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(_reads, 0);
    await _type(tester, '  ');
    expect(_reads, 0);
    expect(_found(tester), isEmpty);
    await _type(tester, 'w');
    final once = _reads;
    expect(once, greaterThan(0));
    await _type(tester, 'wa');
    expect(_reads, once);
  });

  testWidgets('says that there is nothing, and how much there is', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    String said() => find.semantics
        .byPredicate((node) => node.flagsCollection.isLiveRegion)
        .evaluate()
        .map((node) => node.label)
        .where((label) => label.isNotEmpty)
        .single;
    await _pumpPhone(tester);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await _type(tester, 'zebra');
    expect(find.textContaining('zebra'), findsWidgets);
    expect(said(), contains('zebra'));
    expect(_found(tester), isEmpty);
    await _type(tester, 'wanted');
    expect(said(), contains('1'));
    semantics.dispose();
  });

  testWidgets('right to left, with the way to the row', (tester) async {
    await _pumpPhone(tester, locale: const Locale('ar'));
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await _type(tester, 'deeper row 1');
    expect(_found(tester), ['deeper row 1']);
    expect(find.text('second › deeper'), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(NfIcons.settings).last).dx,
      greaterThan(tester.getCenter(find.text('deeper row 1').last).dx),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a TV has no search', (tester) async {
    await pumpPanes(tester, tree: _tree(), preset: FormFactorPreset.tv);
    expect(_button, findsNothing);
    expect(await _find(tester, LogicalKeyboardKey.control), isFalse);
    expect(_field, findsNothing);
  });
}
