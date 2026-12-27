/// What a title's page says of who made it, when, where, and what it cost
/// (plan 4D, Task 4D-6): the words alone. The widgets draw them.
library;

import 'package:flutter/foundation.dart' show Unicode, immutable;
import 'package:intl/intl.dart' show Bidi, NumberFormat;
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:skystream/common/extensions/title_facts.dart'
    show AddonSource, AniListSource, FactsSource, TitleFacts, TmdbSource;
import 'package:skystream/common/extensions/title_kind.dart'
    show TitleKind, titleKindOf;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/features/title/domain/country_names.dart';
import 'package:skystream/features/title/presentation/title_words.dart'
    show dayTextOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Which detail it is, in the order they are shown in: the desktop board's, on
/// every device (C12).
enum DetailKind {
  /// Who made it: only where they have no line of their own ([creditsOf]).
  director,
  creator,
  writer,
  status,
  date,
  language,
  country,
  awards,
  budget,
  revenue,
  addon,
  imdbId,
}

/// One row of a title's details: "Original Language", "Japanese".
@immutable
final class TitleDetail {
  const TitleDetail(this.kind, {required this.label, required this.value});

  final DetailKind kind;
  final String label;
  final String value;

  @override
  bool operator ==(Object other) =>
      other is TitleDetail &&
      other.kind == kind &&
      other.label == label &&
      other.value == value;

  @override
  int get hashCode => Object.hash(kind, label, value);

  @override
  String toString() => '${kind.name}: $value';
}

/// The heading over the details.
String detailsHeadingOf(TitleKind kind, AppLocalizations l10n) =>
    switch (kind) {
      TitleKind.film => l10n.movieDetails,
      TitleKind.series => l10n.showDetails,
      TitleKind.live => l10n.titleChannelDetails,
    };

/// What is known of [item] beyond what stands further up on its page, a row
/// each, in the page's language. What nobody sent has no row, and a budget of 0
/// is one that TMDB doesn't know.
///
/// Its type and how long it is are left out, though a board draws them here: they
/// stand under the title already.
///
/// [languageName] is what the app calls a language of that code, or null where it
/// has no name for it. The [credits] come first, on a TV, whose first screen has
/// no line to spare for them.
List<TitleDetail> titleDetailsOf(
  TitleFacts facts,
  MultimediaItem item,
  AppLocalizations l10n, {
  required TitleKind kind,
  required String? Function(String code) languageName,
  List<TitleCredit> credits = const [],
}) {
  final isAddon = facts.source is AddonSource;
  final date = facts.releaseDate;
  final money = NumberFormat.simpleCurrency(
    locale: l10n.localeName,
    name: 'USD',
    decimalDigits: 0,
  );
  final rows = <(DetailKind, String, String?)>[
    for (final TitleCredit(:role, :names) in credits)
      (role, _labelOf(role, l10n), names),
    (
      DetailKind.status,
      l10n.status,
      statusTextOf(facts.status, facts.source, l10n),
    ),
    if (date != null)
      (
        DetailKind.date,
        kind == TitleKind.series ? l10n.firstAirDate : l10n.releaseDate,
        dayTextOf(date, l10n),
      )
    else
      (DetailKind.date, l10n.titleDetailRelease, _yearsOf(facts, item)),
    (
      DetailKind.language,
      l10n.originalLanguage,
      _languageOf(facts.originalLanguage, languageName),
    ),
    (
      DetailKind.country,
      l10n.originCountry,
      namesInARow(l10n, facts.countries.map(countryNameOf).toSet()),
    ),
    (DetailKind.awards, l10n.titleDetailAwards, facts.awards),
    if (facts.budget case final budget? when budget > 0)
      (DetailKind.budget, l10n.budgetLabel, money.format(budget)),
    if (facts.revenue case final revenue? when revenue > 0)
      (DetailKind.revenue, l10n.revenueLabel, money.format(revenue)),
    if (facts.source case AddonSource(:final name))
      (DetailKind.addon, l10n.titleDetailAddon, name),
    if (isAddon) (DetailKind.imdbId, l10n.titleDetailImdbId, item.imdbId),
  ];
  return List.unmodifiable([
    for (final (kind, label, value) in rows)
      if (value?.trim() case final value? when value.isNotEmpty)
        TitleDetail(kind, label: label, value: value),
  ]);
}

/// When it ran, as an add-on writes it, "2024–2025"; null for the year alone,
/// which stands under the title.
String? _yearsOf(TitleFacts facts, MultimediaItem item) {
  final text = facts.releaseText?.trim();
  return text == '${item.year}' ? null : text;
}

/// Where a title stands, in the page's language: [status] is the word its
/// service has for it. One that nobody here knows yet is shown as it came, with
/// a capital, and never in capitals alone.
///
/// An anime's words are those of the tag under its title (`titleFactsOf`), whose
/// source they come from.
String? statusTextOf(
  String? status,
  FactsSource source,
  AppLocalizations l10n,
) {
  final sent = (status ?? '').trim().replaceAll(RegExp(r'[_\s]+'), ' ');
  if (sent.isEmpty) return null;
  final isAnime = source is AniListSource;
  return switch (sent.toLowerCase()) {
    // TMDB's, of films.
    'rumored' || 'rumoured' => l10n.titleStatusRumored,
    'planned' => l10n.titleStatusPlanned,
    'in production' => l10n.titleStatusInProduction,
    'post production' || 'post-production' => l10n.titleStatusPostProduction,
    'released' => l10n.titleStatusReleased,
    'canceled' || 'cancelled' => l10n.statusCanceled,
    // Its own of series, and an add-on's.
    'returning series' || 'continuing' => l10n.titleStatusReturning,
    'ended' => l10n.titleStatusEnded,
    'pilot' => l10n.titleStatusPilot,
    // AniList's.
    'releasing' => l10n.showStatusOngoing,
    'finished' when isAnime => l10n.showStatusCompleted,
    'not yet released' => l10n.titleStatusNotReleased,
    'hiatus' => l10n.titleStatusOnHiatus,
    final word when word.length > 1 =>
      '${word[0].toUpperCase()}${word.substring(1)}',
    _ => null,
  };
}

/// The codes that stand for no language, or for one that nobody knows.
const _noLanguage = {'xx', 'und', 'zxx', 'mul', 'mis'};

String? _languageOf(String? code, String? Function(String code) nameOf) {
  final sent = code?.trim().toLowerCase() ?? '';
  if (sent.isEmpty || _noLanguage.contains(sent)) return null;
  // TMDB's own code for Cantonese, and no country here.
  if (sent == 'cn') return nameOf('yue') ?? 'Cantonese';
  return nameOf(sent) ?? sent.toUpperCase();
}

/// How many names a line of credits has before it counts the rest.
const int _namesInCredit = 2;

/// Who made a title in one role: "Director", "Jane Roe, John Doe and 3 others".
@immutable
final class TitleCredit {
  const TitleCredit(this.role, this.names);

  /// [DetailKind.director], [DetailKind.creator] or [DetailKind.writer].
  final DetailKind role;
  final String names;

  /// The line it is under the story, "Director: Jane Roe".
  String lineOn(AppLocalizations l10n) => switch (role) {
    DetailKind.creator => l10n.titleCreditCreator(names),
    DetailKind.writer => l10n.titleCreditWriter(names),
    _ => l10n.titleCreditDirector(names),
  };

  @override
  bool operator ==(Object other) =>
      other is TitleCredit && other.role == role && other.names == names;

  @override
  int get hashCode => Object.hash(role, names);

  @override
  String toString() => '${role.name}: $names';
}

String _labelOf(DetailKind role, AppLocalizations l10n) => switch (role) {
  DetailKind.creator => l10n.creator,
  DetailKind.writer => l10n.titleDetailWriter,
  _ => l10n.director,
};

/// Who made it, one for each role, two at most: the director of a film, the
/// creator of a series, and the writer where an add-on sends one, which knows no
/// creators. Of more than two names the others are counted.
List<TitleCredit> creditsOf(
  TitleFacts facts,
  AppLocalizations l10n, {
  required TitleKind kind,
}) {
  String? names(List<String> of) {
    final given = [
      for (final name in {for (final name in of) name.trim()})
        if (name.isNotEmpty) _inOwnDirection(name, l10n),
    ];
    if (given.isEmpty) return null;
    // One that is left has a name as short as its number.
    if (given.length <= _namesInCredit + 1) return namesInARow(l10n, given);
    return l10n.titleNamesAndOthers(
      namesInARow(l10n, given.take(_namesInCredit)),
      given.length - _namesInCredit,
    );
  }

  final directors = names(facts.directors);
  final creators = names(facts.creators);
  final writers = names(facts.writers);
  final isSeries = kind == TitleKind.series;
  return List.unmodifiable(
    [
      if (isSeries && creators != null)
        TitleCredit(DetailKind.creator, creators),
      // A series has another director for nearly every episode.
      if (directors != null && (!isSeries || facts.source is! TmdbSource))
        TitleCredit(DetailKind.director, directors),
      if (writers != null && facts.source is AddonSource)
        TitleCredit(DetailKind.writer, writers),
    ].take(2),
  );
}

/// Those of [title], none of a provider's, which has no facts.
List<TitleCredit> creditsOfTitle(LoadedTitle title, AppLocalizations l10n) =>
    switch (title.facts) {
      null => const [],
      final facts => creditsOf(facts, l10n, kind: titleKindOf(title)),
    };

/// [name] in the direction of its own letters, in the middle of a line that goes
/// from right to left.
String _inOwnDirection(String name, AppLocalizations l10n) =>
    Bidi.isRtlLanguage(l10n.localeName)
    ? '${Unicode.FSI}$name${Unicode.PDI}'
    : name;
