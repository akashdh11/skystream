import 'dart:async' show unawaited;

import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/failure_reason.dart';

/// One ask for season [season] of a TMDB series: its episodes, or why they
/// didn't come.
///
/// It runs from the moment it is made, under a [scope] of its own, and never
/// throws, so whoever made it may leave it before it has landed.
final class SeasonAsk {
  SeasonAsk(this.season, Future<List<Episode>> Function(CallScope scope) ask) {
    unawaited(landed = _run(ask));
  }

  final int season;

  final scope = CallScope();

  /// Its episodes, once they are here.
  List<Episode>? episodes;

  /// Why it has none: [FailureReason.offline] when TMDB couldn't be reached,
  /// else [FailureReason.other]. A cancelled one says that too, and nobody
  /// listens to it any more.
  FailureReason? failed;

  /// Ends when [episodes] or [failed] is known.
  late final Future<void> landed;

  Future<void> _run(Future<List<Episode>> Function(CallScope scope) ask) async {
    try {
      // One that throws at once lands after this turn, as one that fails later
      // does: after the state that says it is asked for.
      episodes = List.unmodifiable(await Future.sync(() => ask(scope)));
    } on TmdbOffline {
      failed = FailureReason.offline;
    } on Object {
      failed = FailureReason.other;
    }
  }
}
