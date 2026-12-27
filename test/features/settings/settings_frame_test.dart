// What Settings' frame gives a page that draws itself (the owner's word of 26
// December 2026, point 5): a header with a line, a switch and buttons of its own,
// more room on a computer than a page of rows has, and pages of its own that stand beside what else
// is on it where there is room for both.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfIconButton,
        NfIcons,
        NfPageHeader,
        NfPageHeaderPart,
        NfRow;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, MaterialUiFinders, expectFocus, focusedStopId, press;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/settings.dart';

import '../../support/app_golden.dart' show pumpAppScreen;
import '../../support/settings_fakes.dart';
import 'support/panes_host.dart';

final class _Count extends Notifier<int> {
  @override
  int build() => 3;

  void more() => state++;
}

final _count = NotifierProvider<_Count, int>(_Count.new);

/// The widths the page was asked about, and how often its head and its body were
/// made.
final List<double> _rooms = [];
int _heads = 0, _bodies = 0;

/// Shelves with a page of its own for each, `a`, `b` and so on, which stand beside
/// their list from 760 dp on.
final _shelves = SettingsPageSpec.body(
  id: 'shelves',
  title: (_) => 'Shelves',
  wide: true,
  beside: (room) {
    _rooms.add(room);
    return room >= 760;
  },
  hasPage: (part) => part.length == 1,
  pageTitle: (_, _, part) => 'Shelf $part',
  head: (context, ref) {
    _heads++;
    final place = SettingsBodyPlace.of(context);
    if (place.page != null && !place.isBeside) {
      return const SettingsPageHead(line: 'One shelf');
    }
    return SettingsPageHead(
      line: '${ref.watch(_count)} shelves',
      beside: NfIconButton(
        key: const ValueKey('switch'),
        icon: NfIcons.check,
        tooltip: 'On',
        stopId: 'settings-shelves.on',
        onPressed: () {},
      ),
      end: [
        NfPageHeaderPart.iconButton(
          NfIconButton(
            icon: NfIcons.add,
            tooltip: 'Add',
            stopId: 'settings-shelves.add',
            onPressed: () =>
                (SettingsBodyPlace.of(context).link!.page as _ShelvesState?)
                    ?.add(),
          ),
        ),
      ],
    );
  },
  body: (_) => const _Shelves(),
);

class _Shelves extends StatefulWidget {
  const _Shelves();

  @override
  State<_Shelves> createState() => _ShelvesState();
}

class _ShelvesState extends State<_Shelves> {
  final ScrollController _scroll = ScrollController();
  SettingsBodyLink? _link;
  int added = 0;

  void add() => added++;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _link = SettingsBodyPlace.of(context).link?..attach(this);
  }

  @override
  void dispose() {
    _link?.detach(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _bodies++;
    final SettingsBodyPlace(:page, :isBeside, :open, :close) =
        SettingsBodyPlace.of(context);
    final list = ListView(
      key: const PageStorageKey('shelves'),
      controller: _scroll,
      children: [
        for (final id in 'abcdefghijklmnopqrstuvwxyz'.split(''))
          NfRow(
            title: 'shelf $id',
            stopId: 'settings-shelves.$id.open',
            onTap: () => open(id),
          ),
      ],
    );
    final books = ListView(
      key: const PageStorageKey('books'),
      children: [
        if (page == 'd')
          NfButton(
            label: 'Take it away',
            stopId: 'settings-shelves-d.close',
            onPressed: close,
          ),
        // Nothing is on `c`.
        for (var index = 0; page != 'c' && index < 40; index++)
          NfRow(
            title: 'book $index of $page',
            stopId: 'settings-shelves-$page.$index',
            onTap: () {},
          ),
      ],
    );
    if (!isBeside) return page == null ? list : books;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: ShellInsets.of(context).start + 48,
        end: ShellInsets.of(context).end + 48,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 272,
            child: FocusGroup(
              id: 'settings-shelves-list',
              kind: FocusGroupKind.list,
              order: 0,
              child: list,
            ),
          ),
          Expanded(
            child: SettingsBodyPart(
              child: FocusGroup(
                id: page == null
                    ? 'settings-shelves-all'
                    : 'settings-shelves-$page',
                kind: FocusGroupKind.list,
                order: 1,
                child: books,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Puts itself into [link], as the page does.
class _Attached extends StatefulWidget {
  const _Attached({super.key, required this.link});

  final SettingsBodyLink link;

  @override
  State<_Attached> createState() => _AttachedState();
}

class _AttachedState extends State<_Attached> {
  @override
  void initState() {
    super.initState();
    widget.link.attach(this);
  }

  @override
  void dispose() {
    widget.link.detach(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

final _tree = SettingsTree([
  [
    fakeSection('general', fakeRows('general', 3)),
    SettingsSection(
      id: 'shelves',
      title: (_) => 'Shelves',
      line: (_, _) => 'about shelves',
      icon: NfIcons.settings,
      page: _shelves,
    ),
  ],
]);

void _width(WidgetTester tester, double width) => tester.view.physicalSize =
    Size(width * tester.view.devicePixelRatio, tester.view.physicalSize.height);

Future<PanesHostState> _pump(
  WidgetTester tester, {
  String place = 'shelves',
  FormFactorPreset preset = FormFactorPreset.desktop,
  double? width,
}) async {
  final host = await pumpPanes(
    tester,
    tree: _tree,
    place: place,
    preset: preset,
  );
  if (width != null) {
    _width(tester, width);
    await tester.pumpAndSettle();
  }
  return host;
}

final Finder _back = find.byMaterialTooltip('Back');

/// Where the books of [shelf] are scrolled to.
double _at(WidgetTester tester, String shelf) => tester
    .state<ScrollableState>(
      find
          .ancestor(
            of: find.textContaining('of $shelf').first,
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

void main() {
  setUp(() {
    _rooms.clear();
    _heads = _bodies = 0;
  });

  testWidgets("the header has the page's line, switch and buttons, and follows "
      'them alone', (tester) async {
    await _pump(tester);
    expect(find.text('3 shelves'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('switch'))).left,
      greaterThan(tester.getRect(find.text('Shelves').last).right),
    );
    // On the gutter of the window's end.
    expect(
      tester
          .getRect(
            find.ancestor(
              of: find.byIcon(NfIcons.add),
              matching: find.byKey(const ValueKey('nf.surface')),
            ),
          )
          .right,
      1392,
    );
    final (heads, bodies) = (_heads, _bodies);
    ProviderScope.containerOf(tester.element(find.text('3 shelves')))
        .read(_count.notifier)
        .more();
    await tester.pumpAndSettle();
    expect(find.text('4 shelves'), findsOneWidget);
    expect((_heads, _bodies), (heads + 1, bodies));
  });

  testWidgets('a button in the header reaches the page, whatever is open', (
    tester,
  ) async {
    await _pump(tester);
    final page = tester.state<_ShelvesState>(find.byType(_Shelves));
    await tester.tap(find.byMaterialTooltip('Add'));
    expect(page.added, 1);
    await tester.tap(find.text('shelf b'));
    await tester.pumpAndSettle();
    await tester.tap(find.byMaterialTooltip('Add'));
    expect(page.added, 2);

    // The shelf has taken the page's place, and its header has no such button.
    // Drawn wide again, the button finds the page that is there now.
    _width(tester, 1100);
    await tester.pumpAndSettle();
    expect(find.byMaterialTooltip('Add'), findsNothing);
    _width(tester, 1440);
    await tester.pumpAndSettle();
    await tester.tap(find.byMaterialTooltip('Add'));
    expect(tester.state<_ShelvesState>(find.byType(_Shelves)).added, 1);
  });

  testWidgets('a State that goes leaves the one that has come in its place', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox(key: ValueKey('host')));
    final link = SettingsBodyLink();
    await tester.pumpWidget(_Attached(key: const ValueKey(1), link: link));
    final first = link.page;
    expect(first, isNotNull);
    await tester.pumpWidget(_Attached(key: const ValueKey(2), link: link));
    expect(link.page, isNotNull);
    expect(link.page, isNot(same(first)));
    await tester.pumpWidget(const SizedBox());
    expect(link.page, isNull);
  });

  testWidgets(
    'a wide page has the room up to the end gutter, stands in two halves where '
    'it says so, and in the middle of more room than it uses',
    (tester) async {
      await _pump(tester);
      expect(_rooms.last, 1024);
      for (final (width, room, start) in [
        (1920.0, 1504.0, 368.0),
        (2316.0, 1900.0, 368.0),
        (3840.0, 1900.0, 1130.0),
        (5120.0, 1900.0, 1770.0),
      ]) {
        _width(tester, width);
        await tester.pumpAndSettle();
        expect(_rooms.last, room);
        final name = find.descendant(
          of: find.byType(NfPageHeader),
          matching: find.text('Shelves'),
        );
        expect(tester.getRect(name).left, start);
        expect(
          tester
              .getRect(
                find.ancestor(
                  of: find.byIcon(NfIcons.add),
                  matching: find.byKey(const ValueKey('nf.surface')),
                ),
              )
              .right,
          start + room,
        );
        expect(
          tester.getRect(find.text('book 0 of null')).left,
          greaterThan(start + 272),
        );
      }
      _width(tester, 1100);
      await tester.pumpAndSettle();
      expect(_rooms.last, 684);
      expect(find.text('book 0 of null'), findsNothing);
    },
  );

  testWidgets(
    'a tablet gives it all of its room too, and a TV is never asked',
    (tester) async {
      await _pump(
        tester,
        preset: FormFactorPreset.tabletLandscape,
        width: 1500,
      );
      // Without the list, the gap beside it and a gutter at either end.
      expect(_rooms.last, 1500 - 268 - 24 - 2 * 32);
      _rooms.clear();
      await _pump(tester, preset: FormFactorPreset.tv);
      expect(_rooms, isEmpty);
      expect(find.text('3 shelves'), findsNothing);
    },
  );

  testWidgets(
    'one that opens beside the list keeps the list as it was, and the '
    'header',
    (tester) async {
      final host = await _pump(tester);
      await tester.drag(find.text('shelf c'), const Offset(0, -300));
      await tester.pumpAndSettle();
      final page = tester.state<_ShelvesState>(find.byType(_Shelves));
      final at = page._scroll.offset;
      expect(at, greaterThan(0));
      for (final id in ['h', 'j']) {
        await tester.tap(find.text('shelf $id'));
        await tester.pumpAndSettle();
        expect(host.went.last, 'shelves/$id');
        expect(find.text('book 0 of $id'), findsOneWidget);
        expect(tester.state(find.byType(_Shelves)), same(page));
        expect(page._scroll.offset, at);
        expect(_back, findsNothing);
        expect(find.text('Shelves'), findsNWidgets(2));
        expect(find.text('3 shelves'), findsOneWidget);
      }
      // A finger's Back closes nothing: what is open is no page over another.
      expect(await pressBack(tester), isFalse);
    },
  );

  testWidgets('keys go from the list into what they open, back to the list, to '
      'the section, and up to the buttons', (tester) async {
    final host = await _pump(tester);
    await press(tester, 'RR');
    expectFocus('settings-shelves.a.open');
    await press(tester, 'DO');
    await tester.pumpAndSettle();
    expect(host.went, ['shelves/b']);
    expectFocus('settings-shelves-b.0');
    await press(tester, 'D');
    expectFocus('settings-shelves-b.1');
    await press(tester, 'L');
    expectFocus('settings-shelves.b.open');
    await press(tester, 'R');
    expect(focusedStopId(), startsWith('settings-shelves-b.'));
    await press(tester, 'LL');
    expectFocus('settings-list.shelves');
    await press(tester, 'R');
    await press(tester, 'UU');
    expectFocus('settings-shelves.on');

    // Back leads to the section, and leaves it open.
    await press(tester, 'D');
    expect(await pressBack(tester), isTrue);
    expectFocus('settings-list.shelves');
    expect(host.went, ['shelves/b']);
    expect(find.text('book 0 of b'), findsOneWidget);
  });

  testWidgets('Back goes on from the section after a key has opened one', (
    tester,
  ) async {
    await _pump(tester);
    await press(tester, 'RRDO');
    await tester.pumpAndSettle();
    expectFocus('settings-shelves-b.0');
    expect(await pressBack(tester), isTrue);
    expectFocus('settings-list.shelves');
    expect(await pressBack(tester), isFalse);
  });

  testWidgets('a click leaves the focus, which nobody sees, on what it opened '
      'the shelf with', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('shelf b'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(focusedStopId(), 'settings-shelves.b.open');
  });

  testWidgets(
    'from the sections the keys go to the list half, also while there '
    'is nothing in the open one',
    (tester) async {
      await _pump(tester, place: 'shelves/c');
      await press(tester, 'RR');
      expect(focusedStopId(), startsWith('settings-shelves.'));
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      expectFocus('settings-shelves-b.0');
      // Back to the half that was left last, whichever it was.
      expect(await pressBack(tester), isTrue);
      await press(tester, 'O');
      expectFocus('settings-shelves-b.0');
      await press(tester, 'LL');
      expectFocus('settings-list.shelves');
      await press(tester, 'O');
      expectFocus('settings-shelves.b.open');
    },
  );

  testWidgets('one that is taken away leaves the focus on its row', (
    tester,
  ) async {
    final host = await _pump(tester);
    await press(tester, 'RRDDDO');
    await tester.pumpAndSettle();
    expectFocus('settings-shelves-d.close');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(host.went, ['shelves/d', 'shelves']);
    expectFocus('settings-shelves.d.open');
    expect(find.text('book 0 of null'), findsOneWidget);
  });

  testWidgets('the keys go along the header, and from the list to what stands '
      'over it', (tester) async {
    await _pump(tester);
    await press(tester, 'RR');
    await press(tester, 'U');
    expectFocus('settings-shelves.on');
    await press(tester, 'R');
    expectFocus('settings-shelves.add');
    await press(tester, 'L');
    expectFocus('settings-shelves.on');
    await press(tester, 'D');
    expectFocus('settings-shelves.a.open');
  });

  testWidgets(
    'both halves stay where they are scrolled to while the window is drawn over '
    'the width, and one that is opened again starts at its top',
    (tester) async {
      await _pump(tester, place: 'shelves/b');
      final list = tester.state<_ShelvesState>(find.byType(_Shelves));
      await tester.drag(find.text('shelf c'), const Offset(0, -300));
      await tester.drag(find.text('book 3 of b'), const Offset(0, -600));
      await tester.pumpAndSettle();
      final (shelves, books) = (list._scroll.offset, _at(tester, 'b'));
      expect(shelves, greaterThan(0));
      expect(books, greaterThan(0));
      for (final width in [1100.0, 1440.0, 1100.0, 3440.0]) {
        _width(tester, width);
        await tester.pumpAndSettle();
        expect(_at(tester, 'b'), books, reason: '$width');
        if (width == 1100) continue;
        final page = tester.state<_ShelvesState>(find.byType(_Shelves));
        expect(page._scroll.offset, shelves, reason: '$width');
      }
      for (final id in ['h', 'g', 'h']) {
        await tester.tap(find.text('shelf $id'));
        await tester.pumpAndSettle();
        expect(_at(tester, id), 0);
        await tester.drag(find.text('book 3 of $id'), const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(_at(tester, id), greaterThan(0));
      }
    },
  );

  testWidgets('a screen reader hears which one has opened', (tester) async {
    final handle = tester.ensureSemantics();
    bool announced(String name) => find.semantics
        .byPredicate(
          (node) =>
              node.label == name &&
              node.getSemanticsData().flagsCollection.namesRoute,
        )
        .evaluate()
        .isNotEmpty;
    await _pump(tester);
    for (final id in ['b', 'e']) {
      await tester.tap(find.text('shelf $id'));
      await tester.pumpAndSettle();
      expect(announced('Shelf $id'), isTrue);
    }
    expect(announced('Shelf b'), isFalse);
    // In the page's place it is the page, and has its name.
    _width(tester, 1100);
    await tester.pumpAndSettle();
    expect(announced('Shelf e'), isTrue);
    expect(announced('Shelves'), isFalse);
    handle.dispose();
  });

  testWidgets(
    'in a narrower window it is a page of its own again, with a Back',
    (tester) async {
      final host = await _pump(tester, place: 'shelves/b');
      expect(_back, findsNothing);
      _width(tester, 1100);
      await tester.pumpAndSettle();
      expect(find.text('shelf b'), findsNothing);
      expect(find.text('book 0 of b'), findsOneWidget);
      expect(find.text('One shelf'), findsOneWidget);
      await tester.tap(_back);
      await tester.pumpAndSettle();
      expect(host.went, ['shelves']);
      expect(find.text('shelf b'), findsOneWidget);
    },
  );

  testWidgets('as a page over another it has the same header', (tester) async {
    for (final (place, title, line) in [
      ('shelves', 'Shelves', '3 shelves'),
      ('shelves/b', 'Shelf b', 'One shelf'),
    ]) {
      await pumpAppScreen(
        tester,
        SettingsPlacePage(
          key: ValueKey(place),
          tree: _tree,
          place: placeAt(place),
          onGo: (_) {},
        ),
      );
      expect(find.text(title), findsOneWidget);
      expect(find.text(line), findsOneWidget);
      expect(_back, findsOneWidget);
    }
    expect(_rooms, isEmpty);
  });
}
