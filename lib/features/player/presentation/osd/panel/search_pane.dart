import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValueExtensions;
import 'package:sky_data/sky_data.dart' show PrefKeys;

import '../../../../../common/data/data_providers.dart'
    show preferencesProvider;
import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilter;
import '../../../application/subtitle_languages_provider.dart';
import '../../../application/subtitle_search_provider.dart';
import '../../../domain/entity/subtitle_model.dart' show OnlineSubtitle;
import '../../../domain/subtitle_search_target.dart';
import '../../../domain/subtitle_source_fault.dart';
import '../../view_models/player_panel_model.dart';
import '../../view_models/player_subtitle_search.dart';
import 'panel_face.dart';
import 'panel_pane.dart';

/// Takes a file that was found and fetched, and says whether it could be used.
typedef SubtitleFound = Future<bool> Function(
  Uri file, {
  String? label,
  String? language,
});

/// The search for subtitles online: a page of the Subtitles tab.
///
/// Where the ids of what plays are known it searches as it opens. A title alone
/// is a guess, a file's name often, and waits for a person.
///
/// The results stand in the order they come. A source that is late adds its own
/// under the others, and so what is said of one that couldn't be asked: nothing
/// that a person looks at moves. Of what words found the files of other titles stand
/// last ([FoundNames]).
final class SearchPane extends ContentPane<OnlineSubtitle> {
  SearchPane(super.desk, {required this._onFound}) {
    // It lives for as long as somebody listens.
    followProvider(subtitleSearchProvider);
    desk.parts.data.addListener(_onData);
    if (_opensById) _search();
  }

  final SubtitleFound _onFound;

  /// What plays.
  late SubtitleSearchTarget? _target = desk.parts.data.value.subtitleTarget;
  late String _text = _target?.title ?? '';
  late int _caret = _text.length;
  late final bool _opensById = searchesById(_target, _text);

  /// What was searched in before, the last one first.
  late List<String> _searched = [
    ...?desk.app
        .read(preferencesProvider)
        .peek(PrefKeys.playerSubtitleSearchLanguages)
        ?.split(','),
  ];

  /// What the film's own subtitle is looked for in first.
  late final String _preferred =
      desk.app.read(subtitleLanguagesProvider).firstOrNull ?? 'en';

  /// What the chips offer, and what is searched in.
  late List<String> _languages = searchLanguages(
    preferred: _preferred,
    app: l10n.localeName.split('_').first,
    searched: _searched,
  );
  late String _language =
      _searched.where(_languages.contains).firstOrNull ?? _preferred;

  /// The rows of the result that is being fetched, and of the last one that
  /// couldn't be used, with what its source said of it.
  String? _loading;
  String? _failed;
  SubtitleSourceFault? _failure;

  /// How many searches there were: each has a list of its own.
  int _searches = 0;

  static const _all = 'all';

  @override
  String get title => l10n.searchSubtitlesOnline;

  @override
  Object get list => _searches;

  @override
  PanelStop get opensAt => _opensById
      ? PanelStop.chips
      : _text.trim().isEmpty
      ? PanelStop.field
      : PanelStop.go;

  /// The film may go on into the next episode, or be another one. What was found
  /// is for the one before, and so is a file that is still on its way.
  void _onData() {
    final before = _target;
    final now = desk.parts.data.value.subtitleTarget;
    // Null while nobody knows yet what comes.
    if (now == null || now == before) return;
    _target = now;
    // Words that a person wrote stay.
    if (_text.trim() == (before?.title.trim() ?? '')) {
      _text = now.title;
      _caret = _text.length;
      changed();
    }
    if (_searches > 0 || searchesById(now, _text)) _search();
  }

  // The words.

  @override
  PanelField get field => PanelField(
    text: _text,
    caret: _caret,
    hint: l10n.searchSubtitleNameHint,
    go: l10n.search,
  );

  @override
  void type(String text, int caret) {
    _text = text;
    _caret = caret;
    changed();
  }

  @override
  void submit() => _search();

  void _search() {
    final text = _text.trim();
    final byId = searchesById(_target, text);
    if (text.isEmpty && !byId) return;
    _names.ask(text, isFilm: _target?.isFilm);
    _searches++;
    _loading = _failed = _failure = null;
    changed();
    unawaited(
      desk.app
          .read(subtitleSearchProvider.notifier)
          .search(
            query: text,
            imdbId: byId ? _target?.imdbId : null,
            tmdbId: byId ? _target?.tmdbId : null,
            // Other words for a series are still for this episode of it.
            season: _target?.season,
            episode: _target?.episode,
            isFilm: _target?.isFilm,
            language: _language,
          ),
    );
  }

  // The languages.

  @override
  bool get isSingle => true;

  @override
  List<SourceFilter> get filters => [
    for (final code in _languages)
      SourceFilter(
        name: code,
        label: searchLanguageName(code),
        selected: code == _language,
      ),
    SourceFilter(name: _all, label: l10n.playerSearchAllLanguages),
  ];

  @override
  void toggle(SourceFilter filter) => filter.name == _all
      ? desk.openPage(LanguagesPane(desk, _language, onPick: _searchIn))
      : _searchIn(filter.name);

  void _searchIn(String language) {
    if (language == _language) return;
    _language = language;
    // Those that are there stay where they are.
    if (!_languages.contains(language)) _languages = [..._languages, language];
    _searched = searchedLanguages(_searched, language);
    unawaited(
      desk.app
          .read(preferencesProvider)
          .set(PrefKeys.playerSubtitleSearchLanguages, _searched.join(','))
          // One that isn't written down is chosen again, and no more.
          .onError((_, _) {}),
    );
    _search();
  }

  // What was found.

  final SearchNews _told = SearchNews();
  final FoundNames _names = FoundNames();

  /// Always that of the search whose results are there.
  SubtitleSearchMode get _mode =>
      desk.app.read(subtitleSearchProvider.notifier).lastMode;

  @override
  String? get news =>
      super.news ??
      switch (desk.app.read(subtitleSearchProvider).value) {
        final found? => _told.of(
          found,
          _faults,
          l10n,
          byWords: _names.of(found, _mode),
        ),
        null => null,
      };

  /// Always those of the search whose results are there.
  List<SubtitleSourceFault> get _faults =>
      desk.app.read(subtitleSearchProvider.notifier).lastFaults;

  @override
  PaneRows build() {
    if (desk.app.read(subtitleSearchProvider).isLoading) {
      return const PaneRows([], alone: [PanelComing()]);
    }
    return super.build();
  }

  @override
  PanelContent<OnlineSubtitle> content() {
    final found = desk.app.read(subtitleSearchProvider);
    return resultsContent(
      found.value,
      l10n,
      mode: _mode,
      byWords: _names.of(found.value, _mode),
      faults: _faults,
      late: desk.app.read(subtitleSearchProvider.notifier).lateFaults,
      loading: _loading,
      failed: _failed,
      failure: _failure,
      unable: found.error,
    );
  }

  @override
  void ask(OnlineSubtitle does) {
    final list = desk.app.read(subtitleSearchProvider).value!;
    unawaited(_use(does, resultRows(list)[list.indexOf(does)]));
  }

  Future<void> _use(OnlineSubtitle subtitle, String row) async {
    if (_loading == row) return;
    final search = _searches;
    _loading = row;
    _failed = _failure = null;
    changed();
    // Another one was pressed since, or another search made.
    bool isWanted() => !isDisposed && _loading == row && _searches == search;
    var isTaken = false;
    SubtitleSourceFault? failure;
    try {
      final path = await desk.app
          .read(subtitleSearchProvider.notifier)
          .downloadAndPrepare(
            subtitle,
            // They choose the file out of a whole season's.
            season: _target?.season,
            episode: _target?.episode,
            frameRate: desk.parts.playback.filmFrameRate,
          );
      if (!isWanted()) return;
      isTaken =
          path != null &&
          await _onFound(
            Uri.file(path),
            label: subtitle.name.isEmpty ? null : subtitle.name,
            language: subtitle.language,
          );
    } on SubtitleSourceFault catch (fault) {
      failure = fault;
    } on Object {
      // Whatever it was, the row says that it didn't work.
    }
    if (!isWanted()) return;
    if (isTaken) return desk.closePage(this);
    _loading = null;
    _failed = row;
    _failure = failure;
    changed();
  }

  @override
  void dispose() {
    desk.parts.data.removeListener(_onData);
    super.dispose();
  }
}

/// All the languages there are to search in, [_now] being the one that is.
final class LanguagesPane extends ContentPane<String> {
  LanguagesPane(super.desk, this._now, {required this._onPick});

  final String _now;
  final void Function(String code) _onPick;

  @override
  String get title => l10n.playerSearchAllLanguages;

  @override
  PanelContent<String> content() => languagesContent(_now);

  @override
  void ask(String does) {
    desk.closePage(this);
    _onPick(does);
  }
}
