/// What the tests of `SourceList` share: a page that holds one and changes it
/// as a panel does while links arrive, the links, and where each stands on the
/// screen.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Theme;
import 'package:nightfall/nightfall.dart' show NfColors, NfIcons;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/sources/source_rows_view.dart';

import '../../support/app_golden.dart';

export 'package:skystream/common/sources/source_card.dart';
export 'package:skystream/common/sources/source_list.dart';
export 'package:skystream/common/sources/source_row.dart';
export 'package:skystream/common/sources/source_rows_view.dart';

/// A link as an add-on gives it.
SourceRow link(
  int id, {
  String? title,
  String? detail,
  int? height = 1080,
  int? bytes,
  int? seeders,
  String? language,
  Set<SourceTag> tags = const {},
  String? system,
  SourceReach reach = SourceReach.notChecked,
  String? reason,
  bool opensApp = false,
  SourceDownload download = SourceDownload.hidden,
}) => SourceRow(
  id: id,
  title: title ?? 'Link $id',
  detail: detail ?? 'Release $id',
  height: height,
  bytes: bytes,
  seeders: seeders,
  language: language,
  tags: tags,
  system: system,
  reach: reach,
  reason: reason,
  opensApp: opensApp,
  download: download,
);

/// A link with everything a badge can say.
SourceRow fullLink({
  int id = 1,
  SourceReach reach = SourceReach.reachable,
  String? reason,
  SourceDownload download = SourceDownload.hidden,
}) => link(
  id,
  title: 'Lumentrio',
  detail: 'The.Saltmarsh.S01E01.2160p.WEB-DL.DV.HDR.x265-GROUP [RD+]',
  height: 2160,
  bytes: 8 * 1024 * 1024 * 1024,
  seeders: 210,
  language: 'Hindi',
  tags: const {SourceTag.hdr, SourceTag.torrent, SourceTag.cached},
  system: 'Stremio',
  opensApp: true,
  reach: reach,
  reason: reason,
  download: download,
);

/// The best link, the rest and those that are down, as the panel gives them
/// (4A-R6). A section with none is left out, as an empty one shows nothing.
List<SourceSection> panel(
  List<SourceRow> ready, {
  List<SourceRow> down = const [],
  bool open = false,
}) => [
  SourceSection(
    id: 'top',
    heading: 'Top pick',
    tone: SourceSectionTone.topPick,
    rows: ready.take(1).toList(),
  ),
  SourceSection(
    id: 'ready',
    heading: 'Ready to play (${ready.length - 1})',
    rows: ready.skip(1).toList(),
  ),
  SourceSection(
    id: 'unavailable',
    heading: '${down.length} unavailable',
    tone: SourceSectionTone.faded,
    rows: down,
    open: open,
  ),
];

/// [panel] of plain links, by their numbers.
List<SourceSection> links(
  Iterable<int> ready, {
  Iterable<int> down = const [],
  bool open = false,
}) => panel(
  [for (final id in ready) link(id)],
  down: [for (final id in down) link(id, reason: 'Blocked (403)')],
  open: open,
);

/// [rows] as the player's tab gives them: one section, with no heading.
List<SourceSection> tab(List<SourceRow> rows) => [
  SourceSection(id: 'all', rows: rows),
];

/// The facts of the quiet line under the name of the link [id], as it is drawn.
/// Empty where there is none.
List<String> factsOf(WidgetTester tester, int id) => [
  for (final text in _linesOf(tester, id))
    // What holds a fact in its own direction isn't part of it.
    ...text.textSpan!
        .toPlainText()
        .replaceAll(RegExp('[\u2066-\u2069]'), '')
        .split('\u00A0· '),
];

/// The colour of each of [factsOf].
Map<String, Color> factInksOf(WidgetTester tester, int id) => {
  for (final text in _linesOf(tester, id))
    for (final fact in (text.textSpan! as TextSpan).children!.cast<TextSpan>())
      if (fact.text != '\u00A0· ')
        fact.text!: (fact.style?.color ?? text.style!.color)!,
};

Iterable<Text> _linesOf(WidgetTester tester, int id) => tester
    .widgetList<Text>(
      find.descendant(of: _rowOf(id), matching: find.byType(Text)),
    )
    .where((text) => text.textSpan != null);

/// The link [id] in either look.
Finder _rowOf(int id) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    SourceCard(:final row) || SourceRowTile(:final row) => row.id == id,
    _ => false,
  },
);

/// The colour of the dot ahead of that line: the check found the link. Null where
/// there is none.
Color? dotOf(WidgetTester tester, int id) => tester
    .widgetList<DecoratedBox>(
      find.descendant(of: _rowOf(id), matching: find.byType(DecoratedBox)),
    )
    .map((box) => box.decoration)
    .whereType<BoxDecoration>()
    .where((box) => box.shape == BoxShape.circle)
    .firstOrNull
    ?.color;

/// Whether the row of the link [id] has the tick of the one that is on now.
bool isTicked(int id) => find
    .descendant(of: tileOf(id), matching: find.byIcon(NfIcons.check))
    .evaluate()
    .isNotEmpty;

/// A page with a stop over a [SourceList], both as wide as a panel is, whose
/// inputs a test changes with [ListPageState.show].
class ListPage extends StatefulWidget {
  const ListPage({
    super.key,
    this.look = SourceLook.cards,
    this.sections = const [],
    this.leading = const [],
    this.waiting = false,
    this.busy = false,
    this.entry,
    this.autofocus = true,
    this.downloads = true,
    this.saves = false,
    this.width,
    this.height,
    this.padding,
    this.controller,
  });

  final SourceLook look;
  final List<SourceSection> sections;
  final List<Widget> leading;
  final bool waiting;
  final bool busy;
  final int? entry;
  final bool autofocus;

  /// Whether the cards have buttons that save. Rows never have.
  final bool downloads;

  /// Whether a pick saves its link.
  final bool saves;

  /// Null for a panel's: on a TV 360, and 460 for the player's, on a desktop
  /// 440 and 480, else the screen's.
  final double? width;

  /// How high the list is; null for what the page leaves it.
  final double? height;
  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;

  @override
  State<ListPage> createState() => ListPageState();
}

class ListPageState extends State<ListPage> {
  late List<SourceSection> sections = widget.sections;
  late List<Widget> leading = widget.leading;
  late bool waiting = widget.waiting;
  late bool busy = widget.busy;
  late int? entry = widget.entry;
  late double? height = widget.height;

  /// The links that were picked and asked to be saved, and the sections that
  /// were pressed.
  final List<int> picks = [];
  final List<int> saved = [];
  final List<String> toggled = [];

  /// The rows the list said the person holds, each as it was told.
  final List<int?> held = [];

  void show(VoidCallback change) => setState(change);

  void _toggle(SourceSection section) => setState(() {
    toggled.add(section.id);
    sections = [
      for (final at in sections)
        if (at.id == section.id)
          SourceSection(
            id: at.id,
            heading: at.heading,
            tone: at.tone,
            rows: at.rows,
            open: !at.open!,
          )
        else
          at,
    ];
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const TestStop('header', size: Size(100, 30)),
      Expanded(
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(
            width: widget.width,
            height: height,
            child: SourceList(
              id: 'links',
              look: widget.look,
              sections: sections,
              leading: leading,
              waiting: waiting,
              busy: busy,
              entry: entry,
              autofocus: widget.autofocus,
              padding: widget.padding,
              controller: widget.controller,
              onPick: (row) => picks.add(row.id),
              onDownload: widget.downloads && widget.look == SourceLook.cards
                  ? (row) => saved.add(row.id)
                  : null,
              picksSave: widget.saves,
              // Setting state in it is allowed, whenever it is told.
              onHeld: widget.look == SourceLook.cards
                  ? (row) => setState(() => held.add(row))
                  : null,
              onToggleSection: widget.look == SourceLook.cards ? _toggle : null,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Pumps [page] on [preset] and lets the focus it asks for land.
///
/// [scale] is the system's text size, and [fallback] the font that draws what
/// the app's own can't.
Future<ListPageState> pumpPage(
  WidgetTester tester,
  ListPage page, {
  FormFactorPreset preset = FormFactorPreset.tv,
  Locale? locale,
  bool reduceMotion = false,
  double scale = 1,
  String? fallback,
}) async {
  if (scale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final cards = page.look == SourceLook.cards;
  final width =
      page.width ??
      switch (preset) {
        FormFactorPreset.tv => cards ? 360.0 : 460.0,
        FormFactorPreset.desktop => cards ? 440.0 : 480.0,
        _ => null,
      };
  final key = GlobalKey<ListPageState>();
  final screen = ListPage(
    key: key,
    look: page.look,
    sections: page.sections,
    leading: page.leading,
    waiting: page.waiting,
    busy: page.busy,
    entry: page.entry,
    autofocus: page.autofocus,
    downloads: page.downloads,
    saves: page.saves,
    width: width,
    height: page.height,
    padding: page.padding,
    controller: page.controller,
  );
  await pumpAppScreen(
    tester,
    fallback == null ? screen : _Fallback(fallback, child: screen),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
  );
  await tester.pump();
  return key.currentState!;
}

/// The card of the link [id], built or not found.
Finder cardOf(int id) => find.byWidgetPredicate(
  (widget) => widget is SourceCard && widget.row.id == id,
);

/// The same in the look of the player's tab: the row of the link [id].
Finder tileOf(int id) => find.byWidgetPredicate(
  (widget) => widget is SourceRowTile && widget.row.id == id,
);

/// Where the card of the link [id] starts on the screen, from the list's top.
double topOf(WidgetTester tester, int id) =>
    tester.getTopLeft(cardOf(id)).dy - viewOf(tester).top;

/// Where the card of the link [id] ends on the screen, from the list's top.
double bottomOf(WidgetTester tester, int id) =>
    tester.getBottomLeft(cardOf(id)).dy - viewOf(tester).top;

/// The list's view on the screen.
Rect viewOf(WidgetTester tester) => tester.getRect(find.byType(SourceList));

/// The list's scroll.
ScrollPosition scrollOf(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(SourceList),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

/// Changes [page] and draws the one frame that shows it.
Future<void> change(
  WidgetTester tester,
  ListPageState page,
  VoidCallback change,
) async {
  page.show(change);
  await tester.pump();
}

/// Fails unless, in the frame just drawn, the card of the link [id] has the
/// focus and is the only one drawn with a TV's.
void expectLit(WidgetTester tester, int id) {
  expectFocus('links.$id');
  expect(
    [
      for (final element in find.byType(SourceCard).evaluate())
        if (_isWhite(element)) (element.widget as SourceCard).row.id,
    ],
    [id],
    reason: 'the card that is lit',
  );
}

bool _isWhite(Element card) {
  final surface = find
      .descendant(
        of: find.byElementPredicate((element) => identical(element, card)),
        matching: find.byType(DecoratedBox),
      )
      .evaluate()
      .first
      .widget;
  final decoration = (surface as DecoratedBox).decoration as ShapeDecoration;
  return decoration.color == const NfColors().text1;
}

/// The numbers of the cards that are built, from top to bottom.
List<int> builtCards(WidgetTester tester) => [
  for (final element in find.byType(SourceCard).evaluate())
    (element.widget as SourceCard).row.id,
];

/// Has the texts in [child] fall back on [font]. A control's take their style
/// from the theme, and the others from round it.
class _Fallback extends StatelessWidget {
  const _Fallback(this.font, {required this.child});

  final String font;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamilyFallback: [font]),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamilyFallback: [font]),
        child: child,
      ),
    );
  }
}
