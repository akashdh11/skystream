// The plain host's window (plan 2F-10, D7; Ruling 2F-12): each kind of node a
// CloudStream plugin's window holds, drawn with the kit, sending what the
// person does to the plugin through its session. v2's ui_node_view_test.dart
// (at f5523ae0) is the behaviour it keeps; the kit's parts are Ruling 2F-12's:
// a toggle is a row that says On or Off and sends `check`, a dropdown opens
// `showNfMenu`, a slider is − and + with its value, progress is a spinner with
// its percentage, a page is its page (plan 2F-11; its own tests are
// cloudstream_page_view_test.dart), and a part the host cannot draw says so.
//
// The window sits in a scroll view on the page of `pumpAppScreen`, as the
// screen puts it in its overlay's, and a test changes it in place, as a new
// `ui` event changes it there. Right to left is the locale Arabic (1E Ruling
// 30). The D-pad, Back, Close and the pictures are the screen's tests, where
// the overlay gives the window its first focus (cloudstream_screen_test.dart).
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        InitialFocus,
        NfButton,
        NfButtonSize,
        NfIconButton,
        NfIcons,
        NfInteractive,
        NfSpinner,
        NfTextField,
        TvTextEntry,
        TvTextEntryScope;
import 'package:sky_extensions/sky_extensions.dart' show CloudStreamUiSession;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/features/extensions/presentation/cloudstream_page_view.dart';
import 'package:skystream/features/extensions/presentation/cloudstream_window_view.dart';

import '../../support/app_golden.dart';
import 'support/cloudstream_ui_fakes.dart';

/// A window shown on a page, which a test changes in place.
final class _Host {
  _Host(this.root);

  final ValueNotifier<Map<String, Object?>> root;

  /// The window's root is [next] from the next frame, as when the plugin's
  /// window changes.
  Future<void> update(WidgetTester tester, Map<String, Object?> next) {
    root.value = next;
    return tester.pump();
  }
}

/// Shows a window whose root is [root] for [session], on a page laid out like
/// [preset], in [locale].
Future<_Host> _show(
  WidgetTester tester,
  CloudStreamUiSession session,
  Map<String, Object?> root, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
}) async {
  final host = _Host(ValueNotifier(root));
  addTearDown(host.root.dispose);
  await pumpAppScreen(
    tester,
    SingleChildScrollView(
      child: ValueListenableBuilder<Map<String, Object?>>(
        valueListenable: host.root,
        builder: (_, root, _) =>
            CloudStreamWindowView(window: window('w1', root), session: session),
      ),
    ),
    preset: preset,
    locale: locale,
  );
  return host;
}

/// The row of the kit that holds [text].
Finder _row(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(NfInteractive));

/// A TV's text entry that answers [value], and records what it was asked:
/// the hint, and whether the text was hidden.
final class _Entry implements TvTextEntry {
  _Entry(this.value);

  final String value;
  final asked = <String>[];

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    asked.add('$hint${obscure ? ', hidden' : ''}');
    return value;
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  late FakeUiApi api;
  late CloudStreamUiSession session;

  setUp(() {
    api = FakeUiApi();
    session = CloudStreamUiSession.test(api);
  });
  tearDown(() => session.dispose());

  testWidgets('text reads plain or as a heading, and tappable text is a row '
      'that clicks; blank text draws nothing', (tester) async {
    await _show(
      tester,
      session,
      column(1, [
        textNode(2, 'Studios', heading: true),
        textNode(3, 'Search is merged'),
        textNode(4, 'Disney', tappable: true),
        textNode(5, '   '),
      ]),
    );
    final semantics = tester.ensureSemantics();
    try {
      final heading = tester.getSemantics(find.text('Studios'));
      expect(heading, isSemantics(label: 'Studios', isHeader: true));
      expect(heading.getSemanticsData().headingLevel, 2);
      expect(
        tester.getSemantics(_row('Disney')),
        isSemantics(label: 'Disney', isButton: true, hasTapAction: true),
      );
    } finally {
      semantics.dispose();
    }
    expect(_row('Search is merged'), findsNothing);
    expect(find.byType(NfInteractive), findsOneWidget);
    await tester.tap(_row('Disney'));
    await tester.pump();
    expect(api.sent, ['4 click null']);
  });

  testWidgets('a button clicks unless disabled; an icon button whose words '
      'name a glyph is an icon button named by them, else its words', (
    tester,
  ) async {
    await _show(
      tester,
      session,
      column(1, [
        {'id': 2, 'kind': 'button', 'text': 'Clear cache', 'tappable': true},
        {
          'id': 3,
          'kind': 'button',
          'text': 'Disabled',
          'tappable': true,
          'enabled': false,
        },
        {'id': 4, 'kind': 'iconButton', 'label': 'Refresh', 'tappable': true},
        {
          'id': 5,
          'kind': 'iconButton',
          'label': 'Frobnicate',
          'tappable': true,
        },
      ]),
    );
    expect(find.widgetWithText(NfButton, 'Clear cache'), findsOneWidget);
    expect(iconButtonNamed('Refresh'), findsOneWidget);
    expect(find.widgetWithText(NfButton, 'Frobnicate'), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, 'Clear cache'));
    await tester.tap(find.widgetWithText(NfButton, 'Disabled'));
    await tester.tap(iconButtonNamed('Refresh'));
    await tester.tap(find.widgetWithText(NfButton, 'Frobnicate'));
    await tester.pump();
    expect(api.sent, ['2 click null', '4 click null', '5 click null']);
  });

  testWidgets(
    'a button that is one sign alone is the icon for it, named by the '
    'app, whichever view it is',
    (tester) async {
      const signs = [
        ('button', '✕', NfIcons.close, 'Close'),
        ('iconButton', '‹', NfIcons.back, 'Back'),
        ('text', '🗑\u{FE0F}', NfIcons.trash, 'Delete'),
        ('image', '🔄', NfIcons.refresh, 'Refresh'),
        ('text', '🔍', NfIcons.search, 'Search'),
        ('button', '⚙\u{FE0E}', NfIcons.settings, 'Settings'),
        ('iconButton', '⋯', NfIcons.more, 'More options'),
      ];
      await _show(
        tester,
        session,
        column(1, [
          for (final (i, (kind, sign, _, _)) in signs.indexed)
            {'id': i + 2, 'kind': kind, 'label': sign, 'tappable': true},
        ]),
      );
      for (final (i, (_, sign, icon, name)) in signs.indexed) {
        expect(tester.widget<NfIconButton>(iconButtonNamed(name)).icon, icon);
        expect(find.text(sign), findsNothing);
        await tester.tap(iconButtonNamed(name));
        await tester.pump();
        expect(api.sent.last, '${i + 2} click null');
      }
    },
  );

  testWidgets(
    'a pressed frame round one sign is its icon, and the extension\'s own '
    'description of a sign names it',
    (tester) async {
      await _show(
        tester,
        session,
        column(1, [
          {
            'id': 2,
            'kind': 'column',
            'tappable': true,
            'children': [
              {'id': 3, 'kind': 'text', 'text': '✕'},
            ],
          },
          {
            'id': 4,
            'kind': 'button',
            'text': '🗑',
            'label': 'Remove this source',
            'tappable': true,
          },
        ]),
      );
      for (final (id, icon, name) in [
        (2, NfIcons.close, 'Close'),
        (4, NfIcons.trash, 'Remove this source'),
      ]) {
        expect(tester.widget<NfIconButton>(iconButtonNamed(name)).icon, icon);
        await tester.tap(iconButtonNamed(name));
        await tester.pump();
        expect(api.sent.last, '$id click null');
      }
    },
  );

  testWidgets(
    'a sign for back beside one that goes on turns pages: both stay signs',
    (tester) async {
      Map<String, Object?> sign(int id, String text) => {
        'id': id,
        'kind': 'button',
        'text': text,
        'tappable': true,
      };
      await _show(
        tester,
        session,
        column(1, [
          {
            'id': 2,
            'kind': 'row',
            'children': [
              sign(3, '‹'),
              {'id': 4, 'kind': 'text', 'text': '2 of 5'},
              sign(5, '›'),
            ],
          },
          {
            'id': 6,
            'kind': 'row',
            'children': [
              sign(7, '←'),
              {'id': 8, 'kind': 'text', 'text': 'Servers'},
            ],
          },
        ]),
      );
      expect(find.widgetWithText(NfButton, '‹'), findsOneWidget);
      expect(find.widgetWithText(NfButton, '›'), findsOneWidget);
      expect(find.byType(NfIconButton), findsOneWidget);
      expect(iconButtonNamed('Back'), findsOneWidget);
    },
  );

  testWidgets(
    'a sign that is no button, one beside words, and one that the app '
    'has no word for stay as they are',
    (tester) async {
      await _show(
        tester,
        session,
        column(1, [
          {'id': 2, 'kind': 'text', 'text': '✕'},
          {'id': 3, 'kind': 'button', 'text': '🗑 Empty', 'tappable': true},
          {'id': 4, 'kind': 'button', 'text': '+', 'tappable': true},
          {'id': 5, 'kind': 'button', 'text': '−', 'tappable': true},
        ]),
      );
      expect(find.text('✕'), findsOneWidget);
      for (final words in ['🗑 Empty', '+', '−']) {
        expect(find.widgetWithText(NfButton, words), findsOneWidget);
      }
      expect(find.byType(NfIconButton), findsNothing);
    },
  );

  testWidgets('a checkbox, a switch and a radio are rows that say On, Off or '
      'selected, and send `check` with the state the person asks for', (
    tester,
  ) async {
    await _show(
      tester,
      session,
      column(1, [
        {
          'id': 2,
          'kind': 'checkbox',
          'text': 'Marvel',
          'checked': true,
          'tappable': true,
        },
        {'id': 3, 'kind': 'switch', 'text': 'Dark posters', 'tappable': true},
        {'id': 4, 'kind': 'radio', 'text': 'Careful', 'tappable': true},
        {
          'id': 5,
          'kind': 'radio',
          'text': 'Fast',
          'checked': true,
          'tappable': true,
        },
      ]),
    );
    expect(
      find.descendant(of: _row('Marvel'), matching: find.text('On')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _row('Dark posters'), matching: find.text('Off')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cs.node.5.state')),
      findsOneWidget,
      reason: 'a selected radio shows that it is',
    );
    expect(
      find.byKey(const ValueKey('cs.node.4.state')),
      findsNothing,
      reason: 'and one that is not, nothing',
    );
    final semantics = tester.ensureSemantics();
    try {
      expect(
        tester.getSemantics(_row('Marvel')),
        isSemantics(
          label: 'Marvel',
          isButton: true,
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(_row('Dark posters')),
        isSemantics(
          label: 'Dark posters',
          hasToggledState: true,
          isToggled: false,
        ),
      );
      expect(
        tester.getSemantics(_row('Fast')),
        isSemantics(
          label: 'Fast',
          hasCheckedState: true,
          isChecked: true,
          isInMutuallyExclusiveGroup: true,
        ),
      );
      expect(
        tester.getSemantics(_row('Careful')),
        isSemantics(label: 'Careful', hasCheckedState: true, isChecked: false),
      );
    } finally {
      semantics.dispose();
    }
    await tester.tap(_row('Marvel'));
    await tester.tap(_row('Dark posters'));
    await tester.tap(_row('Careful'));
    await tester.pump();
    expect(api.sent, ['2 check false', '3 check true', '4 check true']);
  });

  testWidgets("a row of the plugin's words beside a switch is one toggle row "
      "(NetNarva's 23 rows), its second line under the first", (tester) async {
    await _show(tester, session, {
      'id': 1,
      'kind': 'row',
      'children': [
        {
          'id': 2,
          'kind': 'column',
          'weight': 1,
          'children': [textNode(3, 'Arabic Dub'), textNode(4, 'Dubbed audio')],
        },
        {'id': 5, 'kind': 'switch', 'checked': true, 'tappable': true},
      ],
    });
    expect(tester.takeException(), isNull);
    expect(find.byType(NfInteractive), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Dubbed audio')).dy,
      greaterThan(tester.getTopLeft(find.text('Arabic Dub')).dy),
    );
    await tester.tap(_row('Arabic Dub'));
    await tester.pump();
    expect(api.sent, ['5 check false']);
  });

  testWidgets('a field takes typing, sent once the person pauses, and its '
      "keyboard's action submits; the plugin's echo of earlier typing leaves "
      'what was typed since', (tester) async {
    final host = await _show(
      tester,
      session,
      column(1, [
        textNode(2, 'Token'),
        {
          'id': 3,
          'kind': 'field',
          'text': 'old',
          'hint': 'Paste a token',
          'input': 'password',
        },
      ]),
    );
    final field = tester.widget<NfTextField>(find.byType(NfTextField));
    expect(
      (field.label, field.hint, field.obscure, field.stopId),
      ('Token', 'Paste a token', true, 'cs.node.3'),
      reason: 'the text before a field is its label',
    );
    expect(find.text('Token'), findsOneWidget, reason: 'drawn once');
    await tester.enterText(find.byType(EditableText), 'abc');
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.sent, ['3 text abc']);
    await tester.enterText(find.byType(EditableText), 'abc123');
    // The plugin echoes what reached it, while the person is in the field.
    await host.update(
      tester,
      column(1, [
        textNode(2, 'Token'),
        {'id': 3, 'kind': 'field', 'text': 'abc', 'input': 'password'},
      ]),
    );
    expect(
      tester.widget<NfTextField>(find.byType(NfTextField)).controller.text,
      'abc123',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.sent, ['3 text abc', '3 text abc123', '3 submit null']);
  });

  testWidgets("the plugin's own change to a field shows even while the "
      'person is in it (a Reset)', (tester) async {
    Map<String, Object?> field(String text) => {
      'id': 1,
      'kind': 'field',
      'text': text,
    };
    final host = await _show(tester, session, field('old'));
    await tester.enterText(find.byType(EditableText), 'abc');
    await tester.pump(const Duration(milliseconds: 400));
    await host.update(tester, field('abc'));
    await host.update(tester, field(''));
    expect(
      tester.widget<NfTextField>(find.byType(NfTextField)).controller.text,
      '',
    );
  });

  testWidgets('a field the plugin moves (an error appears beside it) keeps '
      'the focus and what is typed', (tester) async {
    final host = await _show(
      tester,
      session,
      column(1, [
        {'id': 3, 'kind': 'field', 'text': ''},
        {'id': 5, 'kind': 'button', 'text': 'Save', 'tappable': true},
      ]),
    );
    await tester.enterText(find.byType(EditableText), 'abc');
    final focused = FocusManager.instance.primaryFocus;
    expect(
      focused?.context?.findAncestorWidgetOfExactType<NfTextField>(),
      isNotNull,
    );
    await host.update(
      tester,
      column(1, [
        column(2, [
          {'id': 3, 'kind': 'field', 'text': ''},
          textNode(4, 'Invalid token'),
        ]),
        {'id': 5, 'kind': 'button', 'text': 'Save', 'tappable': true},
      ]),
    );
    expect(FocusManager.instance.primaryFocus, same(focused));
    expect(
      tester.widget<NfTextField>(find.byType(NfTextField)).controller.text,
      'abc',
    );
    await tester.pump(const Duration(milliseconds: 400));
  });

  group('a control that comes in ahead of the focused one leaves it the focus '
      '(plan 6D-4b)', () {
    Map<String, Object?> button(int id, String text, {num? weight}) => {
      'id': id,
      'kind': 'button',
      'text': text,
      'tappable': true,
      'weight': ?weight,
    };
    Map<String, Object?> row(List<Map<String, Object?>> children) => {
      'id': 1,
      'kind': 'row',
      'children': children,
    };
    final saves = button(5, 'Save');
    final arrangements = <String, (Map<String, Object?>, Map<String, Object?>)>{
      'in a column': (
        column(1, [saves]),
        column(1, [textNode(8, 'New'), button(9, 'Undo'), saves]),
      ),
      'a row of the kit in a column': (
        column(1, [textNode(5, 'Verse', tappable: true)]),
        column(1, [button(9, 'Undo'), textNode(5, 'Verse', tappable: true)]),
      ),
      'in a group inside': (
        column(1, [
          column(2, [saves]),
        ]),
        column(1, [
          column(3, [button(9, 'Undo')]),
          column(2, [saves]),
        ]),
      ),
      'in a row of buttons': (row([saves]), row([button(9, 'Undo'), saves])),
      'in a row that shares its width': (
        row([textNode(2, 'Verse'), saves]),
        row([textNode(2, 'Verse'), button(9, 'Undo'), saves]),
      ),
      'in a row by weight': (
        row([textNode(2, 'Verse'), button(5, 'Save', weight: 1)]),
        row([
          textNode(2, 'Verse'),
          button(9, 'Undo', weight: 1),
          button(5, 'Save', weight: 1),
        ]),
      ),
    };
    for (final MapEntry(key: where, value: (before, after))
        in arrangements.entries) {
      testWidgets(where, (tester) async {
        final host = _Host(ValueNotifier(before));
        addTearDown(host.root.dispose);
        await pumpAppScreen(
          tester,
          InitialFocus(
            stopId: 'cs.node.5',
            child: ValueListenableBuilder<Map<String, Object?>>(
              valueListenable: host.root,
              builder: (_, root, _) => CloudStreamWindowView(
                window: window('w1', root),
                session: session,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pump();
        expectFocus('cs.node.5');
        final focused = FocusManager.instance.primaryFocus;
        await host.update(tester, after);
        expectFocus('cs.node.5');
        expect(FocusManager.instance.primaryFocus, same(focused));
        // And back, as it goes.
        await host.update(tester, before);
        expectFocus('cs.node.5');
        await press(tester, 'O');
        expect(api.sent, ['5 click null']);
      });
    }

    testWidgets('beside a page that fills the window', (tester) async {
      Map<String, Object?> filled(List<Map<String, Object?>> over) =>
          column(1, [
            ...over,
            saves,
            {'id': 7, 'kind': 'page'},
          ]);
      final host = _Host(ValueNotifier(filled(const [])));
      addTearDown(host.root.dispose);
      await pumpAppScreen(
        tester,
        ValueListenableBuilder<Map<String, Object?>>(
          valueListenable: host.root,
          builder: (_, root, _) => CloudStreamWindowView(
            window: window('w1', root),
            session: session,
            fill: true,
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      FocusEngine.of(tester.element(find.text('Save'))).focusStop(
        FocusMemory.routeKeyOf(tester.element(find.text('Save'))),
        'cs.node.5',
      );
      await tester.pump();
      expectFocus('cs.node.5');
      await host.update(tester, filled([button(9, 'Undo')]));
      expectFocus('cs.node.5');
    });

    testWidgets("a field's typing stays with the field", (tester) async {
      Map<String, Object?> field(int id) => {
        'id': id,
        'kind': 'field',
        'text': '',
        'hint': 'Field $id',
      };
      final host = await _show(
        tester,
        session,
        column(1, [
          column(2, [textNode(4, 'Token'), field(3)]),
        ]),
      );
      await tester.enterText(find.byType(EditableText), 'abc');
      final focused = FocusManager.instance.primaryFocus;
      await host.update(
        tester,
        column(1, [
          column(6, [textNode(7, 'Name'), field(8)]),
          column(2, [textNode(4, 'Token'), field(3)]),
        ]),
      );
      expect(FocusManager.instance.primaryFocus, same(focused));
      expect(
        [
          for (final one in tester.widgetList<NfTextField>(
            find.byType(NfTextField),
          ))
            (one.stopId, one.controller.text),
        ],
        [('cs.node.8', ''), ('cs.node.3', 'abc')],
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.sent, ['3 text abc']);
    });
  });

  group('a control that comes in later has its own place for the arrows, not '
      'the last (seen on a TV, 25 December 2026)', () {
    Map<String, Object?> button(int id, String text) => {
      'id': id,
      'kind': 'button',
      'text': text,
      'tappable': true,
    };
    Map<String, Object?> rowOf(int id, List<Map<String, Object?>> children) => {
      'id': id,
      'kind': 'row',
      'children': children,
    };
    final before = button(2, 'Before'), after = button(8, 'After');

    /// Shows [around] with nothing late, puts [late] in, and moves by [there]
    /// and [back] over it: the arrows stop at [stop] between the two others.
    Future<void> comesBetween(
      WidgetTester tester, {
      required Map<String, Object?> Function(List<Map<String, Object?>> late)
      around,
      required List<Map<String, Object?>> late,
      required String stop,
      required String there,
      required String back,
    }) async {
      final host = _Host(ValueNotifier(around(late)));
      addTearDown(host.root.dispose);
      await pumpAppScreen(
        tester,
        InitialFocus(
          stopId: 'cs.node.2',
          child: ValueListenableBuilder<Map<String, Object?>>(
            valueListenable: host.root,
            builder: (_, root, _) => CloudStreamWindowView(
              window: window('w1', root),
              session: session,
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expectFocus('cs.node.2');
      // Gone, and back: as a page an extension takes away for a while.
      await host.update(tester, around(const []));
      await press(tester, there);
      expectFocus('cs.node.8');
      await press(tester, back);
      expectFocus('cs.node.2');
      await host.update(tester, around(late));
      expectFocus('cs.node.2');
      await press(tester, there);
      expectFocus(stop);
      await press(tester, there);
      expectFocus('cs.node.8');
      await press(tester, back);
      expectFocus(stop);
      // It goes with the focus in it: the next one has it.
      await host.update(tester, around(const []));
      await tester.pump();
      expectFocus('cs.node.8');
    }

    final kinds = <String, (List<Map<String, Object?>>, String)>{
      'a button': ([button(7, 'Late')], 'cs.node.7'),
      'an icon': (
        [
          {'id': 7, 'kind': 'iconButton', 'label': 'Save', 'tappable': true},
        ],
        'cs.node.7',
      ),
      'a text that clicks': (
        [textNode(7, 'Late', tappable: true)],
        'cs.node.7',
      ),
      'a switch': (
        [
          {'id': 7, 'kind': 'switch', 'text': 'Late', 'checked': false},
        ],
        'cs.node.7',
      ),
      'a switch beside its words': (
        [
          rowOf(6, [
            textNode(5, 'Late'),
            {'id': 7, 'kind': 'switch', 'checked': false},
          ]),
        ],
        'cs.node.7',
      ),
      'a field': (
        [
          {'id': 7, 'kind': 'field', 'text': '', 'hint': 'Late'},
        ],
        'cs.node.7',
      ),
      'a field with its label': (
        [
          textNode(5, 'Late'),
          {'id': 7, 'kind': 'field', 'text': ''},
        ],
        'cs.node.7',
      ),
      'a dropdown': (
        [
          {
            'id': 7,
            'kind': 'dropdown',
            'options': ['One', 'Two'],
            'selected': 0,
          },
        ],
        'cs.node.7',
      ),
      'a slider': (
        [
          {'id': 7, 'kind': 'slider', 'value': 50, 'max': 100},
        ],
        'cs.node.7.less',
      ),
      'a card': (
        [
          {
            'id': 7,
            'kind': 'column',
            'tappable': true,
            'children': [textNode(5, 'Late'), textNode(6, 'A line')],
          },
        ],
        'cs.node.7',
      ),
      'a group': (
        [
          column(6, [button(7, 'Late')]),
        ],
        'cs.node.7',
      ),
      'a row of buttons': (
        [
          rowOf(6, [button(7, 'Late')]),
        ],
        'cs.node.7',
      ),
      'a row that shares its width': (
        [
          rowOf(6, [textNode(5, 'Verse'), button(7, 'Late')]),
        ],
        'cs.node.7',
      ),
    };
    for (final MapEntry(key: kind, value: (late, stop)) in kinds.entries) {
      testWidgets('$kind in a column', (tester) async {
        await comesBetween(
          tester,
          around: (late) => column(1, [before, ...late, after]),
          late: late,
          stop: stop,
          there: 'D',
          back: 'U',
        );
      });
    }

    testWidgets('a control that goes with the words above it leaves the focus '
        'to the next one', (tester) async {
      Map<String, Object?> root({required bool asking}) => column(1, [
        if (asking) ...[
          column(3, [textNode(4, 'Signing in…')]),
          textNode(5, 'This can take a minute'),
          button(6, 'Stop'),
        ],
        button(7, 'Help'),
        after,
      ]);
      final host = _Host(ValueNotifier(root(asking: true)));
      addTearDown(host.root.dispose);
      await pumpAppScreen(
        tester,
        InitialFocus(
          stopId: 'cs.node.6',
          child: ValueListenableBuilder<Map<String, Object?>>(
            valueListenable: host.root,
            builder: (_, root, _) => CloudStreamWindowView(
              window: window('w1', root),
              session: session,
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expectFocus('cs.node.6');
      await host.update(tester, root(asking: false));
      await tester.pump();
      expectFocus('cs.node.7');
    });

    testWidgets('a button in a row of buttons', (tester) async {
      await comesBetween(
        tester,
        around: (late) => column(9, [
          rowOf(1, [before, ...late, after]),
        ]),
        late: [button(7, 'Late')],
        stop: 'cs.node.7',
        there: 'R',
        back: 'L',
      );
    });

    testWidgets('a button in a row that shares its width', (tester) async {
      await comesBetween(
        tester,
        around: (late) => column(9, [
          rowOf(1, [textNode(3, 'Verse'), before, ...late, after]),
        ]),
        late: [button(7, 'Late')],
        stop: 'cs.node.7',
        there: 'R',
        back: 'L',
      );
    });
  });

  testWidgets("a dropdown says what is chosen, opens the kit's menu, and sends "
      '`select` for another option, and nothing for the one chosen', (
    tester,
  ) async {
    await _show(tester, session, {
      'id': 7,
      'kind': 'dropdown',
      'label': 'Quality',
      'options': ['480p', '720p', '1080p'],
      'selected': 0,
    });
    final semantics = tester.ensureSemantics();
    try {
      final row = tester.getSemantics(_row('480p'));
      expect(row.label, allOf(contains('Quality'), contains('480p')));
      expect(row, isSemantics(isButton: true, hasTapAction: true));
    } finally {
      semantics.dispose();
    }
    await tester.tap(_row('480p'));
    await tester.pumpAndSettle();
    expect(find.text('1080p'), findsOneWidget, reason: 'the menu is open');
    await tester.tap(_row('1080p'));
    await tester.pumpAndSettle();
    expect(api.sent, ['7 select 2']);
    await tester.tap(_row('480p'));
    await tester.pumpAndSettle();
    await tester.tap(_row('480p').last);
    await tester.pumpAndSettle();
    expect(api.sent, ['7 select 2']);
  });

  testWidgets('a dropdown with no options opens nothing', (tester) async {
    await _show(tester, session, {
      'id': 7,
      'kind': 'dropdown',
      'label': 'Server',
      'options': <String>[],
    });
    await tester.tap(find.byType(NfInteractive), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(NfInteractive), findsOneWidget, reason: 'no menu');
    expect(api.sent, isEmpty);
  });

  testWidgets('a dropdown whose window goes takes its open menu with it', (
    tester,
  ) async {
    final host = await _show(
      tester,
      session,
      column(1, [
        {
          'id': 4,
          'kind': 'dropdown',
          'options': ['480p', '720p'],
          'selected': 0,
        },
      ]),
    );
    await tester.tap(_row('480p'));
    await tester.pumpAndSettle();
    expect(find.text('720p'), findsOneWidget);
    await host.update(tester, column(1, [textNode(2, 'Saved')]));
    await tester.pumpAndSettle();
    expect(find.text('720p'), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('a slider is − and + around its value, which move it by '
      "Android's own step, a twentieth of its range, and stop at its ends; "
      "the plugin's own value replaces the one the person moved to", (
    tester,
  ) async {
    Map<String, Object?> slider(int value) => {
      'id': 8,
      'kind': 'slider',
      'value': value,
      'max': 60,
    };
    final host = await _show(tester, session, slider(57));
    expect(find.text('57'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    try {
      expect(
        tester.getSemantics(iconButtonNamed('Decrease')),
        isSemantics(label: 'Decrease', isButton: true),
      );
      expect(
        tester.getSemantics(iconButtonNamed('Increase')),
        isSemantics(label: 'Increase', isButton: true),
      );
    } finally {
      semantics.dispose();
    }
    await tester.tap(iconButtonNamed('Increase'));
    await tester.pump();
    expect(find.text('60'), findsOneWidget, reason: 'it stops at its max');
    expect(
      tester.widget<NfIconButton>(iconButtonNamed('Increase')).onPressed,
      isNull,
    );
    await tester.tap(iconButtonNamed('Decrease'));
    await tester.pump();
    await tester.tap(iconButtonNamed('Decrease'));
    await tester.pump();
    expect(find.text('54'), findsOneWidget);
    expect(api.sent, ['8 slide 60', '8 slide 57', '8 slide 54']);
    await host.update(tester, slider(0));
    expect(find.text('0'), findsOneWidget);
    expect(
      tester.widget<NfIconButton>(iconButtonNamed('Decrease')).onPressed,
      isNull,
      reason: 'it stops at nought',
    );
  });

  testWidgets('progress is a spinner with its percentage; one with no end in '
      'sight is the spinner alone, which says it is loading', (tester) async {
    await _show(
      tester,
      session,
      column(1, [
        {'id': 2, 'kind': 'progress', 'value': 30, 'max': 120},
        {'id': 3, 'kind': 'progress'},
      ]),
    );
    expect(find.byType(NfSpinner), findsNWidgets(2));
    expect(find.text('25%'), findsOneWidget);
    expect(
      tester.widgetList<NfSpinner>(find.byType(NfSpinner)).last.semanticLabel,
      'Loading…',
    );
  });

  testWidgets('a list draws all its items, each a row that clicks', (
    tester,
  ) async {
    await _show(tester, session, {
      'id': 1,
      'kind': 'list',
      'items': 3,
      'children': [
        for (var i = 1; i <= 3; i++)
          textNode(10 + i, 'Item $i', tappable: true),
      ],
    });
    expect(find.byType(NfInteractive), findsNWidgets(3));
    await tester.tap(_row('Item 3'));
    await tester.pump();
    expect(api.sent, ['13 click null']);
  });

  group('a part the host cannot draw (Ruling 2F-70)', () {
    const cantShow = "This part can't be shown in SkyStream yet.";

    testWidgets('an `other` with words or a tap says so, once in its '
        'window; a bare one draws nothing; a page is drawn as its page, '
        'which says nothing of the kind (plan 2F-11)', (tester) async {
      await _show(
        tester,
        session,
        column(1, [
          {'id': 2, 'kind': 'other'},
          {'id': 3, 'kind': 'other', 'label': 'Clouds'},
          {'id': 4, 'kind': 'other', 'tappable': true},
          {'id': 7, 'kind': 'page'},
        ]),
      );
      expect(find.text(cantShow), findsOneWidget);
      expect(find.text('Clouds'), findsNothing);
      expect(find.byType(CloudStreamPageView), findsOneWidget);
    });

    testWidgets('a window whose only `other` is bare draws nothing for it, '
        'as v2', (tester) async {
      await _show(
        tester,
        session,
        column(1, [
          textNode(2, 'Studios'),
          {'id': 3, 'kind': 'other'},
        ]),
      );
      expect(find.text(cantShow), findsNothing);
      expect(find.text('Studios'), findsOneWidget);
    });

    testWidgets('a tappable `other` alone says so', (tester) async {
      await _show(tester, session, {
        'id': 4,
        'kind': 'other',
        'tappable': true,
      });
      expect(find.text(cantShow), findsOneWidget);
    });
  });

  testWidgets('a decorative picture draws nothing, and a labelled picture '
      'that taps is an icon button', (tester) async {
    await _show(
      tester,
      session,
      column(1, [
        {'id': 3, 'kind': 'image'},
        {
          'id': 5,
          'kind': 'row',
          'tappable': true,
          'children': [
            {'id': 6, 'kind': 'image', 'label': 'Search'},
          ],
        },
      ]),
    );
    expect(find.byType(NfIconButton), findsOneWidget);
    await tester.tap(iconButtonNamed('Search'));
    await tester.pump();
    expect(api.sent, ['5 click null']);
  });

  testWidgets('a dropdown with no words and nothing chosen, and a field with '
      'no label, description or hint, are still named for a screen reader '
      '(M3)', (tester) async {
    await _show(
      tester,
      session,
      column(1, [
        {
          'id': 4,
          'kind': 'dropdown',
          'options': ['A', 'B'],
          'selected': -1,
        },
        {'id': 5, 'kind': 'field', 'text': ''},
      ]),
    );
    final semantics = tester.ensureSemantics();
    try {
      final dropdown = tester.getSemantics(
        find.ancestor(
          of: find.byIcon(NfIcons.chevronForward),
          matching: find.byType(NfInteractive),
        ),
      );
      expect(dropdown.label, 'Options');
      final field = tester.getSemantics(find.byType(EditableText));
      expect('${field.label}${field.hint}', contains('Type here'));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a disabled toggle, field, dropdown and slider send nothing '
      '(M7)', (tester) async {
    await _show(
      tester,
      session,
      column(1, [
        {
          'id': 2,
          'kind': 'switch',
          'text': 'Dark posters',
          'tappable': true,
          'enabled': false,
        },
        {
          'id': 3,
          'kind': 'field',
          'text': 'old',
          'label': 'Token',
          'enabled': false,
        },
        {
          'id': 4,
          'kind': 'dropdown',
          'label': 'Quality',
          'options': ['480p', '720p'],
          'selected': 0,
          'enabled': false,
        },
        {'id': 5, 'kind': 'slider', 'value': 30, 'max': 60, 'enabled': false},
      ]),
    );
    await tester.tap(_row('Dark posters'));
    await tester.tap(_row('480p'));
    await tester.pumpAndSettle();
    expect(find.text('720p'), findsNothing, reason: 'no menu opened');
    expect(
      tester.widget<NfTextField>(find.byType(NfTextField)).enabled,
      isFalse,
    );
    // A miss is the point: a disabled field takes no tap.
    await tester.tap(find.byType(EditableText), warnIfMissed: false);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<NfTextField>(),
      isNull,
    );
    for (final name in ['Decrease', 'Increase']) {
      expect(
        tester.widget<NfIconButton>(iconButtonNamed(name)).onPressed,
        isNull,
      );
      await tester.tap(iconButtonNamed(name));
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.sent, isEmpty);
  });

  testWidgets('TV: OK on a field asks the TV entry for the text, which '
      'reaches the plugin and is submitted (M7)', (tester) async {
    final entry = _Entry('abc123');
    await pumpAppScreen(
      tester,
      TvTextEntryScope(
        entry: entry,
        child: InitialFocus(
          stopId: 'cs.node.3',
          child: SingleChildScrollView(
            child: CloudStreamWindowView(
              window: window(
                'w1',
                column(1, [
                  {
                    'id': 3,
                    'kind': 'field',
                    'text': '',
                    'hint': 'Paste a token',
                    'input': 'password',
                  },
                ]),
              ),
              session: session,
            ),
          ),
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    expectFocus('cs.node.3');
    await press(tester, 'O');
    await tester.pump(const Duration(milliseconds: 400));
    expect(entry.asked, ['Paste a token, hidden']);
    expect(api.sent, ['3 text abc123', '3 submit null']);
    expect(
      tester.widget<NfTextField>(find.byType(NfTextField)).controller.text,
      'abc123',
    );
  });

  testWidgets('a slider whose max is nought or below shows nought, and moves '
      'nowhere (M6)', (tester) async {
    for (final max in [0, -5]) {
      await _show(tester, session, {
        'id': 8,
        'kind': 'slider',
        'value': 3,
        'max': max,
      });
      expect(tester.takeException(), isNull, reason: 'max $max');
      expect(find.text('0'), findsOneWidget, reason: 'max $max');
      expect(
        tester.widget<NfIconButton>(iconButtonNamed('Increase')).onPressed,
        isNull,
      );
      expect(
        tester.widget<NfIconButton>(iconButtonNamed('Decrease')).onPressed,
        isNull,
      );
    }
    expect(api.sent, isEmpty);
  });

  testWidgets("a row's weighted children share what is left once a button "
      'has its own size', (tester) async {
    await _show(tester, session, {
      'id': 1,
      'kind': 'row',
      'children': [
        {
          'id': 2,
          'kind': 'text',
          'text': 'SkyStream test settings',
          'heading': true,
          'weight': 1,
        },
        {'id': 3, 'kind': 'text', 'text': '✕', 'tappable': true},
        {'id': 4, 'kind': 'iconButton', 'label': 'Save', 'tappable': true},
      ],
    });
    expect(tester.takeException(), isNull);
    for (final name in ['Close', 'Save']) {
      final button = tester.getRect(iconButtonNamed(name));
      expect(button.width, inInclusiveRange(40, 48));
      expect(button.right, lessThanOrEqualTo(390));
      await tester.tap(iconButtonNamed(name));
      await tester.pump();
    }
    expect(api.sent, ['3 click null', '4 click null']);
  });

  group('a button with a long name beside a weighted text', () {
    Map<String, Object?> row(String label, {bool tappable = false}) => {
      'id': 1,
      'kind': 'row',
      'children': [
        {
          'id': 2,
          'kind': 'text',
          'text': 'Signed out',
          'weight': 1,
          if (tappable) 'tappable': true,
        },
        {'id': 3, 'kind': 'button', 'text': label, 'tappable': true},
      ],
    };

    /// Shows [root] at 200 % text in a window 360 wide.
    Future<_Host> showLarge(
      WidgetTester tester,
      Map<String, Object?> root,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final host = await _show(tester, session, column(9, [root]));
      tester.view.physicalSize =
          const Size(360, 800) * tester.view.devicePixelRatio;
      await tester.pump();
      return host;
    }

    for (final (language, label) in [
      ('English', "Sign in with the site's account"),
      ('Hindi', 'साइट के अपने खाते से साइन इन करें और आगे बढ़ें'),
    ]) {
      testWidgets('goes below it at 200 % where both have no room, in '
          '$language: the text is whole, and nothing hangs out', (
        tester,
      ) async {
        await showLarge(tester, row(label));
        expect(tester.takeException(), isNull);
        final text = tester.getRect(find.text('Signed out'));
        final button = tester.getRect(find.byType(NfButton));
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.text('Signed out'),
            matching: find.byType(RichText),
          ),
        );
        expect(
          text.width,
          greaterThanOrEqualTo(paragraph.getMinIntrinsicWidth(double.infinity)),
        );
        expect(text.left, greaterThanOrEqualTo(0));
        expect(button.top, greaterThanOrEqualTo(text.bottom));
        expect(button.left, greaterThanOrEqualTo(0));
        expect(button.right, 360);
        await tester.tap(find.byType(NfButton));
        await tester.pump();
        expect(api.sent, ['3 click null']);
      });
    }

    testWidgets('goes below it in every width that its own size and the '
        "text's longest word don't share", (tester) async {
      await showLarge(tester, row('Check for updates'));
      final own = NfButton.widthOf(
        tester.element(find.byType(NfButton)),
        'Check for updates',
        size: NfButtonSize.l,
      );
      final word = tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.text('Signed out'),
              matching: find.byType(RichText),
            ),
          )
          .getMinIntrinsicWidth(double.infinity);
      for (final (width, isBeside) in [
        (own + word + 2, true),
        (own + word - 2, false),
        (own + word - 20, false),
      ]) {
        tester.view.physicalSize =
            Size(width, 800) * tester.view.devicePixelRatio;
        await tester.pump();
        expect(tester.takeException(), isNull);
        final text = tester.getRect(find.text('Signed out'));
        final button = tester.getRect(find.byType(NfButton));
        expect(button.top < text.bottom, isBeside, reason: '$width');
        expect(text.width, greaterThanOrEqualTo(word), reason: '$width');
      }
    });

    testWidgets('comes after it by the arrows there too, and keeps the focus '
        'when there is room again', (tester) async {
      final host = await showLarge(
        tester,
        row("Sign in with the site's account", tappable: true),
      );
      expect(tester.takeException(), isNull);
      final page = tester.element(find.byType(NfButton));
      FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), 'cs.node.2');
      await tester.pump();
      expectFocus('cs.node.2');
      await press(tester, 'D');
      expectFocus('cs.node.3');
      await press(tester, 'U');
      expectFocus('cs.node.2');
      await press(tester, 'D');
      final focused = FocusManager.instance.primaryFocus;
      await host.update(tester, column(9, [row('Sign in', tappable: true)]));
      expectFocus('cs.node.3');
      expect(FocusManager.instance.primaryFocus, same(focused));
      await press(tester, 'L');
      expectFocus('cs.node.2');
      await press(tester, 'R');
      expectFocus('cs.node.3');
    });

    testWidgets('stays beside it wherever both have room, as before', (
      tester,
    ) async {
      void expectBeside(double width) {
        final text = tester.getRect(find.text('Signed out'));
        final button = tester.getRect(find.byType(NfButton));
        final drawn = tester.widget<NfButton>(find.byType(NfButton));
        expect(button.right, moreOrLessEquals(width, epsilon: 0.01));
        expect(button.left, greaterThanOrEqualTo(text.left));
        expect(button.center.dy, moreOrLessEquals(text.center.dy, epsilon: 1));
        expect(
          button.width,
          moreOrLessEquals(
            NfButton.widthOf(
              tester.element(find.byType(NfButton)),
              drawn.label,
              size: drawn.size,
            ),
            epsilon: 0.5,
          ),
        );
      }

      await showLarge(tester, row('Update'));
      expectBeside(360);
      // Neither what a field holds nor a long key moves the button.
      for (final (kind, icon) in [('field', false), ('text', true)]) {
        await showLarge(tester, {
          'id': 1,
          'kind': 'row',
          'children': [
            {'id': 2, 'kind': kind, 'text': 'k3' * 40, 'weight': 1},
            {
              'id': 3,
              'kind': icon ? 'iconButton' : 'button',
              'text': icon ? 'Paste' : 'Copy',
              'tappable': true,
            },
          ],
        });
        expect(tester.takeException(), isNull);
        final held = tester.getRect(
          find.byType(kind == 'field' ? NfTextField : RichText).first,
        );
        final button = tester.getRect(
          icon ? iconButtonNamed('Paste') : find.byType(NfButton),
        );
        expect(button.left, greaterThanOrEqualTo(held.right), reason: kind);
      }
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await _show(tester, session, row("Sign in with the site's account"));
      expectBeside(FormFactorPreset.phonePortrait.logicalSize.width);
      await _show(
        tester,
        session,
        row("Sign in with the site's account"),
        preset: FormFactorPreset.tv,
      );
      expectBeside(FormFactorPreset.tv.logicalSize.width);
    });
  });

  testWidgets('a row of buttons sits at its end edge, which right to left is '
      'the left', (tester) async {
    Future<double> saveX(Locale? locale) async {
      await _show(tester, session, {
        'id': 1,
        'kind': 'row',
        'children': [
          {'id': 2, 'kind': 'button', 'text': 'Cancel', 'tappable': true},
          {'id': 3, 'kind': 'button', 'text': 'Save', 'tappable': true},
        ],
      }, locale: locale);
      return tester.getCenter(find.text('Save')).dx;
    }

    expect(await saveX(null), greaterThan(195));
    expect(await saveX(const Locale('ar')), lessThan(195));
  });

  testWidgets('right to left: what the window says stands in its own '
      'direction', (tester) async {
    await _show(tester, session, {
      'id': 1,
      'kind': 'column',
      'children': [
        {'id': 2, 'kind': 'text', 'text': 'Sign in first.'},
      ],
    }, locale: const Locale('ar'));
    expect(find.text('\u2068Sign in first.\u2069'), findsOneWidget);
  });

  testWidgets('right to left: a toggle row says its state at its end edge, '
      'the left', (tester) async {
    Future<double> stateX(Locale? locale) async {
      await _show(tester, session, {
        'id': 2,
        'kind': 'switch',
        'text': 'Marvel',
        'checked': true,
        'tappable': true,
      }, locale: locale);
      final name = locale == null ? 'Marvel' : '\u2068Marvel\u2069';
      return tester
              .getCenter(find.byKey(const ValueKey('cs.node.2.state')))
              .dx -
          tester.getCenter(_row(name)).dx;
    }

    expect(await stateX(null), greaterThan(0));
    expect(await stateX(const Locale('ar')), lessThan(0));
  });

  testWidgets('a control with no words of its own still has a name for a '
      'screen reader', (tester) async {
    await _show(
      tester,
      session,
      column(1, [
        {'id': 2, 'kind': 'iconButton', 'tappable': true},
        {'id': 3, 'kind': 'field', 'label': 'Email', 'text': ''},
        {'id': 4, 'kind': 'switch', 'tappable': true},
        {
          'id': 5,
          'kind': 'dropdown',
          'options': ['A', 'B'],
          'selected': 1,
        },
      ]),
    );
    final semantics = tester.ensureSemantics();
    try {
      expect(tester.getSemantics(find.byType(NfIconButton)).label, isNotEmpty);
      expect(tester.getSemantics(find.byType(EditableText)).label, 'Email');
      expect(
        tester.getSemantics(
          find.ancestor(
            of: find.byKey(const ValueKey('cs.node.4.state')),
            matching: find.byType(NfInteractive),
          ),
        ),
        isSemantics(label: 'Off', hasToggledState: true, isToggled: false),
      );
      expect(tester.getSemantics(_row('B')).label, 'B');
    } finally {
      semantics.dispose();
    }
  });
}
