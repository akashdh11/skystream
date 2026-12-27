/// What a tab of Library gives Library's screen to show (plan 5A, 5A-R15 and
/// 5A-R21).
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:skystream/common/navigation/shell_insets.dart';

/// What a tab of Library shows under the header: its toolbar, if it has one,
/// and its rows, or the [state] it is in.
///
/// It is a value, not a widget. Each tab has a function that builds its frame
/// from what it watches, and `LibraryScreen`, the one page of all three, lays
/// it out: the places from the boards, the room at the sides and at the
/// bottom, the scroll view with the tab's place in it, the words of a state,
/// and where a TV's focus goes. So nothing here pads or scrolls.
@immutable
class LibraryFrame {
  /// The frame of [tab]: its [slivers] with a [toolbar] over them, or its
  /// [state].
  const LibraryFrame({
    required this.tab,
    this.toolbar,
    this.toolbarStays = false,
    this.row,
    this.slivers = const [],
    this.entryStop,
    this.state,
  });

  /// The tab this is the frame of.
  final LibraryTab tab;

  /// The bar over the rows, an `NfToolbar`, or null for none.
  ///
  /// It is given `NfSizes.mediaRowPadding` less room at its sides than the
  /// page's gutter, which it draws in by itself. It scrolls away with the
  /// rows, but for Downloads' on a TV, which stays with the header, and while
  /// it [toolbarStays].
  final Widget? toolbar;

  /// Whether the [toolbar] stops at the top of the page while the rows go on
  /// under it: while somebody is picking, since what they pick is acted on
  /// there. It is the same bar in the same place either way.
  final bool toolbarStays;

  /// A row of cards over the [slivers], which scrolls sideways, or null for none.
  /// It has all of the page's width, and leaves the room at its sides itself.
  final Widget? row;

  /// The rows, or the grid. Each sliver has what the kit's part draws in of the
  /// page's gutters by itself: Downloads' as much as a media row does, as the
  /// [toolbar] has it, and a grid of posters all of them.
  ///
  /// The tab's place is found again as they are laid out, so their extents
  /// have to be known without building every row.
  final List<Widget> slivers;

  /// The stop of the first row or card, where a TV's focus starts, and where
  /// Down goes from the tab when there is no [toolbar]. Null while there is
  /// none.
  final String? entryStop;

  /// What shows in the place of the [slivers], or null while they do.
  final LibraryState? state;
}

/// The room at the page's sides over [context]: what the shell's chrome or the
/// system takes there, and the gutter, as on every page of the app, however wide
/// the window is. It is [less] smaller for what draws that much in by itself.
EdgeInsetsDirectional librarySidesOf(BuildContext context, {double less = 0}) {
  final sides = ShellInsets.sidesOf(context);
  final gutter = context.nf.spacing.gutter - less;
  return EdgeInsetsDirectional.only(
    start: sides.start + gutter,
    end: sides.end + gutter,
  );
}

/// The tabs' focus group, whose stops are [libraryTabStop]'s.
const String libraryTabsGroup = 'library-tabs';

/// The focus stop of [tab] on the tabs.
String libraryTabStop(LibraryTab tab) => '$libraryTabsGroup.${tab.name}';

/// What a tab shows while it has no rows to show.
///
/// The screen has the words and the button of each tab's, so that the three
/// tabs say the same things the same way.
sealed class LibraryState {
  const LibraryState();
}

/// The tab has nothing in it.
final class LibraryEmpty extends LibraryState {
  /// The state of a tab with nothing in it.
  const LibraryEmpty();
}

/// What the tab shows couldn't be read.
final class LibraryFailed extends LibraryState {
  /// The state of a tab that couldn't be read, whose Retry calls [onRetry].
  const LibraryFailed({required this.onRetry});

  /// Asks again. The tab stays in this state until the answer is there, so
  /// that Retry keeps its focus.
  final VoidCallback onRetry;
}

/// What the tab shows hasn't been read yet.
final class LibraryLoading extends LibraryState {
  /// The state of a tab still to be read, with [shapes] in its rows' place
  /// once that has taken a while.
  const LibraryLoading({this.shapes = const []});

  /// Still shapes in the places and the sizes of the rows to come, laid out as
  /// [LibraryFrame.slivers] are.
  final List<Widget> shapes;
}
