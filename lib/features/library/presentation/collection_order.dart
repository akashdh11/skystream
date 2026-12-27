/// Changing the order of a collection's titles (batch 1, part 12).
library;

import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        InputModality,
        NfArtwork,
        NfContext,
        NfIcons,
        NfToasts;
import 'package:sky_data/sky_data.dart' show ListedBookmark;
import 'package:skystream/common/browse/collection_parts.dart';
import 'package:skystream/common/data/data_providers.dart'
    show collectionStoreProvider;
import 'package:skystream/common/data/try_write.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The titles of the collection [id] as rows that can be moved, a sliver.
///
/// - **By hand:** a row is dragged by its handle, or by itself after a long press.
/// - **By keys:** OK or Enter picks a row up. It then goes wherever focus goes, up
///   and down, until OK puts it down, or Back ([CollectionOrderState.putDown]).
/// - **By a screen reader:** each row can be moved by its own actions, which
///   Flutter's list brings along.
///
/// Each move is written as it ends, and changes the one title. While one is being
/// moved or written the rows are the page's own; else they are the store's.
class CollectionOrder extends ConsumerStatefulWidget {
  const CollectionOrder({super.key, required this.id, required this.rows});

  final String id;
  final List<ListedBookmark> rows;

  /// The rows' focus group: their stops are `collection-order.<place>`.
  static const String group = 'collection-order';

  @override
  ConsumerState<CollectionOrder> createState() => CollectionOrderState();
}

class CollectionOrderState extends ConsumerState<CollectionOrder> {
  late List<ListedBookmark> _rows = widget.rows;

  /// Where the row that the keys have picked up is now, and where it was.
  int? _raised;
  int? _raisedFrom;

  /// The title that is dragged, until it lies in its place, and where it was.
  String? _dragged;
  int? _draggedFrom;

  /// Whether [_rows] has a move that wasn't written.
  bool _isOff = false;

  /// How wide the place is that a row is dragged by.
  static const double _handle = 48;

  /// How many moves are being written.
  int _writing = 0;

  @override
  void didUpdateWidget(CollectionOrder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.rows, oldWidget.rows) && !_isBusy) _take();
  }

  /// Whether a title is in hand, or a move is being written.
  bool get _isBusy => _raised != null || _dragged != null || _writing > 0;

  void _take() {
    _rows = widget.rows;
    _isOff = false;
  }

  /// Shows the store's rows again where they aren't the page's: a move was refused,
  /// or titles came or went while one was in hand.
  void _catchUp() {
    if (!mounted || _isBusy) return;
    final isSame =
        !_isOff &&
        _rows.length == widget.rows.length &&
        _urls(_rows).toSet().containsAll(_urls(widget.rows));
    if (!isSame) setState(_take);
  }

  static List<String> _urls(List<ListedBookmark> rows) => [
    for (final row in rows) row.bookmark.url,
  ];

  void _put(int from, int to) {
    final rows = [..._rows];
    rows.insert(to, rows.removeAt(from));
    _rows = rows;
  }

  Future<void> _write(int at) async {
    final url = _rows[at].bookmark.url;
    final before = _rows.elementAtOrNull(at + 1)?.bookmark.url;
    final store = ref.read(collectionStoreProvider);
    _writing++;
    final done = await tryWrite(
      NfToasts.of(context),
      () => store.move(widget.id, url, before: before),
      refused: AppLocalizations.of(context)!.settingsNotSavedUndone,
    );
    _writing--;
    if (!(done ?? false)) _isOff = true;
    _catchUp();
  }

  // --- By hand ---

  void _lifted(int at) {
    _dragged = _rows[at].bookmark.url;
    _draggedFrom = at;
    putDown();
  }

  /// The system took the finger away, and the title is where it was.
  void _cancelled(PointerCancelEvent _) {
    if (_dragged == null) return;
    _dragged = _draggedFrom = null;
    _catchUp();
  }

  /// The title that is dragged was let go over the place [to], counted while it is
  /// still in its own. Where that is no move, [_dropped] never comes.
  void _letGo(int to) {
    final from = _draggedFrom;
    if (from == null || to != from && to != from + 1) return;
    _dragged = _draggedFrom = null;
    _catchUp();
  }

  void _dropped(int from, int to) {
    _dragged = _draggedFrom = null;
    if (from == to) return _catchUp();
    setState(() => _put(from, to));
    unawaited(_write(to));
  }

  // --- By keys ---

  void _pressed(int at) {
    if (putDown()) return;
    // A tap or a click does nothing: a finger and a mouse drag.
    if (!InputModality.of(context).focusVisible) return;
    setState(() => _raised = _raisedFrom = at);
  }

  /// Puts the row down that the keys have picked up, and says whether there was one.
  bool putDown() {
    final at = _raised;
    if (at == null) return false;
    final from = _raisedFrom;
    setState(() => _raised = _raisedFrom = null);
    at == from ? _catchUp() : unawaited(_write(at));
    return true;
  }

  /// Focus has come to the row at [at]: what is picked up comes along.
  void _focused(int at) {
    final from = _raised;
    if (from == null || from == at) return;
    setState(() {
      _put(from, at);
      _raised = at;
    });
  }

  /// Keeps a row that is picked up in the list.
  KeyEventResult _key(int at, KeyEvent event) {
    if (_raised == null) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final stays =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.tab ||
        (key == LogicalKeyboardKey.arrowUp && at == 0) ||
        (key == LogicalKeyboardKey.arrowDown && at == _rows.length - 1);
    return stays ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  Widget _row(BuildContext context, int at, {bool isRaised = false}) {
    final l10n = AppLocalizations.of(context)!;
    final isTv = context.nf.device == DeviceClass.tv;
    final bookmark = _rows[at].bookmark;
    final poster = bookmark.posterUrl.trim();
    final raised = isRaised || _raised == at;
    return CollectionRow(
      picture: NfArtwork.expand(
        url: poster.isEmpty ? null : poster,
        kind: ArtworkKind.poster,
        marksFailure: false,
      ),
      pictureSize: CollectionRow.poster,
      name: bookmark.title,
      line: l10n.collectionPlace(at + 1, _rows.length),
      isRaised: raised,
      end: (color) => SizedBox.square(
        dimension: isTv ? 24 : _handle,
        child: Icon(
          raised ? NfIcons.sort : NfIcons.dragHandle,
          size: 24,
          color: color,
        ),
      ),
      onTap: () => _pressed(at),
      stopId: '${CollectionOrder.group}.$at',
      order: at,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final gutter = tokens.spacing.gutter;
    final isTv = tokens.device == DeviceClass.tv;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
            child: Text(
              isTv ? l10n.collectionOrderByRemote : l10n.collectionOrderByHand,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: gutter - 8),
          sliver: FocusGroup(
            id: CollectionOrder.group,
            kind: FocusGroupKind.list,
            child: SliverReorderableList(
              itemCount: _rows.length,
              itemExtent: CollectionRow.heightOf(
                context,
                pictureSize: CollectionRow.poster,
              ),
              onReorderStart: _lifted,
              onReorderEnd: _letGo,
              onReorderItem: _dropped,
              proxyDecorator: (_, at, _) => _row(context, at, isRaised: true),
              // Keyed by the place: focus stays at one while a title moves to it.
              itemBuilder: (context, at) => ReorderableDelayedDragStartListener(
                key: ValueKey<int>(at),
                index: at,
                enabled: !isTv,
                child: Listener(
                  onPointerCancel: _cancelled,
                  child: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    includeSemantics: false,
                    onFocusChange: (has) {
                      if (has) _focused(at);
                    },
                    onKeyEvent: (_, event) => _key(at, event),
                    child: isTv
                        ? _row(context, at)
                        : _SaidAsOne(
                            label:
                                '${_rows[at].bookmark.title}, '
                                '${l10n.collectionPlace(at + 1, _rows.length)}',
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _row(context, at),
                                // Over the row, whose own surface takes every press.
                                PositionedDirectional(
                                  top: 0,
                                  bottom: 0,
                                  end: 0,
                                  width: _handle + 8,
                                  child: ReorderableDragStartListener(
                                    index: at,
                                    child: const MouseRegion(
                                      cursor: SystemMouseCursors.grab,
                                      child: SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One row for a screen reader: its name and its place, on the very node that the
/// list gives its actions to ("Move up" and the like). A row's own node would lie
/// in that one, which would then be a stop without a name.
///
/// A TV's row keeps its own: there it is picked up by a press.
class _SaidAsOne extends StatelessWidget {
  const _SaidAsOne({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    focusable: true,
    focused: Focus.of(context).hasFocus,
    child: ExcludeSemantics(child: child),
  );
}
