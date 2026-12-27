import 'package:clock/clock.dart';
import 'package:nightfall/nightfall.dart' show NfIcons;

import '../../../../common/accounts/service_answer_text.dart';
import '../../../../common/accounts/service_check.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/subtitle_search_provider.dart'
    show SubtitleSearchMode;
import '../../domain/entity/subtitle_model.dart' show OnlineSubtitle;
import '../../domain/subtitle_search_target.dart';
import '../../domain/subtitle_source_fault.dart';
import '../../domain/subtitle_title.dart';
import '../../domain/track_language.dart' show playerLanguages;
import 'player_panel_model.dart';

/// The languages that the search offers at once: the [preferred] one, the
/// [app]'s, English, and those that were [searched] last. Each is one that there
/// are subtitles in, and none is there twice.
List<String> searchLanguages({
  required String? preferred,
  required String app,
  required List<String> searched,
}) => {
  ?preferred,
  app,
  'en',
  ...searched,
}.where(playerLanguages.values.contains).toList();

/// What is remembered of the languages searched in, [before] and now [code]:
/// the last two, the last one first.
List<String> searchedLanguages(List<String> before, String code) =>
    [code, ...before.where((other) => other != code)].take(2).toList();

/// Every language there are subtitles in, for a person to choose from: [chosen]
/// is searched in now.
PanelContent<String> languagesContent(String chosen) => PanelContent([
  PanelSection(
    rows: [
      for (final MapEntry(key: name, value: code) in playerLanguages.entries)
        PanelOption(id: code, does: code, title: name, chosen: code == chosen),
    ],
  ),
]);

/// What the search calls the language of [code].
String searchLanguageName(String code) => playerLanguages.entries
    .firstWhere(
      (language) => language.value == code,
      orElse: () => MapEntry(code.toUpperCase(), code),
    )
    .key;

/// Whether a search for [text] is one for what plays, so that its ids go along.
/// Whoever writes something else wants that: a source goes by an id before it
/// looks at the words.
bool searchesById(SubtitleSearchTarget? target, String text) =>
    target != null && target.hasId && text.trim() == target.title.trim();

/// What a search by [words] found, and whose each file is. Nobody asks the names of
/// files that were found by an id: they are the title's in any language.
final class FoundByWords {
  const FoundByWords(this.words, this.titles);

  final String words;

  /// Whose each file is, in the order they came.
  final List<FileTitle> titles;

  bool get hasTheTitle => titles.contains(FileTitle.asked);

  /// Whether all there is belongs to other titles, as far as it says so.
  bool get missesTheTitle => !hasTheTitle && titles.contains(FileTitle.other);

  /// The places of the files as they are listed: the title's own first, those that
  /// plainly are another's last, and each kind in the order it came.
  Iterable<int> get order => FileTitle.values.expand(
    (title) => [
      for (final (i, its) in titles.indexed)
        if (its == title) i,
    ],
  );
}

/// Reads the names of what is found for one search after another, each list once:
/// there may be hundreds, and a row that loads builds them all again.
final class FoundNames {
  String _words = '';
  AskedTitle? _asked;
  List<OnlineSubtitle>? _found;
  FoundByWords? _read;

  /// A search for [words] begins, for a film if [isFilm] says so.
  void ask(String words, {bool? isFilm}) {
    _words = words;
    _asked = words.isEmpty ? null : AskedTitle(words, isFilm: isFilm);
    _found = _read = null;
  }

  /// What [found] is, or null where it was found by an id, or there is nothing to
  /// tell.
  FoundByWords? of(List<OnlineSubtitle>? found, SubtitleSearchMode mode) {
    final asked = _asked;
    if (found == null || asked == null || mode == SubtitleSearchMode.byId) {
      return null;
    }
    if (!identical(found, _found)) {
      _found = found;
      _read = FoundByWords(_words, [
        for (final subtitle in found) asked.of(subtitle.name),
      ]);
    }
    return _read;
  }
}

/// What was found so far: [found] is null before the first search. It is listed in
/// the order it came, and what was found [byWords] in the order that has.
///
/// The one with the row [loading] is being fetched, the one with [failed]
/// couldn't be used, for the reason [failure] where its source gave one.
/// [faults] are the sources that couldn't be asked, and stand over the results,
/// but for the [late] ones among them: those stand under the last one, where they
/// push nothing away. [unable] says that nobody could be asked, and why.
PanelContent<OnlineSubtitle> resultsContent(
  List<OnlineSubtitle>? found,
  AppLocalizations l10n, {
  required SubtitleSearchMode mode,
  FoundByWords? byWords,
  List<SubtitleSourceFault> faults = const [],
  List<SubtitleSourceFault> late = const [],
  String? loading,
  String? failed,
  SubtitleSourceFault? failure,
  Object? unable,
}) {
  final told = found == null ? const <String>[] : _toldOf(faults, l10n);
  if (unable != null || found == null || found.isEmpty) {
    return PanelContent([
      PanelSection(
        blank: unable != null
            ? PanelBlank.failed(l10n.subtitleSearchFailed('$unable'))
            : told.isNotEmpty
            ? PanelBlank.failed(told.join('\n'))
            : PanelBlank.empty(
                found == null
                    ? l10n.subtitleSearchPrompt
                    : l10n.noSubtitlesFoundTryAnother,
                icon: found == null ? NfIcons.search : NfIcons.captions,
              ),
      ),
    ]);
  }
  final ids = resultRows(found);
  List<PanelNote> notesOf(Iterable<SubtitleSourceFault> faults) => [
    for (final text in _toldOf(faults, l10n))
      PanelNote(text, icon: NfIcons.alert),
  ];
  final under = notesOf(late);
  return PanelContent([
    PanelSection(
      notes: [
        if (_noteOf(mode, byWords, l10n) case final note?) PanelNote(note),
        ...notesOf(faults.where((fault) => !late.contains(fault))),
      ],
      rows: [
        for (final i in byWords?.order ?? Iterable<int>.generate(found.length))
          PanelOption(
            id: ids[i],
            does: found[i],
            title: found[i].name,
            line: ids[i] == failed
                ? failedLine(failure, l10n)
                : [
                    found[i].language.toUpperCase(),
                    if (found[i].isHearingImpaired) l10n.playerPanelTrackSdh,
                    found[i].source,
                  ].join(' · '),
            failed: ids[i] == failed,
            busy: ids[i] == loading,
          ),
      ],
    ),
    if (under.isNotEmpty) PanelSection(notes: under),
  ]);
}

/// What a row says that couldn't be used: what its source said of it in
/// [failure], if that is something a person can do something about, or that the
/// file is for other episodes or can't be read, which no second try changes.
String failedLine(SubtitleSourceFault? failure, AppLocalizations l10n) =>
    switch (failure) {
      SubtitleSourceFault(needsPerson: true) => _textOf(failure, l10n),
      SubtitleSourceFault(lacksEpisode: true) =>
        l10n.playerPanelSubtitleNoEpisode,
      SubtitleSourceFault(hasAnswered: true) => l10n.playerPanelSubtitleUnread,
      _ => l10n.playerPanelSubtitleFailed,
    };

/// What a screen reader is told as a search goes on. The number of results
/// changes with each source that finds something, so what the notes over them
/// say is told once, as it comes, and not again with every number. Where there
/// are no rows the words stand alone, and are told whole.
///
/// Words that are followed by others at once may never be spoken: a voice
/// waits for the last ones. So a note stays with them for [_settles].
final class SearchNews {
  static const Duration _settles = Duration(seconds: 1);

  List<OnlineSubtitle>? _found;

  /// When each fault was first told.
  Map<SubtitleSourceFault, DateTime> _faults = const {};
  List<SubtitleSourceFault>? _last;

  /// Those of [_faults] that are told with [_found].
  List<SubtitleSourceFault> _fresh = const [];

  /// The words for [found] and [faults], the same ones as long as they are the
  /// same lists.
  String of(
    List<OnlineSubtitle> found,
    List<SubtitleSourceFault> faults,
    AppLocalizations l10n, {
    FoundByWords? byWords,
  }) {
    if (!identical(found, _found) || !identical(faults, _last)) {
      final now = clock.now();
      _faults = {for (final fault in faults) fault: _faults[fault] ?? now};
      _fresh = [
        for (final MapEntry(key: fault, value: told) in _faults.entries)
          if (now.difference(told) < _settles) fault,
      ];
      _found = found;
      _last = faults;
    }
    return foundNews(
      found,
      found.isEmpty ? faults : _fresh,
      l10n,
      byWords: byWords,
    );
  }
}

/// How many [found] are there, or that none of them is what was asked for
/// [byWords], and what the notes over them say of [faults].
String foundNews(
  List<OnlineSubtitle> found,
  List<SubtitleSourceFault> faults,
  AppLocalizations l10n, {
  FoundByWords? byWords,
}) {
  final told = _toldOf(faults, l10n);
  return [
    if (byWords != null && byWords.missesTheTitle)
      l10n.searchNoResultsFor(byWords.words)
    else if (found.isNotEmpty)
      l10n.searchSectionResults(found.length),
    ...told,
    if (found.isEmpty && told.isEmpty) l10n.noSubtitlesFoundTryAnother,
  ].join('\n');
}

/// What is said of [faults]: of those alone that a person can do something
/// about. A key that is refused looks like a service that has nothing. For the
/// others the text for "nothing found" already names the connection.
List<String> _toldOf(
  Iterable<SubtitleSourceFault> faults,
  AppLocalizations l10n,
) => [
  for (final fault in faults)
    if (fault.needsPerson) _textOf(fault, l10n),
];

String _textOf(SubtitleSourceFault fault, AppLocalizations l10n) =>
    switch (fault.why) {
      ServiceRefused(why: ServiceRefusal.signIn) =>
        l10n.playerSubtitleSignInRefused(
          fault.source,
          l10n.settings,
          l10n.accounts,
        ),
      ServiceRefused() => l10n.playerSubtitleKeyRefused(
        fault.source,
        l10n.settings,
        l10n.accounts,
      ),
      final ServiceNotChecked silent => serviceSilentText(
        l10n,
        fault.source,
        silent,
      ),
      ServiceAccepted() => l10n.playerPanelSubtitleFailed,
    };

/// What the rows of [found] are known by. Two sources may give one id, and a
/// source may give a file twice.
List<String> resultRows(List<OnlineSubtitle> found) {
  final seen = <String, int>{};
  return [
    for (final OnlineSubtitle(:source, :id) in found)
      switch (seen.update('$source.$id', (n) => n + 1, ifAbsent: () => 1)) {
        1 => '$source.$id',
        final n => '$source.$id.$n',
      },
  ];
}

/// What is said over results that aren't what was asked for. An id that missed
/// leaves those of the same title. A whole season's are other news: people have
/// to find their own episode among them. It is said only where a name has the title:
/// a source that doesn't know that gives the files of another one.
String? _noteOf(
  SubtitleSearchMode mode,
  FoundByWords? byWords,
  AppLocalizations l10n,
) => switch (mode) {
  _ when byWords != null && byWords.missesTheTitle => l10n.searchNoResultsFor(
    byWords.words,
  ),
  SubtitleSearchMode.byId || SubtitleSearchMode.byTitle => null,
  SubtitleSearchMode.byTitleAfterIdMiss => l10n.subtitleSearchTitleFallback,
  SubtitleSearchMode.bySeasonAfterEpisodeMiss =>
    byWords?.hasTheTitle ?? true ? l10n.subtitleSearchSeasonFallback : null,
};
