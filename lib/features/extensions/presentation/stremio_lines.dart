import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        StremioDirectory,
        StremioDirectoryEmpty,
        StremioDirectoryFailed,
        StremioDirectoryOffline;
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/stremio_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The lines of Stremio's page that stand once on it, by their ids (plan 6G, §4).
/// A line with focus is the stop `settings-stremio.<id>`. The rows between them
/// are [StremioAddonRow.key] and [stremioEntryKey].
abstract final class StremioLine {
  static const String order = 'addons-order',
      noAddons = 'addons-none',
          /// "Add add-on" and "Discover", for whoever has none yet. The header, or a
          /// TV's band, has an "Add add-on" of its own.
          addFirst =
          'addons-add',
      toDiscover = 'addons-discover',
      failed = 'discover-failed',
      retry = 'discover-retry';
}

/// How the part [tab] of Stremio's page stands: the person's add-ons, or
/// Discover, or what came in its place.
///
/// - [before] is how it stood: a row that is being asked keeps its height by it.
/// - Where the part [isSearched], a search ([StremioRows.finds]) leaves the rows
///   that match, and nothing else.
/// - In a safe start nothing can be added.
/// - Where a website can be opened ([opensSites]), an add-on that is set up on one
///   has a button for it.
HubLayout stremioLayoutOf(
  StremioRows rows, {
  required StremioTab tab,
  required HubLayout before,
  required bool isSearched,
  required bool isSafeStart,
  required bool opensSites,
}) {
  final lines = <HubLine>[];
  void put(
    String id, {
    HubShape shape = const HubShape(),
    NfRowPlace place = NfRowPlace.only,
    int index = 0,
    bool isStop = false,
    bool isWide = false,
  }) => lines.add(
    HubLine(
      HubLineKind.own,
      id: id,
      index: index,
      shape: shape,
      place: place,
      isStop: isStop,
      isWide: isWide,
    ),
  );
  void still() {
    for (var i = 0; i < _still; i++) {
      lines.add(
        HubLine(
          HubLineKind.still,
          id: 'still-$i',
          index: i,
          place: _placeOf(i, _still),
          shape: const HubShape(noteLines: 1),
        ),
      );
    }
  }

  if (rows.isReading) {
    still();
    return HubLayout.own(lines);
  }
  final isResult = isSearched && rows.finds != null;

  if (tab == StremioTab.addons) {
    final addons = isResult ? rows.shownAddons : rows.addons;
    // Of one there is no first.
    if (!isResult && addons.length > 1) put(StremioLine.order);
    if (!isResult && addons.isEmpty) {
      put(StremioLine.noAddons);
      if (!isSafeStart) {
        put(
          StremioLine.addFirst,
          place: NfRowPlace.first,
          shape: _bare,
          isStop: true,
        );
        put(
          StremioLine.toDiscover,
          place: NfRowPlace.last,
          shape: _bare,
          isStop: true,
        );
      }
    }
    for (final (index, one) in addons.indexed) {
      put(
        one.key,
        index: index,
        place: _placeOf(index, addons.length),
        shape: _shapeOf(
          one,
          before: before.shapeOf(one.key),
          opensSites: opensSites,
        ),
        isStop: true,
      );
    }
    return HubLayout.own(lines);
  }

  final entries = rows.shownEntries;
  for (final (index, entry) in entries.indexed) {
    put(
      stremioEntryKey(entry),
      index: index,
      place: _placeOf(index, entries.length),
      shape: HubShape(
        noteLines: 1,
        control: !rows.added.containsKey(entry.item.token),
      ),
      isStop: true,
    );
  }
  if (isResult) return HubLayout.own(lines);
  final directory = rows.directory;
  if (directory == null) still();
  if (_hasEnd(directory)) {
    put(StremioLine.failed, isWide: true);
    if (directory is! StremioDirectoryEmpty) {
      put(StremioLine.retry, shape: _bare, isStop: true, isWide: true);
    }
  }
  return HubLayout.own(lines);
}

/// How many rows stand still where some will be.
const int _still = 3;

/// A row with a name alone.
const HubShape _bare = HubShape(lineLines: 0);

/// Whether a line stands in place of Discover's list ([stremioEndOf]).
bool _hasEnd(StremioDirectory? directory) =>
    directory is StremioDirectoryEmpty ||
    directory is StremioDirectoryOffline ||
    directory is StremioDirectoryFailed;

NfRowPlace _placeOf(int index, int count) => switch (index) {
  0 => count == 1 ? NfRowPlace.only : NfRowPlace.first,
  _ => index == count - 1 ? NfRowPlace.last : NfRowPlace.middle,
};

/// What a person has to read whole has two lines, and a row that is being asked
/// keeps them. It has its switch, and before it the button that sets it up; one
/// that was removed has the button that adds it again.
HubShape _shapeOf(
  StremioAddonRow row, {
  required HubShape before,
  required bool opensSites,
}) => HubShape(
  noteLines: switch (row.note) {
    StremioAtSite() || StremioNoAnswer() || StremioOff(helps: true) => 2,
    StremioAsked() => before.noteLines > 1 ? before.noteLines : 1,
    _ => 1,
  },
  control: true,
  toggle: !row.isGone && !(opensSites && row.isConfigurable),
  switchAfter: !row.isGone,
);

/// What stands in place of Discover's list: why it isn't there.
String stremioEndOf(StremioTexts texts, StremioDirectory? directory) =>
    switch (directory) {
      // Their reasons speak of an address that somebody typed, and nobody typed
      // Stremio's.
      StremioDirectoryFailed(:final fault)
          when fault.code == CatalogFaultCode.webPage ||
              fault.code == CatalogFaultCode.broken ||
              fault.code == CatalogFaultCode.notARepository =>
        texts.l10n.extDiscoverUnread,
      StremioDirectoryFailed(:final fault) => texts.l10n.extDiscoverFailed(
        texts.reason(fault),
      ),
      StremioDirectoryOffline() => texts.l10n.extDiscoverOffline,
      _ => texts.l10n.extDiscoverEmpty,
    };

/// What stands in the add-ons' place while there are none. In a safe start
/// nothing can be added, and nothing stands below.
String stremioNoneOf(AppLocalizations l10n, {required bool isSafeStart}) =>
    isSafeStart
    ? HubTexts.firstSentence(l10n.extAddonsNone)
    : l10n.extAddonsNone;

/// How high the lines of [stremioLayoutOf] are, in a column [_width] wide.
final class StremioHeights {
  StremioHeights(
    this._context,
    this._width, {
    required this.directory,
    required this.isSafeStart,
  }) : _tokens = _context.nf,
       _scaler = MediaQuery.textScalerOf(_context),
       _window = FormFactor.of(_context).window,
       _l10n = AppLocalizations.of(_context)!;

  final BuildContext _context;
  final double _width;

  /// What the note in Discover's place says.
  final StremioDirectory? directory;

  /// Whether nothing can be added, for the words where no add-on is.
  final bool isSafeStart;
  final NfTokens _tokens;
  final TextScaler _scaler;
  final WindowClass _window;
  final AppLocalizations _l10n;

  /// Two thousand rows have a handful of shapes.
  final Map<(HubShape, NfRowPlace), double> _rows = {};

  double of(HubLine line, int index) => switch (line.id) {
    StremioLine.order => _noteOf(_l10n.extAddonsOrder),
    StremioLine.noAddons => _noteOf(
      stremioNoneOf(_l10n, isSafeStart: isSafeStart),
    ),
    StremioLine.failed => _noteOf(stremioEndOf(StremioTexts(_l10n), directory)),
    _ => _rowOf(line),
  };

  double _rowOf(HubLine line) => _rows[(line.shape, line.place)] ??=
      line.shape.extentIn(_tokens, _scaler, _window, line.place) +
      _tokens.sizes.rowsApart;

  double _noteOf(String text) =>
      NfInfoNote(text).heightIn(_context, _width) + _tokens.spacing.s8;
}
