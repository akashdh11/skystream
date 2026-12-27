import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        NfContext,
        NfIcons,
        NfInfoNote,
        NfRowCaption;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart';
import 'package:skystream/features/settings/presentation/settings_note.dart';
import 'package:skystream/features/settings/presentation/settings_row_view.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the pages of [tree] on the way to [place] are called, the section's
/// first and the page's own last.
List<String> settingsNamesTo(
  SettingsTree tree,
  SettingsPlace place,
  AppLocalizations l10n,
  SettingsScope scope,
) => [
  if (place.parent case final parent?)
    ...settingsNamesTo(tree, parent, l10n, scope),
  ?tree.nameOf(place, l10n, scope),
];

/// Goes to [page], one that the page at [place] leads to, by its part of the
/// place.
void openSettingsPage(
  SettingsPlace place,
  String page,
  ValueChanged<SettingsPlace> onGo,
) {
  final to = SettingsPlace.tryParse('$place/$page');
  if (to != null) onGo(to);
}

/// What is on the page at [place], without its frame: its rows, in one lazy
/// list (plan 6A, R8), or what a page that draws itself draws. All of it is in
/// one focus group, named after the place (R5).
///
/// It follows what the rows' conditions watch, so a row that comes or goes
/// makes this list again and nothing above it. What a row shows, the row
/// follows itself ([SettingsRowView]).
///
/// ## On a TV
///
/// A page has no header there, and its name is its first caption (§4): the
/// section's name over a first group that has none of its own, and on a page
/// that was opened from another the way to it, "App Data & Developer ›
/// Developer options". Over a first group with a caption of its own the way is
/// a line by itself. A page that draws itself has the name over it.
///
/// A page that is alone on the screen ([isAlone]) says its name in each case, and
/// it is the first heading there: elsewhere the list beside the page is.
///
/// ## What is pinned
///
/// A page's `pinned` widget stays over the list while that scrolls, so that one
/// sees a row and what it does at once (plan 6B, Ruling 6B-R7). In a window
/// lower than [_pinsFrom] it would leave no room for the rows, and is the first
/// thing in the list instead.
///
/// ## The row it stands on
///
/// When the [note] asks for one of its rows, as the search over Settings does,
/// the list moves so that the row stands at its top, with what stands over it.
/// While the focus shows, the row gets it. All of the list is built for that one
/// frame, since the row may lie far below. A page that draws itself is told of the
/// row ([SettingsBodyRow]), and goes there by itself.
///
/// ## Where it is scrolled to
///
/// It has a page storage of its own, which the [note] keeps and not the route it
/// lies on: a turn of the device takes it from one pane to two, or back, and so
/// to another route ([SettingsNote.scrollOf]).
class SettingsPageView extends ConsumerStatefulWidget {
  /// The rows, or the body, of the page that [tree] has at [place].
  const SettingsPageView({
    super.key,
    required this.tree,
    required this.place,
    required this.onGo,
    this.note,
    this.isAlone = false,
  });

  /// All of Settings.
  final SettingsTree tree;

  /// Where the page is.
  final SettingsPlace place;

  /// Opens another place.
  final ValueChanged<SettingsPlace> onGo;

  /// What may ask for one of its rows, and keeps where it is scrolled to. Null
  /// for neither.
  final SettingsNote? note;

  /// Whether the page stands without Settings' list. Only a TV asks: elsewhere
  /// the page's header is over it.
  final bool isAlone;

  /// The least height of the window in which something can stay pinned.
  static const double _pinsFrom = 480;

  @override
  ConsumerState<SettingsPageView> createState() => _SettingsPageViewState();
}

class _SettingsPageViewState extends ConsumerState<SettingsPageView> {
  /// The row that the list is about to stand on, or null.
  String? _asked;

  /// What the page keeps of itself. A page at another place is another widget:
  /// both layouts name theirs by its place.
  late final PageStorageBucket _storage;

  SettingsTree get _tree => widget.tree;
  SettingsPlace get _place => widget.place;

  @override
  void initState() {
    super.initState();
    _storage = widget.note?.scrollOf(_place) ?? PageStorageBucket();
    widget.note?.addListener(_read);
    _ask(widget.note?.takeRow(_place));
  }

  @override
  void didUpdateWidget(SettingsPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.note != oldWidget.note) {
      oldWidget.note?.removeListener(_read);
      widget.note?.addListener(_read);
    }
  }

  @override
  void dispose() {
    widget.note?.removeListener(_read);
    super.dispose();
  }

  void _read() {
    final row = widget.note?.takeRow(_place);
    if (row != null) setState(() => _ask(row));
  }

  void _ask(String? row) {
    if (row == null) return;
    _asked = row;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_asked case final asked? when _tree.find(_place)?.body == null) {
        SettingsList.show(context, asked);
        if (FocusManager.instance.highlightMode ==
            FocusHighlightMode.traditional) {
          final group = settingsGroupOf(_place);
          FocusEngine.of(context).focusStop(
            FocusMemory.routeKeyOf(context),
            settingsStopOf(group, asked),
          );
        }
      }
      setState(() => _asked = null);
    });
  }

  @override
  Widget build(BuildContext context) =>
      PageStorage(bucket: _storage, child: _page(context));

  Widget _page(BuildContext context) {
    final page = _tree.find(_place);
    if (page == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final top = tv ? settingsTopOf(context) : tokens.spacing.s16;
    final group = settingsGroupOf(_place);
    if (page.body case final body?) {
      final drawn = SettingsBodyRow(
        row: _asked,
        child: Builder(builder: body),
      );
      return _BodyGroup(
        id: group,
        child: tv ? _under(context, _nameOf(l10n), top, drawn) : drawn,
      );
    }
    final scope = settingsScopeOf(context, ref.watch);
    final shown = page.shown(scope);
    final opened = _place.parent != null;
    final titled = shown.firstOrNull?.title != null;
    final pinned = page.pinned == null ? null : Builder(builder: page.pinned!);
    final pins =
        pinned != null &&
        FormFactor.of(context).windowSize.height >= SettingsPageView._pinsFrom;
    Widget inList(Widget child) => Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        tokens.spacing.gutter,
        0,
        tokens.spacing.gutter,
        tokens.sizes.groupsApart,
      ),
      child: child,
    );
    final notice = page.notice?.call(l10n, scope);
    final head = [
      if (pinned != null && !pins) inList(pinned),
      if (tv && (opened || widget.isAlone) && titled) inList(_nameOf(l10n)),
      if (notice != null) inList(NfInfoNote(notice, icon: NfIcons.alert)),
    ];
    final list = SettingsList(
      id: group,
      top: pins ? tokens.spacing.s16 : top,
      whole: _asked != null,
      head: head.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: head,
            ),
      groups: [
        for (final (index, SettingsGroup(:title, :aside, :note, :rows))
            in shown.indexed)
          SettingsListGroup(
            note: note?.call(l10n),
            caption: title != null
                ? NfRowCaption(title(l10n), aside: aside?.call(l10n, scope))
                : tv && index == 0
                ? _nameOf(l10n)
                : null,
            rows: [
              for (final row in rows)
                SettingsListRow(
                  id: row.id,
                  build: (at, order) => SettingsRowView(
                    row: row,
                    group: group,
                    place: at,
                    order: order,
                    onOpen: _open,
                  ),
                ),
            ],
          ),
      ],
    );
    // Under the same parents in a low window too: the rows stay who they are when
    // the window turns, and a list of options gives its row the focus back.
    return pinned == null
        ? list
        : _under(context, pins ? pinned : null, top, list);
  }

  /// Opens [page], which a row of this one leads to.
  void _open(SettingsPageSpec page) =>
      openSettingsPage(_place, page.id, widget.onGo);

  /// The page's name as a caption, after the names of the pages it was opened
  /// from.
  Widget _nameOf(AppLocalizations l10n) {
    final names = settingsNamesTo(
      _tree,
      _place,
      l10n,
      settingsScopeOf(context, ref.watch),
    );
    final said = names.join(' › ');
    final caption = NfRowCaption(names.removeLast(), parents: names);
    if (!widget.isAlone) return caption;
    return Semantics(
      container: true,
      header: true,
      headingLevel: 1,
      label: said,
      child: ExcludeSemantics(child: caption),
    );
  }

  /// [body] under [head], if there is one, which starts [top] from the top of
  /// the page, clear of the bars at its sides.
  static Widget _under(
    BuildContext context,
    Widget? head,
    double top,
    Widget body,
  ) {
    final sides = ShellInsets.sidesOf(context);
    final gutter = context.nf.spacing.gutter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (head != null)
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              sides.start + gutter,
              top,
              sides.end + gutter,
              0,
            ),
            child: head,
          ),
        Expanded(child: body),
      ],
    );
  }
}

/// The focus group of a page that draws itself. It follows where the page stands,
/// and what is on the page doesn't.
class _BodyGroup extends StatelessWidget {
  const _BodyGroup({required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: id,
    // Two parts beside each other: ← and → go from one to the other, Up from
    // both to the header, and ← from the first to the list of the sections.
    kind: SettingsBodyPlace.of(context).isBeside
        ? FocusGroupKind.band
        : FocusGroupKind.list,
    child: child,
  );
}
