/// Search's provider picker (plan 3I, decision 3; plan 3G, Rulings 3G-14 and
/// 3G-60; M11): every provider, or one of those a search can ask alone.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NfContext,
        NfIcons,
        NfMenuRow,
        NfTextField,
        OverlayIntent,
        kNoListCount,
        showNfAdaptive;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider;
import 'package:skystream/common/l10n/provider_caption.dart';
import 'package:skystream/common/search/search_words.dart'
    show searchWords, titleMatches;
import 'package:skystream/common/widgets/no_provider_matches.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The filter field's stop.
const String _fieldStop = 'search-picker.field';

/// The list's group: its rows' stops are `search-picker.<i>`.
const String _listGroup = 'search-picker';

/// The key of the row that asks every provider: no entry's id.
const String _allKey = '';

/// What a person picked: the one provider, or null for all of them.
typedef SearchProviderPick = ({SearchableProvider? provider});

/// Opens Search's provider picker over [providers], the entries a search can
/// ask alone, with [current], the id of the one it asks, or null for all. It
/// completes with the pick, or with null when it is dismissed, by Esc, Back or
/// a tap outside. Search's bar opens it, and hands the pick on; the picker
/// writes nothing.
///
/// Home's provider picker (`showProviderPicker`) is its model, not shared: it
/// lists Home's providers.
///
/// ## Where
///
/// `showNfAdaptive` with `OverlayIntent.picker`, titled "Choose provider",
/// with no subtitle: a sheet on a phone, the 560 dialog on a tablet and a
/// desktop, and a panel on a TV, whose filter field asks the system
/// keyboard's entry for its text. It brings its own lazy list
/// (`scrollable: false`).
///
/// ## What it shows
///
/// A filter field, "Search providers", then the rows: **All providers** first,
/// checked while no provider is chosen; the chosen one right under it, checked;
/// then the others in their order, the source order the controller gave. So the
/// way back to all is one press up from the chosen one.
///
/// - **The filter** is of the providers, so All providers shows only while the
///   field is blank. An entry stays while its name has every word of the
///   field's text at the start of one of its words, as a search's title words
///   match a title (`titleMatches` over `searchWords`): case and accents
///   aside. With none left the list says "No provider matches"
///   ([NoProviderMatches]).
/// - **Every row** is an `NfMenuRow` of two lines: a provider's name, captioned
///   with its system's and its plugin's, or a SkyStream one's repository's
///   ([providerCaption]: SkyStream, "CloudStream · Atlas", Stremio), so it is
///   heard as "Nimbus, CloudStream" (Ruling 3G-60), and two entries of one name
///   stay apart; and All providers, captioned with how many there are.
/// - Every row has one height, that of its two lines at the page's text scale
///   (`NfMenuRow.heightOf`); the list is as high as every row, the filter
///   aside, so the surface keeps its height as a person types, and no higher
///   than the room left. A row is keyed by its entry's id, so it keeps its
///   element, and its focus, as the filter moves it.
///
/// ## Focus
///
/// The list opens at its top, with focus on the checked row, which is one of
/// its first two. A change to the filter starts the list at its top again. The
/// stops are `search-picker.field`, then the rows, `search-picker.<i>` by
/// their place in the list shown, in `FocusGroup('search-picker')`, a list.
///
/// One pick closes it: a second in the same frame closes nothing below it.
/// Focus goes back to what opened it, as the kit's overlays give it back.
Future<SearchProviderPick?> showSearchProviderPicker(
  BuildContext context, {
  required List<SearchableProvider> providers,
  String? current,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showNfAdaptive<SearchProviderPick>(
    context,
    intent: OverlayIntent.picker,
    title: l10n.chooseProvider,
    scrollable: false,
    builder: (_) => _SearchProviderPicker(
      // The chosen one first, the others in their order.
      providers: [
        for (final entry in providers)
          if (entry.id == current) entry,
        for (final entry in providers)
          if (entry.id != current) entry,
      ],
      current: current,
    ),
  );
}

/// What [showSearchProviderPicker] holds: the filter field and the list.
class _SearchProviderPicker extends StatefulWidget {
  const _SearchProviderPicker({required this.providers, required this.current});

  /// The providers as they are listed, the chosen one first.
  final List<SearchableProvider> providers;

  /// The id of the one provider asked, or null for all.
  final String? current;

  @override
  State<_SearchProviderPicker> createState() => _SearchProviderPickerState();
}

class _SearchProviderPickerState extends State<_SearchProviderPicker> {
  /// The filter field's text.
  final _filter = TextEditingController();

  final _scroll = ScrollController();

  /// Whether a row has been picked: the picker then ignores every pick.
  bool _done = false;

  @override
  void dispose() {
    _filter.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Closes the picker with [provider], once, and only while it is the route on
  /// top: a pick pops it at once, and a second in the same frame would pop
  /// the route below.
  void _pick(SearchableProvider? provider) {
    if (_done || ModalRoute.isCurrentOf(context) != true) return;
    _done = true;
    Navigator.of(context).pop<SearchProviderPick>((provider: provider));
  }

  /// The filter changed: the list shows what it keeps, from its top.
  void _filtered(String _) {
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final words = searchWords(_filter.text);
    // Every provider, null among them for the row that asks them all.
    final shown = <SearchableProvider?>[
      if (words.isEmpty) null,
      for (final entry in widget.providers)
        if (titleMatches(entry.name, words)) entry,
    ];
    final at = shown.indexWhere((entry) => entry?.id == widget.current);
    // One extent for every row, that of its two lines at the page's text scale.
    final extent = NfMenuRow.heightOf(context, caption: true);
    final indexOf = {
      for (final (index, entry) in shown.indexed) entry?.id ?? _allKey: index,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfTextField(
          controller: _filter,
          search: true,
          // The panel at the side of a TV has no lines.
          filled: FormFactor.of(context).isTv,
          leading: NfIcons.search,
          hint: l10n.searchProviders,
          stopId: _fieldStop,
          onChanged: _filtered,
        ),
        SizedBox(height: context.nf.spacing.s8),
        Flexible(
          // As high as every row, the filter aside, and no higher than the room
          // left.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (widget.providers.length + 1) * extent,
            ),
            child: FocusGroup(
              id: _listGroup,
              kind: FocusGroupKind.list,
              child: ListView.builder(
                controller: _scroll,
                padding: EdgeInsets.zero,
                itemExtent: extent,
                // With nothing to list, the line that says so.
                itemCount: math.max(1, shown.length),
                semanticChildCount: kNoListCount,
                // A row the filter moves keeps its element, and its focus.
                findChildIndexCallback: (key) =>
                    key is ValueKey<String> ? indexOf[key.value] : null,
                itemBuilder: (context, index) {
                  if (shown.isEmpty) return const NoProviderMatches();
                  final entry = shown[index];
                  return KeyedSubtree(
                    key: ValueKey<String>(entry?.id ?? _allKey),
                    child: NfMenuRow(
                      label: entry?.name ?? l10n.searchScopeAll,
                      caption: entry == null
                          ? l10n.searchStatusProviders(widget.providers.length)
                          : providerCaption(
                              l10n,
                              entry.system,
                              pluginName: entry.pluginName,
                              repositoryName: entry.repositoryName,
                            ),
                      oneLine: true,
                      selected: index == at,
                      // The checked row, or the first while the chosen provider
                      // isn't listed, as while its plugin loads.
                      autofocus: index == math.max(0, at),
                      stopId: '$_listGroup.$index',
                      order: index,
                      onPressed: () => _pick(entry),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
