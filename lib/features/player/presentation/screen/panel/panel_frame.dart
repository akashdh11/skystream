/// What a panel over the film stands on, whatever is in it: its route, and the
/// surface that comes from the end side or from below.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfContext, NfToastClearance, afterFrameFocus;

import '../../view_models/player_panel_metrics.dart';

/// The route of a panel over the film. The kit's own dims what is under it and fades as it goes,
/// so this one is the player's, and does itself what the kit's does besides:
/// Tab stays inside, and the focus goes back to what opened it.
class PanelRoute extends PopupRoute<void> {
  PanelRoute({
    required this.builder,
    required this.barrierLabel,
    required this.slides,
    required this.givesFocusBack,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  final WidgetBuilder builder;
  final bool slides;
  final bool givesFocusBack;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  /// What lets Escape and Back close it.
  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      slides ? const Duration(milliseconds: 200) : Duration.zero;

  /// What had the focus as it opened, until it closes.
  FocusNode? _opener;

  /// The player's route.
  Route<dynamic>? _below;

  @override
  void install() {
    final focused = FocusManager.instance.primaryFocus;
    // A scope has it when nothing in the page does.
    _opener = givesFocusBack && focused is! FocusScopeNode ? focused : null;
    super.install();
  }

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    final before = _below;
    _below = previousRoute;
    if (before == null || before == previousRoute) return;
    // The player has gone from under it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isActive) navigator?.removeRoute(this);
    });
  }

  @override
  bool didPop(void result) {
    final popped = super.didPop(result);
    _leave();
    return popped;
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  void _leave() {
    final opener = _opener;
    _opener = _below = null;
    if (opener == null) return;
    // Once Flutter has handed the focus to the page below, which remembers a
    // button of its own.
    afterFrameFocus(() => _giveBack(opener));
  }

  /// Unless something else has taken the screen by then, or the button has gone.
  static void _giveBack(FocusNode opener) {
    if (opener.parent == null || !opener.canRequestFocus) return;
    final context = opener.context;
    if (context == null || !context.mounted) return;
    if (ModalRoute.isCurrentOf(context) == false) return;
    opener.requestFocus();
  }

  /// A press beside the panel closes it from a page too: Back is what goes back
  /// one step.
  @override
  Widget buildModalBarrier() => ModalBarrier(
    semanticsLabel: barrierLabel,
    barrierSemanticsDismissible: semanticsDismissible,
    onDismiss: () {
      if (isCurrent) navigator?.pop();
    },
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);
}

/// The surface, at its place in the window: at the end side or from below. It
/// is made of the same widgets there and there, so what it holds stays as it is
/// when the window changes.
///
/// It slides in as its route comes. From below a finger can pull it down again,
/// which closes it.
class PanelSurface extends StatefulWidget {
  const PanelSurface({
    super.key,
    required this.metrics,
    required this.label,
    required this.onClose,
    required this.child,
  });

  final PanelMetrics metrics;

  /// What a screen reader says as it comes.
  final String label;
  final VoidCallback onClose;
  final Widget child;

  @override
  State<PanelSurface> createState() => _PanelSurfaceState();
}

class _PanelSurfaceState extends State<PanelSurface>
    with SingleTickerProviderStateMixin {
  /// How far a finger has pulled it down, as a share of its height.
  late final AnimationController _pulled = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  @override
  void didUpdateWidget(PanelSurface old) {
    super.didUpdateWidget(old);
    // The window was turned under the finger, which lets go of nothing now.
    if (!widget.metrics.fromBelow) _pulled.value = 0;
  }

  @override
  void dispose() {
    _pulled.dispose();
    super.dispose();
  }

  void _pull(DragUpdateDetails details) {
    final height = widget.metrics.size.height;
    if (height > 0) _pulled.value += details.delta.dy / height;
  }

  void _letGo(DragEndDetails details) {
    final down = details.primaryVelocity ?? 0;
    if (down > 700 || down >= 0 && _pulled.value > .4) return widget.onClose();
    unawaited(_pulled.animateBack(0, curve: Curves.easeOut));
  }

  @override
  Widget build(BuildContext context) {
    final PanelSurface(:metrics, :label, :child) = widget;
    final tokens = context.nf;
    final colors = tokens.colors;
    final PanelMetrics(:size, :corner, :rtl, :fromBelow) = metrics;
    // Only one from below has any, and there its foot is at the window's edge.
    final corners = BorderRadius.vertical(top: corner);
    final grabber = tokens.sizes.grabber;
    return Align(
      alignment: fromBelow
          ? Alignment.bottomCenter
          : AlignmentDirectional.centerEnd,
      child: Padding(
        padding: EdgeInsets.only(bottom: metrics.bottom),
        child: NfToastClearance(
          end: fromBelow ? 0 : size.width,
          bottom: fromBelow ? size.height : 0,
          child: _Slide(
            shown:
                ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation,
            pulled: _pulled,
            away: fromBelow ? const Offset(0, 1) : Offset(rtl ? -1 : 1, 0),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: label,
              child: GestureDetector(
                onVerticalDragUpdate: fromBelow ? _pull : null,
                onVerticalDragEnd: fromBelow ? _letGo : null,
                child: SizedBox.fromSize(
                  size: size,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.sheet,
                      borderRadius: corners,
                    ),
                    child: ClipRRect(
                      borderRadius: corners,
                      child: Padding(
                        padding: metrics.insets,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: fromBelow ? 3 * grabber.height : 0,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: SizedBox.fromSize(
                                  size: fromBelow ? grabber : Size.zero,
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: colors.outline,
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(child: child),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Moves [child] out by its own size, the way [away] says: by as much as it
/// isn't [shown], and downwards by as much as it is [pulled].
class _Slide extends StatelessWidget {
  const _Slide({
    required this.shown,
    required this.pulled,
    required this.away,
    required this.child,
  });

  final Animation<double> shown;
  final Animation<double> pulled;
  final Offset away;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([shown, pulled]),
    builder: (context, child) {
      final there =
          Curves.fastOutSlowIn.transform(shown.value) *
          (away.dy == 0 ? 1 : 1 - pulled.value);
      return FractionalTranslation(
        translation: away * (1 - there),
        child: child,
      );
    },
    child: RepaintBoundary(child: child),
  );
}
