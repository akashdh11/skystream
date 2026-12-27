import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        InputModality,
        NfContext,
        NfIconButton,
        NfIcons,
        NfSkeleton,
        NfTextField,
        afterFrameFocus;
import 'package:sky_data/sky_data.dart' show PrefKeys;

import '../../../../../common/data/data_providers.dart'
    show preferencesProvider;
import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilter, SourceFilterStrip;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/subtitle_languages_provider.dart';
import '../../../application/subtitle_search_provider.dart';
import '../../../domain/entity/subtitle_model.dart' show OnlineSubtitle;
import '../../../domain/subtitle_search_target.dart';
import '../../../domain/subtitle_source_fault.dart';
import '../../view_models/player_subtitle_search.dart';
import 'panel_host.dart';
import 'panel_row_tile.dart' show PanelRowLook;
import 'panel_rows.dart';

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
/// under the others, and nothing that a person looks at moves. Of what words found
/// the files of other titles stand last ([FoundNames]).
class SubtitleSearchPage extends ConsumerStatefulWidget {
  const SubtitleSearchPage(this.panel, {super.key, required this.onFound});

  final PanelHost panel;
  final SubtitleFound onFound;

  @override
  ConsumerState<SubtitleSearchPage> createState() => _SubtitleSearchPageState();
}

class _SubtitleSearchPageState extends ConsumerState<SubtitleSearchPage> {
  static const String _id = 'player.panel.search';
  static const String _all = 'all';
  static const String _languageList = 'languages';

  /// What plays.
  late SubtitleSearchTarget? _target =
      widget.panel.parts.data.value.subtitleTarget;
  late final TextEditingController _text = TextEditingController(
    text: _target?.title ?? '',
  );
  late final bool _opensById = searchesById(_target, _text.text);

  /// What was searched in before, the last one first.
  late List<String> _searched;

  /// Whether all languages are listed, in the place of what was found.
  bool _choosing = false;

  /// What the chips offer, and what is searched in.
  List<String> _languages = const [];
  late String _language;

  final FocusNode _field = FocusNode(debugLabel: '$_id.field');
  final FocusNode _button = FocusNode(debugLabel: '$_id.go');

  /// Round the results.
  final FocusNode _list = FocusNode(debugLabel: '$_id.list');

  /// The rows of the result that is being fetched, and of the last one that
  /// couldn't be used, with what its source said of it.
  String? _loading;
  String? _failed;
  SubtitleSourceFault? _failure;

  /// How many searches there were: each has a list of its own.
  int _searches = 0;

  @override
  void initState() {
    super.initState();
    _searched = [
      ...?ref
          .read(preferencesProvider)
          .peek(PrefKeys.playerSubtitleSearchLanguages)
          ?.split(','),
    ];
    widget.panel.parts.data.addListener(_onData);
    widget.panel.stepBack = _stopChoosing;
    // A provider can't change while the tree is built.
    if (_opensById) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_languages.isNotEmpty) return;
    // What the film's own subtitle is looked for in first.
    final preferred = ref.read(subtitleLanguagesProvider).firstOrNull ?? 'en';
    _languages = searchLanguages(
      preferred: preferred,
      app: Localizations.localeOf(context).languageCode,
      searched: _searched,
    );
    _language = _searched.where(_languages.contains).firstOrNull ?? preferred;
  }

  @override
  void dispose() {
    widget.panel.parts.data.removeListener(_onData);
    widget.panel.stepBack = null;
    _text.dispose();
    _field.dispose();
    _button.dispose();
    _list.dispose();
    super.dispose();
  }

  /// The film may go on into the next episode, or be another one. What was found
  /// is for the one before, and so is a file that is still on its way.
  void _onData() {
    final before = _target;
    final now = widget.panel.parts.data.value.subtitleTarget;
    // Null while nobody knows yet what comes.
    if (now == null || now == before) return;
    _target = now;
    // Words that a person wrote stay.
    if (_text.text.trim() == (before?.title.trim() ?? '')) {
      _text.text = now.title;
    }
    if (_searches == 0 && !searchesById(now, _text.text)) return;
    _leaveList();
    _search();
  }

  void _search() {
    // A keyboard on the screen would stay over what is found.
    if (_field.hasFocus && !InputModality.of(context).focusVisible) {
      _field.unfocus();
    }
    final text = _text.text.trim();
    final target = _target;
    final byId = searchesById(target, text);
    if (text.isEmpty && !byId) return;
    _names.ask(text, isFilm: target?.isFilm);
    setState(() {
      _searches++;
      _loading = _failed = _failure = null;
      _choosing = false;
    });
    unawaited(
      ref
          .read(subtitleSearchProvider.notifier)
          .search(
            query: text,
            imdbId: byId ? target?.imdbId : null,
            tmdbId: byId ? target?.tmdbId : null,
            // Other words for a series are still for this episode of it.
            season: target?.season,
            episode: target?.episode,
            isFilm: target?.isFilm,
            language: _language,
          ),
    );
  }

  /// The keyboard's own key for it, or a TV's entry, which is gone by then.
  void _submit(String _) {
    _search();
    // A keyboard would be left with the focus nowhere.
    if (InputModality.of(context).focusVisible) _button.requestFocus();
  }

  void _toggle(SourceFilter chip) {
    if (chip.name != _all) return _searchIn(chip.name);
    if (_stopChoosing()) return;
    // A keyboard on the screen would cover them.
    if (!InputModality.of(context).focusVisible) _field.unfocus();
    setState(() => _choosing = true);
    if (InputModality.of(context).focusVisible) {
      FocusEngine.of(context).requestEntry('player.panel.$_languageList');
    }
  }

  /// Back from the languages to what was found. Says whether they were there.
  bool _stopChoosing() {
    if (!_choosing) return false;
    _leaveList();
    setState(() => _choosing = false);
    return true;
  }

  /// Before what stands under the languages goes: a focus in it comes to them,
  /// once they show which one is searched in. It is let go first, or the engine
  /// finds the stop beside the one that goes.
  void _leaveList() {
    if (!_list.hasFocus) return;
    FocusManager.instance.primaryFocus?.unfocus();
    afterFrameFocus(() {
      if (mounted) FocusEngine.of(context).requestEntry('$_id.strip');
    }, requestFrame: true);
  }

  void _searchIn(String language) {
    _stopChoosing();
    if (language == _language) return;
    setState(() {
      _language = language;
      // Those that are there stay where they are.
      if (!_languages.contains(language)) {
        _languages = [..._languages, language];
      }
    });
    _searched = searchedLanguages(_searched, language);
    unawaited(
      ref
          .read(preferencesProvider)
          .set(PrefKeys.playerSubtitleSearchLanguages, _searched.join(','))
          // One that isn't written down is chosen again, and no more.
          .onError((_, _) {}),
    );
    _search();
  }

  Future<void> _use(OnlineSubtitle subtitle, String row) async {
    if (_loading == row) return;
    final search = _searches;
    setState(() {
      _loading = row;
      _failed = _failure = null;
    });
    // Another one was pressed since, or another search made.
    bool isWanted() => mounted && _loading == row && _searches == search;
    var taken = false;
    SubtitleSourceFault? failure;
    try {
      final path = await ref
          .read(subtitleSearchProvider.notifier)
          .downloadAndPrepare(
            subtitle,
            // They choose the file out of a whole season's.
            season: _target?.season,
            episode: _target?.episode,
            frameRate: widget.panel.parts.playback.filmFrameRate,
          );
      if (!isWanted()) return;
      taken =
          path != null &&
          await widget.onFound(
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
    if (taken) return widget.panel.closePage();
    setState(() {
      _loading = null;
      _failed = row;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Heard while the languages are there too: nobody else keeps what was found.
    final found = ref.watch(subtitleSearchProvider);
    final chips = widget.panel.chips;
    final gap = context.nf.spacing.s8;
    // Its focus comes to the languages where it searches by itself, one press
    // over what it finds; else to what a person does next.
    return FocusGroup(
      id: '$_id.around',
      kind: FocusGroupKind.grid,
      entry: FocusEntry.first,
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                chips.left,
                widget.panel.padding.top,
                chips.right,
                0,
              ),
              child: FocusGroup(
                id: '$_id.head',
                kind: FocusGroupKind.grid,
                entry: FocusEntry.first,
                order: _opensById ? 1 : 0,
                child: _head(l10n, gap),
              ),
            ),
            // Between a keyboard and the top of a phone that is held sideways
            // there is room for what is written, and for little else.
            if (MediaQuery.viewInsetsOf(context).bottom == 0 ||
                box.maxHeight > 240)
              Padding(
                padding: chips,
                child: FocusGroup(
                  id: '$_id.strip',
                  kind: FocusGroupKind.row,
                  order: _opensById ? 0 : 1,
                  child: SourceFilterStrip(
                    id: '$_id.language',
                    single: true,
                    filled: true,
                    filters: [
                      for (final code in _languages)
                        SourceFilter(
                          name: code,
                          label: searchLanguageName(code),
                          selected: code == _language && !_choosing,
                        ),
                      SourceFilter(
                        name: _all,
                        label: l10n.playerSearchAllLanguages,
                        selected: _choosing,
                      ),
                    ],
                    onToggle: _toggle,
                  ),
                ),
              ),
            Expanded(
              child: FocusGroup(
                id: '$_id.list',
                kind: FocusGroupKind.list,
                entry: FocusEntry.first,
                order: 2,
                child: Focus(
                  focusNode: _list,
                  canRequestFocus: false,
                  skipTraversal: true,
                  includeSemantics: false,
                  child: _choosing ? _allLanguages() : _results(l10n, found),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _head(AppLocalizations l10n, double gap) {
    // Nothing to search for yet: that comes first.
    final isEmpty = _target?.title.trim().isEmpty ?? true;
    return Row(
      children: [
        Expanded(
          child: NfTextField(
            controller: _text,
            filled: true,
            hint: l10n.searchSubtitleNameHint,
            clearLabel: MaterialLocalizations.of(context).clearButtonTooltip,
            textInputAction: TextInputAction.search,
            onSubmitted: _submit,
            focusNode: _field,
            stopId: '$_id.field',
            order: isEmpty ? 0 : 1,
          ),
        ),
        SizedBox(width: gap),
        NfIconButton(
          icon: NfIcons.search,
          tooltip: l10n.search,
          onPressed: _search,
          focusNode: _button,
          stopId: '$_id.go',
          order: isEmpty ? 1 : 0,
        ),
      ],
    );
  }

  Widget _allLanguages() => PanelRows<String>(
    key: const ValueKey(_languageList),
    panel: widget.panel,
    id: _languageList,
    content: languagesContent(_language),
    onPress: _searchIn,
  );

  Widget _results(
    AppLocalizations l10n,
    AsyncValue<List<OnlineSubtitle>?> found,
  ) {
    final list = found.isLoading ? null : found.value;
    // A screen reader hears what came of a search and of a pick. Where there are
    // no rows that is all there is to read.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: _news(l10n, found),
      child: ExcludeSemantics(
        excluding: list == null || list.isEmpty,
        child: found.isLoading
            ? _Coming(widget.panel.padding)
            : _rows(l10n, list, found.error),
      ),
    );
  }

  String _news(AppLocalizations l10n, AsyncValue<List<OnlineSubtitle>?> found) {
    if (found.isLoading || _loading != null) return l10n.loading;
    if (_failed != null) return failedLine(_failure, l10n);
    if (found.error case final error?) {
      return l10n.subtitleSearchFailed('$error');
    }
    return switch (found.value) {
      null => l10n.subtitleSearchPrompt,
      final list => _told.of(list, _faults, l10n, byWords: _byWords(list)),
    };
  }

  final SearchNews _told = SearchNews();
  final FoundNames _names = FoundNames();

  FoundByWords? _byWords(List<OnlineSubtitle>? list) => _names.of(list, _mode);

  /// Always that of the search whose results are there.
  SubtitleSearchMode get _mode =>
      ref.read(subtitleSearchProvider.notifier).lastMode;

  /// Always those of the search whose results are there.
  List<SubtitleSourceFault> get _faults =>
      ref.read(subtitleSearchProvider.notifier).lastFaults;

  Widget _rows(
    AppLocalizations l10n,
    List<OnlineSubtitle>? list,
    Object? error,
  ) => PanelRows<OnlineSubtitle>(
    key: ValueKey(_searches),
    panel: widget.panel,
    id: 'results',
    content: resultsContent(
      list,
      l10n,
      mode: _mode,
      byWords: _byWords(list),
      faults: _faults,
      late: ref.read(subtitleSearchProvider.notifier).lateFaults,
      loading: _loading,
      failed: _failed,
      failure: _failure,
      unable: error,
    ),
    onPress: (subtitle) =>
        unawaited(_use(subtitle, resultRows(list!)[list.indexOf(subtitle)])),
  );
}

/// Results that haven't come yet: a few rows that stand still, over a film that
/// goes on.
class _Coming extends StatelessWidget {
  const _Coming(this.padding);

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final look = PanelRowLook(context.nf, AppLocalizations.of(context)!);
    // As many as fit, and no list to scroll.
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topCenter,
        maxHeight: double.infinity,
        child: Padding(
          padding: padding,
          child: LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (title, line) in const [
                  (.8, .35),
                  (.65, .3),
                  (.75, .35),
                  (.55, .25),
                  (.7, .3),
                ])
                  Padding(
                    padding: look.padding.add(
                      EdgeInsets.only(bottom: look.gap),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NfSkeleton.text(width: box.maxWidth * title),
                        SizedBox(height: look.underNote),
                        NfSkeleton.text(
                          width: box.maxWidth * line,
                          caption: true,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
