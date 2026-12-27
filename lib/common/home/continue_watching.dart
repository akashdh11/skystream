/// Continue watching (plan 3D, Rulings 3D-17 and 3D-18, with Ruling 3D-16's
/// low memory and Ruling 3D-20): the newest history rows that can reopen
/// their title, each with the target that opens it and its provider's label,
/// which Home's rail draws (3E); and how a history row turns back into that
/// target ([historyTargetOf]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        StremioTitle,
        TitleTarget,
        kCompletedFraction,
        kStartsOverFraction,
        redactAddresses,
        resumablePosition;
import 'package:sky_data/sky_data.dart'
    show HistoryEntry, HistoryStore, PrefKeys, Preferences;
import 'package:sky_extensions/sky_extensions.dart' show kStremioItemSource;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, historyStoreProvider, preferencesProvider;
import 'package:skystream/common/extensions/provider_labels.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/home/watched_words.dart' show isLiveRow;
import 'package:skystream/common/lifecycle/pressure_drop.dart'
    show PressureDrop, PressureDropHolder;

part 'continue_watching.g.dart';

/// The most rows Continue watching lists (Ruling 3D-17).
const int kContinueWatchingMax = 20;

/// How many of the newest history rows Continue watching reads first, and
/// the most it reads (Ruling 3D-17, M9): 40, doubled while too few of them
/// open, up to 1,000.
const int _firstWindow = 40;
const int _maxWindow = 1000;

/// One card of Continue watching (Ruling 3D-17): a history [row] that can
/// reopen its title, the [target] that opens it, and the label of the
/// provider that wrote it ([providerLabelOf]).
///
/// A hand-written value (Ruling 2J-11): equal by every field. Its [toString]
/// holds the row's title, the target and the label, every address in them
/// cut to its host, and never the row's own `toString`, which prints the
/// add-on's address and the last stream's whole (M8).
@immutable
final class ContinueWatchingItem {
  const ContinueWatchingItem(
    this.row,
    this.target, {
    this.providerLabel,
    this.elsewhere,
  });

  /// The history row: the title's name, art and progress, and for a series
  /// the episode played last.
  final HistoryEntry row;

  /// What the card opens: [historyTargetOf] of [row].
  final TitleTarget target;

  /// The name of the provider that wrote [row], or null when none shows: a
  /// placeholder's row, a TMDB row's, or a provider no longer installed.
  final String? providerLabel;

  /// How much of it was watched on another device, from 0 to 1, where that is
  /// newer than [row]: the place a press goes on from, so the card shows it.
  /// Null when [row] has the newest place, as this device's history always
  /// says; Home puts it in (`withPlacesElsewhere`).
  final double? elsewhere;

  /// Whether a play goes on where it was left, by the player's own rule
  /// ([resumablePosition]): not what has barely begun, what has nothing left to
  /// see, or a live channel.
  bool get resumes => switch (elsewhere) {
    final part? => part < kStartsOverFraction,
    null => resumesHere,
  };

  /// [resumes] by [row] alone: another player is told this device's place, and
  /// knows of no other. A series whose episode is finished goes on with the next.
  bool get resumesHere =>
      row.positionMs < row.durationMs * kCompletedFraction &&
      resumablePosition(
            position: Duration(milliseconds: row.positionMs),
            duration: Duration(milliseconds: row.durationMs),
            live: isLiveRow(row),
          ) !=
          null;

  /// This card with its place on another device.
  ContinueWatchingItem withElsewhere(double part) => ContinueWatchingItem(
    row,
    target,
    providerLabel: providerLabel,
    elsewhere: part,
  );

  @override
  bool operator ==(Object other) =>
      other is ContinueWatchingItem &&
      other.row == row &&
      other.target == target &&
      other.providerLabel == providerLabel &&
      other.elsewhere == elsewhere;

  @override
  int get hashCode => Object.hash(row, target, providerLabel, elsewhere);

  /// The title, the target, the label and the place elsewhere, every address cut
  /// to its host.
  @override
  String toString() => redactAddresses(
    'ContinueWatchingItem(${row.title}, $target'
    '${providerLabel == null ? '' : ', label: $providerLabel'}'
    '${elsewhere == null ? '' : ', elsewhere: $elsewhere'})',
  );
}

/// What reopens the title of the history [row], or null when nothing can
/// ([savedTitleTarget], with which bookmarks and downloads open too). With no
/// [view] it is what the row alone says, so a removed provider's row still
/// opens: its page says that the extension isn't installed.
TitleTarget? historyTargetOf(HistoryEntry row, {SearchableProviders? view}) =>
    savedTitleTarget(SavedTitle.ofHistory(row), view: view);

/// The name of the provider that wrote the history [row], as [view] has it now,
/// or null when none shows ([providerLabelOf]). [target] is what the row opens.
String? historyLabelOf(
  HistoryEntry row, {
  required TitleTarget? target,
  required SearchableProviders view,
}) => providerLabelOf(
  row.provider,
  // v2.8 left out the source of an add-on's title.
  source: target is StremioTitle ? kStremioItemSource : row.source,
  view: view,
);

/// Continue watching (Ruling 3D-17): the newest [kContinueWatchingMax]
/// history rows that can reopen their title, newest first, each with its
/// target ([historyTargetOf]) and its provider's label ([providerLabelOf]).
///
/// - **The app's, for the session** (keep-alive): Home's rail reads it, and
///   its rows stay while Home is in its tab's history (Ruling 3D-16).
/// - **After the data layer** (I5; carry 8, Ruling 3D-20): it watches
///   `dataReadyProvider`, and until that has completed, its value there and
///   not loading, it gives no value and reads nothing: no history and no
///   searchable view, whose build starts its drift watches. A data layer
///   that fails, or is readied again, is not completed.
/// - **What it reads:** the history store and the preferences, read before
///   anything else, and the searchable view, listened to and never watched
///   (N10). While `watchHistoryEnabled` is false it gives an empty list and
///   reads no history.
/// - **The window** (M9, N1): it reads the newest 40 rows first, and doubles
///   the window while fewer than 20 of its rows open whatever the view holds
///   and it came back full, up to 1,000 (40, 80, 160, 320, 640, 1,000), giving
///   nothing until the window settles. A row that only opens with the view,
///   as one stamped with an add-on's name, is kept with them until the view
///   says. The window keeps the size it reached until the list is
///   built again (a drop, or start-up's Retry): a change of the rows, the
///   switch or the view reads at that size, from which it may still double.
/// - **When it gives:** once the switch, the window and the view's first
///   value are read (a view that fails before its first value gives the rows
///   with no provider's label), then at each change of the rows, the switch
///   or the view; an equal list, item by item, is not given again. A failed
///   history read is given as the stream's error.
/// - **While nothing watches it** Riverpod pauses its stream, and it reads
///   nothing: its last list stays, and its next watcher reads the switch and
///   the window again, at the size the window reached.
/// - **Low memory** (Ruling 3D-16, I1): at a critical warning, a list nothing
///   watches drops now, and a watched one once its last watcher goes; a
///   `background` warning keeps it. The drop gives an empty list first, lets
///   go of its rows and the window it reached, and invalidates the list, so
///   whatever reaches it next builds it again: the window from 40. A read,
///   or a covered Home's rebuild, builds it while nothing watches it, and
///   [PressureDrop]'s priming pauses its stream until a watcher's return.
///   The warning is heard through the memory-pressure bus itself, registered
///   once a build, since Riverpod deactivates a provider's own subscriptions
///   while nothing watches it, which is when the warning must be heard.
///
/// A notifier rather than a function of a `Ref`, which Ruling 3D-17 writes:
/// Riverpod pauses a stream provider's own subscription to its stream while
/// nothing watches it, so a list a function's stream gave while unwatched
/// would wait in that stream and never reach the provider before the drop's
/// invalidation; the notifier sets the empty list itself. Its value and its
/// name are the function's.
@Riverpod(keepAlive: true)
class ContinueWatching extends _$ContinueWatching
    with
        PressureDrop<
          _Rail,
          AsyncValue<List<ContinueWatchingItem>>,
          List<ContinueWatchingItem>
        > {
  @override
  Stream<List<ContinueWatchingItem>> build() {
    // The current build's reading of history, the drop's holder: none while
    // the data layer is not ready, and once the list has dropped.
    holdNone();
    final ready = ref.watch(dataReadyProvider);
    if (ready is! AsyncData<void> || ready.isLoading) {
      // The data layer is not ready: no value, and nothing read yet.
      final waiting = StreamController<List<ContinueWatchingItem>>();
      ref.onDispose(waiting.close);
      return waiting.stream;
    }
    final built = ref;
    final rail = _Rail(
      history: ref.read(historyStoreProvider),
      prefs: ref.read(preferencesProvider),
      // Something watches the list: an active listener (Ruling 3D-16).
      watched: () => built.mounted && !built.isPaused,
    );
    ref.onDispose(rail.close);
    // Held as this build's, and registered with the bus itself, a plain
    // callback Riverpod never pauses, so that a warning reaches the list while
    // nothing watches it; its leave at `ref.onCancel`; its return primed,
    // should this build be made unwatched, the priming's close pausing its
    // stream (Ruling 3G-119).
    holdForDrop(
      rail,
      listenOnce: () => built.container
          .listen<AsyncValue<List<ContinueWatchingItem>>>(
            continueWatchingProvider,
            (_, _) {},
          )
          .close(),
    );
    // The view's value, as it holds one while loading again or failing too;
    // with none, a failure, given or being retried, is a failed view.
    ref.listen<AsyncValue<SearchableProviders>>(searchableProvidersProvider, (
      _,
      next,
    ) {
      if (next.value case final view?) {
        rail.view = view;
      } else if (next.hasError) {
        rail.viewFailed();
      }
    }, fireImmediately: true);
    rail.start();
    return rail.items;
  }

  /// The drop's own state (Ruling 3D-16, I1), which [PressureDrop] sets at a
  /// critical warning: at once while nothing watches the list, else once its
  /// last watcher goes; `background`, no sign the process goes, keeps it.
  /// The drop, in this order:
  /// 1. an empty list;
  /// 2. the rows and the window it reached let go, nothing read any more;
  /// 3. `ref.invalidateSelf()`, which on a paused provider runs its disposers
  ///    and schedules no rebuild, so the list keeps only the empty list
  ///    until something builds it again: a watcher's return, a read, or a
  ///    covered Home's rebuild, the last two while nothing watches it, which
  ///    [PressureDrop]'s priming covers.
  @override
  AsyncValue<List<ContinueWatchingItem>> get droppedState =>
      const AsyncData([]);
}

/// One build's reading of history for Continue watching, from its start to
/// its close: the switch, the window and the rows of it that open, the view,
/// and the lists it gives. It reads nothing while Riverpod pauses its stream.
/// Its low-memory drop is [PressureDrop]'s.
final class _Rail extends PressureDropHolder {
  _Rail({
    required this.history,
    required this.prefs,
    required bool Function() watched,
  }) : _watched = watched;

  final HistoryStore history;
  final Preferences prefs;

  final bool Function() _watched;

  /// Whether something watches the list now.
  @override
  bool get watched => _watched();

  late final StreamController<List<ContinueWatchingItem>> _out =
      StreamController(onPause: _pause, onResume: _resume);

  /// The lists, each different from the one before.
  Stream<List<ContinueWatchingItem>> get items => _out.stream;

  /// How many of the newest rows are read: kept until the list is built
  /// again.
  int _window = _firstWindow;

  /// The newest rows of the settled window that open or may open with the
  /// view, newest first, down to the last that is needed when none of the
  /// second kind does. Null until a window has settled, and while the switch
  /// is off.
  List<HistoryEntry>? _opening;

  /// The searchable view's last value: null until it has given one.
  SearchableProviders? _view;

  /// The switch as last read: false until it has been read.
  bool _enabled = false;

  /// The last list given.
  List<ContinueWatchingItem>? _last;

  StreamSubscription<bool>? _switch;
  StreamSubscription<List<HistoryEntry>>? _reading;

  /// Whether Riverpod has paused the list's stream: nothing watches it.
  bool _paused = false;

  bool _closed = false;

  /// Whether it has closed: nothing more is read or given.
  @override
  bool get closed => _closed;

  /// Starts following the switch, and with it history.
  void start() => _followSwitch();

  /// The searchable view's newest value: the labels made again.
  set view(SearchableProviders view) {
    _view = view;
    _make();
  }

  /// The searchable view failed: before its first value the rows are given
  /// with no provider's label, and after it the labels stay.
  void viewFailed() {
    if (_view == null) view = const SearchableProviders([]);
  }

  void _followSwitch() {
    unawaited(_switch?.cancel());
    _switch = prefs.watch(PrefKeys.watchHistoryEnabled).listen(_onSwitch);
  }

  void _onSwitch(bool enabled) {
    if (_closed || _paused) return;
    _enabled = enabled;
    if (!enabled) {
      _stopReading();
      _opening = null;
      _give(const []);
    } else if (_reading == null) {
      _read();
    }
  }

  /// Reads the newest rows at the window as it stands, as they change.
  void _read() {
    _stopReading();
    final window = _window;
    _reading = history
        .watchRecent(limit: window)
        .listen(
          (rows) => _onRows(window, rows),
          onError: (Object error, StackTrace stack) {
            if (_closed) return;
            _last = null;
            _out.addError(error, stack);
          },
        );
  }

  /// The window of [window] rows read as [rows]: its newest rows that open or
  /// may open kept, or the window doubled while fewer than
  /// [kContinueWatchingMax] of its rows open whatever the view holds and it came
  /// back full, up to [_maxWindow].
  void _onRows(int window, List<HistoryEntry> rows) {
    if (_closed || _paused || window != _window) return;
    final opening = <HistoryEntry>[];
    var certain = 0;
    for (final row in rows) {
      final opens = historyTargetOf(row) != null;
      // Without a stamp that can name something, no view helps.
      if (!opens && isPlaceholderStamp(row.provider)) continue;
      opening.add(row);
      if (opens && ++certain == kContinueWatchingMax) break;
    }
    if (certain < kContinueWatchingMax &&
        rows.length >= window &&
        window < _maxWindow) {
      _window = math.min(window * 2, _maxWindow);
      _read();
      return;
    }
    _opening = opening;
    _make();
  }

  /// Makes the list of the newest rows that open with the view, and gives it.
  /// A row stamped with a provider's display name opens that provider (Ruling
  /// 3D-39(b)), and what opens without the view opens with any.
  void _make() {
    final opening = _opening;
    final view = _view;
    if (_closed || _paused || !_enabled || opening == null || view == null) {
      return;
    }
    final items = <ContinueWatchingItem>[];
    for (final row in opening) {
      final target = historyTargetOf(row, view: view);
      if (target == null) continue;
      items.add(
        ContinueWatchingItem(
          row,
          target,
          providerLabel: historyLabelOf(row, target: target, view: view),
        ),
      );
      if (items.length == kContinueWatchingMax) break;
    }
    _give(List.unmodifiable(items));
  }

  /// Gives [items] unless they equal the last list, item by item: a list's
  /// own `==` is identity, so Riverpod would tell its listeners of a list
  /// they cannot tell apart.
  void _give(List<ContinueWatchingItem> items) {
    if (_closed) return;
    final last = _last;
    if (last != null && listEquals(last, items)) return;
    _last = items;
    _out.add(items);
  }

  void _stopReading() {
    unawaited(_reading?.cancel());
    _reading = null;
  }

  /// Riverpod paused the list's stream: nothing watches it, so nothing is
  /// read until it resumes. What was read stays.
  void _pause() {
    _paused = true;
    _stopReading();
    unawaited(_switch?.cancel());
    _switch = null;
  }

  /// Something watches the list again: the switch and the window are read
  /// again, at the size the window reached.
  void _resume() {
    if (_closed) return;
    _paused = false;
    _followSwitch();
  }

  /// Stops reading: nothing is given after.
  void close() {
    if (_closed) return;
    _closed = true;
    _stopReading();
    unawaited(_switch?.cancel());
    _switch = null;
    unawaited(_out.close());
  }

  /// The drop's second step: closed, and its rows, its last list and the
  /// window it reached let go.
  @override
  void drop() {
    close();
    _opening = null;
    _last = null;
    _view = null;
    _window = _firstWindow;
  }
}
