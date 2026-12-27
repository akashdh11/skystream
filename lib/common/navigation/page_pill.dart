/// A page's own pill at the end of the line on which the shell's pill lies (the
/// owner, 27 December 2026): how Home and Explore have their controls there, in
/// every window with a pill at its top.
library;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfMotion,
        NfPillAway,
        RevealInsets,
        RevealPolicy;
import 'package:skystream/common/navigation/pill_line_end.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart';

/// Tells the pages whether the shell's pill is out of the way: on a phone held
/// sideways, where it hides as the page scrolls down. The shell puts it round its
/// tabs.
class ShellPillScope extends InheritedWidget {
  /// Puts [hides] over [child].
  const ShellPillScope({super.key, required this.hides, required super.child});

  /// Whether the shell's pill is hidden, or null where it never hides.
  final ValueListenable<bool>? hides;

  @override
  bool updateShouldNotify(ShellPillScope oldWidget) =>
      !identical(hides, oldWidget.hides);
}

/// Takes [child], a part of the page's on the line of the shell's pill, out of the
/// way with that pill, and brings it back with it: at the same time, as far and as
/// fast (`NfPillAway`).
class GoesWithShellPill extends StatelessWidget {
  /// [child], which goes and comes with the shell's pill.
  const GoesWithShellPill({super.key, required this.child});

  /// The page's part.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hides = context
        .dependOnInheritedWidgetOfExactType<ShellPillScope>()
        ?.hides;
    return ValueListenableBuilder<bool>(
      valueListenable: hides ?? const AlwaysStoppedAnimation<bool>(false),
      builder: (_, hidden, child) => NfPillAway(hidden: hidden, child: child!),
      child: child,
    );
  }
}

/// Moves [child], a page whose top stands still under the shell's pill, up by [by]
/// into the pill's room while that pill is out of the way, and back with it, as fast.
///
/// [child] is laid out [by] taller than the room it has, at rest and moved alike, so
/// nothing in it is laid out as it moves. While the pill shows, that much of its foot
/// lies under the edge of the window: [child] keeps [by] free at its end, and what is
/// brought into view comes to rest above it ([RevealInsets]).
///
/// Under Reduce Motion it moves at once.
class RisesWithShellPill extends StatelessWidget {
  /// [child], which takes the pill's room, [by] dp high, while the pill is away.
  const RisesWithShellPill({super.key, required this.by, required this.child})
    : assert(by >= 0, 'by is not negative');

  /// How far [child] moves up, in dp: 0 under a pill that never goes.
  final double by;

  /// The page.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hides = context
        .dependOnInheritedWidgetOfExactType<ShellPillScope>()
        ?.hides;
    final motion = context.nf.motion;
    final still = NfMotion.reduced(context);
    return ValueListenableBuilder<bool>(
      valueListenable: hides ?? const AlwaysStoppedAnimation<bool>(false),
      builder: (_, hidden, child) => RevealInsets(
        bottom: hidden ? 0 : by,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: hidden ? by : 0),
          duration: still ? Duration.zero : motion.standard,
          curve: motion.standardCurve,
          builder: (_, up, child) =>
              Transform.translate(offset: Offset(0, -up), child: child),
          child: child,
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            bottom: -by,
            child: RepaintBoundary(child: child),
          ),
        ],
      ),
    );
  }
}

/// The first sliver of a page that has a pill of its own: the [pill] at the place
/// that [PillLineEnd] gives it, which stays there as the page scrolls under it. It
/// takes no room, and what lies beside it shows and is hit.
///
/// What is brought into view comes to rest under it, on a page in [PagePillReveals].
///
/// Its focus group, [group], is entered at [entryStopId]. Tab comes to it first of
/// the page, wherever the page is, so it goes from the shell's pill to this one and
/// on to the page.
class PagePillBand extends StatelessWidget {
  /// The band of [pill], and of [others] on its line.
  const PagePillBand({
    super.key,
    required this.group,
    required this.entryStopId,
    required this.place,
    required this.pill,
    this.others = const [],
  });

  /// The id of its focus group.
  final String group;

  /// The stop that the group is entered at.
  final String entryStopId;

  /// Where the pill stands.
  final PillLineEnd place;

  /// The pill, at most [PillLineEnd.most] wide, or null for none.
  final Widget? pill;

  /// What else the page has there, each placed in a `Stack` as wide as the page.
  final List<Widget> others;

  @override
  Widget build(BuildContext context) => PinnedBandSliver.bare(
    child: FocusTraversalOrder(
      order: const NumericFocusOrder(0),
      child: FocusGroup(
        id: group,
        kind: FocusGroupKind.band,
        entry: FocusEntry.first,
        entryStopId: entryStopId,
        bandReveal: const RevealPolicy.pageStart(),
        staysOver: true,
        child: SizedBox(
          height: place.foot,
          child: Stack(
            children: [
              if (pill case final pill?)
                PositionedDirectional(
                  top: place.top,
                  end: place.end,
                  height: place.height,
                  child: GoesWithShellPill(child: pill),
                ),
              ...others,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tells the focus engine what covers a page that may have a [PagePillBand]: the band,
/// which it knows of as of any header that stays, reaches at least as far down as the
/// shell's pill, so that pill's room isn't counted besides.
class PagePillReveals extends StatelessWidget {
  /// The page [child], whose pill stands at [place].
  const PagePillReveals({super.key, required this.place, required this.child});

  /// Where the page's pill stands, or null while it has none.
  final PillLineEnd? place;

  /// The page.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final insets = ShellInsets.of(context);
    return RevealInsets(
      top: place == null ? insets.top : 0,
      bottom: insets.bottom,
      child: child,
    );
  }
}
