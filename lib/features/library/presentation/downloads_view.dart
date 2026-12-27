/// Library's Downloads on the screen (plan 5A, task 5A-9): the frame of the
/// tab, and its one lazy list.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart'
    show RenderSliver, ScrollDirection, SliverConstraints;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfSkeleton,
        afterFrameFocus;
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, focusedContext, stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/downloads_live.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/saved_play.dart';
import 'package:skystream/features/library/presentation/anchored_rows.dart';
import 'package:skystream/features/library/presentation/download_lines.dart';
import 'package:skystream/features/library/presentation/download_row.dart';
import 'package:skystream/features/library/presentation/downloads_bar.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';

/// The frame of the Downloads tab. While it is watched, so is the disk, what is
/// to go on goes on, and a press of Play may open the player.
///
/// What it watches here builds the page anew, so that is only which row is the
/// first, and whether there is any. The rest is watched by the list, and by
/// each row.
@Dependencies([DownloadsSelection])
LibraryFrame downloadsFrame(BuildContext context, WidgetRef ref) {
  ref
    ..watch(downloadLooksWhileShownProvider)
    ..watch(downloadsAttendedProvider)
    // For as long as they show. Its state is a row's own affair.
    ..listen(savedPlayProvider, (_, _) {});
  final first = ref.watch(
    downloadsListProvider.select(
      (state) => state.whenData((list) => list.first),
    ),
  );
  const tab = LibraryTab.downloads;
  if (first.value case final key?) {
    return LibraryFrame(
      tab: tab,
      toolbar: const DownloadsBar(),
      toolbarStays: ref.watch(
        downloadsSelectionProvider.select((ticked) => ticked != null),
      ),
      entryStop: downloadStopOf(key),
      slivers: const [_Rows()],
    );
  }
  return LibraryFrame(
    tab: tab,
    state: switch (first) {
      AsyncValue(hasError: true) => LibraryFailed(
        onRetry: () => ref.invalidate(libraryDownloadsProvider),
      ),
      // There was nothing when somebody looked last, which says nothing of now.
      AsyncValue(hasValue: true, isLoading: false) => const LibraryEmpty(),
      _ => const LibraryLoading(shapes: [_Shapes()]),
    },
  );
}

/// The rows, in one list that builds what is in view.
///
/// Each row's height follows from what it holds (`DownloadShape`), so no row is
/// measured, and none is kept alive. Only what the rows can say is, once each
/// ([DownloadLines]). The list is laid out again only when its
/// rows, their places or their heights change; what they say they watch
/// themselves. What the person sees stays where it is meanwhile
/// ([AnchoredRows]), and focus goes with its row, or to the one that stands for
/// it (`DownloadsList.standInFor`).
@Dependencies([DownloadsSelection])
class _Rows extends ConsumerStatefulWidget {
  const _Rows();

  @override
  ConsumerState<_Rows> createState() => _RowsState();
}

class _RowsState extends ConsumerState<_Rows> implements DownloadsInView {
  /// The rows built so far. A row that is handed the list's next build as the
  /// same widget isn't built again.
  final Map<String, DownloadLine> _lines = {};
  RowsLayout? _layout;
  Object? _routeKey;

  /// Which row stands for one that has gone, in the change being drawn.
  String? Function(String key)? _heirOf;

  /// The row that had focus and is done, in the change being drawn. It has left
  /// for "Downloaded", and the page doesn't go with it.
  String? _left;

  late final DownloadsHostState _host = DownloadsHost.of(context);

  @override
  void initState() {
    super.initState();
    _host.rows = this;
  }

  @override
  void dispose() {
    if (identical(_host.rows, this)) _host.rows = null;
    super.dispose();
  }

  @override
  List<String> get inView {
    final list = context.findRenderObject();
    final layout = _layout;
    if (list is! RenderSliver || layout == null) return const [];
    final SliverConstraints(:scrollOffset, :overlap, :remainingPaintExtent) =
        list.constraints;
    return layout.between(
      scrollOffset + overlap,
      scrollOffset + remainingPaintExtent,
    );
  }

  /// The row that has focus, while focus shows. The list is built in the frame
  /// that takes another tab's rows out, and focus with them.
  String? get _focused => focusShows
      ? focusedContext?.findAncestorWidgetOfExactType<DownloadLine>()?.entryKey
      : null;

  void _changed(DownloadsList? before, DownloadsList? now) {
    if (before == null || now == null) return;
    _heirOf = (key) => now.standInFor(key, before: before);
    final focused = _focused;
    if (focused == null) return;
    if (now.placeOf(focused) != null) {
      final next = now.successorOf(focused, before: before);
      if (next == null) return;
      _left = focused;
      _focus(next);
      return;
    }
    final heir = _heirOf!(focused);
    // Without a row left the page goes to its tab.
    if (heir != null) _focus(heir);
  }

  /// Puts focus on the row [key], once it is drawn and the kit's recovery has
  /// had its turn.
  void _focus(String key) => afterFrameFocus(() {
    final routeKey = _routeKey;
    if (!mounted || routeKey == null) return;
    FocusEngine.of(context).focusStop(routeKey, downloadStopOf(key));
  });

  /// Ends a glide that brings the row with focus into view. It goes to an
  /// offset from before the rows changed, so it would undo what [AnchoredRows]
  /// has just put right; the row's own reveal is asked for again. A scroll of the
  /// person's own goes on, with the page as it lies now.
  void _endGlide(String key) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final position = Scrollable.maybeOf(context)?.position;
        if (position == null || !position.isScrollingNotifier.value) return;
        if (position.userScrollDirection != ScrollDirection.idle) return;
        position.jumpTo(position.pixels);
        final routeKey = _routeKey;
        final stop = stopIdOf(FocusManager.instance.primaryFocus);
        if (routeKey != null && stop != null && _focused == key) {
          FocusEngine.of(context).focusStop(routeKey, stop);
        }
      });

  @override
  Widget build(BuildContext context) {
    ref.listen(
      downloadsListProvider,
      (before, now) => _changed(before?.value, now.value),
    );
    final rows = ref.watch(
      downloadsListProvider.select(
        (state) => _RowShapes(state.value?.entries ?? const []),
      ),
    );
    final lines = ref.watch(downloadLinesProvider);
    final extents = <DownloadShape, double>{};
    final columns = downloadColumnsIn(context);
    final layout = RowsLayout(
      rows.keys,
      [
        for (final shape in rows.shapes)
          extents[shape] ??= shape.extentIn(context, lines),
      ],
      columns: columns,
      lies: rows.lies,
    );
    final left = _left;
    _left = null;
    final focused = _focused == left ? null : _focused;
    if (focused != null && _layout?.isAs(layout) == false) _endGlide(focused);
    _layout = layout;
    _lines.removeWhere((key, _) => layout.placeOf(key) == null);
    return RouteNote(
      onRoute: (_, routeKey) => _routeKey = routeKey,
      child: FocusGroup(
        id: downloadsGroup,
        kind: columns == 1 ? FocusGroupKind.list : FocusGroupKind.columns,
        child: AnchoredRows(
          layout: layout,
          gap: downloadGapIn(context),
          held: focused,
          heirOf: _heirOf,
          row: (key) => _lines[key] ??= DownloadLine(key),
        ),
      ),
    );
  }
}

/// The keys of the list and the shape of each line: all that the list itself
/// goes by.
@immutable
final class _RowShapes {
  _RowShapes(List<DownloadsEntry> entries)
    : keys = [for (final entry in entries) entry.key],
      shapes = [
        for (var i = 0; i < entries.length; i++) DownloadShape.of(entries, i),
      ],
      lies = [
        for (final entry in entries)
          switch (entry) {
            DownloadsHead() => RowLies.across,
            // An open show's episodes are under it.
            DownloadEntry(show: _?) => RowLies.under,
            _ => RowLies.next,
          },
      ];

  final List<String> keys;
  final List<DownloadShape> shapes;

  /// Where each lies among several columns.
  final List<RowLies> lies;

  @override
  bool operator ==(Object other) =>
      other is _RowShapes &&
      listEquals(other.keys, keys) &&
      listEquals(other.shapes, shapes) &&
      listEquals(other.lies, lies);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(keys),
    Object.hashAll(shapes),
    Object.hashAll(lies),
  );
}

/// Still shapes where the rows will be, while the store is read.
class _Shapes extends StatelessWidget {
  const _Shapes();

  static const int _count = 4;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes, spacing = tokens.spacing;
    final art = sizes.mediaRowArt;
    final padding = sizes.mediaRowPadding;
    final shape = Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        padding,
        padding,
        padding + sizes.mediaRowGap,
      ),
      child: Row(
        spacing: sizes.mediaRowSpace,
        children: [
          NfSkeleton.box(width: art.width, height: art.height),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.s8,
              children: const [
                NfSkeleton.text(width: 160),
                NfSkeleton.text(width: 100, caption: true),
              ],
            ),
          ),
        ],
      ),
    );
    final columns = downloadColumnsIn(context), gap = downloadGapIn(context);
    return SliverList.builder(
      itemCount: _count,
      itemBuilder: (context, _) => Row(
        spacing: gap,
        children: [
          for (var column = 0; column < columns; column++)
            Expanded(child: shape),
        ],
      ),
    );
  }
}
