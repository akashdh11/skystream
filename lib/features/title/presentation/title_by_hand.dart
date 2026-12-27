import 'dart:async' show Timer, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FormFactor, NfToast, NfToastKind, NfToasts, showNfMenu;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListOrigin, ProviderOrigin, SavedOrigin, StremioOrigin, TmdbOrigin;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/title/application/other_player.dart'
    show otherPlayerProvider;
import 'package:skystream/features/title/application/several_downloads.dart'
    show episodesToSave;
import 'package:skystream/features/title/application/title_marks.dart'
    show MarkOutcome, MarksNotSaved;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberOf;
import 'package:skystream/features/title/application/title_selection.dart'
    show SelectAll, SelectNothing;
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/presentation/download_control.dart';
import 'package:skystream/features/title/presentation/download_press.dart'
    show episodesDownloadPressedProvider;
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/episode_menu.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/selection_bar.dart';
import 'package:skystream/features/title/presentation/title_words.dart'
    show seasonTextsOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How long a season may take that is wanted for a mark before the episode's card
/// says what it waits for.
const Duration _quietWait = Duration(milliseconds: 500);

/// What a person does with a series' episodes by hand on its page, but play them
/// (plan 4E, Tasks 4E-3 and 4E-4).
///
/// ## Marks
///
/// Every episode has a menu ([episodeActionsOf]), which can mark it as watched,
/// with all before it, or take its mark off. The last change can be taken back for
/// as long as the page is open: by the toast that says it, by the button beside
/// "Episodes", and by the keys that undo on the system, Ctrl or ⌘ + Z (4E-R2a).
///
/// ## Selecting
///
/// From the button beside "Episodes", or from an episode's menu, a press ticks an
/// episode, and the bar ([selectionToolbar]) marks all that are ticked, or saves
/// them. Back, Esc and the page's own arrow end that before they leave the page
/// ([handled]).
mixin EpisodesByHand<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The page.
  TitlePageKey get page;

  /// Whether the focus shows, and is on the page.
  bool get showsFocus;

  /// Plays [episode], which was pressed.
  void playEpisode(Episode episode);

  /// Whether a press on [episode] plays it, rather than opening its links.
  bool playsEpisode(Episode episode);

  /// Opens the links that the add-ons have for [episode].
  void openLinksOf(Episode episode);

  /// Whether an episode's menu is open: one at a time.
  bool _menuOpen = false;

  late final _toasts = MarkToasts(ref.read(page.marks.notifier));

  /// Opens the menu of the episode that looks like [look], at [at] or under what
  /// has the focus, and does what is picked. Nothing once the page has gone.
  /// While episodes are selected it is the menu of those.
  Future<void> openMenu(EpisodeLook look, Offset? at) async {
    final load = ref.read(page.load);
    if (_menuOpen || load is! TitleLoaded) return;
    if (ref.read(page.selecting) != null) return _openSelectionMenu(at);
    final EpisodeLook(:episode) = look;
    final marks = ref.read(page.marks.notifier);
    final l10n = AppLocalizations.of(context)!;
    final name = episodeMenuNameOf(
      look.shown,
      l10n,
      season: seasonNumberOf(load.title, episode),
    );
    final EpisodeAction? picked;
    _menuOpen = true;
    try {
      picked = await showNfMenu(
        context,
        title: inOwnDirection(context, name.title),
        subtitle: switch (name.subtitle) {
          final said? => inOwnDirection(context, said),
          null => null,
        },
        at: at,
        actions: episodeActionsOf(
          look,
          l10n,
          origin: load.title.origin,
          plays: playsEpisode(episode),
          finds: switch (load.title.origin) {
            TmdbOrigin() || AniListOrigin() => ref.read(page.finders).mayFind,
            // Its panel says that nobody is on, and leads to who can be.
            ProviderOrigin() || StremioOrigin() => true,
            // Nobody can be asked, and what is saved plays.
            SavedOrigin() => false,
          },
          // As Play says it: another player may start at 0:00.
          resumes:
              (ref.read(otherPlayerProvider)?.takesPlace ?? true) &&
              ref.read(page.watch)?.resumeIn(episode) != null,
          hasUnwatchedBefore: marks.hasUnwatchedBefore(episode),
          download: ref.read(page.saves)?.shownOf(episode, isOut: look.isOut),
        ),
      );
    } finally {
      _menuOpen = false;
    }
    if (picked == null || !mounted) return;
    switch (picked) {
      case EpisodeAction.press:
        playEpisode(episode);
      case EpisodeAction.searchAddons:
        openLinksOf(episode);
      case EpisodeAction.watched:
        _say(await marks.mark([episode], watched: true));
      case EpisodeAction.unwatched:
        _say(await marks.mark([episode], watched: false));
      case EpisodeAction.watchedUpTo:
        final outcome = await marks.markUpTo(
          episode,
          onAsk: (season) => _waitFor(season, episode),
        );
        _endWait(episode);
        _say(outcome);
      case EpisodeAction.download:
        pressDownload(context, ref, page, episode);
      case EpisodeAction.select:
        ref.read(page.selecting.notifier).start(from: episode);
    }
  }

  /// Opens the menu of the episodes that are selected.
  Future<void> _openSelectionMenu(Offset? at) async {
    final selection = ref.read(page.selecting)!;
    final l10n = AppLocalizations.of(context)!;
    final SelectionAction? picked;
    _menuOpen = true;
    try {
      picked = await showNfMenu(
        context,
        title: l10n.titleSelectedCount(selection.count),
        at: at,
        actions: selectionActionsOf(
          _selectsNow(),
          l10n,
          hasSome: selection.count > 0,
          saves: savesOn(ref.read, page),
        ),
      );
    } finally {
      _menuOpen = false;
    }
    if (picked == null || !mounted) return;
    switch (picked) {
      case SelectionAction.all:
        _selectAll();
      case SelectionAction.watched:
        await _markSelected(watched: true);
      case SelectionAction.unwatched:
        await _markSelected(watched: false);
      case SelectionAction.download:
        _saveSelected();
      case SelectionAction.end:
        _endSelecting();
    }
  }

  SelectAll _selectsNow() {
    final selection = ref.read(page.selecting);
    final seasons = ref.read(page.seasons);
    final shelf = ref.read(page.shelf);
    return selection == null || seasons == null || shelf == null
        ? const SelectNothing()
        : SelectAll.of(selection, seasons: seasons, shelf: shelf);
  }

  /// A press on [episode]: it plays, and while episodes are selected it is
  /// ticked, or with Shift down all from the last one pressed to it.
  void pressEpisode(Episode episode) {
    final selecting = page.selecting;
    if (ref.read(selecting) == null) {
      final isSecond =
          FormFactor.of(context).isTv &&
          ref.read(titleSecondPressProvider(page)).isResting;
      return isSecond ? null : playEpisode(episode);
    }
    final notifier = ref.read(selecting.notifier);
    HardwareKeyboard.instance.isShiftPressed
        ? unawaited(_sayMissing(notifier.reach(episode)))
        : notifier.toggle(episode);
  }

  /// The button over the episodes: it begins to select, and ends it.
  void pressSelect() {
    final selecting = page.selecting;
    if (ref.read(selecting) != null) return _endSelecting();
    ref.read(selecting.notifier).start();
    if (showsFocus) _focusEpisodes();
  }

  void _selectAll() =>
      unawaited(_sayMissing(ref.read(page.selecting.notifier).all()));

  /// Says which season was needed to select more and didn't come, if one is.
  Future<void> _sayMissing(Future<int?> season) async {
    final missing = await season;
    if (missing == null || !mounted) return;
    NfToasts.of(context).show(
      NfToast(
        AppLocalizations.of(context)!.titleSelectNoSeason(_seasonText(missing)),
        kind: NfToastKind.error,
      ),
    );
  }

  bool _isMarking = false;

  /// Marks the episodes that are selected, which ends that. When it can't be
  /// saved they stay selected.
  Future<void> _markSelected({required bool watched}) async {
    final selected = ref.read(page.selecting)?.episodes;
    if (_isMarking || selected == null || selected.isEmpty) return;
    _isMarking = true;
    final MarkOutcome outcome;
    try {
      outcome = await ref
          .read(page.marks.notifier)
          .mark(selected, watched: watched);
    } finally {
      _isMarking = false;
    }
    if (!mounted) return;
    if (outcome is! MarksNotSaved) _endSelecting();
    _say(outcome);
  }

  /// Saves the episodes that are selected, but for those that are saved, on their
  /// way or not out yet (4E-R5). They stay selected until the first has begun.
  void _saveSelected() {
    final selection = ref.read(page.selecting);
    final seasons = ref.read(page.seasons), saves = ref.read(page.saves);
    if (selection == null || seasons == null || saves == null) return;
    final episodes = episodesToSave(
      selection,
      seasons: seasons,
      saves: saves,
      now: clock.now(),
    ).toList();
    if (episodes.isEmpty) return;
    // Download goes off with the last that can be saved, under the panel that
    // lies over it, and the focus leaves it before this ends.
    final wasInBar = _isInBar;
    ref.read(episodesDownloadPressedProvider)(
      context,
      page,
      episodes,
      onBegun: () {
        if (mounted) _endSelecting(wasInBar: wasInBar);
      },
    );
  }

  bool get _isInBar =>
      stopIdOf(FocusManager.instance.primaryFocus)
          ?.startsWith('$selectionBar.') ??
      false;

  /// Ends selecting. Where the focus is in the bar, which goes with it, or
  /// [wasInBar] as this was pressed, it goes to the episode that had it last.
  void _endSelecting({bool wasInBar = false}) {
    if (wasInBar || _isInBar) {
      ref.read(titleSecondPressProvider(page)).begin();
      _focusEpisodes();
    }
    ref.read(page.selecting.notifier).end();
  }

  void _focusEpisodes() =>
      FocusEngine.of(context).requestEntry('title-episodes');

  void _say(MarkOutcome outcome) {
    if (!mounted) return;
    _toasts.say(
      outcome,
      context,
      isTv: FormFactor.of(context).isTv,
      seasonText: _seasonText,
    );
  }

  /// What the page calls [season]: "Season 3", or its name.
  String _seasonText(int season) {
    final load = ref.read(page.load);
    final title = load is TitleLoaded ? load.title : null;
    return seasonTextsOf(
      [season],
      AppLocalizations.of(context)!,
      sent: title?.item.seasonNames ?? const [],
      facts: title?.facts?.seasons ?? const [],
    )[season]!;
  }

  /// What an episode waits for before it is marked, for its card, once it has
  /// taken [_quietWait].
  final waits = ValueNotifier<EpisodeWait?>(null);
  ({Episode episode, int season})? _wanted;
  Timer? _waitTimer;

  void _waitFor(int season, Episode episode) {
    if (!mounted) return;
    _wanted = (episode: episode, season: season);
    if (waits.value != null) return _tellWait();
    _waitTimer ??= Timer(_quietWait, _tellWait);
  }

  void _tellWait() {
    final (:episode, :season) = _wanted!;
    waits.value = (
      episode: episode,
      words: AppLocalizations.of(context)!
          .titleLoadingSeason(_seasonText(season)),
    );
  }

  void _endWait(Episode episode) {
    if (!mounted || !identical(_wanted?.episode, episode)) return;
    _waitTimer?.cancel();
    _waitTimer = null;
    _wanted = null;
    waits.value = null;
  }

  /// Takes the last marks back.
  void undo() => unawaited(_toasts.undo(context));

  /// The bar that says what is ticked and does something with it. It is empty
  /// while nobody selects.
  Widget get selectionToolbar => SelectionBar(
    page: page,
    seasonText: _seasonText,
    onAll: _selectAll,
    onMark: (watched) => unawaited(_markSelected(watched: watched)),
    onSave: _saveSelected,
    onEnd: _endSelecting,
  );

  bool get _canUndo => mounted && ref.read(page.marks) != null;
  bool get _canSelectAll => mounted && ref.read(page.selecting) != null;

  /// [child], the page, with the keys for all of this: the system's own for Undo
  /// and for Select all, and Back, which ends selecting first.
  Widget handled(Widget child) => Actions(
    // Flutter's own keys for them, on each system. A text field's are its own.
    actions: {
      UndoTextIntent: _WhileAction<UndoTextIntent>(() => _canUndo, undo),
      SelectAllTextIntent: _WhileAction<SelectAllTextIntent>(
        () => _canSelectAll,
        _selectAll,
      ),
    },
    child: Consumer(
      builder: (context, ref, child) {
        // Asked with what was watched, so that the first card that shows says
        // whether it is saved. Never built again for it.
        ref.watch(page.saves.select((_) => null));
        return PopScope(
          canPop: ref.watch(page.selecting.select((it) => it == null)),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _endSelecting();
          },
          child: child!,
        );
      },
      child: child,
    ),
  );

  /// Undo and Select all while nothing has the focus, as after a press of the
  /// mouse: Flutter hands a key to what has it and what is round that, and then
  /// the page isn't.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !(_canUndo || _canSelectAll)) return false;
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null && focused is! FocusScopeNode ||
        !FocusEngine.of(context).isShown(ModalRoute.of(context))) {
      return false;
    }
    final isApple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    bool isKey(LogicalKeyboardKey key) => SingleActivator(
      key,
      control: !isApple,
      meta: isApple,
      includeRepeats: false,
    ).accepts(event, HardwareKeyboard.instance);
    if (_canUndo && isKey(LogicalKeyboardKey.keyZ)) {
      undo();
      return true;
    }
    if (_canSelectAll && isKey(LogicalKeyboardKey.keyA)) {
      _selectAll();
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _waitTimer?.cancel();
    waits.dispose();
    super.dispose();
  }
}

/// Does [_run] while [_isOn] says so. Else the keys go on.
class _WhileAction<T extends Intent> extends Action<T> {
  _WhileAction(this._isOn, this._run);

  final bool Function() _isOn;
  final VoidCallback _run;

  @override
  bool isEnabled(T intent) => _isOn();

  @override
  void invoke(T intent) => _run();
}
