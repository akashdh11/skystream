/// The search among the links of the sources panel (plan 4A, 4A-R7): a field,
/// and under it the names that fill it with a press.
library;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, NfContext, NfIcons, NfTextField;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/features/title/application/sources_view_controller.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the button that opens the search and puts it away. The stops of
/// what it opens begin with it and a hyphen.
const sourcesSearchStop = 'sources-search';

/// The field's stop. Its × is `<this>.clear`.
const sourcesSearchFieldStop = 'sources-search-field';

/// The names' id, which their stops begin with.
const sourcesSearchNamesId = 'sources-search-chip';

/// The field and the names under it, while the search is open. Where there is no
/// room for the names there is none for the links either: what the search finds
/// is counted beside the field then.
class SourcesSearchPart extends ConsumerWidget {
  const SourcesSearchPart({
    super.key,
    required this.request,
    required this.text,
    required this.focus,
    required this.hasNames,
    required this.onChanged,
  });

  final SourcesRequest request;

  /// The field's text and its focus, which the panel holds.
  final TextEditingController text;
  final FocusNode focus;

  /// Whether there is room for the names.
  final bool hasNames;

  /// Told what the field says, each time a person changes it.
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (isSearching, names) = ref.watch(
      sourcesViewControllerProvider(request)
          .select((view) => (view.isSearching, view.names)),
    );
    if (!isSearching) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final gap = EdgeInsets.only(bottom: context.nf.spacing.s12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: gap,
          // A row at all times: the field keeps its place in it, and with that
          // the keyboard.
          child: Row(
            children: [
              Expanded(
                child: FocusGroup(
                  id: 'sources-search-row',
                  kind: FocusGroupKind.row,
                  child: NfTextField(
                    controller: text,
                    focusNode: focus,
                    hint: l10n.addonSourcesSearchHint,
                    leading: NfIcons.search,
                    clearLabel: l10n.searchClearQuery,
                    textInputAction: TextInputAction.search,
                    onChanged: onChanged,
                    stopId: sourcesSearchFieldStop,
                  ),
                ),
              ),
              if (!hasNames) ...[
                SizedBox(width: context.nf.spacing.s12),
                _Found(request),
              ],
            ],
          ),
        ),
        if (hasNames && names.isNotEmpty)
          Padding(
            padding: gap,
            child: SourceFilterStrip(
              id: sourcesSearchNamesId,
              filters: names,
              filled: true,
              onToggle: _fill,
            ),
          ),
      ],
    );
  }

  /// Searches for [name], or for nothing again when that is what is searched
  /// for.
  void _fill(SourceFilter name) {
    final wanted = name.selected ? '' : name.label;
    text.value = TextEditingValue(
      text: wanted,
      selection: TextSelection.collapsed(offset: wanted.length),
    );
    onChanged(wanted);
  }
}

/// How many links the search has found.
class _Found extends ConsumerWidget {
  const _Found(this.request);

  final SourcesRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(
      sourcesViewControllerProvider(request).select(
        (view) =>
            view.sections.fold(0, (sum, section) => sum + section.rows.length),
      ),
    );
    final tokens = context.nf;
    return Semantics(
      liveRegion: true,
      child: Text(
        inOwnDirection(
          context,
          AppLocalizations.of(context)!.sourcesCount(count),
        ),
        style: tokens.typography.label.copyWith(color: tokens.colors.text2),
      ),
    );
  }
}
