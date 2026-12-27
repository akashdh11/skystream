import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;
import 'package:skystream/common/browse/item_for_all.dart';
import 'package:skystream/common/metadata/title_ids.dart' show sentImdbIdOf;
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/common/tracking/tracker.dart' show TitleAccount;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'film_watched.g.dart';

/// Hears of each title that was watched to its end. It never throws.
typedef FilmWatched = Future<void> Function(MultimediaItem item);

/// The id that [item]'s source sent, at TMDB or else at IMDb, or null for none that can
/// be one: some send a 0, or a number alone, which would be another film's at TMDB.
String? _filmOf(MultimediaItem item) {
  if (item.tmdbId case final id? when id > 0) return '$id';
  final imdbId = sentImdbIdOf(item);
  return imdbId != null && _imdbId.hasMatch(imdbId) ? imdbId : null;
}

final _imdbId = RegExp(r'^tt\d+$');

/// Takes a film that somebody has watched to its end off their watchlist at TMDB (batch
/// 2, part B), where they are signed in.
///
/// An episode isn't a series watched to its end, so it changes nothing. A film without an
/// id is nobody's guess, and one for adults, or of an extension that hasn't said that it
/// brings none, is never told ([isItemForAll]).
@Riverpod(keepAlive: true)
FilmWatched filmWatched(Ref ref) => (item) async {
  if (item.contentType != MultimediaContentType.movie) return;
  final film = _filmOf(item);
  if (film == null) return;
  try {
    if (ref.read(signedInTmdbAccountProvider) == null) return;
    if (!await isPlayedForAll(ref.read, item) || !ref.mounted) return;
    await ref.read(signedInTmdbAccountProvider)?.filmWatched(film);
  } on Object catch (error) {
    talker.warning(
      '${TitleAccount.tmdb.title}: it could not be told of a film '
      '(${error.runtimeType})',
    );
  }
};
