import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NavChrome,
        NfContext,
        NfInfoNote,
        NfRowPlace,
        RevealInsets,
        RevealPolicy,
        ScrollReveal,
        kNoListCount,
        tvPx;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;

/// The focus group of Settings' first page, the list of the sections. Their
/// stops are `settings-list.<section>`.
const String settingsListGroup = 'settings-list';

/// The focus group of the page at [place]: `settings-app-developer` for
/// `app/developer` (plan 6A, R5).
///
/// The page's rows are the stops `<group>.<the last part of the row's id>`, and
/// its Back is `<group>.back`. The TV's rail finds its way back to a stop by its
/// group, which is the text before the last dot.
String settingsGroupOf(SettingsPlace place) =>
    'settings-${place.toString().replaceAll('/', '-')}';

/// How far from the window's top the first line of Settings starts over
/// [context], in one pane and in two: under the pill, 24 dp on a tablet and 32 on
/// a desktop, as the boards draw it, and 16 on a phone on its side, as Library's
/// does; and over the bottom pill in the bar that every page has at its top. On a
/// TV, at 68, the page's name and the first section start on one line, under the
/// "Settings" that stands over the list.
double settingsTopOf(BuildContext context) {
  final tokens = context.nf;
  final spacing = tokens.spacing;
  final chrome = FormFactor.of(context).navChrome;
  final clear = math.max(
    ShellInsets.of(context).top,
    MediaQuery.viewPaddingOf(context).top,
  );
  if (chrome == NavChrome.bottomPill) {
    // The title's box is as high as a Back's disc.
    return clear + tokens.sizes.barMiddle(chrome) - tokens.sizes.buttonM / 2;
  }
  return switch (tokens.device) {
    DeviceClass.phone => clear + spacing.s16,
    DeviceClass.tablet => clear + spacing.s24,
    DeviceClass.desktop => clear + spacing.s32,
    DeviceClass.tv => tvPx(136),
  };
}

/// How much of the window's lower end is covered over [context], or may be: by the
/// pill, by the system's bar, or on a TV by its frame. Many TVs cut off 27 dp of
/// the 540, and none says so.
double settingsCoveredBelow(BuildContext context) {
  final tokens = context.nf;
  // The view's padding, not the media's (1E Ruling 31).
  final covered = math.max(
    ShellInsets.of(context).bottom,
    MediaQuery.viewPaddingOf(context).bottom,
  );
  return tokens.device == DeviceClass.tv
      ? math.max(covered, tokens.spacing.s32)
      : covered;
}

/// The stop of the row [rowId] on the page whose group is [group].
String settingsStopOf(String group, String rowId) =>
    '$group.${rowId.substring(rowId.lastIndexOf('.') + 1)}';

/// A row of a [SettingsList].
@immutable
final class SettingsListRow {
  /// The row [id], which [build] draws.
  const SettingsListRow({required this.id, required this.build});

  /// Its name in the list. It keeps its state and the focus by it, whatever
  /// comes and goes round it.
  final String id;

  /// The row, at its place in its group and in the order of the whole list.
  final Widget Function(NfRowPlace place, int order) build;
}

/// The rows of a [SettingsList] that make one card.
@immutable
final class SettingsListGroup {
  /// The [rows] under [caption] and [note], or under none.
  const SettingsListGroup({this.caption, this.note, required this.rows});

  /// What stands over them, an `NfRowCaption`.
  final Widget? caption;

  /// What is said about all of them, between the caption and them.
  final String? note;

  /// The rows, top to bottom.
  final List<SettingsListRow> rows;
}

/// What the first page of Settings and its pages of rows are made of: one lazy
/// list in one focus group (plan 6A, R5 and R8).
///
/// A row draws its own part of its group's card, so a change builds one row,
/// and a long page builds what is on the screen.
///
/// ## An item is a row, with what stands over it
///
/// A group's caption and its note are built into the item of its first row, and
/// [head] into the list's first. The focus engine brings a whole item into view with its
/// row, so on a TV, where nothing but a row takes the focus, going up to a
/// group's first row shows its caption again, and going up to the first row of
/// all shows the page's name, at its own height: the room over it, [top], is in
/// that item too. As items of their own they would stay out of sight.
///
/// ## Its place
///
/// The list keeps its offset under [id], in the storage of its page: while
/// another tab shows, and while a page lies over it. The system's restoration
/// keeps it too, for an app that was closed in the background.
///
/// ## Its edges
///
/// The list is as wide as the page. Its items keep clear of the shell's chrome
/// and of the system's bars at the sides, and its last one at the bottom, so it
/// scrolls under them. [top] is where the first one starts, which the page
/// knows.
///
/// ## Rows that come and go
///
/// A row can bring another one back above itself, or send one away: "Reset
/// subtitle appearance" brings the opacity of the box. The focused row moves
/// then, and nothing but a key would bring it into view again, so the list does
/// it itself while focus shows.
class SettingsList extends StatefulWidget {
  /// The list of [groups], in the focus group [id].
  const SettingsList({
    super.key,
    required this.id,
    required this.top,
    this.head,
    required this.groups,
    this.whole = false,
  });

  /// The name of its focus group, and of its scroll.
  final String id;

  /// How far the first item starts from the top of the view.
  final double top;

  /// What stands over the first group, from side to side, with the room under
  /// it; null for nothing.
  final Widget? head;

  /// Its groups, top to bottom, none of them empty.
  final List<SettingsListGroup> groups;

  /// Whether it has all of its rows built, those out of sight too: for the
  /// moment in which [show] looks for one.
  final bool whole;

  /// Moves the list that lies under [context], so that the row [id] stands where
  /// its first one does at rest, with what stands over it, or as near to it as
  /// the list's end lets it. It does nothing while that row isn't built ([whole]).
  static void show(BuildContext context, String id) {
    Element? found;
    void look(Element element) {
      if (found != null) return;
      if (element.widget case _Item(:final key)
          when key == ValueKey<String>(id)) {
        found = element;
      } else if (element.widget is! _Item) {
        element.visitChildElements(look);
      }
    }

    context.visitChildElements(look);
    final item = found?.findRenderObject();
    if (item == null) return;
    final position = Scrollable.of(found!).position;
    final start = RenderAbstractViewport.of(item).getOffsetToReveal(item, 0);
    position.jumpTo(
      (start.offset - settingsTopOf(context)).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  /// Its rows, top to bottom.
  List<String> get _rows => [
    for (final group in groups)
      for (final row in group.rows) row.id,
  ];

  @override
  State<SettingsList> createState() => _SettingsListState();
}

class _SettingsListState extends State<SettingsList> {
  @override
  void didUpdateWidget(SettingsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id ||
        listEquals(widget._rows, oldWidget._rows)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _keepFocusInView());
  }

  /// Brings the row that has the focus into view, when the change has pushed it
  /// out, as a key that came to it would. A finger's page stays where it is.
  void _keepFocusInView() {
    final focus = FocusManager.instance;
    final focused = focus.primaryFocus?.context;
    if (!mounted ||
        focused == null ||
        !focused.mounted ||
        focus.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    Element? item;
    var mine = false;
    focused.visitAncestorElements((element) {
      if (element.widget is _Item) item ??= element;
      mine = identical(element, context);
      return !mine;
    });
    if (!mine || item == null) return;
    ScrollReveal.reveal(
      item!,
      const RevealPolicy.centreIfClipped(),
      animate: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final SettingsList(:id, :top, :head, :groups, :whole) = widget;
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final isTv = tokens.device == DeviceClass.tv;
    final covered = settingsCoveredBelow(context);
    final sides = ShellInsets.sidesOf(context);
    final items = <Widget>[];
    for (final (index, SettingsListGroup(:caption, :note, :rows))
        in groups.indexed) {
      for (final (at, row) in rows.indexed) {
        final order = items.length;
        items.add(
          _Item(
            key: ValueKey<String>(row.id),
            above: switch ((index, at)) {
              (0, 0) => top,
              (_, 0) => sizes.groupsApart,
              _ => sizes.rowsApart,
            },
            head: order == 0 ? head : null,
            caption: at == 0 ? caption : null,
            note: at == 0 ? note : null,
            // Kept by its id, as its caption comes and goes beside it.
            row: KeyedSubtree(
              key: ValueKey<String>(row.id),
              child: row.build(_placeOf(at, rows.length), order),
            ),
          ),
        );
      }
    }
    final list = ListView(
      key: PageStorageKey<String>(id),
      restorationId: id,
      semanticChildCount: kNoListCount,
      scrollCacheExtent: whole ? const ScrollCacheExtent.pixels(10000) : null,
      padding: EdgeInsetsDirectional.only(
        start: sides.start,
        end: sides.end,
        bottom: isTv ? covered : covered + tokens.spacing.s24,
      ),
      children: items,
    );
    return FocusGroup(
      id: id,
      kind: FocusGroupKind.list,
      child: isTv ? RevealInsets(bottom: covered, child: list) : list,
    );
  }

  /// The place of the row at [index] in a group of [count].
  static NfRowPlace _placeOf(int index, int count) => switch (index) {
    0 => count == 1 ? NfRowPlace.only : NfRowPlace.first,
    _ => index == count - 1 ? NfRowPlace.last : NfRowPlace.middle,
  };
}

/// A row with what stands over it.
class _Item extends StatelessWidget {
  const _Item({
    super.key,
    required this.above,
    required this.head,
    required this.caption,
    required this.note,
    required this.row,
  });

  /// The gap between it and the item before it, or the view's top.
  final double above;

  final Widget? head;
  final Widget? caption;
  final String? note;
  final Widget row;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(top: above),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?head,
        Padding(
          key: const ValueKey<String>('row'),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.nf.spacing.gutter,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?caption,
              if (note case final note?)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: context.nf.spacing.s8,
                  ),
                  child: NfInfoNote(note),
                ),
              row,
            ],
          ),
        ),
      ],
    ),
  );
}
