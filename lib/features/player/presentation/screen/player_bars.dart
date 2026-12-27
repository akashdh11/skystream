import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform;
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        InputModality,
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfMenuAction,
        NfSpinner,
        NfSpinnerSize,
        showNfMenu;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/chrome_visibility_controller.dart';
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../../application/screen_reader.dart' show screenReaderIsOn;
import '../film_prompts.dart';
import '../input/film_focus.dart';
import '../input/player_focus.dart';
import '../player_keys.dart';
import '../seek_bar_controller.dart';
import '../select.dart';
import '../view_models/player_bar.dart';
import '../view_models/player_bar_places.dart';
import '../view_models/player_clock.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_prompts.dart' show GoOnHint, StartOverHint;
import '../view_models/player_stops.dart';
import '../view_models/small_window.dart';
import '../wait_sign.dart';
import 'new_name_heard.dart';
import 'offer_pill.dart';
import 'player_bar_button.dart';
import 'player_clock_view.dart';
import 'player_fade.dart';
import 'player_look.dart';
import 'player_title_band.dart';
import 'seek_bar.dart';
import 'words_measure.dart';

/// All that the player draws over a film that plays, on every device: the title
/// at the top, the seek bar with the buttons at the bottom, and in the middle
/// the discs one touches, or the spinner; neither while the thumb is dragged.
/// The offer of another place stands beside the clock. [PlayerMetrics] and
/// [BarPlaces] say where each stands.
///
/// It fills the window and takes no touch between its parts, so what lies under
/// it gets those.
///
/// Every part is as large as what it shows and has a layer of its own, and with
/// the controls hidden there is none at all: a film that plays costs no drawing.
class PlayerBars extends StatefulWidget {
  const PlayerBars({
    super.key,
    required this.chrome,
    required this.mode,
    required this.focus,
    required this.facts,
    required this.heading,
    required this.seekBar,
    required this.onPressed,
    required this.onStep,
    this.prompts,
    this.remaining = false,
    this.weak = false,
  });

  /// Hides them. They keep themselves up through it while a finger, a mouse or a
  /// key is on them, or their menu is open.
  final ChromeVisibilityController chrome;
  final ValueListenable<ChromeMode> mode;

  /// Has the nodes of the buttons, and is told which there are.
  final PlayerFocus focus;

  final BarFacts facts;
  final PlayerHeading heading;
  final SeekBarController seekBar;

  /// One of the buttons, or the clock, was pressed.
  final ValueChanged<PlayerStop> onPressed;

  /// Asks for a step of the film, forward or back.
  final ValueChanged<Duration> onStep;

  /// Has the offer of another place, and takes the press on it.
  final FilmPrompts? prompts;

  /// Whether the clock counts down, as the viewer has set it.
  final bool remaining;

  /// A device with little memory (`PlayerFade.on`).
  final bool weak;

  /// The smallest window with controls. Android's picture-in-picture window is
  /// smaller, and is for a moment still there when the app is back.
  static const least = SmallWindow.least;

  @override
  State<PlayerBars> createState() => _PlayerBarsState();
}

class _PlayerBarsState extends State<PlayerBars> {
  late var _holds = _Holds(widget.chrome);
  late var _wait = WaitSign(widget.seekBar.playback);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    // Nobody tells an app in the background that a key came up.
    _lifecycle = AppLifecycleListener(onInactive: () => _holds.clear());
  }

  @override
  void didUpdateWidget(PlayerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chrome != widget.chrome) {
      _holds.clear();
      _holds = _Holds(widget.chrome);
    }
    if (oldWidget.seekBar.playback != widget.seekBar.playback) {
      // Whoever listens lets go of it as the tree is built.
      final old = _wait;
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      _wait = WaitSign(widget.seekBar.playback);
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    _holds.clear();
    _wait.dispose();
    super.dispose();
  }

  /// A key that is down on a button keeps the controls up until it comes up,
  /// wherever the focus is by then. It doesn't bring them: the chip that skips
  /// can have the focus without them.
  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent) {
      _holds.remove(event.physicalKey);
    } else if (widget.mode.value == ChromeMode.full &&
        widget.focus.onBars != null) {
      _holds.add(event.physicalKey);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => PlayerLook(
    device: widget.facts.device,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final window = constraints.biggest;
        if (SmallWindow.holds(window)) return const SizedBox.shrink();
        final metrics = PlayerMetrics(
          device: widget.facts.device,
          window: window,
          safeArea: MediaQuery.viewPaddingOf(context),
          textScaler: MediaQuery.textScalerOf(context),
          colors: context.nf.colors,
        );
        return ValueListenableBuilder(
          valueListenable: widget.mode,
          builder: (context, mode, _) {
            widget.focus.present(
              device: metrics.device,
              controls: mode == ChromeMode.full,
            );
            return _bars(context, metrics, mode);
          },
        );
      },
    ),
  );

  Widget _bars(BuildContext context, PlayerMetrics metrics, ChromeMode mode) {
    final moves = PlayerFade.on(context, metrics.device, weak: widget.weak);
    final top = metrics.topScrim.height;
    final touch =
        metrics.device == DeviceClass.phone ||
        metrics.device == DeviceClass.tablet;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: top,
          child: PlayerFade(
            shown: mode == ChromeMode.full,
            moves: moves,
            child: _TitleBand(
              key: PlayerKeys.topBar,
              metrics: metrics,
              heading: widget.heading,
              holds: _holds,
              backNode: widget.focus.node(PlayerStop.back),
              onBack: () => widget.onPressed(PlayerStop.back),
            ),
          ),
        ),
        // Over the title: in the lowest window Play reaches up to it.
        ValueListenableBuilder(
          valueListenable: _wait,
          builder: (context, waits, _) => Select(
            to: widget.seekBar,
            select: () => widget.seekBar.value.scrub.on,
            // Who drags the thumb sees that the film waits for them, and looks
            // at pictures that the discs would cut into.
            builder: (context, drags) => waits && !drags
                ? _Spinner(metrics)
                : !touch
                ? const SizedBox.shrink()
                : Center(
                    child: PlayerFade(
                      shown: mode == ChromeMode.full && !drags,
                      moves: moves,
                      child: _Middle(
                        metrics: metrics,
                        playing: widget.facts.playing,
                        paused: widget.facts.paused,
                        seekBar: widget.seekBar,
                        holds: _holds,
                        onPlayPause: () =>
                            widget.onPressed(PlayerStop.playPause),
                        onStep: widget.onStep,
                      ),
                    ),
                  ),
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([widget.prompts]),
          builder: (context, _) {
            final height = _BottomBand.heightOf(
              metrics,
              offers: widget.prompts?.hint != null,
            );
            return Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: height,
              child: PlayerFade(
                shown: mode != ChromeMode.hidden,
                moves: moves,
                child: _BottomBand(
                  key: PlayerKeys.bottomBar,
                  metrics: metrics,
                  height: height,
                  facts: widget.facts,
                  seekBar: widget.seekBar,
                  prompts: widget.prompts,
                  remaining: widget.remaining,
                  seekBarAlone: mode == ChromeMode.seekBar,
                  holds: _holds,
                  focus: widget.focus,
                  onPressed: widget.onPressed,
                  onStep: widget.onStep,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Why the controls have to stay. Each reason counts once.
final class _Holds {
  _Holds(this.chrome);

  final ChromeVisibilityController chrome;
  final _reasons = <Object>{};

  void add(Object reason) {
    if (_reasons.add(reason)) chrome.poke(hold: true);
  }

  void remove(Object reason) {
    if (_reasons.remove(reason)) chrome.release();
  }

  void clear() => _reasons.toList().forEach(remove);
}

/// The place of a part of the controls: a press there is no press on the
/// picture, and they stay for as long as a finger is down on it or a mouse rests
/// on it.
class _Ground extends StatefulWidget {
  const _Ground({
    required this.holds,
    this.behavior = HitTestBehavior.opaque,
    required this.child,
  });

  final _Holds holds;

  /// [HitTestBehavior.deferToChild] where only a part of [child] is ground.
  final HitTestBehavior behavior;
  final Widget child;

  @override
  State<_Ground> createState() => _GroundState();
}

class _GroundState extends State<_Ground> {
  @override
  void didUpdateWidget(_Ground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.holds != widget.holds) oldWidget.holds.remove(this);
  }

  /// A region that goes from under a mouse isn't told that the mouse has left.
  @override
  void dispose() {
    widget.holds.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    hitTestBehavior: widget.behavior,
    onEnter: (_) => widget.holds.add(this),
    onExit: (_) => widget.holds.remove(this),
    child: Listener(
      behavior: widget.behavior,
      onPointerDown: (event) => widget.holds.add(event.pointer),
      onPointerUp: (event) => widget.holds.remove(event.pointer),
      onPointerCancel: (event) => widget.holds.remove(event.pointer),
      child: widget.child,
    ),
  );
}

class _Scrim extends StatelessWidget {
  const _Scrim(this.scrim, {required this.fromTop});

  final PlayerScrim scrim;
  final bool fromTop;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
          end: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
          colors: [
            for (final point in scrim.points)
              const Color(0xFF000000).withValues(alpha: point.opacity),
          ],
          stops: [
            for (final point in scrim.points) point.distance / scrim.height,
          ],
        ),
      ),
    ),
  );
}

/// The sign that the film waits, on a disc as that of Play/Pause: the picture
/// under it may be white.
class _Spinner extends StatelessWidget {
  const _Spinner(this.metrics);

  final PlayerMetrics metrics;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: SizedBox.square(
        dimension: metrics.playFace,
        child: DecoratedBox(
          decoration: _onDisc(metrics),
          child: Center(
            child: NfSpinner(
              key: PlayerKeys.bufferingIndicator,
              size: NfSpinnerSize.l,
              color: metrics.waits,
              semanticLabel: AppLocalizations.of(context)!.loading,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The ground of what stands in the middle of the picture, where no scrim is.
BoxDecoration _onDisc(PlayerMetrics metrics) =>
    BoxDecoration(shape: BoxShape.circle, color: metrics.middleFill);

/// Play/Pause and the two steps, for a finger. A keyboard has keys for them, so
/// they are no stops of the focus.
class _Middle extends StatelessWidget {
  const _Middle({
    required this.metrics,
    required this.playing,
    required this.paused,
    required this.seekBar,
    required this.holds,
    required this.onPlayPause,
    required this.onStep,
  });

  final PlayerMetrics metrics;
  final bool playing;
  final bool paused;
  final SeekBarController seekBar;
  final _Holds holds;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onStep;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ExcludeFocus(
      child: Select(
        to: seekBar,
        select: () => (seekBar.value.canStep, seekBar.value.step),
        builder: (context, bar) {
          final (canStep, step) = bar;
          Widget stepDisc({required bool forward}) => _disc(
            face: metrics.middleFace,
            glyph: stepGlyph(step.inSeconds, forward: forward),
            glyphSize: metrics.middleGlyph,
            label: forward
                ? l10n.playerForwardSeconds(step.inSeconds)
                : l10n.playerRewindSeconds(step.inSeconds),
            onPressed: () => onStep(forward ? step : -step),
          );
          return Row(
            key: PlayerKeys.centreCluster,
            mainAxisSize: MainAxisSize.min,
            // They follow the film, in every language.
            textDirection: TextDirection.ltr,
            spacing: metrics.middleGap,
            children: [
              if (canStep) stepDisc(forward: false),
              NewNameHeard(
                when: paused,
                child: _disc(
                  face: metrics.playFace,
                  glyph: playing ? NfIcons.pause : NfIcons.play,
                  glyphSize: metrics.playGlyph,
                  label: playing ? l10n.pause : l10n.play,
                  onPressed: onPlayPause,
                ),
              ),
              if (canStep) stepDisc(forward: true),
            ],
          );
        },
      ),
    );
  }

  Widget _disc({
    required double face,
    required IconData glyph,
    required double glyphSize,
    required String label,
    required VoidCallback onPressed,
  }) => _Ground(
    holds: holds,
    child: SizedBox.square(
      dimension: face,
      child: NfInteractive(
        kind: NfInteractionKind.control,
        shape: const CircleBorder(),
        onTap: onPressed,
        semanticLabel: label,
        builder: (_, _) => DecoratedBox(
          decoration: _onDisc(metrics),
          child: Center(
            child: Icon(glyph, size: glyphSize, color: metrics.icon),
          ),
        ),
      ),
    ),
  );
}

class _TitleBand extends StatelessWidget {
  const _TitleBand({
    super.key,
    required this.metrics,
    required this.heading,
    required this.holds,
    required this.backNode,
    required this.onBack,
  });

  final PlayerMetrics metrics;
  final PlayerHeading heading;
  final _Holds holds;
  final FocusNode backNode;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _Scrim(metrics.topScrim, fromTop: true),
        Positioned.fromRect(
          rect: metrics.titleBand,
          child: _Ground(
            holds: holds,
            child: PlayerTitleBand(
              metrics: metrics,
              heading: heading,
              back: metrics.device == DeviceClass.tv
                  ? null
                  : PlayerBarButton(
                      key: PlayerKeys.backButton,
                      metrics: metrics,
                      glyph: NfIcons.back,
                      disc: metrics.backFill,
                      label: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      focusNode: backNode,
                      onPressed: onBack,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomBand extends StatefulWidget {
  const _BottomBand({
    super.key,
    required this.metrics,
    required this.height,
    required this.facts,
    required this.seekBar,
    required this.prompts,
    required this.remaining,
    required this.seekBarAlone,
    required this.holds,
    required this.focus,
    required this.onPressed,
    required this.onStep,
  });

  final PlayerMetrics metrics;
  final double height;
  final BarFacts facts;
  final SeekBarController seekBar;
  final FilmPrompts? prompts;
  final bool remaining;

  /// While a remote seeks: only the seek bar is up, with its time.
  final bool seekBarAlone;
  final _Holds holds;
  final PlayerFocus focus;
  final ValueChanged<PlayerStop> onPressed;
  final ValueChanged<Duration> onStep;

  /// How high it is: as its shade, and while there is an offer ([offers]) as that
  /// may stand in a low window: above the seek bar, and over a chip there. What
  /// stands outside of it can't be pressed.
  static double heightOf(PlayerMetrics metrics, {required bool offers}) =>
      math.max(
        metrics.bottomScrim.height,
        offers
            ? metrics.askBottom(bars: true) +
                  metrics.chip +
                  metrics.discGap +
                  metrics.button
            : 0,
      );

  @override
  State<_BottomBand> createState() => _BottomBandState();
}

class _BottomBandState extends State<_BottomBand> {
  PlayerMetrics get _metrics => widget.metrics;

  /// Where what is offered above the seek bar stands in the window, while it is
  /// there.
  final _offered = ValueNotifier<Rect?>(null);

  @override
  void dispose() {
    _offered.dispose();
    super.dispose();
  }

  /// Where this band begins in the window.
  double get _top => _metrics.window.height - widget.height;

  Widget _at(Rect rect, {Key? key, required Widget child}) =>
      Positioned.fromRect(
        key: key,
        rect: rect.translate(0, -_top),
        child: child,
      );

  /// The clock without its time: the room it takes changes with this alone. What
  /// is offered beside it stands after what it says now, and moves as that gets a
  /// figure more.
  Object _roomFor(PlayerClock clock) => (
    clock.runtimeType,
    clock.widest,
    clock.stopOn(_metrics.device),
    switch (clock) {
      FilmClock(:final time) when widget.prompts?.hint != null => time.length,
      _ => 0,
    },
  );

  PlayerClock _clock(AppLocalizations l10n) =>
      widget.seekBar.value.clock(l10n, remaining: widget.remaining);

  Future<void> _more(BuildContext context, List<BarButton> buttons, Rect at) =>
      widget.holds.chrome.whileHeld(() async {
        final window = context.findRenderObject()! as RenderBox;
        final picked = await showNfMenu<PlayerStop>(
          context,
          // The bars may be drawn larger than they are laid out.
          anchor: MatrixUtils.transformRect(
            window.getTransformTo(null),
            at.translate(0, -_top),
          ),
          actions: [
            for (final button in buttons)
              NfMenuAction(
                label: button.label,
                value: button.id,
                icon: barGlyph(button.icon),
                current: button.on,
              ),
          ],
        );
        if (picked != null) widget.onPressed(picked);
      });

  @override
  Widget build(BuildContext context) {
    final metrics = _metrics;
    final l10n = AppLocalizations.of(context)!;
    final band = Rect.fromLTRB(
      0,
      metrics.seekTarget.top,
      metrics.window.width,
      metrics.window.height,
    );
    final line = _at(
      metrics.seekTarget,
      child: SeekBar(
        key: PlayerKeys.seekBar,
        controller: widget.seekBar,
        metrics: metrics,
        focusNode: widget.focus.node(PlayerStop.seekBar),
        timed: widget.seekBarAlone,
        prompts: widget.prompts,
        offered: widget.seekBarAlone ? null : _offered,
        onStep: widget.onStep,
      ),
    );
    // Where a press is the seek bar's reaches the offer above it, whose press is
    // its own. A mouse has pictures there, which lie over the offer.
    final lineFirst =
        metrics.device == DeviceClass.phone ||
        metrics.device == DeviceClass.tablet;
    // Round the seek bar and the buttons, not behind them: what lies behind them
    // hears nothing of a mouse or a finger that is on one.
    return _Ground(
      holds: widget.holds,
      behavior: HitTestBehavior.deferToChild,
      child: Stack(
        fit: StackFit.expand,
        // The time over the thumb, and the picture over that.
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: metrics.bottomScrim.height,
            child: _Scrim(metrics.bottomScrim, fromTop: false),
          ),
          // The room between them. Above it the picture is free.
          _at(band, child: const AbsorbPointer(child: SizedBox.expand())),
          if (lineFirst) line,
          if (!widget.seekBarAlone)
            Positioned.fill(
              key: const ValueKey('buttons'),
              child: Select(
                to: widget.seekBar,
                select: () =>
                    (_roomFor(_clock(l10n)), widget.seekBar.value.seekable),
                builder: (context, _) => _buttons(context, l10n),
              ),
            ),
          if (!lineFirst) line,
        ],
      ),
    );
  }

  /// Has TalkBack say the time as a press on it has just turned it: what is left
  /// for what is over, or the other way. The clock's name changes with every
  /// second, so nothing tells that this change is an answer.
  void _sayTurned(BuildContext context, AppLocalizations l10n) {
    if (defaultTargetPlatform != TargetPlatform.android || !screenReaderIsOn) {
      return;
    }
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        widget.seekBar.value.spoken(l10n, remaining: !widget.remaining),
        Directionality.of(context),
      ),
    );
  }

  Widget _buttons(BuildContext context, AppLocalizations l10n) {
    final metrics = _metrics;
    final tv = metrics.device == DeviceClass.tv;
    final clock = _clock(l10n);
    final all = PlayerBar.of(widget.facts, l10n);
    final words = WidgetWords(context, metrics);
    final widestName = !tv
        ? null
        : [
            for (final button in [...all.start, ...all.end, all.moreButton])
              words.room(button.name, metrics.name),
          ].reduce(math.max);
    FittedBar fitted(double clockWidth) => fitBar(
      metrics.rows.first.width,
      all,
      metrics: metrics,
      clockWidth: clockWidth,
      widestName: widestName,
    );
    var clockWidth = clockRoom(clock, metrics);
    var bar = fitted(clockWidth);
    // In a very narrow window with large type.
    final short = !bar.fits;
    if (short) {
      clockWidth = clockRoom(clock, metrics, short: true);
      bar = fitted(clockWidth);
    }
    final buttons = [...bar.start, ...bar.end];
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.prompts,
        widget.prompts?.cornerAt,
        // The one with the focus is wider there, and the others move along.
        if (tv)
          for (final button in buttons) widget.focus.node(button.id),
      ]),
      builder: (context, _) => _row(
        context,
        l10n,
        bar: bar,
        buttons: buttons,
        clockWidth: clockWidth,
        short: short,
      ),
    );
  }

  /// The button that says its name: the one with the focus of a remote. An air
  /// mouse only makes one white, or they would run away from it.
  BarButton? _named(BuildContext context, List<BarButton> buttons) =>
      _metrics.device == DeviceClass.tv && InputModality.focusVisibleOf(context)
      ? buttons
            .where((button) => widget.focus.node(button.id).hasFocus)
            .firstOrNull
      : null;

  Widget _row(
    BuildContext context,
    AppLocalizations l10n, {
    required FittedBar bar,
    required List<BarButton> buttons,
    required double clockWidth,
    required bool short,
  }) {
    final metrics = _metrics;
    final clock = _clock(l10n);
    final words = WidgetWords(context, metrics);
    final prompts = widget.prompts;
    final hint = prompts?.hint;
    final named = _named(context, buttons);
    final places = BarPlaces(
      bar,
      metrics: metrics,
      clockWidth: clockWidth,
      clockNow: clockNow(clock, metrics, short: short),
      offer: hint == null
          ? null
          : metrics.offer(words.room(hint.face(l10n).title, metrics.name)),
      chip: prompts?.cornerAt.value,
      named: named == null
          ? null
          : (
              id: named.id,
              words: math.min(
                words.room(named.name, metrics.name),
                metrics.nameMost,
              ),
            ),
      direction: Directionality.of(context),
    );
    // Above the seek bar the pictures stand that somebody looks for a place by.
    final offer = places.offersInRow || !(prompts?.dragged ?? false)
        ? places.offer
        : null;
    _offered.value = places.offersInRow ? null : offer;
    widget.focus.present(
      rows: bar.stops(
        clock: clock.stopOn(metrics.device),
        offers: places.offersInRow,
      ),
      seekable: widget.seekBar.value.seekable,
      startOver: offer != null && !places.offersInRow,
    );
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        for (final ground in places.grounds)
          _at(
            ground,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: metrics.ground,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        // Each second it is drawn anew, and nothing beside it: its width goes no
        // further than its room.
        _at(
          key: const ValueKey('clock'),
          places.clock,
          child: RepaintBoundary(
            key: PlayerKeys.clock,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Select(
                to: widget.seekBar,
                select: () => _clock(l10n),
                builder: (context, clock) {
                  final stop = clock.stopOn(metrics.device);
                  return PlayerClockView(
                    clock: clock,
                    metrics: metrics,
                    short: short,
                    spoken: widget.seekBar.value.spoken(
                      l10n,
                      remaining: widget.remaining,
                    ),
                    does: widget.seekBar.value.clockDoes(
                      l10n,
                      remaining: widget.remaining,
                    ),
                    focusNode: stop == null ? null : widget.focus.node(stop),
                    onPressed: stop == null
                        ? null
                        : () {
                            widget.onPressed(stop);
                            if (clock is FilmClock) _sayTurned(context, l10n);
                          },
                  );
                },
              ),
            ),
          ),
        ),
        if (hint != null && offer != null)
          _at(
            key: const ValueKey('offer'),
            offer,
            child: OfferPill(
              // One that comes in the other's place is another one.
              key: switch (hint) {
                StartOverHint() => PlayerKeys.resumeHint,
                GoOnHint() => PlayerKeys.goOnHint,
              },
              metrics: metrics,
              hint: hint,
              inRow: places.offersInRow,
              settles: prompts!.hintSettles,
              focusNode: widget.focus.node(PlayerStop.startOver),
              onPressed: () => prompts.answer(PlayerStop.startOver),
            ),
          ),
        for (final button in buttons)
          _at(
            key: PlayerKeys.button(button.id),
            places.buttons[button.id]!,
            child: NewNameHeard(
              when: button.icon == BarIcon.play && widget.facts.paused,
              child: PlayerBarButton(
                metrics: metrics,
                glyph: barGlyph(button.icon),
                label: button.label,
                name: button.id == named?.id ? button.name : null,
                on: button.on,
                held: button.held,
                focusNode: widget.focus.node(button.id),
                onPressed: button.id == PlayerStop.more
                    ? () => _more(context, bar.more, places.buttons[button.id]!)
                    : () => widget.onPressed(button.id),
              ),
            ),
          ),
      ],
    );
  }
}
