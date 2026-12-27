import 'package:flutter/foundation.dart' show TargetPlatform, immutable;
import 'package:flutter/widgets.dart' show IconData;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:skystream/common/search/search_words.dart'
    show SearchText, searchWords;
import 'package:skystream/common/settings/settings_place.dart';
import 'package:skystream/common/settings/settings_row.dart';
import 'package:skystream/common/settings/settings_scope.dart';
import 'package:skystream/common/settings/settings_tree.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Something in Settings that a search leads to: a page, or a row on one.
@immutable
final class SettingsHit {
  const SettingsHit._({
    required this.place,
    required this.row,
    required this.icon,
    required this.title,
    required this.path,
  });

  /// The page to open.
  final SettingsPlace place;

  /// The id of the row to stand on there, or null when it is the page itself
  /// that was found.
  final String? row;

  /// The glyph of the row, or of the section.
  final IconData icon;

  /// What it is called.
  final String title;

  /// What the pages that lead to it are called, the section's first. Empty for a
  /// section.
  final List<String> path;
}

/// What a search over Settings looks through: the sections, the pages and the
/// rows that this device shows now (plan 6F, Ruling 6F-R20).
///
/// All of it comes from the registry, so a row that is declared is found. It is
/// read once, as this is made, and nothing of it is followed: a search is over
/// in seconds.
///
/// ## What is found
///
/// A page or a row has every word of the search, each at the start of one of its
/// own words, without regard to capitals and accents (`titleMatches`): in its
/// title, in the line under it, in the options to pick from, in the caption over
/// its group, or in the names of the pages that lead there. One word at least is
/// its own and not those pages', so "subtitles colour" finds the colour, and
/// "subtitles" doesn't list the whole page twice.
///
/// A line that says how something stands isn't searched: to know it can start
/// work, as counting what the caches hold does, and what it says, such as who is
/// signed in, is no name of the row. So a line that watches anything is passed
/// over, and `searchText`, of a row or a section, stands in for one that is
/// missed.
///
/// It looks in the app's language and in English, which many a guide is written
/// in.
///
/// Those that have all of it in the title come first, then the others, each part
/// in the order of the pages.
final class SettingsSearch {
  /// What there is to find in [tree], as [scope] answers now, in [l10n] and in
  /// [english].
  SettingsSearch(
    SettingsTree tree,
    SettingsScope scope, {
    required AppLocalizations l10n,
    required AppLocalizations english,
  }) : _entries = [
         for (final section in tree.shown(scope))
           if (SettingsPlace.tryParse(section.id) case final place?)
             ..._Reader(scope, l10n, english).section(section, place),
       ];

  final List<_Entry> _entries;

  /// What [query] finds, the best first. Nothing for one without a letter or a
  /// digit.
  List<SettingsHit> find(String query) {
    final words = searchWords(query);
    if (words.isEmpty) return const [];
    final named = <SettingsHit>[];
    final others = <SettingsHit>[];
    for (final entry in _entries) {
      if (entry.titles.any((title) => title.has(words))) {
        named.add(entry.hit);
      } else if (entry.has(words)) {
        others.add(entry.hit);
      }
    }
    return [...named, ...others];
  }
}

/// A [hit], and the words it is found by.
final class _Entry {
  const _Entry(
    this.hit, {
    required this.titles,
    required this.more,
    required this.way,
  });

  final SettingsHit hit;

  /// Its title in each language.
  final List<SearchText> titles;

  /// What else it says itself.
  final SearchText more;

  /// What the pages that lead to it are called.
  final SearchText way;

  /// Whether each of [words] is its own or the way's, and one its own.
  bool has(List<String> words) {
    var own = false;
    return words.every((word) {
          final asked = [word];
          if (more.has(asked) || titles.any((title) => title.has(asked))) {
            return own = true;
          }
          return way.has(asked);
        }) &&
        own;
  }
}

/// A scope for the lines that are searched: it answers nothing that can change.
final class _StillScope implements SettingsScope {
  const _StillScope(this._scope);

  final SettingsScope _scope;

  @override
  DeviceClass get device => _scope.device;

  @override
  TargetPlatform get platform => _scope.platform;

  @override
  T watch<T>(ProviderListenable<T> provider) => throw const _Watched();
}

/// Thrown by [_StillScope] at a line that watches something.
final class _Watched implements Exception {
  const _Watched();
}

/// Makes the entries of a section, page by page.
final class _Reader {
  const _Reader(this.scope, this.l10n, this.english);

  final SettingsScope scope;
  final AppLocalizations l10n;
  final AppLocalizations english;

  Iterable<_Entry> section(SettingsSection section, SettingsPlace place) sync* {
    yield _entry(
      place: place,
      row: null,
      icon: section.icon,
      title: section.title,
      path: const [],
      way: SearchText(''),
      also: [_still(section.line), ?section.searchText],
    );
    yield* _page(section.page, place, [section.title]);
  }

  /// The rows of [page] at [place], which [path] leads to, its own name last.
  Iterable<_Entry> _page(
    SettingsPageSpec page,
    SettingsPlace place,
    List<SettingsText> path,
  ) sync* {
    final way = _text(path);
    for (final group in page.groups) {
      for (final row in group.rows) {
        if (!row.isShown(scope)) continue;
        final below = row is PageRow
            ? SettingsPlace.tryParse('$place/${row.page.id}')
            : null;
        yield _entry(
          // A row that opens a page stands for that page: one press less.
          place: below ?? place,
          row: below == null ? row.id : null,
          icon: row.icon,
          title: row.title,
          path: path,
          way: way,
          also: [
            ?group.title,
            _still(row.line),
            ?row.searchText,
            if (row is RangeRow) ?row.help,
            if (row is ChoiceRow)
              for (final option in row.options)
                if (option.isShown(scope)) option.label,
          ],
        );
        if (row is PageRow && below != null) {
          yield* _page(row.page, below, [...path, row.page.title]);
        }
      }
    }
  }

  /// What [line] says, or nothing when it watches anything for it.
  SettingsText _still(
    String? Function(AppLocalizations l10n, SettingsScope scope) line,
  ) => (l10n) {
    try {
      return line(l10n, _StillScope(scope)) ?? '';
    } on _Watched {
      return '';
    }
  };

  /// All of [texts], in both languages.
  SearchText _text(Iterable<SettingsText> texts) => SearchText(
    {
      for (final text in texts) ...[text(l10n), text(english)],
    }.join('\n'),
  );

  _Entry _entry({
    required SettingsPlace place,
    required String? row,
    required IconData icon,
    required SettingsText title,
    required List<SettingsText> path,
    required SearchText way,
    required List<SettingsText> also,
  }) => _Entry(
    SettingsHit._(
      place: place,
      row: row,
      icon: icon,
      title: title(l10n),
      path: [for (final name in path) name(l10n)],
    ),
    titles: [
      for (final name in {title(l10n), title(english)}) SearchText(name),
    ],
    more: _text(also),
    way: way,
  );
}
