import 'dart:async';

import 'package:skystream/common/playback/player_line.dart' show PlayerLine;
import 'package:sky_downloads/sky_downloads.dart' show DownloadExecutor;

/// Lets the downloads make way for a film that is being watched and runs low.
///
/// Both know only the [PlayerLine]: this tells the executor for as long as the
/// player needs it, and the player whether a download has left it.
final class WayForFilm {
  WayForFilm(this._line) {
    _line.needed.addListener(_say);
  }

  /// How often the word is said again. It counts three times as long, so one
  /// that comes late changes nothing, and an app that hangs holds nothing up.
  static const Duration again = Duration(seconds: 30);

  final PlayerLine _line;
  DownloadExecutor? _executor;
  StreamSubscription<bool>? _heard;
  Timer? _timer;
  bool _isClosed = false;

  /// Speaks to [executor] from now on, or to nobody when there is none. A film
  /// can need the line already.
  void serve(DownloadExecutor? executor) {
    if (_isClosed) return;
    unawaited(_heard?.cancel());
    _executor = executor;
    // Nobody knows yet of a download that rests at this one.
    _line.downloadRests.value = false;
    _heard = executor?.madeWay.listen(
      (hasMadeWay) => _line.downloadRests.value = hasMadeWay,
    );
    if (_line.needed.value) _say();
  }

  void _say() {
    final wanted = _line.needed.value;
    _timer?.cancel();
    _timer = wanted
        ? Timer.periodic(again, (_) => _executor?.makeWay(wanted: true))
        : null;
    _executor?.makeWay(wanted: wanted);
  }

  /// Lets go of both. The downloads that rest go on: whoever comes next says it
  /// again when it has to be.
  ///
  /// It comes from a provider that ends, where nobody may change another one. So
  /// [PlayerLine.downloadRests] stays as it is until somebody [serve]s again.
  void close() {
    _isClosed = true;
    _line.needed.removeListener(_say);
    _timer?.cancel();
    unawaited(_heard?.cancel());
    if (_line.needed.value) _executor?.makeWay(wanted: false);
  }
}
