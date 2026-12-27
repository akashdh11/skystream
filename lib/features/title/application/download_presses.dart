/// What the presses on Download leave behind for the next one.
library;

import 'dart:async' show Timer;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show StreamQualityTier, StreamResult, tierOfLink;
import 'package:skystream/common/downloads/link_problem.dart' show webAddressOf;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadId;
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/features/title/presentation/second_press.dart';

part 'download_presses.g.dart';

/// How far a download is that a press has taken and the queue doesn't know yet.
enum TakenDownload {
  /// Its provider is asked for its links.
  asks,

  /// It has a link, or is about to: one is picked, checked and put in the queue.
  begins,

  /// It comes after another one of the same title.
  waits,

  /// It is in the queue, of which the pages hear in a moment.
  begun,
}

extension TakenOnes on Map<DownloadId, TakenDownload> {
  /// What [id] waits for: its own links, or those of another one of its title. Null
  /// for one that is about to begin, or isn't among them.
  TakenDownload? waitOf(DownloadId id) => switch (this[id]) {
    TakenDownload.asks => TakenDownload.asks,
    TakenDownload.waits
        when entries.any(
          (it) => it.key.title == id.title && it.value == TakenDownload.asks,
        ) =>
      TakenDownload.waits,
    _ => null,
  };
}

/// The downloads that presses have taken and the queue doesn't know yet. A title's
/// page shows them as if they were in it (`TitleSavesState.shownOf`), so that every
/// press is seen at once.
@Riverpod(keepAlive: true)
class TakenDownloads extends _$TakenDownloads {
  /// How long one that has begun stays when no page hears of it ([heardOf]).
  static const Duration _longest = Duration(seconds: 2);

  final _leaving = <DownloadId, Timer>{};

  @override
  Map<DownloadId, TakenDownload> build() {
    ref.onDispose(() {
      for (final timer in _leaving.values) {
        timer.cancel();
      }
    });
    return const {};
  }

  void put(DownloadId id, TakenDownload how) {
    _leaving.remove(id)?.cancel();
    if (state[id] != how) state = {...state, id: how};
  }

  /// Nothing comes of [id], or it is in the queue and its page knows that.
  void drop(DownloadId id) {
    _leaving.remove(id)?.cancel();
    if (state.containsKey(id)) state = {...state}..remove(id);
  }

  /// [id] is in the queue. A page hears of that a moment later, from the database:
  /// until then it is among these.
  void begun(DownloadId id) {
    put(id, TakenDownload.begun);
    _leaving[id] = Timer(_longest, () => drop(id));
  }

  /// A page has heard that [ids] are in the queue.
  void heardOf(Iterable<DownloadId> ids) {
    if (_leaving.isEmpty) return;
    ids.where(_leaving.containsKey).toList().forEach(drop);
  }
}

/// Those of this run of the app: nothing of it is stored.
@Riverpod(keepAlive: true)
DownloadPresses downloadPresses(Ref ref) => DownloadPresses();

final class DownloadPresses {
  /// Of how many titles the source is known.
  static const int _most = 50;

  /// What was picked last, by the title's key, and what has begun from it.
  final Map<
    String,
    ({String name, StreamQualityTier tier, String? host, Set<DownloadId> begun})
  >
  _picked = {};

  /// Whether the person has said that a download may use their mobile data.
  bool isMobileDataFine = false;

  /// Begins as the list of sources closes: the second of two quick presses would
  /// land on the control behind it.
  final SecondPress afterPick = SecondPress();

  /// The download [id] has begun from [link], which the person has picked in the
  /// list when it [isChosen].
  void begun(DownloadId id, StreamResult link, {required bool isChosen}) {
    if (!isChosen) {
      _picked[id.title]?.begun.add(id);
      return;
    }
    final name = _nameOf(link);
    _picked.remove(id.title);
    if (name == null) return;
    _picked[id.title] = (
      name: name,
      tier: tierOfLink(link),
      host: webAddressOf(link)?.host,
      begun: {id},
    );
    if (_picked.length > _most) _picked.remove(_picked.keys.first);
  }

  /// The person has taken [id] back: what they had picked may have been the reason.
  void undone(DownloadId id) => _picked.remove(id.title);

  /// The one among [links] that is called as what was picked for another episode of
  /// the same title last, and is as high: where several are, the one from the same
  /// host. Null where that doesn't tell which, and for whoever saves [id] anew:
  /// something was wrong with it.
  ProviderLink? usualIn(DownloadId id, List<ProviderLink> links) {
    final last = _picked[id.title];
    if (last == null || last.begun.contains(id)) return null;
    final like = [
      for (final link in links)
        if (_nameOf(link.stream) == last.name &&
            tierOfLink(link.stream) == last.tier)
          link,
    ];
    return like.singleOrNull ??
        like
            .where((link) => webAddressOf(link.stream)?.host == last.host)
            .singleOrNull;
  }

  static String? _nameOf(StreamResult link) {
    final name = link.source.trim();
    return name.isEmpty || name.toLowerCase() == 'auto' ? null : name;
  }
}
