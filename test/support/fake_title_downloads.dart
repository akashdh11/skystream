// Plan 4A (Task 4A-1b; contract 2): the downloads that tests and the design
// round give the app, whose own provider gives null until the lane `library`
// binds the real ones.
import 'dart:async';

import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaItem,
        ProviderTitle,
        StreamResult,
        TitleTarget,
        titleKeyOf;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart';

/// Downloads that a test drives by hand: [put] says how one is doing, [save]
/// gives it a copy to play, and [onCheck] and [refusal] say what a check and a
/// start answer.
///
/// It keeps the contract's rules, so what a page does over it is what it does
/// over the real ones, but for one: it knows a download by its id alone, and
/// not by season, number, dub and name. Nothing moves by itself: no timer, no
/// file, no network.
final class FakeTitleDownloads implements TitleDownloads {
  /// Every link [check] was asked about, in order.
  final checked = <StreamResult>[];

  /// Every request [start] was given, in order, the refused ones too.
  final requests = <DownloadRequest>[];

  /// What [check] answers about a link: at first, that it can be saved. A
  /// future keeps the page waiting, as a slow site does.
  FutureOr<DownloadCheck> Function(StreamResult link) onCheck = (_) =>
      const DownloadCheck();

  /// What [start] answers in place of queueing, or null when nothing is in the
  /// way.
  DownloadStart? refusal;

  /// The same for one request alone. A future keeps whoever starts it waiting,
  /// and null queues it.
  FutureOr<DownloadStart?> Function(DownloadRequest request) onStart = (_) =>
      null;

  /// Whether the system won't delete a file, as one from an earlier
  /// installation: [delete] then takes away only the entry, when it is asked to.
  bool keepsFiles = false;

  /// What [delete] waits for, as on a slow drive, or null when it is quick.
  Future<void>? deleting;

  /// The same, for [copyOf].
  Future<void>? looking;

  /// How long [watchTitle] takes to tell of a change, as one that hears of it from a
  /// database; null when it is at once.
  Duration? tellsAfter;

  /// The titles that [savedTitle] knows ([keep]), by address, with the episodes of one
  /// that brings no list; how often it was asked; and what it waits for, or null.
  final _kept = <String, SavedTitle>{};
  int keptAsked = 0;
  Future<void>? keeping;

  /// Keeps [item] as a download of it would: [savedTitle] gives it with those of its
  /// entries that are finished then, or with [episodes] where it brings no list.
  void keep(MultimediaItem item, {List<Episode> episodes = const []}) =>
      _kept[item.url] = (item: item, episodes: episodes);

  final _states = <DownloadId, DownloadState>{};
  final _copies = <DownloadId, DownloadedCopy>{};

  /// Told the title of each change.
  final _listeners = <void Function(String title)>{};

  /// How [id] is doing, or null when there is no such download.
  DownloadState? stateOf(DownloadId id) => _states[id];

  /// Sets how [id] is doing and tells its title's listeners, if that is a
  /// change. Null takes the download away, as a finished one goes whose file
  /// was removed outside the app.
  ///
  /// A finished one set here has no copy to play, as when the card its folder
  /// is on is out; [save] gives it one.
  void put(DownloadId id, DownloadState? state) {
    _copies.remove(id);
    if (_states[id] == state) return;
    if (state == null) {
      _states.remove(id);
    } else {
      _states[id] = state;
    }
    for (final tell in List.of(_listeners)) {
      tell(id.title);
    }
  }

  /// Finishes [id], with [copy] to play.
  void save(DownloadId id, DownloadedCopy copy) {
    put(id, const DownloadState(phase: DownloadPhase.done));
    _copies[id] = copy;
  }

  @override
  Stream<Map<DownloadId, DownloadState>> watchTitle(MultimediaItem item) {
    final title = DownloadId.of(item).title;
    return Stream.multi((listener) {
      void tell(String changed) {
        if (changed != title) return;
        listener.add(
          Map.unmodifiable({
            for (final MapEntry(key: id, value: state) in _states.entries)
              if (id.title == title) id: state,
          }),
        );
      }

      void hear(String changed) => switch (tellsAfter) {
        final after? => Future.delayed(after, () => tell(changed)).ignore(),
        null => tell(changed),
      };

      tell(title);
      _listeners.add(hear);
      listener.onCancel = () {
        _listeners.remove(hear);
      };
    });
  }

  @override
  Future<DownloadCheck> check(StreamResult link, {required CallScope scope}) {
    const cancelled = DownloadCheck(problem: DownloadProblem.other);
    checked.add(link);
    if (scope.isCancelled) return Future.value(cancelled);
    return Future.any([
      Future.value(onCheck(link)),
      scope.whenCancelled.then((_) => cancelled),
    ]);
  }

  /// Every link [look] was asked about, in order.
  final looked = <StreamResult>[];

  /// What [look] answers about a link: at first nothing.
  FutureOr<DownloadCheck?> Function(StreamResult link) onLook = (_) => null;

  @override
  Future<DownloadCheck?> look(StreamResult link, {required CallScope scope}) {
    looked.add(link);
    if (scope.isCancelled) return Future.value();
    return Future.any([
      Future.value(onLook(link)),
      scope.whenCancelled.then((_) => null),
    ]);
  }

  @override
  Future<DownloadStart> start(DownloadRequest request) async {
    requests.add(request);
    if (refusal ?? await onStart(request) case final refusal?) return refusal;
    final id = DownloadId.of(request.item, request.episode);
    switch (_states[id]?.phase) {
      case null || DownloadPhase.failed:
        put(id, const DownloadState(phase: DownloadPhase.queued));
      case DownloadPhase.paused:
        await resume(id);
      case DownloadPhase.queued ||
          DownloadPhase.starting ||
          DownloadPhase.running ||
          DownloadPhase.waiting ||
          DownloadPhase.done:
        return DownloadStart.alreadyThere;
    }
    return DownloadStart.started;
  }

  @override
  Future<void> pause(DownloadId id) async => _move(id, const {
    DownloadPhase.queued,
    DownloadPhase.starting,
    DownloadPhase.running,
    DownloadPhase.waiting,
  }, DownloadPhase.paused);

  @override
  Future<void> resume(DownloadId id) async =>
      _move(id, const {DownloadPhase.paused}, DownloadPhase.running);

  @override
  Future<void> cancel(DownloadId id) async {
    if (_states[id]?.phase != DownloadPhase.done) put(id, null);
  }

  @override
  Future<void> retry(DownloadId id) async =>
      _move(id, const {DownloadPhase.failed}, DownloadPhase.queued);

  @override
  Future<bool> delete(DownloadId id, {bool entryOnly = false}) async {
    if (deleting case final slow?) await slow;
    if (_states[id]?.phase != DownloadPhase.done) return false;
    if (!entryOnly && keepsFiles) return false;
    put(id, null);
    return true;
  }

  @override
  Future<DownloadedCopy?> copyOf(
    MultimediaItem item, [
    Episode? episode,
  ]) async {
    if (looking case final slow?) await slow;
    return _copies[DownloadId.of(item, episode)];
  }

  @override
  Future<SavedTitle?> savedTitle(TitleTarget target) async {
    keptAsked++;
    if (keeping case final slow?) await slow;
    final kept =
        _kept[switch (target) {
          ProviderTitle(:final address) => address,
          _ => titleKeyOf(target),
        }];
    if (kept == null) return null;
    final listed = kept.item.episodes;
    if (listed == null) return kept;
    final episodes = [
      for (final entry in listed)
        if (_states[DownloadId.of(kept.item, entry)]?.phase ==
            DownloadPhase.done)
          entry,
    ];
    return episodes.isEmpty ? null : (item: kept.item, episodes: episodes);
  }

  /// Takes [id] to [phase] when it is in one of [from], with what has arrived.
  void _move(DownloadId id, Set<DownloadPhase> from, DownloadPhase phase) {
    final state = _states[id];
    if (state == null || !from.contains(state.phase)) return;
    put(
      id,
      DownloadState(
        phase: phase,
        progress: state.progress,
        receivedBytes: state.receivedBytes,
        totalBytes: state.totalBytes,
      ),
    );
  }
}
