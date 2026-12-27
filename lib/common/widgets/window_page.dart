import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfContext,
        NfPageHeader,
        NfPageHeaderPart,
        RevealInsets,
        tvPx;

/// A page over the whole window that is opened with `showNfFullScreen`, and not
/// by the router: one for a PIN, or for what comes back from a backup.
///
/// It has the bar that every page has, with a Back and what [end] puts there. A
/// TV has [title] alone: there Back is a key of the remote.
class WindowPage extends StatelessWidget {
  const WindowPage({
    super.key,
    required this.group,
    this.title,
    this.end = const [],
    required this.child,
  });

  /// What its stops' ids begin with.
  final String group;

  final String? title;
  final List<NfPageHeaderPart> end;

  /// The page under the bar. It has the room there is, and keeps clear of the
  /// sides and of the bar at the bottom by [insetsOf].
  final Widget child;

  /// Closes the page that [context] is in, with [value].
  ///
  /// It does nothing once the page is closing. Such a page often closes when
  /// something slow is done, and a person may have gone Back meanwhile: a pop by
  /// the navigator would then take the page under it. Where something lies over
  /// it, it goes from under that.
  static void close(BuildContext context, [Object? value]) {
    if (!context.mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      route.navigator!.pop(value);
    } else {
      route.navigator!.removeRoute(route, value);
    }
  }

  /// What the page keeps clear of its edges.
  static EdgeInsets insetsOf(BuildContext context) {
    final spacing = context.nf.spacing;
    // The view's padding, not the media's (1E Ruling 31).
    final safe = MediaQuery.viewPaddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return EdgeInsets.fromLTRB(
      safe.left + spacing.gutter,
      spacing.s16,
      safe.right + spacing.gutter,
      spacing.s24 + math.max(safe.bottom, keyboard),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final title = this.title;
    final safe = MediaQuery.viewPaddingOf(context);
    final Widget? head;
    if (tokens.device != DeviceClass.tv) {
      head = Padding(
        padding: EdgeInsets.fromLTRB(safe.left, safe.top, safe.right, 0),
        child: NfPageHeader(
          isBar: true,
          title: title,
          onBack: () => unawaited(Navigator.maybePop(context)),
          backLabel: MaterialLocalizations.of(context).backButtonTooltip,
          backStopId: '$group.back',
          end: end,
        ),
      );
    } else if (title != null) {
      head = Padding(
        padding: EdgeInsetsDirectional.only(
          start: tokens.spacing.gutter,
          end: tokens.spacing.gutter,
          top: tvPx(54),
        ),
        child: Semantics(
          container: true,
          header: true,
          headingLevel: 1,
          child: Text(
            title,
            style: tokens.typography.titleL.copyWith(
              color: tokens.colors.text1,
            ),
          ),
        ),
      );
    } else {
      head = null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?head,
        Expanded(
          // What the focus comes to keeps clear of the bottom too, and doesn't
          // stand at the very edge of a TV.
          child: RevealInsets(bottom: insetsOf(context).bottom, child: child),
        ),
      ],
    );
  }
}
