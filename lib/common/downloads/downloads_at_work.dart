/// What works at unfinished downloads in this process.
library;

import 'dart:async';

/// Whoever writes parts of films says so here, so that the erasing
/// (`eraseUnfinishedDownloads`) can stop it: it also runs when the app's database
/// didn't open, and has nobody else to ask.
final class DownloadsAtWork {
  DownloadsAtWork();

  /// The app's own.
  static final DownloadsAtWork app = DownloadsAtWork();

  final Set<Future<void> Function()> _stops = {};
  final Set<Future<void>> _leaving = {};
  bool _isOver = false;

  /// Whether nothing may begin any more in this run of the app.
  bool get isOver => _isOver;

  /// [stop] ends something that works from now on, and returns when it writes
  /// nothing any more. It may be called after that has ended by itself.
  void add(Future<void> Function() stop) => _stops.add(stop);

  /// What [stop] would end is over.
  void remove(Future<void> Function() stop) => _stops.remove(stop);

  /// Something that worked here is on its way out until [over].
  void leaves(Future<void> over) {
    late final Future<void> last;
    last = over
        .catchError((Object _) {})
        .whenComplete(() => _leaving.remove(last));
    _leaving.add(last);
  }

  /// Ends when all that was on its way out has gone. Two that work at the same
  /// files at once would spoil them: after a Restart inside the app the old root
  /// can still be closing its files when the new one begins.
  Future<void> get othersAreGone => Future.wait([..._leaving]);

  /// Stops all there is, for good. It never throws.
  Future<void> stopAll() async {
    _isOver = true;
    await Future.wait([
      othersAreGone,
      for (final stop in _stops)
        Future.sync(stop).catchError((Object _) {
          // Whether anything is left shows on the disk.
        }),
    ]);
    _stops.clear();
  }
}
