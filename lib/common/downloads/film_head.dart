/// Reads what a film begins with, from its site (plan 5B, R19).
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart'
    show
        Answered,
        Asker,
        BotCheck,
        CutLine,
        FilmFollows,
        Standing,
        TryAgain,
        TryAgainReason;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/site_check.dart' show siteLinkOf;

/// What a site answers when it is asked for the first bytes of a film.
sealed class FilmHead {
  const FilmHead();
}

/// They are [bytes]: as many as were asked for, or all of a shorter film.
final class HeadIs extends FilmHead {
  const HeadIs(this.bytes);

  final Uint8List bytes;
}

/// Not now: the site [isBusy], or it can't be reached.
final class HeadLater extends FilmHead {
  const HeadLater({this.isBusy = false});

  final bool isBusy;
}

/// The site gives no film for this link.
final class HeadRefused extends FilmHead {
  const HeadRefused();
}

/// Asks sites for the first bytes of films, one film at a time at each site:
/// some refuse a second line. It never throws.
class FilmHeads {
  FilmHeads({
    required this._asker,
    required this._sites,
    this.solveLimit = const Duration(minutes: 2),
  });

  final Asker _asker;
  final DownloadSites _sites;

  /// How long the site's bot check may take.
  final Duration solveLimit;

  final Map<String, Future<void>> _last = {};

  /// The first [count] bytes of the film at [link].
  Future<FilmHead> of(SavedLink link, {required int count}) async {
    final before = _last[link.site];
    final over = Completer<void>();
    _last[link.site] = over.future;
    try {
      await before;
      await _sites.ready();
      var answered = await _ask(link, count);
      if (answered.verdict is BotCheck && await _getsPast(link.address)) {
        answered = await _ask(link, count);
      }
      return await _read(answered, count);
    } on Object {
      return const HeadLater();
    } finally {
      over.complete();
    }
  }

  /// As the engine asks: what is much shorter than the film was is a clip in the
  /// place of one that is gone, and says nothing about the film.
  Future<Answered> _ask(SavedLink link, int count) => _asker.ask(
    siteLinkOf(link, _sites),
    Standing.nothing(least: link.isJustChosen ? 0 : link.bytes ?? 0),
    until: count,
  );

  Future<bool> _getsPast(Uri address) =>
      _sites.solve(address).timeout(solveLimit, onTimeout: () => false);

  Future<FilmHead> _read(Answered answered, int count) async {
    final body = answered.body;
    if (body == null) {
      return switch (answered.verdict) {
        TryAgain(:final why) => HeadLater(isBusy: why == TryAgainReason.busy),
        _ => const HeadRefused(),
      };
    }
    try {
      if (answered.verdict case FilmFollows(:final from) when from > 0) {
        return const HeadRefused();
      }
      final bytes = BytesBuilder(copy: false);
      while (bytes.length < count) {
        final next = await body.next();
        if (next == null) break;
        bytes.add(next);
      }
      final all = bytes.takeBytes();
      return HeadIs(all.length > count ? all.sublist(0, count) : all);
    } on CutLine {
      return const HeadLater();
    } finally {
      await body.close();
    }
  }
}
