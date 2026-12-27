// Settings' first page (plan 6A, Task 6A-4): what it lists and under which
// captions, what a press opens, what a change builds again, where it keeps
// clear of the chrome and the bars, and what a screen reader hears. Its place
// in the app, with Back and the scroll it comes back to, is
// test/app/router/settings_routes_test.dart's. On a TV the list stands beside a
// page always: what that is to a list whose sections come and go, or don't fit
// the screen, is here too, and the rest is settings_tv_test.dart's.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfRow;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/builds.dart';
import '../../support/settings_fakes.dart';
import 'support/panes_host.dart' show sectionNamed;

final _l10n = AppLocalizationsEn();

/// Something that rows are shown by, off at first.
final class _Flag extends Notifier<bool> {
  @override
  bool build() => false;

  void turn({required bool on}) => state = on;
}

final _flag = NotifierProvider<_Flag, bool>(_Flag.new);

bool _whenFlagged(SettingsScope scope) => scope.watch(_flag);

/// The rows of a section that is there while the flag is on.
List<SettingsRow> _flagged(String section) => [
  ActionRow(
    id: '$section.a',
    icon: fakeRows(section, 1).single.icon,
    title: (_) => 'a',
    onPressed: (_, _) async {},
    shownWhen: _whenFlagged,
  ),
];

/// The list over [tree], laid out like [preset] in chrome of [insets], on a TV
/// with its page. Gives what is opened from it, in order.
Future<List<String>> _pump(
  WidgetTester tester,
  SettingsTree tree, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  EdgeInsetsDirectional insets = EdgeInsetsDirectional.zero,
  Locale? locale,
}) async {
  final opened = <String>[];
  final note = SettingsNote();
  addTearDown(note.dispose);
  await pumpAppScreen(
    tester,
    ShellInsets(
      insets: insets,
      child: SettingsScreen(
        tree: tree,
        twoPanes: preset == FormFactorPreset.tv,
        onGo: (place) => opened.add('$place'),
        note: note,
      ),
    ),
    preset: preset,
    locale: locale,
  );
  await tester.pumpAndSettle();
  return opened;
}

void _turn(WidgetTester tester, {required bool on}) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
      listen: false,
    ).read(_flag.notifier).turn(on: on);

/// What the page says, top to bottom.
List<String> _texts(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Text),
    ),
  ))
    text.data ?? text.textSpan!.toPlainText(),
];

void main() {
  setUpAll(loadAppTestFonts);

  final tree = SettingsTree([
    [
      fakeSection('one', fakeRows('one', 1)),
      fakeSection('two', fakeRows('two', 1)),
    ],
    [fakeSection('three', _flagged('three'))],
    [fakeSection('four', fakeRows('four', 1))],
    [fakeSection('five', fakeRows('five', 1))],
  ]);

  testWidgets(
    'names the sections in their groups, each with its line, and a '
    "group's caption stands over its own sections, whichever group is empty",
    (tester) async {
      await _pump(tester, tree);
      expect(_texts(tester), [
        'Settings',
        'Search',
        ...['one', 'about one', 'two', 'about two'],
        ...['Extensions', 'four', 'about four'],
        ...['App', 'five', 'about five'],
      ]);

      // As its first row comes, so does the section, with its caption.
      _turn(tester, on: true);
      await tester.pumpAndSettle();
      expect(_texts(tester), [
        'Settings',
        'Search',
        ...['one', 'about one', 'two', 'about two'],
        ...[_l10n.settingsGroupAccounts, 'three', 'about three'],
        ...['Extensions', 'four', 'about four'],
        ...['App', 'five', 'about five'],
      ]);

      await _pump(
        tester,
        SettingsTree([
          [fakeSection('one', _flagged('one'))],
          [fakeSection('two', fakeRows('two', 1))],
        ]),
      );
      expect(_texts(tester), [
        'Settings',
        'Search',
        ...[_l10n.settingsGroupAccounts, 'two', 'about two'],
      ]);
    },
  );

  testWidgets('a press opens the section', (tester) async {
    final opened = await _pump(tester, tree);
    for (final title in ['two', 'five']) {
      await tester.tap(find.widgetWithText(NfRow, title));
    }
    expect(opened, ['two', 'five']);
  });

  testWidgets('on a TV the focus stays on its section as another comes and '
      'goes, and goes to the next as its own goes', (tester) async {
    await _pump(tester, tree, preset: FormFactorPreset.tv);
    // The shell isn't here to give the first focus: the first key does.
    await press(tester, 'DDD');
    expectFocus('settings-list.four');
    _turn(tester, on: true);
    await tester.pumpAndSettle();
    expectFocus('settings-list.four');
    await press(tester, 'U');
    expectFocus('settings-list.three');
    _turn(tester, on: false);
    await tester.pumpAndSettle();
    expectFocus('settings-list.four');
  });

  testWidgets('a line that changes builds its own row and no other', (
    tester,
  ) async {
    await _pump(
      tester,
      SettingsTree([
        [
          fakeSection('one', fakeRows('one', 1)),
          fakeSection(
            'two',
            fakeRows('two', 1),
            line: (_, scope) => scope.watch(_flag) ? 'on' : 'off',
          ),
        ],
      ]),
    );
    expect(_texts(tester), containsAllInOrder(['two', 'off']));
    final built = await builtBy(tester, () async => _turn(tester, on: true));
    expect(_texts(tester), containsAllInOrder(['two', 'on']));
    expect([for (final row in built.whereType<NfRow>()) row.title], ['two']);
    expect(built.whereType<ListView>(), isEmpty);
  });

  testWidgets('keeps clear of the chrome and of the bars, and scrolls under '
      'them', (tester) async {
    final long = SettingsTree([
      [
        for (var index = 0; index < 14; index++)
          fakeSection('s$index', fakeRows('s$index', 1)),
      ],
    ]);
    Rect box(String text) => tester.getRect(find.text(text).last);

    // A phone with a cutout and a home bar, and the pill over that.
    await _pump(
      tester,
      long,
      insets: const EdgeInsetsDirectional.only(bottom: 68 + 34),
    );
    tester.view.viewPadding = const FakeViewPadding(
      top: 47 * 3,
      bottom: 34 * 3,
    );
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpAndSettle();
    // As Library's: 8 dp under the bar, in the middle of 40.
    expect(box('Settings').center.dy, moreOrLessEquals(47 + 8 + 20));
    // The list fills the page behind them, and ends clear of both.
    expect(
      tester.getRect(find.byType(ListView)),
      const Rect.fromLTRB(0, 0, 390, 844),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.widgetWithText(NfRow, 's13')).bottom,
      844 - (68 + 34) - 24,
    );

    // On its side, the pill at the top, and the cutout beside the page.
    await _pump(
      tester,
      long,
      preset: FormFactorPreset.phoneLandscape,
      insets: const EdgeInsetsDirectional.only(top: 72),
    );
    tester.view.viewPadding = const FakeViewPadding(
      left: 47 * 3,
      bottom: 21 * 3,
    );
    await tester.pumpAndSettle();
    expect(box('Settings').top, inInclusiveRange(72 + 8, 72 + 24));
    expect(box('Settings').left, 47 + 20);
    expect(tester.getRect(find.widgetWithText(NfRow, 's0')).left, 47 + 20);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.widgetWithText(NfRow, 's13')).bottom,
      390 - 21 - 24,
    );
  });

  testWidgets('its title begins where the boards draw it', (tester) async {
    // Under the pill, which ends at 80 on a desktop and at 78 elsewhere.
    for (final (preset, pill, at) in [
      (FormFactorPreset.phoneLandscape, 78.0, const Offset(20, 94)),
      (FormFactorPreset.tabletPortrait, 78.0, const Offset(32, 102)),
      (FormFactorPreset.desktop, 80.0, const Offset(48, 112)),
    ]) {
      await _pump(
        tester,
        tree,
        preset: preset,
        insets: EdgeInsetsDirectional.only(top: pill),
      );
      expect(tester.getTopLeft(find.text('Settings')), at, reason: '$preset');
    }
  });

  testWidgets('on a TV the title stays over a list that is longer than the '
      'screen, and the section with the focus is on it', (tester) async {
    await _pump(
      tester,
      SettingsTree([
        [
          for (var index = 0; index < 14; index++)
            fakeSection('s$index', fakeRows('s$index', 1)),
        ],
      ]),
      preset: FormFactorPreset.tv,
      insets: const EdgeInsetsDirectional.only(start: 40),
    );
    final title = tester.getRect(find.text('Settings'));
    for (final (keys, stop) in [('D' * 14, 's13'), ('U' * 13, 's0')]) {
      await press(tester, keys);
      await tester.pumpAndSettle();
      expectFocus('settings-list.$stop');
      final box = tester.getRect(sectionNamed(stop));
      expect(box.top, greaterThanOrEqualTo(title.bottom), reason: stop);
      expect(box.bottom, lessThanOrEqualTo(540), reason: stop);
      expect(tester.getRect(find.text('Settings').hitTestable()), title);
    }
  });

  testWidgets('a screen reader hears the page by its name, the title and the '
      'captions as headings, and each row as one button', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pump(tester, tree);
      expect(
        tester.getSemantics(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && (widget.properties.namesRoute ?? false),
          ),
        ),
        isSemantics(label: 'Settings', namesRoute: true, scopesRoute: true),
      );
      expect(
        tester.getSemantics(find.text('Settings')),
        isSemantics(label: 'Settings', isHeader: true),
      );
      expect(
        tester.getSemantics(find.text('App')),
        isSemantics(label: 'App', isHeader: true),
      );
      expect(
        tester.getSemantics(find.text('five')),
        isSemantics(
          label: 'five\nabout five',
          isButton: true,
          hasTapAction: true,
        ),
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('nothing is cut at 200 % text, in English, Hindi and Kannada', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final language in ['en', 'hi', 'kn']) {
      await _pump(tester, tree, locale: Locale(language));
      _turn(tester, on: true);
      await tester.pumpAndSettle();
      for (final text in find.byType(RichText).evaluate()) {
        final paragraph = text.renderObject! as RenderParagraph;
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: '$language: ${paragraph.text.toPlainText()}',
        );
      }
      expect(tester.takeException(), isNull, reason: language);
    }
  });
}
