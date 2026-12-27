// Plan 3I, Task 3I-6: the box of a search's bot checks (decisions 13 and 14;
// TVN-15), which Search and the title page share.
// - Closed it is one line with Verify and a chevron, in the words of every mix
//   of states; open, a row a site under it. A press anywhere on the line opens
//   and closes it, but on Verify.
// - Its height, closed and open, is what `SiteChecksBox.heightOf` counts
//   before it is laid out, for every state, width, text scale and direction,
//   and nothing in it is cut or spills for it. It holds all the way to a
//   site's clear.
// - The rows scroll inside it past two fifths of the window's height.
// - The remote's way through it, Tab's, and what a stop that goes leaves.
// - What a screen reader hears, and that it draws no frame at rest.
//
// The box is hosted as the shell hosts a screen (pumpAppScreen), in a page that
// scrolls, with a stop above it and one below, as Search's list holds it.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        FocusStop,
        InitialFocus,
        NfButton,
        NfIcons,
        NfSpinner;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/l10n/site_check_text.dart'
    show siteCheckHostOf;
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tablet = FormFactorPreset.tabletPortrait;
const _desktop = FormFactorPreset.desktop;
const _tv = FormFactorPreset.tv;

/// The providers' names, in the order their sections stand.
const _names = {'a': 'Kestrel', 'b': 'Nimbus', 'c': 'Orbit'};

/// The states a row can stand in.
const _states = HostCheckState.values;

/// The states the header has a Verify for.
const _verifying = {
  HostCheckState.needsPerson,
  HostCheckState.stillNotCleared,
  HostCheckState.keepsAsking,
  HostCheckState.opening,
};

/// The states whose row has a Verify.
const _tried = {..._verifying, HostCheckState.blocked};

SearchCheck _row(
  String host,
  HostCheckState state, {
  Set<String> sections = const {'a'},
  bool nameless = false,
  bool silenced = false,
  bool searchingAgain = false,
  bool canUpdate = false,
  String? movedFrom,
}) => SearchCheck(
  host: host,
  state: state,
  elsewhere: state == HostCheckState.sentElsewhere ? 'elsewhere.example' : null,
  movedFrom: movedFrom,
  silenced: silenced,
  sectionIds: sections,
  nameless: nameless,
  searchingAgain: searchingAgain,
  canUpdate: canUpdate,
);

/// [count] rows, `s0.example` on, each at [state].
List<SearchCheck> _many(int count, HostCheckState state) => [
  for (var index = 0; index < count; index++) _row('s$index.example', state),
];

/// A page with the box, which a case changes and reads.
final class _Page extends ChangeNotifier {
  _Page(this._rows, {bool open = false, this.above = 0}) : _open = open;

  /// How much of the page lies between the stop above the box and the box.
  final double above;

  List<SearchCheck> get rows => _rows;
  List<SearchCheck> _rows;
  set rows(List<SearchCheck> rows) {
    _rows = rows;
    notifyListeners();
  }

  bool get open => _open;
  bool _open;
  set open(bool open) {
    _open = open;
    notifyListeners();
  }

  /// What was asked: a host's Verify by its host, `all`, and `ask <host>`.
  final asked = <String>[];

  /// How high the page counted the box, in the build that drew it.
  double counted = 0;

  /// The page's own scroll.
  final scroll = ScrollController();
}

/// Draws [page]'s box a gutter in from the sides, a stop above it and one
/// below, in a list that scrolls. Focus starts on [initial].
class _Host extends StatelessWidget {
  const _Host(this.page, {this.initial});

  final _Page page;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 2 * 20;
    final list = SingleChildScrollView(
      controller: page.scroll,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NfButton(label: 'Above', onPressed: () {}, stopId: 'above'),
          SizedBox(height: page.above),
          ListenableBuilder(
            listenable: page,
            builder: (context, _) {
              page.counted = SiteChecksBox.heightOf(
                context,
                width: width,
                openRows: page.open ? page.rows : null,
                names: _names,
              );
              return SiteChecksBox(
                groupId: 'checks',
                rows: page.rows,
                open: page.open,
                names: _names,
                width: width,
                onOpen: (open) => page.open = open,
                onVerify: page.asked.add,
                onVerifyAll: () => page.asked.add('all'),
                onUnsilence: (host) => page.asked.add('ask $host'),
                onUpdateBrowser: () => page.asked.add('update'),
              );
            },
          ),
          NfButton(label: 'Below', onPressed: () {}, stopId: 'below'),
          const SizedBox(height: 2000),
        ],
      ),
    );
    final initial = this.initial;
    return FocusGroup(
      id: 'page',
      kind: FocusGroupKind.panel,
      child: initial == null
          ? list
          : InitialFocus(stopId: initial, child: list),
    );
  }
}

/// Pumps [page] on [preset], in a [window] of another size when given, at the
/// text [scale].
Future<void> _pump(
  WidgetTester tester,
  _Page page, {
  FormFactorPreset preset = _phone,
  Size? window,
  double scale = 1,
  Locale? locale,
  String? initial,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(page.scroll.dispose);
  addTearDown(page.dispose);
  await pumpAppScreen(
    tester,
    _Host(page, initial: initial),
    preset: preset,
    locale: locale,
  );
  if (window != null) {
    tester.view.physicalSize = window * preset.devicePixelRatio;
  }
  await tester.pumpAndSettle();
}

final _box = find.byType(SiteChecksBox);

/// The row of [host].
Finder _rowOf(String host) => find.byKey(ValueKey<String>(host));

/// The text [text] in the box.
Finder _text(String text) =>
    find.descendant(of: _box, matching: find.text(text, findRichText: false));

/// The box's one line: its first text.
String _line(WidgetTester tester) => tester
    .widget<Text>(find.descendant(of: _box, matching: find.byType(Text)).first)
    .data!;

/// What the row of [host] says, line by line, its buttons' labels left out.
List<String> _said(WidgetTester tester, String host) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: _rowOf(host), matching: find.byType(Text)),
  ))
    if (text.data ?? text.textSpan!.toPlainText() case final said
        when !const {'Verify', 'Ask again', 'Update'}.contains(said))
      said,
];

/// The stops of the box in the tree, in [siteCheckStops]' order of lines.
Set<String> _stops(WidgetTester tester) => {
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(of: _box, matching: find.byType(FocusStop)),
  ))
    stop.id,
};

/// The rows' scroll position.
ScrollPosition _scrolled(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _box, matching: find.byType(Scrollable)),
    )
    .position;

/// Checks that every text in the box is drawn as high as it takes at its
/// width, inside the box, and, with [labels], that its buttons' labels are
/// whole: the test fonts hold no Hindi and no Kannada, whose squares are far
/// wider than their letters.
void _expectWhole(WidgetTester tester, String where, {bool labels = true}) {
  expect(tester.takeException(), isNull, reason: where);
  final box = tester.getRect(_box).inflate(0.01);
  final texts = find.descendant(of: _box, matching: find.byType(RichText));
  for (final element in texts.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final words = paragraph.text.toPlainText();
    expect(
      paragraph.size.height + 0.01,
      greaterThanOrEqualTo(
        paragraph.getMinIntrinsicHeight(paragraph.size.width),
      ),
      reason: '$where: "$words" is as high as it takes',
    );
    if (labels && paragraph.maxLines == 1) {
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: '$where: "$words" is whole',
      );
    }
    final rect = MatrixUtils.transformRect(
      paragraph.getTransformTo(null),
      Offset.zero & paragraph.size,
    );
    expect(rect.left, greaterThanOrEqualTo(box.left), reason: where);
    expect(rect.right, lessThanOrEqualTo(box.right), reason: where);
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  group('closed', () {
    testWidgets('it is one line, Verify and the chevron, 58 dp high, and shows '
        'no row until the line is pressed, on each device', (tester) async {
      for (final preset in [_phone, _tablet, _desktop, _tv]) {
        final page = _Page([
          _row('kestrel.example', HostCheckState.needsPerson),
        ]);
        await _pump(tester, page, preset: preset);
        expect(_line(tester), '1 site needs you');
        expect(tester.getSize(_box).height, 58, reason: preset.name);
        expect(_text('kestrel.example'), findsNothing);
        expect(_stops(tester), {'checks.verify', 'checks.sites'});
        expect(find.byIcon(NfIcons.chevronDown), findsOneWidget);

        await tester.tap(findStop('checks.sites'));
        await tester.pumpAndSettle();
        expect(page.open, isTrue, reason: preset.name);
        expect(find.byIcon(NfIcons.chevronUp), findsOneWidget);
        expect(_text('kestrel.example'), findsOneWidget);
        expect(tester.getSize(_box).height, greaterThan(58));

        await tester.tap(findStop('checks.sites'));
        await tester.pumpAndSettle();
        expect(page.open, isFalse);
        expect(_text('kestrel.example'), findsNothing);
        expect(tester.getSize(_box).height, 58);
        expect(page.asked, isEmpty, reason: 'nothing opened by itself');
      }
    });

    for (final (name, preset, window) in [
      ('phone', _phone, null),
      // Verify and the chevron stand under the line there.
      ('narrow', _phone, const Size(240, 640)),
      ('desktop', _desktop, null),
      ('TV', _tv, null),
    ]) {
      testWidgets('a press on its shield, its words, its empty room or its '
          'chevron opens and closes it, and one on Verify only verifies: '
          '$name', (tester) async {
        final page = _Page(_many(2, HostCheckState.needsPerson));
        await _pump(tester, page, preset: preset, window: window);
        final header = tester.getRect(findStop('checks.sites'));
        final box = tester.getRect(_box);
        expect(header.width, moreOrLessEquals(box.width, epsilon: 2.1));
        expect(header.height, moreOrLessEquals(box.height, epsilon: 2.1));
        final verify = tester.getRect(findStop('checks.verify'));
        expect(header.contains(verify.center), isTrue);
        for (final (what, at) in [
          ('its shield', tester.getCenter(find.byIcon(NfIcons.shieldCheck))),
          ('its words', tester.getCenter(_text('2 sites need you'))),
          ('its foot', header.bottomLeft + const Offset(20, -3)),
          ('before Verify', verify.centerLeft - const Offset(6, 0)),
          ('its chevron', tester.getCenter(find.byIcon(NfIcons.chevronDown))),
          ('its end', header.centerRight - const Offset(3, 0)),
        ]) {
          for (final open in [true, false]) {
            await tester.tapAt(at);
            await tester.pumpAndSettle();
            expect(page.open, open, reason: '$what: $open');
          }
        }
        expect(page.asked, isEmpty);
        await tester.tapAt(verify.center);
        await tester.pumpAndSettle();
        expect(page.asked, ['all']);
        expect(page.open, isFalse, reason: 'Verify opens no rows');
      });
    }

    testWidgets('its line says how the sites stand, for every mix of them', (
      tester,
    ) async {
      final page = _Page([_row('a.example', HostCheckState.checking)]);
      await _pump(tester, page);
      for (final (states, line) in [
        ([HostCheckState.checking], 'Checking 1 site automatically…'),
        (
          [HostCheckState.checking, HostCheckState.checking],
          'Checking 2 sites automatically…',
        ),
        ([HostCheckState.needsPerson], '1 site needs you'),
        ([HostCheckState.stillNotCleared], '1 site needs you'),
        ([HostCheckState.keepsAsking], '1 site needs you'),
        ([HostCheckState.cleared], '1 cleared'),
        ([HostCheckState.blocked], "1 couldn't be checked"),
        ([HostCheckState.unreachable], "1 couldn't be checked"),
        ([HostCheckState.sentElsewhere], "1 couldn't be checked"),
        ([HostCheckState.ineffective], "1 couldn't be checked"),
        (
          [HostCheckState.cleared, HostCheckState.checking],
          '1 cleared · 1 checking',
        ),
        (
          [HostCheckState.blocked, HostCheckState.needsPerson],
          "1 site needs you · 1 couldn't be checked",
        ),
        (
          [
            HostCheckState.unreachable,
            HostCheckState.checking,
            HostCheckState.cleared,
            HostCheckState.needsPerson,
            HostCheckState.stillNotCleared,
          ],
          "2 sites need you · 1 cleared · 1 checking · 1 couldn't be checked",
        ),
        // A page that opens says so, whatever else stands.
        ([HostCheckState.opening], "Opening s0.example's check…"),
        (
          [
            HostCheckState.needsPerson,
            HostCheckState.opening,
            HostCheckState.checking,
          ],
          "Opening s1.example's check…",
        ),
      ]) {
        page.rows = [
          for (final (index, state) in states.indexed)
            _row('s$index.example', state),
        ];
        await tester.pump();
        expect(_line(tester), line, reason: '$states');
      }
    });

    testWidgets('Verify stands while a site needs the person or its page '
        'opens: one site by its host, more as Verify all, busy meanwhile', (
      tester,
    ) async {
      final page = _Page(_many(1, HostCheckState.needsPerson));
      await _pump(tester, page);

      expect(_text('Verify'), findsOneWidget);
      await tester.tap(_text('Verify'));
      expect(page.asked, ['s0.example']);
      page.asked.clear();

      // The one that needs the person, wherever it stands.
      page.rows = [
        _row('done.example', HostCheckState.cleared),
        _row('wants.example', HostCheckState.keepsAsking),
        _row('tried.example', HostCheckState.checking),
      ];
      await tester.pump();
      await tester.tap(_text('Verify'));
      expect(page.asked, ['wants.example']);
      page.asked.clear();

      page.rows = _many(3, HostCheckState.needsPerson);
      await tester.pump();
      expect(_text('Verify'), findsNothing);
      await tester.tap(_text('Verify all'));
      expect(page.asked, ['all']);
      page.asked.clear();

      // Busy while one of them opens, still for all of them.
      page.rows = [
        _row('s0.example', HostCheckState.opening),
        _row('s1.example', HostCheckState.needsPerson),
      ];
      await tester.pumpAndSettle();
      expect(tester.widget<NfButton>(_button('checks.verify')).busy, isTrue);
      await tester.tap(_text('Verify all'));
      page.rows = _many(1, HostCheckState.opening);
      await tester.pumpAndSettle();
      expect(tester.widget<NfButton>(_button('checks.verify')).busy, isTrue);
      await tester.tap(_text('Verify'));
      expect(page.asked, isEmpty, reason: 'a busy Verify asks for nothing');

      for (final state in _states.where(
        (state) => !_verifying.contains(state),
      )) {
        page.rows = _many(2, state);
        await tester.pump();
        expect(_stops(tester), {'checks.sites'}, reason: state.name);
      }
    });

    testWidgets('with no row it draws nothing and has no stop', (tester) async {
      final page = _Page(const [], open: true);
      await _pump(tester, page);
      expect(tester.getSize(_box), Size.zero);
      expect(_stops(tester), isEmpty);
      expect(siteCheckStops('checks', const [], open: true), isEmpty);
    });
  });

  group('a row', () {
    testWidgets('says its host, whom its check names and its state, in the '
        'words of each, with Verify where a person can clear it', (
      tester,
    ) async {
      final page = _Page(const [], open: true);
      await _pump(tester, page);
      for (final (state, words) in [
        (HostCheckState.checking, 'Checking automatically…'),
        (HostCheckState.needsPerson, 'Needs a quick check from you'),
        (HostCheckState.opening, 'Opening the check…'),
        (HostCheckState.cleared, 'Cleared'),
        (HostCheckState.unreachable, "Couldn't reach the site"),
        (HostCheckState.blocked, 'Blocked by the site; try without a VPN'),
        (
          HostCheckState.sentElsewhere,
          'Sends the browser to elsewhere.example; the extension may need '
              'updating',
        ),
        (HostCheckState.stillNotCleared, 'Still not cleared'),
        (
          HostCheckState.ineffective,
          'The check passed, but this site still refuses SkyStream. Try '
              'again in a few minutes.',
        ),
        (
          HostCheckState.keepsAsking,
          'This site keeps asking. Try later, or without a VPN.',
        ),
        (
          HostCheckState.outdated,
          "This device's browser is too old for this site's check",
        ),
      ]) {
        page.rows = [_row('kestrel.example', state)];
        await tester.pumpAndSettle();
        expect(_said(tester, 'kestrel.example'), [
          'kestrel.example',
          'Kestrel',
          words,
        ], reason: state.name);
        expect(
          findStop('checks.0'),
          _tried.contains(state) ? findsOneWidget : findsNothing,
          reason: state.name,
        );
        expect(findStop('checks.ask-0'), findsNothing, reason: state.name);
      }
      expect(
        _states,
        hasLength(11),
        reason: 'a new state wants its words here',
      );

      page.rows = [
        _row('kestrel.example', HostCheckState.cleared, searchingAgain: true),
      ];
      await tester.pump();
      expect(
        _said(tester, 'kestrel.example').last,
        'Cleared · searching again…',
      );
    });

    testWidgets('names the providers in the order of their sections, one that '
        'has no name last, and says where its site moved from', (tester) async {
      final page = _Page([
        _row(
          'kestrel.example',
          HostCheckState.needsPerson,
          sections: const {'c', 'a'},
          nameless: true,
          movedFrom: 'kestrel.old',
        ),
        _row(
          'nameless.example',
          HostCheckState.needsPerson,
          sections: const {},
          nameless: true,
        ),
      ], open: true);
      await _pump(tester, page);
      expect(_said(tester, 'kestrel.example'), [
        'kestrel.example · moved from kestrel.old',
        'Kestrel, Orbit, A CloudStream extension',
        'Needs a quick check from you',
      ]);
      expect(_said(tester, 'nameless.example'), [
        'nameless.example',
        'A CloudStream extension',
        'Needs a quick check from you',
      ]);
    });

    testWidgets("Verify asks for its own host's check, and is busy while its "
        'page opens', (tester) async {
      final page = _Page(_many(3, HostCheckState.needsPerson), open: true);
      await _pump(tester, page);
      await tester.tap(findStop('checks.1'));
      expect(page.asked, ['s1.example']);
      page.asked.clear();

      page.rows = [
        for (final (index, row) in page.rows.indexed)
          index == 1 ? _row(row.host, HostCheckState.opening) : row,
      ];
      await tester.pumpAndSettle();
      expect(tester.widget<NfButton>(_button('checks.1')).busy, isTrue);
      await tester.tap(findStop('checks.1'));
      expect(page.asked, isEmpty);
      await tester.tap(findStop('checks.2'));
      expect(page.asked, ['s2.example'], reason: 'another still can');
    });

    testWidgets('a site that blocks can be looked at from its row alone, for '
        'a person who left their VPN: the header asks nobody', (tester) async {
      final page = _Page(_many(2, HostCheckState.blocked), open: true);
      await _pump(tester, page);
      expect(_line(tester), "2 couldn't be checked");
      expect(_stops(tester), {'checks.sites', 'checks.0', 'checks.1'});
      expect(siteCheckStops('checks', page.rows, open: true), [
        ['checks.sites'],
        ['checks.0'],
        ['checks.1'],
      ]);
      await tester.tap(findStop('checks.1'));
      expect(page.asked, ['s1.example']);

      // Beside one that wants a person, the header's Verify is that one's.
      page.asked.clear();
      page.rows = [
        ...page.rows,
        _row('wants.example', HostCheckState.needsPerson),
      ];
      await tester.pumpAndSettle();
      await tester.tap(findStop('checks.verify'));
      expect(page.asked, ['wants.example']);
    });

    testWidgets("where the device's browser is too old for the check and can "
        'be updated, the row says so with Update, its one button; the header '
        'has none', (tester) async {
      final page = _Page([
        _row('kestrel.example', HostCheckState.outdated, canUpdate: true),
      ], open: true);
      await _pump(tester, page);
      expect(
        _said(tester, 'kestrel.example').last,
        "Update Android System WebView to clear this site's check",
      );
      expect(_stops(tester), {'checks.sites', 'checks.0'});
      expect(siteCheckStops('checks', page.rows, open: true), [
        ['checks.sites'],
        ['checks.0'],
      ]);
      await tester.tap(_text('Update'));
      expect(page.asked, ['update']);
    });

    testWidgets("a site the person silenced says it won't open by itself, with "
        'Ask again, whatever its state', (tester) async {
      final page = _Page(const [], open: true);
      await _pump(tester, page);
      for (final state in _states) {
        page.rows = [_row('kestrel.example', state, silenced: true)];
        await tester.pumpAndSettle();
        expect(
          _said(tester, 'kestrel.example').last,
          "Won't open by itself",
          reason: state.name,
        );
        await tester.tap(findStop('checks.ask-0'));
        expect(page.asked, ['ask kestrel.example'], reason: state.name);
        page.asked.clear();
      }
      page.rows = [_row('kestrel.example', HostCheckState.needsPerson)];
      await tester.pumpAndSettle();
      expect(_text("Won't open by itself"), findsNothing);
      expect(findStop('checks.ask-0'), findsNothing);
    });

    testWidgets('shows a host alone, however it is given', (tester) async {
      const given = 'https://user@kestrel.example:8080/watch?key=1#top';
      final page = _Page([
        _row(given, HostCheckState.needsPerson, movedFrom: 'http://old.test/a'),
      ], open: true);
      await _pump(tester, page);
      expect(
        _said(tester, given).first,
        'kestrel.example · moved from old.test',
      );
      page.rows = [_row(given, HostCheckState.opening)];
      await tester.pump();
      expect(_line(tester), "Opening kestrel.example's check…");
    });
  });

  test("a host given as an address is shown without its scheme, its user, its "
      'port, its path, its query or its fragment', () {
    for (final (given, shown) in [
      ('kestrel.example', 'kestrel.example'),
      ('https://kestrel.example', 'kestrel.example'),
      ('//kestrel.example/watch', 'kestrel.example'),
      ('kestrel.example/watch?id=1', 'kestrel.example'),
      ('kestrel.example?id=1', 'kestrel.example'),
      ('kestrel.example#top', 'kestrel.example'),
      ('kestrel.example:8080', 'kestrel.example'),
      ('https://me:word@kestrel.example:8080/a', 'kestrel.example'),
      ('[2001:db8::1]:8080', '[2001:db8::1]'),
      ('http://[2001:db8::1]/a', '[2001:db8::1]'),
      ('', ''),
    ]) {
      expect(siteCheckHostOf(given), shown, reason: given);
    }
  });

  group('its height', () {
    /// Every row a site can have, one at a time: each state, silenced or not,
    /// with little to say and with much.
    final rows = [
      for (final state in _states)
        for (final silenced in [false, true])
          for (final long in [false, true])
            _row(
              long ? 'a-long-name-for-one-site.streaming.example' : 'k.example',
              state,
              silenced: silenced,
              sections: long ? const {'a', 'b', 'c'} : const {'a'},
              nameless: long,
              movedFrom: long ? 'its-name-until-last-week.example' : null,
              searchingAgain: long && state == HostCheckState.cleared,
              canUpdate: long && state == HostCheckState.outdated,
            ),
    ];

    for (final (preset, widths) in [
      (_phone, [320.0, 360.0, 412.0]),
      (_tablet, [600.0, 834.0, 1194.0]),
      (_desktop, [500.0, 1024.0, 1440.0]),
      (_tv, [960.0]),
    ]) {
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        testWidgets('is the one counted before it is laid out, in every state '
            'at 100 and 200 % text, with every text whole: ${preset.name}, '
            '$locale', (tester) async {
          for (final width in widths) {
            for (final scale in [1.0, 2.0]) {
              final page = _Page([rows.first]);
              // High enough for the tallest row: its view is another case's.
              await _pump(
                tester,
                page,
                preset: preset,
                window: Size(width, 1600),
                scale: scale,
                locale: locale,
              );
              final closed = tester.getSize(_box).height;
              // The tests' font draws a letter of Arabic as wide as it is
              // high, about twice what a device's does: on a phone the button
              // then has no room beside the line.
              final asOnADevice =
                  locale.languageCode == 'en' || preset != _phone;
              if (scale == 1 && asOnADevice) {
                expect(closed, 58, reason: '$width wide at 100 %');
              }
              for (final row in rows) {
                final where =
                    '$width at $scale, ${row.state.name}'
                    '${row.silenced ? ', silenced' : ''}';
                page
                  .._rows = [row]
                  ..open = false;
                await tester.pump();
                expect(tester.getSize(_box).height, page.counted);
                expect(
                  page.counted,
                  closed,
                  reason: '$where: closed, it is as high whatever it says',
                );
                _expectWhole(tester, '$where, closed');
                page.open = true;
                await tester.pump();
                expect(tester.getSize(_box).height, page.counted);
                _expectWhole(tester, '$where, open');
                _expectRowFits(tester, row, where);
              }
              page
                .._rows = _many(2, HostCheckState.needsPerson)
                ..open = false;
              await tester.pump();
              expect(tester.getSize(_box).height, closed);
              _expectWhole(
                tester,
                '$width at $scale, Verify all',
                // Nor has the button's word there, at twice the size.
                labels: asOnADevice,
              );
              // Five ems of the line at least, beside the buttons or over
              // them.
              expect(
                // In Arabic it stands in its own direction, between marks.
                tester
                    .getSize(
                      find.textContaining(
                        lookupAppLocalizations(locale).checksNeedYou(2),
                      ),
                    )
                    .width,
                greaterThanOrEqualTo(5 * 11 * scale),
                reason: '$width at $scale: the line keeps its room',
              );
            }
          }
        });
      }
    }

    testWidgets('counts a page of rows as they are drawn, up to two fifths of '
        "the window's height", (tester) async {
      for (final preset in [_phone, _tablet, _desktop, _tv]) {
        final page = _Page([rows.first], open: true);
        await _pump(tester, page, preset: preset);
        final most = preset.logicalSize.height * 0.4;
        var sum = 0.0;
        for (var count = 1; count <= 40; count++) {
          page.rows = [
            for (var index = 0; index < count; index++)
              _row('s$index.example', _states[index % _states.length]),
          ];
          await tester.pump();
          expect(tester.getSize(_box).height, page.counted);
          final last = _rowOf('s${count - 1}.example');
          if (sum <= most && last.evaluate().isNotEmpty) {
            sum += tester.getSize(last).height;
          }
          expect(
            page.counted,
            moreOrLessEquals(58 + (sum > most ? most : sum)),
            reason: '${preset.name}, $count rows',
          );
        }
        expect(sum, greaterThan(most), reason: 'some scrolled');
      }
    });

    testWidgets(
      "holds as a site clears, from its first check on, and so do its "
      'texts\' lines',
      (tester) async {
        for (final (preset, width) in [
          (_phone, 320.0),
          (_phone, 390.0),
          (_desktop, 1024.0),
          (_tv, 960.0),
        ]) {
          for (final locale in ['en', 'hi', 'kn']) {
            for (final scale in [1.0, 2.0]) {
              for (final silenced in [false, true]) {
                final page = _Page([
                  _row(
                    'a-long-name-for-one-site.streaming.example',
                    HostCheckState.checking,
                    silenced: silenced,
                  ),
                ], open: true);
                await _pump(
                  tester,
                  page,
                  preset: preset,
                  window: Size(width, 1600),
                  scale: scale,
                  locale: Locale(locale),
                );
                final where = '$width, $locale, $scale, silenced: $silenced';
                final was = tester.getSize(_box).height;
                final host = page.rows.single.host;
                final name = tester.getRect(_text(host));
                for (final (state, again) in [
                  (HostCheckState.needsPerson, false),
                  (HostCheckState.opening, false),
                  (HostCheckState.cleared, true),
                  (HostCheckState.cleared, false),
                ]) {
                  page.rows = [
                    _row(
                      host,
                      state,
                      silenced: silenced,
                      searchingAgain: again,
                    ),
                  ];
                  await tester.pump();
                  expect(
                    tester.getSize(_box).height,
                    was,
                    reason: '$where: ${state.name}, again: $again',
                  );
                  expect(
                    tester.getSize(_text(host)),
                    name.size,
                    reason: '$where: ${state.name}, the host keeps its lines',
                  );
                  _expectWhole(
                    tester,
                    '$where: ${state.name}',
                    labels: locale == 'en',
                  );
                }
              }
            }
          }
        }
      },
    );
  });

  group('its rows', () {
    testWidgets('scroll inside it past two fifths of the window, only those '
        'near the view built: forty sites on a phone, and five in a window '
        '360 high', (tester) async {
      final forty = _Page(_many(40, HostCheckState.needsPerson), open: true);
      await _pump(tester, forty);
      const view = 844 * 0.4;
      expect(tester.getSize(_box).height, moreOrLessEquals(58 + view));
      expect(_rowOf('s0.example'), findsOneWidget);
      expect(_rowOf('s39.example'), findsNothing);
      expect(
        find.descendant(of: _box, matching: find.byType(FocusGroup)).evaluate(),
        hasLength(lessThan(16)),
        reason: 'a view and the next are built, not forty rows',
      );
      await tester.drag(_text('s2.example'), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(_scrolled(tester).pixels, greaterThan(100));
      expect(forty.scroll.offset, 0, reason: 'the page stays');
      for (var turn = 0; turn < 12; turn++) {
        await tester.drag(_box, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(_rowOf('s39.example'), findsOneWidget);
      expect(
        tester.getRect(_rowOf('s39.example')).bottom,
        moreOrLessEquals(tester.getRect(_box).bottom),
      );

      final five = _Page(_many(5, HostCheckState.needsPerson), open: true);
      await _pump(
        tester,
        five,
        preset: FormFactorPreset.phoneLandscape,
        window: const Size(740, 360),
      );
      expect(tester.getSize(_box).height, moreOrLessEquals(58 + 144));
      await tester.drag(_text('s0.example'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(_scrolled(tester).pixels, greaterThan(50));
    });

    testWidgets(
      'that all fit scroll with the page: a drag on them is its own',
      (tester) async {
        final page = _Page(_many(1, HostCheckState.needsPerson), open: true);
        await _pump(tester, page);
        await tester.drag(_text('s0.example'), const Offset(0, -100));
        await tester.pumpAndSettle();
        expect(page.scroll.offset, greaterThan(50));
        expect(_scrolled(tester).pixels, 0);
      },
    );

    testWidgets('keep the row and the place of a site as others join and go', (
      tester,
    ) async {
      final page = _Page(_many(3, HostCheckState.needsPerson), open: true);
      await _pump(tester, page);
      final first = tester.element(_rowOf('s1.example'));
      page.rows = [
        ...page.rows,
        _row('late.example', HostCheckState.needsPerson),
      ];
      await tester.pump();
      expect(tester.element(_rowOf('s1.example')), same(first));
      page.rows = page.rows.sublist(1);
      await tester.pump();
      expect(tester.element(_rowOf('s1.example')), same(first));
      expect(findStop('checks.0'), findsOneWidget);
    });

    testWidgets('fade out over their end while more follow, and not at it', (
      tester,
    ) async {
      final page = _Page(_many(12, HostCheckState.needsPerson), open: true);
      await _pump(tester, page);
      final fade = find.descendant(
        of: _box,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).gradient != null,
        ),
      );
      expect(fade, findsOneWidget);
      _scrolled(tester).jumpTo(_scrolled(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      _scrolled(tester).jumpTo(_scrolled(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      expect(fade, findsNothing);
      page.rows = _many(1, HostCheckState.needsPerson);
      await tester.pumpAndSettle();
      expect(fade, findsNothing, reason: 'nothing more follows');
    });
  });

  group('on a TV', () {
    testWidgets('Verify and the chevron are one line, and each arrow down goes '
        'to the next row with a stop, on its first, and up the same way', (
      tester,
    ) async {
      final page = _Page([
        _row('a.example', HostCheckState.needsPerson, silenced: true),
        _row('b.example', HostCheckState.cleared),
        _row('c.example', HostCheckState.stillNotCleared),
      ], open: true);
      await _pump(tester, page, preset: _tv, initial: 'above');
      expect(siteCheckStops('checks', page.rows, open: true), [
        ['checks.verify', 'checks.sites'],
        ['checks.ask-0', 'checks.0'],
        ['checks.2'],
      ]);
      expect(_stops(tester), {
        for (final line in siteCheckStops('checks', page.rows, open: true))
          ...line,
      });
      Future<void> goes(String key, String stop) async {
        await press(tester, key);
        await tester.pumpAndSettle();
        expectFocus(stop);
      }

      await goes('D', 'checks.verify');
      await goes('R', 'checks.sites');
      await goes('R', 'checks.sites');
      await goes('L', 'checks.verify');
      await goes('D', 'checks.ask-0');
      await goes('R', 'checks.0');
      await goes('D', 'checks.2');
      await goes('D', 'below');
      await goes('U', 'checks.2');
      await goes('U', 'checks.ask-0');
      await goes('U', 'checks.verify');
      await goes('R', 'checks.sites');
      await goes('D', 'checks.ask-0');
      await goes('U', 'checks.verify');
      await goes('U', 'above');
    });

    testWidgets(
      'its row is white under focus, with Verify on it as it was, and '
      'its words and its signs black',
      (tester) async {
        final page = _Page(_many(1, HostCheckState.needsPerson));
        await _pump(tester, page, preset: _tv, initial: 'checks.verify');
        const white = Color(0xFFF5F5F5);
        Color? fill() {
          final row = tester.widget<DecoratedBox>(
            find
                .ancestor(
                  of: _text('1 site needs you'),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          return (row.decoration as ShapeDecoration).color;
        }

        Set<Color?> inks() => {
          tester.widget<Text>(_text('1 site needs you')).style!.color,
          for (final icon in [NfIcons.shieldCheck, NfIcons.chevronDown])
            tester.widget<Icon>(find.byIcon(icon)).color,
        };
        expect(fill(), isNull);
        expect(inks(), isNot(contains(const Color(0xFF000000))));
        final before = tester.getRect(findStop('checks.verify'));

        await press(tester, 'R');
        await tester.pumpAndSettle();
        expectFocus('checks.sites');
        expect(fill(), white);
        expect(inks(), {const Color(0xFF000000)});
        expect(tester.getRect(findStop('checks.verify')), before);
      },
    );

    testWidgets('closed, down from its line leaves it, and OK on its row '
        'opens it with focus where it was', (tester) async {
      final page = _Page(_many(2, HostCheckState.needsPerson));
      await _pump(tester, page, preset: _tv, initial: 'checks.sites');
      expectFocus('checks.sites');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(page.open, isTrue);
      expectFocus('checks.sites');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(page.open, isFalse);
      await press(tester, 'D');
      expectFocus('below');
    });

    testWidgets('opened at the end of the view, or as a row joins there, it is '
        'brought into view with focus where it is', (tester) async {
      final page = _Page(_many(1, HostCheckState.unreachable), above: 420);
      await _pump(tester, page, preset: _tv, initial: 'checks.sites');
      final view = tester.getRect(find.byType(SingleChildScrollView));
      expect(tester.getRect(_box).bottom, lessThanOrEqualTo(view.bottom));
      expect(page.scroll.offset, 0);

      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(page.open, isTrue);
      expect(page.scroll.offset, greaterThan(0));
      expect(tester.getRect(_box).bottom, lessThanOrEqualTo(view.bottom));
      expectFocus('checks.sites');

      page.scroll.jumpTo(0);
      page.rows = _many(3, HostCheckState.unreachable);
      await tester.pumpAndSettle();
      expect(page.scroll.offset, greaterThan(0));
      expect(tester.getRect(_box).bottom, lessThanOrEqualTo(view.bottom));
      expectFocus('checks.sites');

      // Off a TV the page is the person's: a press opens it where it is.
      final other = _Page(_many(3, HostCheckState.unreachable), above: 760);
      await _pump(tester, other, preset: _desktop);
      await tester.tap(findStop('checks.sites'));
      await tester.pumpAndSettle();
      expect(other.open, isTrue);
      expect(other.scroll.offset, 0);
    });

    testWidgets('down first brings the hidden rows into view, no row lost '
        'between, and only then leaves: rows with no stop', (tester) async {
      final page = _Page(_many(9, HostCheckState.unreachable), open: true);
      await _pump(tester, page, preset: _tv, initial: 'checks.sites');
      final box = tester.getRect(_box);
      final read = <String>{};
      void look() {
        for (final row in page.rows) {
          final at = _rowOf(row.host);
          if (at.evaluate().isEmpty) continue;
          final rect = tester.getRect(at);
          if (rect.top >= box.top + 55 && rect.bottom <= box.bottom) {
            read.add(row.host);
          }
        }
      }

      look();
      expect(read, isNot(hasLength(9)));
      var presses = 0;
      while (focusedStopId() == 'checks.sites' && presses < 9) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        look();
        presses++;
      }
      expectFocus('below');
      expect(read, {for (final row in page.rows) row.host});
      expect(_scrolled(tester).extentAfter, 0);

      // Back in the box, it reads from its top again.
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('checks.sites');
      expect(_scrolled(tester).pixels, 0);
    });

    testWidgets('down from the last stop reads the rest from it, focus on it '
        'all the way, and up brings a far row back before it goes there', (
      tester,
    ) async {
      final page = _Page([
        _row('first.example', HostCheckState.needsPerson),
        ..._many(14, HostCheckState.unreachable),
        _row('last.example', HostCheckState.unreachable, silenced: true),
      ], open: true);
      await _pump(tester, page, preset: _tv, initial: 'checks.0');
      expectFocus('checks.0');
      var presses = 0;
      while (focusedStopId() == 'checks.0' && presses < 12) {
        final before = _scrolled(tester).pixels;
        await press(tester, 'D');
        await tester.pumpAndSettle();
        if (focusedStopId() == 'checks.0') {
          expect(_scrolled(tester).pixels, greaterThan(before));
          expect(
            findStop('checks.0', skipOffstage: false),
            findsOneWidget,
            reason: 'the row with focus stays built',
          );
        }
        presses++;
      }
      expect(presses, greaterThan(2), reason: 'it read on the way');
      expectFocus('checks.ask-15');
      await press(tester, 'D');
      expectFocus('below');
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('checks.ask-15');

      presses = 0;
      while (focusedStopId() == 'checks.ask-15' && presses < 12) {
        await press(tester, 'U');
        await tester.pumpAndSettle();
        presses++;
      }
      expect(presses, greaterThan(2), reason: 'it read on the way back');
      expectFocus('checks.0');
      expect(_scrolled(tester).pixels, 0);
      await press(tester, 'U');
      expectFocus('checks.verify');
    });

    testWidgets('a row longer than the view is read a view at a time', (
      tester,
    ) async {
      final page = _Page([
        _row('a.example', HostCheckState.ineffective),
        _row('b.example', HostCheckState.ineffective),
      ], open: true);
      await _pump(
        tester,
        page,
        preset: _tv,
        window: const Size(420, 200),
        scale: 2,
        initial: 'checks.sites',
      );
      expect(
        tester.getSize(_rowOf('a.example')).height,
        greaterThan(80),
        reason: 'longer than two fifths of the window',
      );
      final seen = <double>[_scrolled(tester).pixels];
      while (focusedStopId() == 'checks.sites' && seen.length < 12) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        seen.add(_scrolled(tester).pixels);
      }
      expectFocus('below');
      for (var index = 1; index < seen.length - 1; index++) {
        final step = seen[index] - seen[index - 1];
        expect(step, inExclusiveRange(0, 80.01), reason: '$seen');
      }
      expect(_scrolled(tester).extentAfter, 0);
    });

    testWidgets('a stop that goes leaves focus in the box: Verify to the '
        'chevron, a row\'s to the next of its kind, the last to the header', (
      tester,
    ) async {
      final page = _Page(_many(2, HostCheckState.needsPerson));
      await _pump(tester, page, preset: _tv, initial: 'checks.verify');
      expectFocus('checks.verify');
      page.rows = _many(2, HostCheckState.cleared);
      await tester.pumpAndSettle();
      expectFocus('checks.sites');

      page
        .._rows = [
          _row('a.example', HostCheckState.needsPerson, silenced: true),
          _row('b.example', HostCheckState.needsPerson),
          _row('c.example', HostCheckState.needsPerson),
        ]
        ..open = true;
      await tester.pumpAndSettle();
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('checks.ask-0');
      // Asked again, its Verify takes focus.
      page.rows = [
        _row('a.example', HostCheckState.needsPerson),
        ...page.rows.skip(1),
      ];
      await tester.pumpAndSettle();
      expectFocus('checks.0');
      // Its host cleared, the next row's.
      page.rows = [
        _row('a.example', HostCheckState.cleared),
        ...page.rows.skip(1),
      ];
      await tester.pumpAndSettle();
      expectFocus('checks.1');
      page.rows = [
        for (final row in page.rows) _row(row.host, HostCheckState.cleared),
      ];
      await tester.pumpAndSettle();
      expectFocus('checks.sites');
    });

    testWidgets('a site that blocks again after its Verify keeps the row as '
        'high, and focus on its button', (tester) async {
      final page = _Page([
        _row('a.example', HostCheckState.blocked),
        _row('b.example', HostCheckState.needsPerson),
      ], open: true);
      await _pump(tester, page, preset: _tv, initial: 'checks.0');
      expectFocus('checks.0');
      final height = tester.getSize(_box).height;
      await press(tester, 'O');
      expect(page.asked, ['a.example']);
      for (final state in [HostCheckState.opening, HostCheckState.blocked]) {
        page.rows = [_row('a.example', state), page.rows.last];
        await tester.pumpAndSettle();
        expectFocus('checks.0');
        expect(tester.getSize(_box).height, height, reason: state.name);
      }
    });

    testWidgets('OK asks for what the focused button says', (tester) async {
      final page = _Page([
        _row('a.example', HostCheckState.needsPerson, silenced: true),
      ], open: true);
      await _pump(tester, page, preset: _tv, initial: 'checks.verify');
      await press(tester, 'O');
      await press(tester, 'D O');
      await press(tester, 'R O');
      expect(page.asked, ['a.example', 'ask a.example', 'a.example']);
    });
  });

  group('with a keyboard on a desktop', () {
    for (final locale in ['en', 'ar']) {
      testWidgets('Tab goes through Verify, the chevron and the rows in '
          'reading order, and back: $locale', (tester) async {
        final page = _Page([
          _row('a.example', HostCheckState.needsPerson, silenced: true),
          _row('b.example', HostCheckState.cleared),
          _row('c.example', HostCheckState.keepsAsking),
        ], open: true);
        await _pump(tester, page, preset: _desktop, locale: Locale(locale));
        const order = [
          'above',
          'checks.verify',
          'checks.sites',
          'checks.ask-0',
          'checks.0',
          'checks.2',
          'below',
        ];
        for (final stop in order) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          expectFocus(stop);
        }
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        for (final stop in order.reversed.skip(1)) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          expectFocus(stop);
        }
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

        // Reading order is the way they lie, too: the row that opens the box
        // reaches from its shield round Verify to its chevron.
        double x(Finder of) => tester.getCenter(of).dx;
        final ltr = locale == 'en';
        final verify = x(findStop('checks.verify'));
        expect(x(find.byIcon(NfIcons.shieldCheck)) < verify, ltr);
        expect(verify < x(find.byIcon(NfIcons.chevronUp)), ltr);
        expect(x(findStop('checks.ask-0')) < x(findStop('checks.0')), ltr);
      });
    }

    testWidgets('Tab reaches every one of forty rows, brought into view', (
      tester,
    ) async {
      final page = _Page(_many(40, HostCheckState.needsPerson), open: true);
      await _pump(tester, page, preset: _desktop);
      for (final stop in ['above', 'checks.verify', 'checks.sites']) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expectFocus(stop);
      }
      final box = tester.getRect(_box);
      for (var index = 0; index < 40; index++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expectFocus('checks.$index');
        final stop = tester.getRect(findStop('checks.$index'));
        expect(stop.top, greaterThanOrEqualTo(box.top + 58), reason: '$index');
        expect(stop.bottom, lessThanOrEqualTo(box.bottom), reason: '$index');
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expectFocus('below');
    });
  });

  testWidgets('a screen reader hears the line as one button and a heading that '
      'says whether the sites are shown, each row as one, and whose check each '
      'button is', (tester) async {
    final handle = tester.ensureSemantics();
    final page = _Page([
      _row(
        'a.example',
        HostCheckState.needsPerson,
        silenced: true,
        movedFrom: 'a.old',
      ),
    ]);
    await _pump(tester, page);
    Matcher line({required bool expanded}) => isSemantics(
      label: '1 site needs you',
      isHeader: true,
      isButton: true,
      hasTapAction: true,
      onTapHint: expanded ? 'Hide the sites' : 'Show the sites',
      hasExpandedState: true,
      isExpanded: expanded,
    );
    expect(
      tester.getSemantics(findStop('checks.sites')),
      line(expanded: false),
    );
    expect(
      tester.getSemantics(_text('1 site needs you')),
      tester.getSemantics(findStop('checks.sites')),
      reason: 'the words are the button',
    );
    expect(
      tester.getSemantics(findStop('checks.verify')),
      isSemantics(label: 'Verify', isButton: true, hasTapAction: true),
    );

    page.open = true;
    await tester.pumpAndSettle();
    expect(tester.getSemantics(findStop('checks.sites')), line(expanded: true));
    expect(
      tester.getSemantics(_text('Kestrel')),
      isSemantics(
        label:
            'a.example · moved from a.old\nKestrel\n'
            "Needs a quick check from you\nWon't open by itself",
        isButton: false,
      ),
    );
    expect(
      tester.getSemantics(findStop('checks.ask-0')),
      isSemantics(label: 'Ask again, a.example', isButton: true),
    );
    expect(
      tester.getSemantics(findStop('checks.0')),
      isSemantics(label: 'Verify, a.example', isButton: true),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('it draws no frame at rest, closed or open, while a check is '
      'tried and while a page opens, and turns no spinner', (tester) async {
    for (final preset in [_phone, _tablet, _desktop, _tv]) {
      for (final open in [false, true]) {
        final page = _Page([
          _row('a.example', HostCheckState.checking),
          _row('b.example', HostCheckState.opening),
        ], open: open);
        // It settles, which a page that turns something never does.
        await _pump(tester, page, preset: preset);
        final where = '${preset.name}, open: $open';
        expect(tester.binding.hasScheduledFrame, isFalse, reason: where);
        expect(tester.binding.transientCallbackCount, 0, reason: where);
        expect(find.byType(NfSpinner), findsNothing, reason: where);
        for (final state in _states) {
          page.rows = _many(2, state);
          await tester.pumpAndSettle();
          expect(find.byType(NfSpinner), findsNothing, reason: where);
        }
      }
    }
  });
}

/// The button whose stop is [stop].
Finder _button(String stop) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == stop,
  description: 'the button "$stop"',
);

/// Checks that the row of [row] is as high as what it shows takes: with its
/// texts inside it, a row that can't clear any more no higher than they or its
/// button need.
void _expectRowFits(WidgetTester tester, SearchCheck row, String where) {
  final rect = tester.getRect(_rowOf(row.host));
  final l10n = AppLocalizations.of(tester.element(_box))!;
  final labels = [
    l10n.clearanceVerify,
    l10n.checkAskAgain,
    l10n.checkUpdateWebView,
  ];
  final texts = [
    for (final element
        in find
            .descendant(of: _rowOf(row.host), matching: find.byType(RichText))
            .evaluate())
      if (element.renderObject case final RenderParagraph paragraph
          when !labels.contains(paragraph.text.toPlainText()))
        MatrixUtils.transformRect(
          paragraph.getTransformTo(null),
          Offset.zero & paragraph.size,
        ),
  ];
  final stops = [
    for (final stop in ['checks.ask-0', 'checks.0'])
      if (findStop(stop).evaluate().isNotEmpty) tester.getRect(findStop(stop)),
  ];
  for (final part in [...texts, ...stops]) {
    expect(part.top, greaterThanOrEqualTo(rect.top + 9.99), reason: where);
    expect(part.bottom, lessThanOrEqualTo(rect.bottom - 9.99), reason: where);
  }
  for (final (index, a) in stops.indexed) {
    for (final b in [...texts, ...stops.skip(index + 1)]) {
      expect(
        a.deflate(0.01).overlaps(b),
        isFalse,
        reason: '$where: nothing lies on a button',
      );
    }
  }
  final mayClear =
      _tried.contains(row.state) ||
      row.state == HostCheckState.checking ||
      row.state == HostCheckState.cleared;
  if (mayClear) return;
  final top = texts.first.top;
  final bottom = [
    texts.last.bottom,
    for (final stop in stops) stop.bottom,
  ].reduce((a, b) => a > b ? a : b);
  final first = [
    top,
    for (final stop in stops) stop.top,
  ].reduce((a, b) => a < b ? a : b);
  expect(
    rect.height,
    moreOrLessEquals(bottom - first + 20, epsilon: 1.01),
    reason: '$where: no higher than it needs',
  );
}
