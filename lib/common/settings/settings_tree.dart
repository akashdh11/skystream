import 'package:flutter/widgets.dart' show IconData;
import 'package:skystream/common/settings/settings_place.dart';
import 'package:skystream/common/settings/settings_row.dart';
import 'package:skystream/common/settings/settings_scope.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// One entry of Settings' list, and the page it opens.
final class SettingsSection {
  /// The section that opens [page].
  const SettingsSection({
    required this.id,
    required this.title,
    required this.line,
    required this.icon,
    required this.page,
    this.searchText,
    this.attention,
  });

  /// The first part of a place, such as `general`: lower-case letters, digits
  /// and hyphens.
  final String id;

  /// What it is called in the list.
  final SettingsText title;

  /// What is inside, for the list in one pane.
  final SettingsLine line;

  /// The glyph beside it.
  final IconData icon;

  /// Its own page.
  final SettingsPageSpec page;

  /// What a search over Settings finds it by besides its title, for one whose
  /// [line] says how something stands: such a line isn't searched
  /// (`SettingsSearch`).
  final SettingsText? searchText;

  /// How much in it waits for the person, for one where something can: the list
  /// beside a page marks it with a dot. The [line] says it in words.
  final int Function(SettingsScope scope)? attention;
}

/// All of Settings: the sections in their groups, each with its page and the
/// pages opened from there.
///
/// It is data, and the same on every device. What of it is shown is asked for a
/// [SettingsScope], and follows what the rows' conditions watch.
final class SettingsTree {
  /// The sections, in groups, top to bottom.
  const SettingsTree(this.groups);

  /// Every section, those that this device does not show included. [shownGroups]
  /// has the ones to draw.
  final List<List<SettingsSection>> groups;

  /// The sections to list: those with something on their page.
  List<SettingsSection> shown(SettingsScope scope) => [
    for (final (group: _, :sections) in shownGroups(scope)) ...sections,
  ];

  /// The sections to list in their groups, without a group that has none.
  ///
  /// `group` is the place in [groups]: a group's caption is found by it, also
  /// when one before it is left out.
  List<({int group, List<SettingsSection> sections})> shownGroups(
    SettingsScope scope,
  ) => [
    for (final (index, group) in groups.indexed)
      if (group.where((section) => section.page.isShown(scope)).toList()
          case final sections when sections.isNotEmpty)
        (group: index, sections: sections),
  ];

  /// The page at [place], or null when there is none or it is not shown now, on
  /// this device.
  ///
  /// Only the conditions on the way there are asked, so nothing else is
  /// followed.
  SettingsPageSpec? page(SettingsPlace place, SettingsScope scope) {
    final parent = place.parent;
    if (parent == null) {
      final page = find(place);
      return page != null && page.isShown(scope) ? page : null;
    }
    final above = page(parent, scope);
    if (above == null) return null;
    if (partAt(place) != null) return above;
    final row = rowTo(place);
    return row != null && row.isShown(scope) ? row.page : null;
  }

  /// The page the tree has at [place], shown now or not, or null when it has
  /// none.
  ///
  /// It asks no condition. So whoever draws the page that is open takes it from
  /// here, and follows nothing: what the page's rows watch is for its list of
  /// rows to follow.
  ///
  /// A page that draws itself stands for its own pages too ([partAt]).
  SettingsPageSpec? find(SettingsPlace place) {
    final parent = place.parent;
    if (parent == null) {
      return groups
          .expand((group) => group)
          .where((section) => section.id == place.section)
          .firstOrNull
          ?.page;
    }
    return rowTo(place)?.page ?? (partAt(place) == null ? null : find(parent));
  }

  /// The last part of [place] when that is a page of its own which the page above
  /// it, one that draws itself, has there ([SettingsPageSpec.hasPage]); null for
  /// every page that a section or a row opens, and where there is none. Such a
  /// page has none below it.
  String? partAt(SettingsPlace place) {
    final parent = place.parent;
    if (parent == null || partAt(parent) != null) return null;
    final part = place.pages.last;
    return find(parent)?.hasPage?.call(part) ?? false ? part : null;
  }

  /// What the page at [place] is called now, or null when there is none.
  String? nameOf(
    SettingsPlace place,
    AppLocalizations l10n,
    SettingsScope scope,
  ) {
    final page = find(place);
    if (page == null) return null;
    final part = partAt(place);
    return (part == null ? null : page.pageTitle?.call(l10n, scope, part)) ??
        page.title(l10n);
  }

  /// The row that opens the page at [place], shown now or not, or null for the
  /// page of a section, which the list opens, for one of a page that draws
  /// itself, and where there is no page.
  PageRow? rowTo(SettingsPlace place) {
    final parent = place.parent;
    if (parent == null) return null;
    return find(parent)?.groups
        .expand((group) => group.rows)
        .whereType<PageRow>()
        .where((row) => row.page.id == place.pages.last)
        .firstOrNull;
  }

  /// The place to open when [place] was asked for: it, or the closest above it
  /// that has a page to show. Null is the list itself.
  SettingsPlace? nearest(SettingsPlace place, SettingsScope scope) {
    SettingsPlace? at = place;
    while (at != null && page(at, scope) == null) {
      at = at.parent;
    }
    return at;
  }
}
