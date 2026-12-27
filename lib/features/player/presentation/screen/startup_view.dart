import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfPickerOption,
        isActivationKey,
        showNfPicker;
import 'package:sky_core/sky_core.dart' show LaunchLogo;

import '../../../../common/sources/source_row.dart';
import '../../../../common/widgets/quiet_row.dart' show QuietRowLook;
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_notice.dart';
import '../../data/player_platform_service.dart' show PlayerFormFactor;
import '../../domain/torrent_files.dart' show TorrentFile;
import '../player_form_factor_scope.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart';
import '../view_models/small_window.dart';
import '../view_models/startup_model.dart';
import '../view_models/startup_places.dart';
import 'between_line.dart';
import 'player_bar_button.dart';
import 'player_look.dart';
import 'player_page_name.dart';
import 'startup_layout.dart';
import 'startup_rows.dart';
import 'startup_title.dart';
import 'startup_words.dart';
import 'tv_look_scale.dart';

/// What the player shows until there is a picture, and when nothing plays: a
/// [StartupModel] on the screen. Between two videos it is a line over the last
/// picture of the first ([BetweenLine]), unless somebody has to do something.
///
/// In the middle stands what opens, with what goes on under it, and the links stand
/// where the options panel has them over the film ([StartupPlaces]). They are the
/// way on: a press on one opens it at once.
class PlayerStartupView extends StatefulWidget {
  const PlayerStartupView({
    super.key,
    required this.title,
    required this.onPick,
    required this.onBack,
    this.locked = const AlwaysStoppedAnimation(false),
    this.episodeLine,
    this.logo,
    this.sourceName,
    this.status,
    this.detail,
    this.reason,
    this.attempt,
    this.rows = const [],
    this.currentIndex,
    this.failed = false,
    this.failure,
    this.onRetry,
    this.onDoubleClick,
    this.isTv = false,
    this.notice,
    this.check,
    this.onVerify,
    this.onExtensions,
    this.signInWanted = false,
    this.onSignIn,
    this.players = const [],
    this.refused,
    this.onElsewhere,
    this.files = const [],
    this.onFile,
    this.onHold,
    this.overPicture = false,
    this.inPip = false,
  });

  /// The name of the film, or of the series that the episode is from.
  final String title;

  /// "S1 E3 · Whiteout".
  final String? episodeLine;

  /// The title's logo, which stands for its name, where this device has it.
  final LaunchLogo? logo;

  // The facts, as [StartupFacts] tells of them.

  final String? sourceName;
  final String? status;
  final PlayerNotice? notice;
  final String? detail;
  final String? reason;
  final ({int index, int total})? attempt;
  final List<StartupRow> rows;
  final int? currentIndex;
  final bool failed;
  final PlayerFailure? failure;
  final List<StartupPlayer> players;
  final StartupRefused? refused;
  final StartupCheck? check;
  final bool signInWanted;
  final List<TorrentFile> files;
  final bool overPicture;

  /// Whether the app itself is the small window, as on Android: the system keeps
  /// every touch there, and its own Play tries again.
  final bool inPip;

  /// A link was pressed, by its place in [rows].
  final ValueChanged<int> onPick;
  final VoidCallback onBack;

  /// Whether the player's lock is on: see OpeningLock.
  final ValueListenable<bool> locked;

  /// Everything is to begin again. Null where it can't.
  final VoidCallback? onRetry;

  /// The page of the site that wants to see a person is to open.
  final VoidCallback? onVerify;

  /// The extensions in Settings are to open.
  final VoidCallback? onExtensions;

  /// The sign-in of the Wi-Fi is to open.
  final VoidCallback? onSignIn;

  /// The link is to open in another player, by the [StartupPlayer.id]. It
  /// answers whether that has it now: then no further press counts. Without this
  /// none of [players] is offered.
  final Future<bool> Function(String id)? onElsewhere;

  /// One of [files] was chosen.
  final ValueChanged<TorrentFile>? onFile;

  /// Somebody with a remote is choosing: no other link is to be tried until the
  /// next pick.
  final VoidCallback? onHold;

  /// Full screen or not. Null where there is no window for it.
  final VoidCallback? onDoubleClick;

  final bool isTv;

  /// The key of the row at [index].
  static Key rowKey(int index) => PlayerKeys.startupRow(index);

  @override
  State<PlayerStartupView> createState() => _PlayerStartupViewState();
}

class _PlayerStartupViewState extends State<PlayerStartupView> {
  // The names of the stops: the focus engine passes over a button without one.
  static const _backStop = 'player-startup-back';
  static String _stopOf(StartupAction action) =>
      'player-startup-${action.name}';

  /// The view itself, which has a TV's focus while there is nothing to press.
  final _self = FocusNode(debugLabel: 'player-startup');
  final _back = FocusNode(debugLabel: _backStop);
  final _buttons = {
    for (final action in StartupAction.values)
      action: FocusNode(debugLabel: _stopOf(action)),
  };
  final _rows = GlobalKey<StartupRowsState>();

  StartupModel? _model;

  /// Whether the viewer has moved in the list since the last pick.
  bool _held = false;

  /// What the focus is on by itself: nobody has moved it as long as it is there.
  FocusNode? _entered;

  /// Whether that has just gone, so that where the engine puts the focus next
  /// is nobody's choice.
  bool _lost = false;
  Timer? _settles;

  /// Whether that has changed while something was over the player.
  bool _due = false;

  /// Whether another player has been asked, and hasn't said that it can't.
  bool _handsOver = false;

  /// The parts of the view, each with what it was drawn from.
  final _parts = <Symbol, (Object, Widget)>{};

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refresh();
  }

  @override
  void didUpdateWidget(PlayerStartupView old) {
    super.didUpdateWidget(old);
    _refresh();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    _settles?.cancel();
    for (final node in [_self, _back, ..._buttons.values]) {
      node.dispose();
    }
    super.dispose();
  }

  // -------------------------------------------------------------- what there is

  DeviceClass _device() => widget.isTv
      ? DeviceClass.tv
      : switch (PlayerFormFactorScope.maybeOf(context)) {
          PlayerFormFactor.desktop => DeviceClass.desktop,
          PlayerFormFactor.tablet => DeviceClass.tablet,
          PlayerFormFactor.phone => DeviceClass.phone,
          _ =>
            MediaQuery.sizeOf(context).shortestSide >= 600
                ? DeviceClass.tablet
                : DeviceClass.phone,
        };

  void _refresh() {
    final view = widget;
    StartupModel model() => StartupModel.of(
      StartupFacts(
        sourceName: view.sourceName,
        status: view.status,
        notice: view.notice,
        detail: view.detail,
        reason: view.reason,
        attempt: view.attempt,
        rows: view.rows,
        currentIndex: view.currentIndex,
        failed: view.failed,
        failure: view.failure,
        players: view.onElsewhere == null ? const [] : view.players,
        refused: view.refused,
        canRetry: view.onRetry != null,
        check: view.check,
        signInWanted: view.signInWanted,
        files: view.files,
        held: _held,
        overPicture: view.overPicture,
      ),
      AppLocalizations.of(context)!,
      device: _device(),
    );
    final before = _model;
    var now = model();
    // Whoever was choosing has nothing to choose from any more.
    if (_held && !now.held) {
      _held = false;
      now = model();
    }
    _model = now;
    // A torrent's files for the links, or the other way about: every row goes.
    // That somebody went along the one list says nothing of the other.
    final relisted =
        before != null &&
        (before.phase == StartupPhase.choosing) !=
            (now.phase == StartupPhase.choosing);
    final lost = _lost = _loses(now, relisted: relisted);
    if (now.held) return;
    if (_due ||
        relisted ||
        now.entry != before?.entry ||
        now.full != before?.full) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _enter(anyway: relisted && lost),
      );
    }
  }

  void _set({required bool held}) {
    if (_held == held) return;
    setState(() {
      _held = held;
      _refresh();
    });
  }

  // ------------------------------------------------------------ a TV's focus

  bool get _tv => _model?.device == DeviceClass.tv;

  /// Whether a panel or a dialog over the player has the remote.
  bool get _covered => !(ModalRoute.of(context)?.isCurrent ?? true);

  /// Whether what has the focus goes as [now] is drawn. The engine then hands it
  /// to a neighbour that nobody chose.
  bool _loses(StartupModel now, {required bool relisted}) {
    if (!_tv || !_self.hasFocus || _self.hasPrimaryFocus) return false;
    for (final MapEntry(key: action, value: node) in _buttons.entries) {
      if (node.hasFocus) {
        return now.buttons.every((button) => button.action != action);
      }
    }
    return relisted || now.rows.isEmpty;
  }

  /// Puts the focus where [StartupModel.entry] says, unless somebody has moved
  /// it, or [anyway].
  void _enter({bool anyway = false}) {
    final model = _model;
    if (!mounted || model == null || !_tv || !model.full) return;
    // The page is told once it is on top again.
    _due = _covered;
    if (_due) return;
    final now = FocusManager.instance.primaryFocus;
    final moved = _self.hasFocus && now != _self && now != _entered;
    if (moved && !anyway) return;
    final (:action, :row) = model.entry;
    final FocusNode? to;
    if (action != null) {
      to = _buttons[action];
    } else if (row != null) {
      to = _rows.currentState?.nodeOf(row);
      if (to == null) {
        // Too far away: the list opens there, in the next frame. Until then the
        // focus is on none of the rows that go.
        _entered = _self..requestFocus();
        _rows.currentState?.open();
        WidgetsBinding.instance.addPostFrameCallback((_) => _enterRow(row));
        return;
      }
    } else {
      to = _self;
    }
    _give(to);
  }

  void _enterRow(int row) {
    if (mounted && !_covered) _give(_rows.currentState?.nodeOf(row));
  }

  void _give(FocusNode? to) {
    if (to == null || to.context == null) return;
    _entered = to;
    if (to.hasPrimaryFocus) return;
    to.requestFocus();
    if (to == _self) return;
    _settles?.cancel();
    _settles = Timer(StartupModel.settles, () {});
  }

  /// The focus has fallen to the page, or to nothing in here: what had it has
  /// gone, or something over the player has closed.
  void _onFocus() {
    if (!mounted || !_tv) return;
    final now = FocusManager.instance.primaryFocus;
    if (_lost && _self.hasFocus && now != _self && now != _entered) {
      _lost = false;
      return _enter(anyway: true);
    }
    final fell = now is FocusScopeNode && _self.ancestors.contains(now);
    // On the view itself it is only while there is nothing better.
    final waits = _model?.entry == (action: null, row: null);
    if (fell || now == _self && !waits) _enter();
  }

  /// From the list to the buttons at its start side.
  bool _toButtons(TraversalDirection direction) {
    final toStart = Directionality.of(context) == TextDirection.rtl
        ? TraversalDirection.right
        : TraversalDirection.left;
    final button = _model?.buttons.lastOrNull;
    if (direction != toStart || button == null) return false;
    _buttons[button.action]!.requestFocus();
    return true;
  }

  KeyEventResult _onKey(FocusNode self, KeyEvent event) {
    if (!_tv) return KeyEventResult.ignored;
    _lost = false;
    final arrow = _arrows.contains(event.logicalKey);
    if (self.hasPrimaryFocus) {
      // There is nothing to press yet, here or on the page below.
      return arrow || isActivationKey(event.logicalKey)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    // Whoever moves the focus knows what an OK will press.
    if (arrow && event is KeyDownEvent) _settles?.cancel();
    if (arrow && event is KeyDownEvent && (_model?.arrowHolds ?? false)) {
      _set(held: true);
      widget.onHold?.call();
    }
    return KeyEventResult.ignored;
  }

  static final _arrows = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  // ------------------------------------------------------------------ presses

  /// Whether a press was meant for what had the focus before.
  bool get _early => _settles?.isActive ?? false;

  void _onRow(SourceRow row) {
    if (_early) return;
    if (_model?.phase == StartupPhase.choosing) {
      final file = widget.files
          .where((file) => file.index == row.id)
          .firstOrNull;
      if (file != null) widget.onFile?.call(file);
      return;
    }
    final place = _model?.placeOf(row.id);
    if (place == null) return;
    // From here on the focus goes along again.
    _entered = FocusManager.instance.primaryFocus;
    _set(held: false);
    widget.onPick(place);
  }

  /// [button] is where the action was pressed, for a small window beside it.
  void _onAction(StartupAction action, BuildContext button) {
    if (_early) return;
    switch (action) {
      case StartupAction.elsewhere:
        unawaited(_openElsewhere(button));
      case StartupAction.signIn:
        widget.onSignIn?.call();
      case StartupAction.verify:
        widget.onVerify?.call();
      case StartupAction.extensions:
        widget.onExtensions?.call();
      case StartupAction.tryAgain:
        widget.onRetry?.call();
    }
  }

  Future<void> _openElsewhere(BuildContext button) async {
    if (_handsOver) return;
    _handsOver = true;
    var opened = false;
    try {
      final StartupModel(:players, :asksWhich) = _model!;
      final place = asksWhich
          ? await showNfPicker(
              button,
              title: AppLocalizations.of(context)!.playerStartupElsewhere,
              options: [
                for (final (id: _, :name, :line) in players)
                  NfPickerOption(name, line: line),
              ],
            )
          : 0;
      if (!mounted || place == null) return;
      opened = await widget.onElsewhere?.call(players[place].id) ?? false;
    } finally {
      _handsOver = opened;
    }
  }

  // ---------------------------------------------------------------- the build

  /// The widget that draws [of]: the same one, which isn't built again, until
  /// that is something else.
  Widget _part(Symbol name, Object of, Widget Function() draw) {
    final last = _parts[name];
    if (last != null && last.$1 == of) return last.$2;
    final drawn = draw();
    _parts[name] = (of, drawn);
    return drawn;
  }

  @override
  Widget build(BuildContext context) {
    final model = _model!;
    return PlayerLook(
      device: model.device,
      child: TvLookScale(
        device: model.device,
        child: Focus(
          focusNode: _self,
          canRequestFocus: _tv && model.full,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final metrics = PlayerMetrics(
                device: model.device,
                window: constraints.biggest,
                safeArea: MediaQuery.viewPaddingOf(context),
                textScaler: MediaQuery.textScalerOf(context),
                colors: context.nf.colors,
              );
              if (!model.full) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    BetweenLine(metrics: metrics, model: model),
                    if (!_tv && !_tiny(metrics))
                      _corner(metrics, disc: metrics.middleFill),
                  ],
                );
              }
              return _whole(context, model, metrics);
            },
          ),
        ),
      ),
    );
  }

  Widget _whole(
    BuildContext context,
    StartupModel model,
    PlayerMetrics metrics,
  ) {
    final doubleClick = widget.onDoubleClick != null;
    final small = widget.inPip || _tiny(metrics);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Beside what can be pressed and never round it: a press would wait
        // there for the second one.
        if (doubleClick)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onDoubleTap: () => widget.onDoubleClick?.call(),
          ),
        if (widget.inPip)
          Center(child: _sign(model))
        else if (small)
          Center(
            child: PlayerPageName.unseen(
              [widget.title, ?widget.episodeLine].join(' · '),
              child: _alone(model),
            ),
          )
        else
          _content(context, model, metrics),
        if (!_tv && !widget.inPip)
          _corner(metrics, disc: small ? metrics.middleFill : metrics.backFill),
      ],
    );
  }

  /// All that is seen where nothing can be pressed.
  Widget _sign(StartupModel model) => _part(#sign, (
    model.phase,
    model.line,
    model.counts,
  ), () => StartupSign(model: model));

  /// Too small for words.
  static bool _tiny(PlayerMetrics metrics) => SmallWindow.holds(metrics.window);

  /// What a window has that is too small for words: the wait, or the button that
  /// tries again.
  Widget _alone(StartupModel model) {
    final again = model.buttons
        .where((button) => button.action == StartupAction.tryAgain)
        .firstOrNull;
    return _part(
      #sign,
      (model.phase, model.line, model.counts, again),
      () => again == null
          ? StartupSign(model: model)
          // A screen reader still hears why.
          : Semantics(
              container: true,
              explicitChildNodes: true,
              liveRegion: true,
              label: model.line,
              child: NfButton(
                label: again.label,
                icon: NfIcons.refresh,
                stopId: _stopOf(again.action),
                focusNode: _buttons[again.action],
                onPressed: () {
                  if (!_early) widget.onRetry?.call();
                },
              ),
            ),
    );
  }

  /// Back, where the bars have it. It stands on a [disc].
  Widget _corner(PlayerMetrics metrics, {required Color disc}) {
    final PlayerMetrics(:titleBand, :button, :backInset) = metrics;
    final small = _tiny(metrics)
        ? metrics.smallPlaces(Directionality.of(context)).back
        : null;
    if (small != null) {
      return Positioned.fromRect(
        rect: small,
        child: _backButton(metrics, disc: disc),
      );
    }
    return Positioned.fromRect(
      rect: titleBand,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: EdgeInsets.only(top: backInset),
          child: SizedBox.square(
            dimension: button,
            child: _backButton(metrics, disc: disc),
          ),
        ),
      ),
    );
  }

  Widget _backButton(PlayerMetrics metrics, {required Color disc}) {
    // As the bars call theirs.
    final label = MaterialLocalizations.of(context).backButtonTooltip;
    return _unlessLocked(
      _part(
        #back,
        (metrics, label, disc),
        () => PlayerBarButton(
          key: PlayerKeys.startupBack,
          metrics: metrics,
          glyph: NfIcons.back,
          disc: disc,
          label: label,
          focusNode: _back,
          onPressed: () => widget.onBack(),
        ),
      ),
    );
  }

  /// Behind the lock [child] takes no press, so a screen reader is not offered
  /// one.
  Widget _unlessLocked(Widget child) => ValueListenableBuilder(
    valueListenable: widget.locked,
    builder: (_, locked, child) =>
        ExcludeSemantics(excluding: locked, child: child),
    child: child,
  );

  Widget _content(
    BuildContext context,
    StartupModel model,
    PlayerMetrics metrics,
  ) {
    // The links have their place before there are any, so that nothing moves as
    // they come. Once it is clear that there are none, all of the window is for why.
    final listed = model.rows.isNotEmpty || model.phase != StartupPhase.failed;
    final places = StartupPlaces.of(
      metrics,
      rtl: Directionality.of(context) == TextDirection.rtl,
      listed: listed,
    );
    return FocusGroup(
      id: 'startup.view',
      // An arrow goes on to the list where that stands: beside the buttons, or
      // under them.
      kind: places.fromBelow ? FocusGroupKind.list : FocusGroupKind.row,
      child: StartupLayout(
        places: places,
        line: StartupWords(metrics: metrics, model: model).lineIn(context),
        title: _part(
          #title,
          (metrics, places, widget.title, widget.episodeLine, widget.logo),
          () => StartupTitle(
            metrics: metrics,
            places: places,
            title: widget.title,
            rest: widget.episodeLine,
            logo: widget.logo,
          ),
        ),
        words: _words(model, metrics),
        actions: _actions(model, metrics, beside: !places.fromBelow),
        list: listed ? _panel(context, model, metrics, places) : null,
      ),
    );
  }

  /// What goes on, or why nothing does.
  Widget _words(StartupModel model, PlayerMetrics metrics) {
    final said = _part(#words, (
      metrics,
      (model.line, model.tried, model.before, model.counts),
      (model.held, model.phase),
    ), () => StartupWords(metrics: metrics, model: model));
    return widget.onDoubleClick == null
        ? said
        : GestureDetector(
            excludeFromSemantics: true,
            onDoubleTap: () => widget.onDoubleClick?.call(),
            child: said,
          );
  }

  /// The buttons, and what there is to know before one is pressed. [beside]: the
  /// list stands at their end side.
  Widget? _actions(
    StartupModel model,
    PlayerMetrics metrics, {
    required bool beside,
  }) {
    final StartupModel(:buttons, :note) = model;
    if (buttons.isEmpty && note == null) return null;
    final gap = metrics.cardInset;
    return Padding(
      padding: EdgeInsets.only(top: gap * 1.5),
      child: _part(
        #actions,
        (metrics, beside, buttons.join(), note),
        () => Column(
          spacing: gap,
          children: [
            if (buttons.isNotEmpty)
              FocusGroup(
                id: 'startup.actions',
                kind: FocusGroupKind.row,
                // Before the list, whichever of them came last.
                order: 0,
                leavesAtEnd: beside,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final (:action, :label) in buttons)
                      Builder(
                        builder: (button) => NfButton(
                          label: label,
                          icon: switch (action) {
                            StartupAction.signIn => NfIcons.wifi,
                            StartupAction.verify => NfIcons.shieldCheck,
                            StartupAction.extensions => NfIcons.puzzle,
                            StartupAction.tryAgain => NfIcons.refresh,
                            StartupAction.elsewhere => NfIcons.external,
                          },
                          style: action == buttons.first.action
                              ? NfButtonStyle.filled
                              : NfButtonStyle.tonal,
                          size: NfButtonSize.l,
                          // The name of a player can be long.
                          labelLines:
                              context.nf.typography.isLarge(metrics.textScaler)
                              ? NfEmptyState.buttonLines
                              : 1,
                          stopId: _stopOf(action),
                          focusNode: _buttons[action],
                          onPressed: () => _onAction(action, button),
                        ),
                      ),
                  ],
                ),
              ),
            if (note != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  note,
                  style: metrics.smallOverPicture,
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The list, in the form of the options panel. Its heading gives way where that
  /// leaves less than two rows.
  Widget _panel(
    BuildContext context,
    StartupModel model,
    PlayerMetrics metrics,
    StartupPlaces places,
  ) {
    final StartupPlaces(:panel, :insets, :fromBelow) = places;
    final look = QuietRowLook(context.nf);
    final headed =
        StartupHead.heightOf(metrics, panel) +
        panel.rows.top +
        2 * StartupRows.leastOf(look, metrics.textScaler);
    return _unlessLocked(
      // Read as a whole, so that its heading comes with its rows.
      Semantics(
        container: true,
        explicitChildNodes: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: metrics.colors.sheet,
            borderRadius: fromBelow
                ? BorderRadius.vertical(top: panel.corner)
                : null,
          ),
          child: Padding(
            padding: insets,
            child: LayoutBuilder(
              builder: (context, room) => Column(
                children: [
                  if (room.maxHeight >= headed)
                    _part(
                      #head,
                      (metrics, panel, model.heading, model.count),
                      () => StartupHead(
                        metrics: metrics,
                        panel: panel,
                        model: model,
                      ),
                    ),
                  Expanded(
                    child: model.rows.isEmpty
                        ? StartupNoRows(look: look, padding: panel.rows)
                        : FocusGroup(
                            id: 'startup.rows',
                            kind: FocusGroupKind.list,
                            order: 1,
                            onEdge: fromBelow ? null : _toButtons,
                            child: StartupRows(
                              key: _rows,
                              rows: model.rows,
                              areFiles: model.phase == StartupPhase.choosing,
                              current: model.current,
                              ended: model.phase == StartupPhase.failed,
                              follows: !_tv,
                              padding: panel.rows,
                              onPress: _onRow,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
