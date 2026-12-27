/// Which video of a torrent is to play, asked of the viewer.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier, ValueListenable;
import 'package:sky_core/sky_core.dart';

import '../domain/torrent_files.dart';

/// Waits for the viewer to say which video of a torrent they want.
///
/// [value] is what there is to choose from: empty while nothing is asked.
class TorrentQuestion extends ChangeNotifier
    implements ValueListenable<List<TorrentFile>> {
  @override
  List<TorrentFile> get value => _files;
  List<TorrentFile> _files = const [];

  Completer<TorrentFile?>? _asked;

  /// What was said to play ([keep]).
  final Map<_Asked, int> _answers = {};

  bool _gone = false;

  /// Which of the [files] of the torrent at [link] is to play. The viewer is
  /// asked only where the files themselves don't say it ([fileToPlay]), and not
  /// about an [episode] whose answer is kept ([keep]). Whether this one is to be
  /// is for whoever asks: it can be another episode.
  ///
  /// Null when nobody waits for it any more: after [leave], once something else
  /// is asked, and after the player has closed.
  Future<TorrentFile?> ask(
    List<TorrentFile> files, {
    required String link,
    Episode? episode,
  }) async {
    if (_gone) return null;
    leave();
    final known =
        _numbered(_answers[_about(link, episode)], files) ??
        fileToPlay(files, episode: episode);
    if (known != null) return known;
    final asked = _asked = Completer<TorrentFile?>();
    _files = files;
    notifyListeners();
    return asked.future;
  }

  /// The number of what was said to play as [episode] from the torrent at [link],
  /// here or in the panel. Null while nothing was.
  int? answerFor(String link, {Episode? episode}) =>
      _answers[_about(link, episode)];

  /// The viewer picked the one with the number [index].
  void answer(int index) {
    if (_numbered(index, _files) case final picked?) _end(picked);
  }

  /// [file] of the torrent at [link] plays as [episode] from now on: the question
  /// was answered with it, or the viewer picked it in the panel. So nobody is
  /// asked again when that is opened again, after a stall for example.
  void keep(TorrentFile file, {required String link, Episode? episode}) =>
      _answers[_about(link, episode)] = file.index;

  /// The viewer has gone, or picked another source.
  void leave() => _end(null);

  void _end(TorrentFile? picked) {
    final asked = _asked;
    if (asked == null) return;
    _asked = null;
    _files = const [];
    asked.complete(picked);
    notifyListeners();
  }

  static _Asked _about(String link, Episode? episode) =>
      (link: link, season: episode?.season, episode: episode?.episode);

  static TorrentFile? _numbered(int? index, List<TorrentFile> files) {
    for (final file in files) {
      if (file.index == index) return file;
    }
    return null;
  }

  @override
  void dispose() {
    _gone = true;
    _asked?.complete(null);
    _asked = null;
    super.dispose();
  }
}

/// What a question was about.
typedef _Asked = ({String link, int? season, int? episode});
