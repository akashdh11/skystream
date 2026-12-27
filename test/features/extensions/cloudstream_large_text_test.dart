// Plan 7C, A11-01c: the windows that CloudStream's plugins make, at the largest
// text size. Nothing overflows, no control is out of reach and no essential
// word is cut (R5), down to the end of each list.
//
// The app draws a plugin's window with its own parts, so what is wrong with
// them is the app's. The words are the plugin's, and as long as it likes:
// those here are as long as plugins have them. A page inside a window is a
// site's own, which sets its own text.
//
// What is wrong today stands beside its window with the number it has in the
// list of plan 7C (large-text-report.md). A test falls on a fault that isn't
// named, and as well on a named one that has been mended: then its line goes.
//
// A TV has no text size of its own, so it isn't here.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:challenge_browser/challenge_browser.dart'
    show DialogKind, PageDialog;
import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show InputDecorator;
import 'package:nightfall/nightfall.dart' show NfButton, NfInteractive;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamPages,
        CloudStreamUiSession,
        CloudStreamUiWindow,
        ExtensionFailed;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamPagesProvider;
import 'package:skystream/features/extensions/extensions.dart';

import '../../support/app_golden.dart' show loadAppTestFonts, pumpAppScreen;
import '../../support/readable.dart';
import 'support/cloudstream_page_fakes.dart';
import 'support/cloudstream_ui_fakes.dart';

const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.desktop,
];

/// A fault that is known: its number in the list of plan 7C, and the presets
/// that have it.
typedef _Known = Map<String, (int, Set<String>)>;

typedef _MayCut = bool Function(Widget above, String text);

/// What is wrong on a page: what is cut, what overflows, and what is out of
/// reach.
final class _Look {
  _Look(this.tester, {this.mayCut});

  final WidgetTester tester;
  final _MayCut? mayCut;
  final _cut = <String>{};
  final _whole = <String>{};
  final _other = <String>{};

  /// What is wrong. Without one of the words the page [says] it isn't the page
  /// that was meant, and nothing it shows proves anything.
  Set<String> wrong({required List<String> says}) => {
    for (final text in says)
      if (!_cut.contains(text) && !_whole.contains(text)) 'not there: $text',
    ..._other,
    // A name may be cut in one place where another says it whole.
    for (final text in _cut.difference(_whole)) 'cut: $text',
  };

  /// Looks at the page [open] opens, and at each list in it down to its end.
  Future<void> at(Future<void> Function() open) async {
    final FlutterExceptionHandler? before = FlutterError.onError;
    FlutterError.onError = (error) =>
        _other.add('broken: ${error.exceptionAsString().split('\n').first}');
    try {
      await open();
      look();
      await _downEach(tester, look);
    } finally {
      FlutterError.onError = before;
    }
  }

  void look() {
    final seen = textsOn(tester, mayCut: mayCut);
    _cut.addAll(seen.cut);
    _whole.addAll(seen.whole);
    _other
      ..addAll(outOfReach(tester))
      ..addAll(_tooLow(tester));
  }
}

/// Goes down each list on the page from its top to its end, and looks after each
/// step. A list may have opened on a row in its middle.
Future<void> _downEach(WidgetTester tester, void Function() look) async {
  final lists = [
    for (final list in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    ))
      if (list.widget.axis == Axis.vertical) list,
  ];
  for (final list in lists) {
    if (!list.mounted) continue;
    if (list.position.extentBefore > 0) {
      list.position.jumpTo(list.position.minScrollExtent);
      await tester.pump(const Duration(milliseconds: 300));
      look();
    }
    for (var stop = 0; stop < 30 && list.mounted; stop++) {
      final at = list.position;
      if (at.pixels >= at.maxScrollExtent) break;
      at.jumpTo(
        math.min(at.maxScrollExtent, at.pixels + at.viewportDimension * .8),
      );
      await tester.pump(const Duration(milliseconds: 300));
      look();
    }
  }
}

/// The texts in a list that is lower than one line of them: they can be scrolled
/// and still not be read.
Iterable<String> _tooLow(WidgetTester tester) sync* {
  for (final element in find.byType(RichText).evaluate()) {
    final drawn = element.renderObject;
    if (drawn is! RenderParagraph || !drawn.hasSize) continue;
    final list = element.findAncestorStateOfType<ScrollableState>();
    if (list == null || list.widget.axis != Axis.vertical) continue;
    final line = drawn.getFullHeightForCaret(const TextPosition(offset: 0));
    final room = list.position.viewportDimension;
    if (room < line - .5) {
      yield 'too low (${room.round()} of ${line.round()}): '
          '${drawn.text.toPlainText()}';
    }
  }
}

/// That the text below [within] is twice as large as it is written.
void _expectTwice(WidgetTester tester, Finder within) =>
    expect(MediaQuery.textScalerOf(tester.element(within.first)).scale(10), 20);

/// What [look] finds on each preset is what [known] says, and nothing else.
Future<void> _expectOnly(
  _Known known,
  Future<Set<String>> Function(FormFactorPreset preset) look,
) async {
  final found = <String, Set<String>>{};
  for (final preset in _presets) {
    for (final fault in await look(preset)) {
      (found[fault] ??= {}).add(preset.name);
    }
  }
  expect(found, {
    for (final MapEntry(key: fault, value: (_, presets)) in known.entries)
      fault: presets,
  });
}

// ------------------------------------------------------------ the windows

/// What a plugin shows, and what is done in it before it is looked at.
typedef _Window = ({
  List<Map<String, Object?>> windows,
  Future<void> Function(
    WidgetTester tester,
    FakeUiApi api,
    CloudStreamPages pages,
  )?
  then,
  List<String> says,
  _Known known,
});

Map<String, Object?> _button(int id, String text) => {
  'id': id,
  'kind': 'button',
  'text': text,
  'tappable': true,
};

Map<String, Object?> _field(int id, {String? hint, String? label}) => {
  'id': id,
  'kind': 'field',
  'text': '',
  'hint': ?hint,
  'label': ?label,
};

Map<String, Object?> _row(int id, List<Map<String, Object?>> children) => {
  'id': id,
  'kind': 'row',
  'children': children,
};

Map<String, Object?> _switch(int id, String text, String line) => _row(id, [
  column(id + 1, [textNode(id + 2, text), textNode(id + 3, line)]),
  {'id': id + 4, 'kind': 'switch', 'checked': true, 'tappable': true},
]);

const _page = {'id': 7, 'kind': 'page'};

/// The settings of a plugin: one of each part.
Map<String, Object?> _settings({bool fullScreen = false}) => windowJson(
  'w1',
  column(1, [
    textNode(10, 'Streaming settings', heading: true),
    textNode(11, 'These apply to every film and series from this site.'),
    _switch(20, 'Prefer the second server', 'Slower, and it breaks off less'),
    textNode(30, 'Address of the site'),
    _field(31, hint: 'https://films.example'),
    {
      'id': 40,
      'kind': 'dropdown',
      'label': 'Quality',
      'options': _qualities,
      'selected': 0,
    },
    {'id': 50, 'kind': 'radio', 'text': 'Fastest', 'checked': true},
    {
      'id': 51,
      'kind': 'radio',
      'text': 'With subtitles in my language',
      'tappable': true,
    },
    {'id': 60, 'kind': 'slider', 'value': 1200, 'max': 6000},
    {'id': 61, 'kind': 'progress', 'value': 45, 'max': 100},
    {'id': 62, 'kind': 'other', 'text': 'A chart'},
    _row(70, [_button(71, 'Reset to defaults'), _button(72, 'Save')]),
  ]),
  fullScreen: fullScreen,
);

const _qualities = [
  'The best there is',
  '1080p, or the next one below it that the server has',
  '720p',
];

const _said = [
  'Streaming settings',
  'Prefer the second server',
  'Slower, and it breaks off less',
  'Address of the site',
  'The best there is',
  'With subtitles in my language',
  '1200',
  '45%',
  _cantShow,
  'Save',
];

/// What the app says of an action that the plugin fails at.
const _error =
    'java.net.SocketTimeoutException: failed to connect to '
    'films.example (port 443) after 10000ms';

Future<void> _failsToSave(
  WidgetTester tester,
  FakeUiApi api,
  CloudStreamPages _,
) async {
  api.failing = const ExtensionFailed(_plugin, _error);
  final save = find.widgetWithText(NfButton, 'Save');
  await tester.ensureVisible(save);
  await tester.pump();
  await tester.tap(save);
}

/// What stands in the place of a page that can't be opened.
const _cantShow = "This part can't be shown in SkyStream yet.";

Future<void> _pageFails(
  WidgetTester tester,
  FakeUiApi _,
  CloudStreamPages pages,
) async {
  await tester.runAsync(
    () =>
        pages.open(pageOp(), FakePageReports().call).onError<Object>((_, _) {}),
  );
}

final _windows = <String, _Window>{
  'before its first window': (
    windows: [],
    // It waits before it says that it does.
    then: (tester, _, _) => tester.pump(const Duration(seconds: 2)),
    says: ['Made-up Films'],
    known: {},
  ),
  'its settings': (
    windows: [_settings()],
    then: null,
    says: ['Made-up Films', ..._said],
    known: {},
  ),
  'its settings on the whole screen': (
    windows: [_settings(fullScreen: true)],
    then: null,
    says: _said,
    known: {},
  ),
  'the menu of a choice': (
    windows: [_settings()],
    then: (tester, _, _) async {
      final row = find.ancestor(
        of: find.text(_qualities.first),
        matching: find.byType(NfInteractive),
      );
      await tester.ensureVisible(row);
      await tester.pump();
      await tester.tap(row);
    },
    says: _qualities,
    known: {},
  ),
  'an action that failed': (
    windows: [_settings()],
    then: _failsToSave,
    says: ["The extension didn't take that: $_error"],
    known: {},
  ),
  'an action that failed on the whole screen': (
    windows: [_settings(fullScreen: true)],
    then: _failsToSave,
    says: ["The extension didn't take that: $_error"],
    known: {},
  ),
  'a dialog over the whole screen': (
    windows: [
      _settings(fullScreen: true),
      windowJson(
        'w2',
        column(80, [
          textNode(81, 'Clear the saved servers?', heading: true),
          textNode(
            82,
            'The app asks the site for them again when you open a film.',
          ),
          _row(83, [_button(84, 'Keep them'), _button(85, 'Clear')]),
        ]),
      ),
    ],
    then: null,
    says: ['Clear the saved servers?', 'Keep them', 'Clear'],
    known: {},
  ),
  'a list of what can be opened': (
    windows: [
      windowJson(
        'w1',
        column(1, [
          for (final (i, (title, line)) in [
            ('Films and series', '1204 titles, last looked at yesterday'),
            ('Films for the whole family in your language', '88 titles'),
            ('Shows', 'Nothing here yet'),
          ].indexed)
            {
              'id': 10 + 10 * i,
              'kind': 'row',
              'tappable': true,
              'children': [
                {'id': 11 + 10 * i, 'kind': 'image'},
                textNode(12 + 10 * i, title),
                textNode(13 + 10 * i, line),
              ],
            },
          textNode(50, 'Look for new servers now', tappable: true),
        ]),
      ),
    ],
    then: null,
    says: [
      'Films for the whole family in your language',
      '1204 titles, last looked at yesterday',
      'Look for new servers now',
    ],
    known: {},
  ),
  'a field and a text with a button beside them': (
    windows: [
      windowJson(
        'w1',
        column(1, [
          _row(2, [
            {..._field(3, hint: 'Address', label: 'Address'), 'weight': 1},
            _button(4, 'Add repository'),
          ]),
          _row(5, [
            {...textNode(6, 'Nimbus, 12 plugins'), 'weight': 1},
            _button(8, 'Check for updates'),
          ]),
        ]),
      ),
    ],
    then: null,
    says: ['Nimbus, 12 plugins', 'Add repository', 'Check for updates'],
    known: {},
  ),
  'a button with a long name': (
    windows: [
      windowJson(
        'w1',
        column(1, [_button(2, "Sign in with the site's account")]),
      ),
    ],
    then: null,
    says: ["Sign in with the site's account"],
    known: {},
  ),
  'a text with such a button beside it': (
    windows: [
      windowJson(
        'w1',
        column(1, [
          _row(2, [
            {...textNode(3, 'Signed out'), 'weight': 1},
            _button(4, "Sign in with the site's account"),
          ]),
        ]),
      ),
    ],
    then: null,
    says: ['Signed out', "Sign in with the site's account"],
    known: {},
  ),
  'a page between words and buttons': (
    windows: [
      windowJson(
        'w1',
        column(1, [
          textNode(2, 'Sign in to the site', heading: true),
          textNode(3, 'Close this window once you see your name.'),
          _page,
          _row(4, [_button(5, 'Try again'), _button(6, "I'm signed in")]),
        ]),
      ),
    ],
    then: _pageFails,
    says: ['Sign in to the site', _cantShow, 'Try again', "I'm signed in"],
    known: {},
  ),
  'a page that fills the screen, under words and buttons': (
    windows: [
      windowJson(
        'w1',
        column(1, [
          textNode(2, 'Sign in to the site', heading: true),
          textNode(3, 'Close this window once you see your name.'),
          _page,
          _row(4, [_button(5, 'Try again'), _button(6, "I'm signed in")]),
        ]),
        fullScreen: true,
      ),
    ],
    then: _pageFails,
    says: ['Sign in to the site', _cantShow, 'Try again', "I'm signed in"],
    known: {},
  ),
};

/// Whose words may be cut: a field's hint, which says again what the field is
/// for, and which a screen reader hears whole.
bool _mayCut(Widget above, String text) => above is InputDecorator;

const _below = ValueKey<String>('below');

const _plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Verse');

/// Never until all is still: a spinner turns.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A window with one fault of each kind, so that what the tests don't find in the
/// others isn't there.
const _faulty = Stack(
  children: [
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: NfButton(
            label: 'Open in another player',
            onPressed: null,
            stopId: 'cut',
          ),
        ),
        SizedBox(
          width: 60,
          child: Row(children: [SizedBox(width: 100, height: 20)]),
        ),
        SizedBox(
          height: 20,
          child: SingleChildScrollView(child: Text('Nothing plays')),
        ),
      ],
    ),
    Positioned(
      left: -30,
      top: 200,
      child: NfButton(label: 'Back', onPressed: null, stopId: 'out'),
    ),
  ],
);

void main() {
  // The letters of the test font are twice as wide as the app's.
  setUpAll(loadAppTestFonts);

  void large(WidgetTester tester) {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// What a plugin's screen is shown over.
  Future<CloudStreamPages> under(
    WidgetTester tester,
    FormFactorPreset preset,
  ) async {
    // Each page fails that is asked for, and until then a spinner turns.
    final pages = CloudStreamPages(
      create: () async => throw UnsupportedError('no page'),
      desktop: true,
    );
    addTearDown(pages.dispose);
    await pumpAppScreen(
      tester,
      const SizedBox.expand(key: _below),
      preset: preset,
      overrides: [cloudStreamPagesProvider.overrideWithValue(pages)],
    );
    return pages;
  }

  testWidgets('a window that is wrong is found to be', (tester) async {
    large(tester);
    final look = _Look(tester);
    await look.at(() => pumpAppScreen(tester, _faulty));
    expect(look.wrong(says: ['Nowhere']), {
      'not there: Nowhere',
      'cut: Open in another player',
      'broken: A RenderFlex overflowed by 40 pixels on the right.',
      startsWith('too low (20 of '),
      'out of reach: out',
    });
  });

  group("a plugin's screen:", () {
    for (final MapEntry(key: name, value: (:windows, :then, :says, :known))
        in _windows.entries) {
      testWidgets(name, (tester) async {
        large(tester);
        await _expectOnly(known, (preset) async {
          final api = FakeUiApi();
          final session = CloudStreamUiSession.test(
            api,
            plugin: _plugin,
            name: 'Made-up Films',
            windows: [
              for (final json in windows) CloudStreamUiWindow.fromJson(json),
            ],
          );
          addTearDown(session.dispose);
          final look = _Look(tester, mayCut: _mayCut);
          await look.at(() async {
            final pages = await under(tester, preset);
            unawaited(
              showCloudStreamScreen(
                tester.element(find.byKey(_below)),
                session,
              ),
            );
            await _wait(tester);
            if (then == null) return;
            await then(tester, api, pages);
            await _wait(tester);
          });
          _expectTwice(tester, find.byType(CloudStreamScreen));
          session.receive(uiClosed(1));
          await _wait(tester);
          await tester.pumpWidget(const SizedBox());
          return look.wrong(says: says);
        });
      });
    }
  });

  group("a page's own dialog:", () {
    for (final (kind, known) in <(DialogKind, _Known)>[
      (DialogKind.alert, {}),
      (DialogKind.confirm, {}),
      (DialogKind.prompt, {}),
    ]) {
      testWidgets(kind.name, (tester) async {
        large(tester);
        const message =
            'You are signed out, since somebody signed in with this account on '
            'another device. Do you want to go on here?';
        await _expectOnly(known, (preset) async {
          final look = _Look(tester, mayCut: _mayCut);
          await look.at(() async {
            await under(tester, preset);
            unawaited(
              showCloudStreamPageDialog(
                tester.element(find.byKey(_below)),
                PageDialog(id: 1, kind: kind, message: message),
              ),
            );
            await _wait(tester);
          });
          _expectTwice(tester, find.text(message));
          await tester.pumpWidget(const SizedBox());
          return look.wrong(
            says: [message, 'OK', if (kind != DialogKind.alert) 'Cancel'],
          );
        });
      });
    }
  });
}
