import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ProviderTitle, TitleTarget;
import 'package:sky_data/sky_data.dart'
    show ListedTitlesStore, PrefKeys, listedMarkOf;
import 'package:skystream/common/browse/kept_place.dart'
    show sameTitleOf, titleIdOf;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, profileDatabaseProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'listed_titles.g.dart';

/// Where the open profile's [ListedTitles] are kept.
@Riverpod(keepAlive: true)
ListedTitlesStore listedTitlesStore(Ref ref) =>
    ListedTitlesStore(ref.watch(profileDatabaseProvider));

/// The titles that were played here and whose plugin gives them another address
/// in their details than in its listing: the mark of that address, by the mark
/// of the listing's title.
///
/// The history goes by the details' address. So a title that a listing shows is
/// looked for there by [listedAs]. They are marks and no addresses, and nothing is
/// kept while the watch history isn't. What the history or "Clear cache" takes
/// out of the store can stay here until the next play or start: it says nothing
/// without its row in the history.
@Riverpod(keepAlive: true)
class ListedTitles extends _$ListedTitles {
  @override
  Future<Map<String, String>> build() =>
      ref.watch(listedTitlesStoreProvider).read(now: clock.now());

  /// The writes, one after the other.
  Future<void> _last = Future.value();

  /// Keeps that the title [listed] has [address] in its details, unless that is
  /// the same one.
  Future<void> note(ProviderTitle listed, String address) {
    if (address == listed.address ||
        address.trim().isEmpty ||
        !ref.read(preferencesProvider).peek(PrefKeys.watchHistoryEnabled)) {
      return _last;
    }
    return _last = _last.then((_) async {
      try {
        // Or what the first read finds would take the place of this.
        await future;
        if (!ref.mounted) return;
        final titles = await ref
            .read(listedTitlesStoreProvider)
            .note(titleIdOf(listed), address, now: clock.now());
        if (ref.mounted) state = AsyncData(titles);
      } on Object catch (error) {
        // Home says "Play" where it could say "Resume".
        talker.warning('A listing was not kept (${error.runtimeType})');
      }
    });
  }
}

/// Whether [played], a title of the history, is what a listing shows as
/// [listed]: the same one, or by [titles], the state of [ListedTitles].
bool listedAs(
  TitleTarget listed,
  TitleTarget played,
  Map<String, String> titles,
) {
  if (sameTitleOf(listed, played)) return true;
  if (titles.isEmpty || listed is! ProviderTitle || played is! ProviderTitle) {
    return false;
  }
  // The plugin first: a mark is reckoned, and most are of another.
  return listed.plugin == played.plugin &&
      listed.provider == played.provider &&
      titles[titleMarkOf(listed)] == listedMarkOf(played.address);
}

/// The mark of [target], what a listing shows: it tells it from another title,
/// without its address or its name.
String titleMarkOf(TitleTarget target) => listedMarkOf(titleIdOf(target));
