import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass, OverlayKind;
import '../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../kit/controls/nf_button.dart' show NfButton, NfButtonStyle;
import '../kit/feedback/nf_spinner.dart' show NfSpinner;
import '../kit/interaction/nf_touch_target.dart' show NfTouchTarget;
import '../tokens/nf_motion.dart' show NfMotion;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import 'nf_confirm.dart' show NfConfirmContent;
import 'nf_overlay_route.dart' show NfOverlayRoute;

/// Opens an alert whose content and buttons are the caller's, and completes
/// with the value that pops it, or with null when it is dismissed.
///
/// [builder] builds an [NfAlert], or a widget of the app that builds one and
/// builds it anew as what it stands for goes on: "Resolving…" with Cancel, then
/// what went wrong with Retry and Close. For a question with two answers there
/// is `confirmNf`, and the two look alike.
///
/// A tap on the scrim closes it unless [dismissible] is false; Back and Esc
/// always do. The caller closes it with [NfAlert.close]. Focus goes back to what
/// opened it. See `NfOverlayRoute`.
Future<T?> showNfAlert<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  final tokens = context.nf;
  return NfOverlayRoute.open<T>(
    context,
    NfOverlayRoute<T>(
      kind: OverlayKind.dialog560,
      width: tokens.sizes.alertWidth,
      padding: tokens.sizes.alertPadding,
      bleed: NfConfirmContent.bleedOf(tokens),
      dismissible: dismissible,
      // The alert scrolls what is above its buttons, and not the buttons.
      scrollable: false,
      builder: builder,
    ),
  );
}

/// What a button of an [NfAlert] is for, which says how it looks.
enum NfAlertRole {
  /// What the alert is about, filled. An alert has one at most.
  main,

  /// Anything else, a text button: Cancel, Close, Pause.
  plain,

  /// What destroys something, a text button in red.
  danger,
}

/// One button of an [NfAlert].
@immutable
final class NfAlertAction {
  /// A button that says [label] and calls [onPressed].
  const NfAlertAction({
    required this.id,
    required this.label,
    required this.onPressed,
    this.icon,
    this.role = NfAlertRole.plain,
    this.busy = false,
  }) : assert(
         !busy || onPressed != null,
         'a busy button takes no press by itself; one that is off loses the '
         'focus, and the next OK would land on another',
       );

  /// Which button it is, for as long as the alert is open. A button that keeps
  /// its id keeps the focus, whatever else of it changes. Its focus stop is
  /// `alert.<id>`.
  final String id;

  /// What it says.
  final String label;

  /// What a press does, or null when the button is off. A press doesn't close
  /// the alert by itself: [NfAlert.close] does.
  final VoidCallback? onPressed;

  /// A glyph ahead of the label, or null for none.
  final IconData? icon;

  /// What it is for.
  final NfAlertRole role;

  /// Whether it waits for something: a spinner takes the glyph's place, a press
  /// does nothing, and it keeps the focus. It keeps its [onPressed] meanwhile.
  final bool busy;
}

/// What an alert opened by [showNfAlert] holds: a title, a text, anything under
/// it, and one to three buttons. All of it may change while the alert is open,
/// from one [NfAlert] to the next in the same place.
///
/// ## Layout
///
/// The title is in the large title style, the text in the body style and
/// text-2, 16 dp under it, and the buttons 24 dp under what is above them; on a
/// TV these are 12 and 20, as `confirmNf` has them. [NfAlert.waiting] has a
/// spinner in the title's place, and what is waited for beside it.
///
/// The buttons are at the end, and at the start on a TV, in the order given:
/// side by side when they all fit so, else each on a line of its own, never two
/// and one. A label wider than the alert is cut with an ellipsis.
///
/// What is too tall for the room scrolls, and the buttons stay in sight under
/// it. Only where they could take more than half of the room, as three can on a
/// phone held sideways, do they scroll with the rest, also when they are short
/// enough to stand side by side there.
///
/// ## Focus
///
/// It starts on the [NfAlertRole.main] button, else on the last one that
/// destroys nothing, so that Enter or OK does what the alert is about and never
/// more. A button keeps it while its [NfAlertAction.id] stays; when that goes, or
/// is switched off, the button that focus would start on gets it, before the
/// next frame. An arrow that finds no button in its way scrolls what is above
/// the buttons.
///
/// ## A screen reader
///
/// The title names the route, and with none the text does.
/// A title or a text that changes while the alert is open is read once more, as a
/// live region, and the other is not. [child] never is: a percent that changes
/// every second would never stop talking.
class NfAlert extends StatefulWidget {
  /// An alert that says [title], and [body] under it, with [actions], one to
  /// three.
  const NfAlert({
    super.key,
    this.title,
    this.body,
    this.child,
    required this.actions,
  }) : _isWaiting = false;

  /// An alert that waits for what [text] says, with one button to end it.
  NfAlert.waiting({
    super.key,
    required String text,
    required NfAlertAction action,
  }) : title = null,
       body = text,
       child = null,
       actions = [action],
       _isWaiting = true;

  /// What the alert is called, or null for none.
  final String? title;

  /// The text under the title, or null for none.
  final String? body;

  /// What stands under the text, or null for nothing. Nothing in it takes the
  /// focus: the arrows reach the buttons alone.
  final Widget? child;

  /// The buttons, in the order they are read.
  final List<NfAlertAction> actions;

  final bool _isWaiting;

  /// Closes the alert that [context] is in, with [value].
  ///
  /// It does nothing once the alert is closing, by Back or by an answer that
  /// was faster, nor while something lies over it. A pop by a navigator goes to
  /// whatever is on top of it, which then is the page under the alert, or what
  /// lies over it.
  static void close(BuildContext context, [Object? value]) {
    if (!context.mounted) return;
    final route = ModalRoute.of(context);
    assert(route is NfOverlayRoute, 'the context is not one in the alert');
    if (route is NfOverlayRoute && route.isCurrent) {
      route.navigator!.pop(value);
    }
  }

  @override
  State<NfAlert> createState() => _NfAlertState();
}

class _NfAlertState extends State<NfAlert> {
  /// The buttons, which stand under the scroll view or in it.
  final GlobalKey _buttonsKey = GlobalKey();

  final ScrollController _scroll = ScrollController();

  /// Where an arrow last sent the scroll view, while it is on its way.
  double? _goal;

  /// The focus node of each button there has been, by its id.
  final Map<String, FocusNode> _nodes = {};

  /// Whether the title and the text have changed since the alert opened: from
  /// then on each is a live region. Until then the reading of the route tells
  /// them.
  bool _hasNewTitle = false;
  bool _hasNewBody = false;

  /// Whether nothing lies over the alert.
  bool _isOnTop = true;

  /// Whether the button that focus was on has gone, or was switched off, and
  /// focus has not been put on another one since.
  bool _hasLostFocus = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isOnTop = ModalRoute.isCurrentOf(context) ?? true;
    // The button that opened what lay over the alert may be gone by now.
    if (_hasLostFocus) _restoreFocus();
  }

  @override
  void didUpdateWidget(NfAlert old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) _hasNewTitle = true;
    if (old.body != widget.body) _hasNewBody = true;
    // Where focus is, or goes back to once nothing lies over the alert.
    final at = FocusScope.of(context, createDependency: false).focusedChild;
    for (final NfAlertAction(:id) in old.actions) {
      if (at == null || at != _nodes[id]) continue;
      if (!widget.actions.any((now) => now.id == id && now.onPressed != null)) {
        _hasLostFocus = true;
      }
    }
    if (_hasLostFocus) _restoreFocus();
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// The button that focus starts on, and goes to when the one it was on goes;
  /// null when every button is off.
  NfAlertAction? get _first {
    NfAlertAction? first;
    for (final action in widget.actions) {
      if (action.onPressed == null) continue;
      if (action.role == NfAlertRole.main) return action;
      if (first == null || action.role == NfAlertRole.plain) first = action;
    }
    return first;
  }

  /// Puts focus on [_first], since the button that had it is lost, unless
  /// something lies over the alert or every button is off: then it is done once
  /// that is over.
  ///
  /// `FocusRecovery` answers a loss first, in the focus change that reports it,
  /// and under another route Flutter does. The one goes by place, the other by
  /// what had focus before, and either could be what destroys something. This
  /// comes right behind them, before a frame is drawn.
  void _restoreFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduleMicrotask(() {
        if (!mounted || !_isOnTop || !_hasLostFocus) return;
        final node = _nodes[_first?.id];
        if (node == null) return;
        _hasLostFocus = false;
        node.requestFocus();
      });
    });
  }

  /// Scrolls what is above the buttons by most of its height, for an arrow
  /// that found no button in its way. False when there is nothing more to see
  /// there.
  bool _scrollOn(TraversalDirection direction) {
    final way = switch (direction) {
      TraversalDirection.up => -1,
      TraversalDirection.down => 1,
      _ => 0,
    };
    if (way == 0 || !_scroll.hasClients) return false;
    final position = _scroll.position;
    final body = context.nf.typography.body;
    final line =
        MediaQuery.textScalerOf(context).scale(body.fontSize!) *
        (body.height ?? 1);
    final from = position.isScrollingNotifier.value
        ? _goal ?? position.pixels
        : position.pixels;
    final goal =
        (from + way * math.max(line, position.viewportDimension - line)).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
    if (goal == from) return false;
    _goal = goal;
    if (NfMotion.reduced(context)) {
      position.jumpTo(goal);
    } else {
      final motion = context.nf.motion;
      unawaited(
        position.animateTo(
          goal,
          duration: motion.standard,
          curve: motion.standardCurve,
        ),
      );
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    assert(
      actions.isNotEmpty && actions.length <= 3,
      'an alert has one to three buttons',
    );
    assert(
      {for (final action in actions) action.id}.length == actions.length,
      'every button has an id of its own',
    );
    assert(
      actions.where((action) => action.role == NfAlertRole.main).length <= 1,
      'an alert has one main button at most',
    );
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final between = tv ? spacing.tvControlGap : spacing.s8;
    // The gap of an alert's text to its buttons (`confirmNf`).
    final above = (tv ? spacing.s12 : spacing.s16) + spacing.s8;
    // On a touch screen a button is laid out as high as its tap target, which
    // is more than it draws.
    final drawn = tokens.sizes.buttonM;
    final height = NfTouchTarget.applies(tokens, drawn)
        ? tokens.sizes.touchTarget
        : drawn;
    final apart = math.max(0.0, between - (height - drawn));
    final tallest = actions.length * (height + apart) - apart + above;

    final first = _first;
    final buttons = OverflowBar(
      key: _buttonsKey,
      alignment: tv ? MainAxisAlignment.start : MainAxisAlignment.end,
      overflowAlignment: tv
          ? OverflowBarAlignment.start
          : OverflowBarAlignment.end,
      spacing: between,
      overflowSpacing: apart,
      children: [
        for (final action in actions)
          NfButton(
            key: ValueKey(action.id),
            label: action.label,
            icon: action.icon,
            style: nfAlertButtonStyle(action.role, tv: tv),
            danger: action.role == NfAlertRole.danger,
            busy: action.busy,
            autofocus: action == first,
            focusNode: _nodes[action.id] ??= FocusNode(
              debugLabel: 'NfAlert ${action.id}',
            ),
            stopId: 'alert.${action.id}',
            onPressed: action.onPressed,
          ),
      ],
    );
    return FocusGroup(
      id: 'alert',
      kind: FocusGroupKind.panel,
      onEdge: _scrollOn,
      child: LayoutBuilder(
        builder: (context, box) {
          final together = tallest > box.maxHeight / 2;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  primary: false,
                  controller: _scroll,
                  // The focus of a button in it shows round the button.
                  clipBehavior: together ? Clip.none : Clip.hardEdge,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _content(tokens),
                      if (together) ...[SizedBox(height: above), buttons],
                    ],
                  ),
                ),
              ),
              if (!together) ...[SizedBox(height: above), buttons],
            ],
          );
        },
      ),
    );
  }

  /// What is above the buttons.
  Widget _content(NfTokens tokens) {
    final NfAlert(:title, :body, :child) = widget;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final gap = tv ? spacing.s12 : spacing.s16;
    Widget text(String text, {required Color color, bool names = false}) =>
        Semantics(
          namesRoute: names,
          liveRegion: _hasNewBody,
          child: Text(
            text,
            style: tokens.typography.body.copyWith(color: color),
          ),
        );
    final parts = [
      if (widget._isWaiting)
        Padding(
          padding: EdgeInsetsDirectional.only(top: spacing.s4),
          child: Row(
            children: [
              const NfSpinner(),
              SizedBox(width: gap),
              Expanded(
                child: text(body!, color: tokens.colors.text1, names: true),
              ),
            ],
          ),
        )
      else ...[
        if (title != null)
          Semantics(
            container: true,
            header: true,
            headingLevel: 1,
            namesRoute: true,
            liveRegion: _hasNewTitle,
            child: Text(
              title,
              style: tokens.typography.titleL.copyWith(
                color: tokens.colors.text1,
              ),
            ),
          ),
        if (body != null)
          text(body, color: tokens.colors.text2, names: title == null),
        if (child != null) ExcludeFocus(child: child),
      ],
    ];
    // Only the buttons reach into the padding at the end.
    final bleed = NfConfirmContent.bleedOf(tokens);
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: parts,
    );
    return bleed == null ? column : Padding(padding: bleed, child: column);
  }
}

/// How a button for [role] looks under an alert or a form. A TV has no text
/// buttons: there they rest tonal, and focus fills one.
NfButtonStyle nfAlertButtonStyle(NfAlertRole role, {required bool tv}) => tv
    ? NfButtonStyle.tonal
    : role == NfAlertRole.main
    ? NfButtonStyle.filled
    : NfButtonStyle.text;
