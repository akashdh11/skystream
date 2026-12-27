import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        FormFactor,
        NavChrome,
        NfContext,
        NfPageHeader,
        NfRow,
        NfRowCaption,
        NfRowEnd,
        NfRowPlace;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart';
import 'package:skystream/features/settings/presentation/settings_note.dart';
import 'package:skystream/features/settings/presentation/settings_page_header.dart';
import 'package:skystream/features/settings/presentation/settings_panes.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/features/settings/presentation/settings_search_field.dart';
import 'package:skystream/features/settings/presentation/settings_section_list.dart'
    show settingsGroupName;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Settings' first page, the tab's own (plan 6A).
///
/// In a window with room for [twoPanes] it is all of Settings: the sections, and
/// the page of one beside them ([SettingsPanes]).
///
/// Else it is the list alone: its title, and under it the sections in their
/// groups, each a row with a line on what is inside. It lists the sections that
/// have something to show on this device now, and follows what that depends on. A
/// section opens its page, over the list. The list keeps clear of the shell's
/// chrome and of the system's bars, and scrolls under them. A TV has two panes
/// always.
///
/// Over the list stands the search ([showSettingsSearch]), but on a TV. What is
/// picked there opens its page, and the [note] says which row it was, for the
/// page to stand on it (`SettingsPageView`).
class SettingsScreen extends StatefulWidget {
  /// The sections of [tree], and beside them the page at [open] when there are
  /// [twoPanes].
  const SettingsScreen({
    super.key,
    required this.tree,
    this.open,
    this.twoPanes = false,
    required this.onGo,
    this.note,
    this.onBack,
  }) : assert(!twoPanes || note != null, 'the panes read the note');

  /// All of Settings.
  final SettingsTree tree;

  /// The place whose page is open, beside the list or over it, or null when the
  /// location names none.
  final SettingsPlace? open;

  /// Whether the list and a page stand side by side.
  final bool twoPanes;

  /// Opens a place.
  final ValueChanged<SettingsPlace> onGo;

  /// What the app leaves when it opens Settings from elsewhere: the panes enter
  /// the page it is for, and the list alone shows the section it is for. With
  /// one pane a page is entered as it opens.
  final SettingsNote? note;

  /// Goes back from the list, where it lies over another page of the app. Null in
  /// the tab, which has nothing to go back to.
  final VoidCallback? onBack;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    widget.note?.openAt(widget.open, twoPanes: widget.twoPanes);
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.note?.openAt(widget.open, twoPanes: widget.twoPanes);
  }

  /// It is this page's and not the list's: the window may be turned while the
  /// search is open, and another list stands here then.
  Future<void> _search() async {
    final found = await showSettingsSearch(context, widget.tree);
    if (found == null || !mounted) return;
    widget.note?.leave(found.place, row: found.row);
    widget.onGo(found.place);
  }

  @override
  Widget build(BuildContext context) {
    final SettingsScreen(:tree, :open, :twoPanes, :onGo, :note, :onBack) =
        widget;
    final search = note == null || context.nf.device == DeviceClass.tv
        ? null
        : () => unawaited(_search());
    final page = note != null && twoPanes
        ? SettingsPanes(
            tree: tree,
            place: open,
            onGo: onGo,
            note: note,
            onSearch: search,
          )
        : _ListPage(
            tree: tree,
            onGo: onGo,
            note: note,
            onSearch: search,
            onBack: onBack,
          );
    return search == null
        ? page
        : SettingsSearchKey(onPressed: search, child: page);
  }
}

/// The list as a page of its own, which a section's page opens over.
class _ListPage extends StatefulWidget {
  const _ListPage({
    required this.tree,
    required this.onGo,
    required this.note,
    required this.onSearch,
    required this.onBack,
  });

  final SettingsTree tree;
  final ValueChanged<SettingsPlace> onGo;
  final SettingsNote? note;

  /// Opens the search, or null for none.
  final VoidCallback? onSearch;

  /// Goes back, or null for a list without a Back.
  final VoidCallback? onBack;

  @override
  State<_ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<_ListPage> {
  /// The list. It is the same widget as long as the tree is: the router makes
  /// this page again as another opens over it and as that one closes, and none
  /// of that reaches the rows.
  late Widget _sections = _made();

  /// The section that the list is about to show, or null.
  String? _asked;

  Widget _made() => _Sections(
    tree: widget.tree,
    onGo: (place) => widget.onGo(place),
    onSearch: widget.onSearch == null ? null : () => widget.onSearch?.call(),
    hasTitle: widget.onBack == null,
    whole: _asked != null,
  );

  @override
  void initState() {
    super.initState();
    SettingsPanes.forgetRest(context);
    widget.note?.addListener(_read);
    _ask(widget.note?.takeSection());
  }

  @override
  void didUpdateWidget(_ListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.note != oldWidget.note) {
      oldWidget.note?.removeListener(_read);
      widget.note?.addListener(_read);
    }
    if (widget.tree != oldWidget.tree ||
        (widget.onSearch == null) != (oldWidget.onSearch == null) ||
        (widget.onBack == null) != (oldWidget.onBack == null)) {
      _sections = _made();
    }
  }

  @override
  void dispose() {
    widget.note?.removeListener(_read);
    super.dispose();
  }

  void _read() {
    final section = widget.note?.takeSection();
    if (section == null) return;
    setState(() => _ask(section));
  }

  /// Has the whole list built for the next frame, and [section] shown at its
  /// end: the list may still lie under a page that is about to go.
  void _ask(String? section) {
    if (section == null) return;
    _asked = section;
    _sections = _made();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_asked case final asked?) {
        SettingsList.show(context, asked);
        // With keys the next one goes on from there. Without a focus it would
        // go to the first section, and take the list back to its top.
        if (FocusManager.instance.highlightMode ==
            FocusHighlightMode.traditional) {
          FocusEngine.of(context).focusStop(
            FocusMemory.routeKeyOf(context),
            '$settingsListGroup.$asked',
          );
        }
      }
      setState(() {
        _asked = null;
        _sections = _made();
      });
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
    scopesRoute: true,
    namesRoute: true,
    explicitChildNodes: true,
    label: AppLocalizations.of(context)!.settings,
    child: switch (widget.onBack) {
      final onBack? => _underBack(context, onBack),
      null => _sections,
    },
  );

  /// The list under its Back, which stays as the list is scrolled, as on a page
  /// of Settings.
  Widget _underBack(BuildContext context, VoidCallback onBack) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingsPageHeader(
        isBar: true,
        title: AppLocalizations.of(context)!.settings,
        onBack: onBack,
        backStopId: '$settingsListGroup.back',
      ),
      Expanded(child: _sections),
    ],
  );
}

/// The list. It follows what the sections' rows are shown by, and builds again
/// when a section comes or goes.
class _Sections extends ConsumerWidget {
  const _Sections({
    required this.tree,
    required this.onGo,
    required this.onSearch,
    required this.hasTitle,
    required this.whole,
  });

  final SettingsTree tree;
  final ValueChanged<SettingsPlace> onGo;

  /// Opens the search, or null for none.
  final VoidCallback? onSearch;

  /// Whether the title is at the list's head, and not over the list.
  final bool hasTitle;

  /// Whether the rows out of sight are built too.
  final bool whole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    // Over the bottom pill the title stands in the bar that every page has at its
    // top, as a page's beside its Back and Library's. In other windows a tab's
    // title stands under the pill.
    final isUpright = FormFactor.of(context).navChrome == NavChrome.bottomPill;
    return SettingsList(
      id: settingsListGroup,
      top: hasTitle ? settingsTopOf(context) : spacing.s16,
      whole: whole,
      head: Padding(
        padding: EdgeInsetsDirectional.only(bottom: spacing.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasTitle)
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: isUpright ? tokens.sizes.buttonM : 0,
                ),
                child: Center(
                  heightFactor: 1,
                  child: NfPageHeader(title: l10n.settings, titleLines: null),
                ),
              ),
            if (onSearch case final onSearch?)
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  spacing.gutter,
                  // The box round an upright phone's title has room under it.
                  hasTitle ? (isUpright ? spacing.s8 : spacing.s12) : 0,
                  spacing.gutter,
                  0,
                ),
                child: SettingsSearchButton(onPressed: onSearch, order: -1),
              ),
          ],
        ),
      ),
      groups: [
        for (final (:group, :sections) in tree.shownGroups(
          settingsScopeOf(context, ref.watch),
        ))
          SettingsListGroup(
            // The page's title stands over the first group.
            caption: switch (settingsGroupName(l10n, group)) {
              final name? when group > 0 => NfRowCaption(name),
              _ => null,
            },
            rows: [
              for (final section in sections)
                SettingsListRow(
                  id: section.id,
                  build: (place, order) => _SectionRow(
                    section: section,
                    place: place,
                    order: order,
                    onGo: onGo,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The row of a section. It asks for the section's line through its own `ref`.
class _SectionRow extends ConsumerWidget {
  const _SectionRow({
    required this.section,
    required this.place,
    required this.order,
    required this.onGo,
  });

  final SettingsSection section;
  final NfRowPlace place;
  final int order;
  final ValueChanged<SettingsPlace> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return NfRow(
      title: section.title(l10n),
      line: section.line(l10n, settingsScopeOf(context, ref.watch)),
      icon: section.icon,
      onTap: () {
        if (SettingsPlace.tryParse(section.id) case final to?) onGo(to);
      },
      end: NfRowEnd.chevron,
      place: place,
      stopId: '$settingsListGroup.${section.id}',
      order: order,
    );
  }
}
