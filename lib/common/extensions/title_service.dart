/// The title service (plan 2J-8; Rulings 2J-1, 2J-7, 2J-9 and 2J-19): where a
/// title page finds its title's provider or add-on, in the searchable-providers
/// view, and how it loads the title from it, stamped for the player and 2I.
/// Plan 3K (Rulings 3K-4 to 3K-9) adds TMDB's titles, loaded from TMDB's
/// client, a series' episodes a season at a time, and AniList's titles,
/// linked to TMDB's through ani.zip and checked by TMDB. Plan 4D (4D-R2 to R4
/// and R12) adds what is known beyond an item, TMDB's texts in the app's
/// language, and the episodes of an anime that isn't linked.
library;

// Prefixed: riverpod_annotation exports an AsyncError of its own, which a
// plain import of dart:async's would lose to.
import 'dart:async' as async show AsyncError, FutureRecord2, ParallelWaitError;
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle,
        redactAddresses;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListDetails,
        AniListFailure,
        AniListTitleLanguage,
        AniZipEpisode,
        AniZipMapping,
        PrefKeys,
        TmdbBlocked,
        TmdbClient,
        TmdbFailure,
        TmdbNoKey,
        TmdbNotFound,
        TmdbRef,
        TmdbRefused,
        TmdbSeasonDetails,
        TmdbTitlePage;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CloudStreamProvider,
        CloudStreamProviderId,
        CloudStreamRuntime,
        ExtensionCancelled,
        SkyStreamProvider,
        SkyStreamRuntime,
        StremioAddon,
        StremioMeta,
        StremioRuntime;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show
        aniListEpisodesOf,
        aniListIdFits,
        aniListItemOf,
        seasonOfEntry,
        tmdbEpisodesOf,
        tmdbPageItemOf,
        tmdbSeasonsOf,
        tmdbTitleOfAniList,
        withScopeToken;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_place.dart'
    show stremioAddonByRef;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_kind.dart'
    show stremioTmdbKindOf;
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/extensions/tmdb_languages.dart';
import 'package:skystream/common/extensions/tmdb_match.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_words.dart'
    show aniListTitleLanguageOf, exploreGenreLanguageOf, exploreLanguageOf;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;
import 'package:skystream/common/metadata/title_ids.dart'
    show aniListIdIn, sentImdbIdOf;
import 'package:skystream/common/search/title_closeness.dart'
    show TitleNames, bareNameOf, nameIn;

part 'title_service.g.dart';

/// Where a loaded title came from: what its sources are asked of later.
@immutable
sealed class TitleOrigin {
  const TitleOrigin();
}

/// A provider title's origin: [provider] of [plugin], a SkyStream or a
/// CloudStream plugin.
final class ProviderOrigin extends TitleOrigin {
  const ProviderOrigin({required this.plugin, this.provider});

  /// The plugin's system: SkyStream or CloudStream.
  ExtensionSystem get system => plugin.system;

  /// The plugin that loaded the title.
  final ExtensionId plugin;

  /// The provider within [plugin]: a SkyStream sub-provider's id, or a
  /// CloudStream provider's name. Null for a SkyStream plugin's base provider.
  final String? provider;

  @override
  bool operator ==(Object other) =>
      other is ProviderOrigin &&
      other.plugin == plugin &&
      other.provider == provider;

  @override
  int get hashCode => Object.hash(ProviderOrigin, plugin, provider);

  /// The plugin by its label.
  @override
  String toString() =>
      'ProviderOrigin(${plugin.label}'
      '${provider == null ? '' : ', $provider'})';
}

/// The provider a [ProviderOrigin] names, as its runtime serves it
/// ([servedProviderOf]).
sealed class ServedProvider {
  const ServedProvider();
}

/// A SkyStream plugin's provider: its base one, or a sub-provider.
final class ServedSkyStream extends ServedProvider {
  const ServedSkyStream(this.provider);

  /// The provider of the origin's namespace.
  final SkyStreamProvider provider;
}

/// A CloudStream plugin's provider.
final class ServedCloudStream extends ServedProvider {
  const ServedCloudStream(this.provider);

  /// The provider, by its id.
  final CloudStreamProvider provider;
}

/// The provider [origin] names, from the runtime of its system alone, which
/// [skyStream] or [cloudStream] gives: where a title page loads its title
/// from (`AppTitleService`) and where its sources panel asks for links
/// (`AppSourcesCalls`), so the panel asks the provider that loaded the page.
/// - SkyStream: the namespace's provider, the base one
///   (`SkyStreamRuntime.baseNamespaceOf`) when the origin names no
///   sub-provider, else the sub-provider's (`subNamespaceOf`);
/// - CloudStream: its provider by its id (`CloudStreamProviderId.format`).
///
/// A provider its runtime no longer serves, or a CloudStream origin that
/// names no provider, throws `ExtensionCancelled`, as a call its runtime
/// ended does. A Stremio or a Nuvio origin is the caller's error: a provider
/// origin names a SkyStream or a CloudStream plugin.
ServedProvider servedProviderOf(
  ProviderOrigin origin, {
  required SkyStreamRuntime Function() skyStream,
  required CloudStreamRuntime Function() cloudStream,
}) {
  final plugin = origin.plugin;
  final provider = origin.provider;
  switch (plugin.system) {
    case ExtensionSystem.skystream:
      final served = skyStream().provider(
        provider == null
            ? SkyStreamRuntime.baseNamespaceOf(plugin.id)
            : SkyStreamRuntime.subNamespaceOf(plugin.id, provider),
      );
      if (served == null) throw ExtensionCancelled(plugin);
      return ServedSkyStream(served);
    case ExtensionSystem.cloudstream:
      final served = provider == null
          ? null
          : cloudStream().provider(
              CloudStreamProviderId.format(plugin, provider),
            );
      if (served == null) throw ExtensionCancelled(plugin);
      return ServedCloudStream(served);
    case ExtensionSystem.stremio || ExtensionSystem.nuvio:
      throw ArgumentError.value(
        origin,
        'origin',
        'a provider origin names a SkyStream or a CloudStream plugin',
      );
  }
}

/// A Stremio title's origin: the [meta] that [addon] answered with.
final class StremioOrigin extends TitleOrigin {
  const StremioOrigin({required this.meta, required this.addon, this.listedBy});

  /// The meta, as the add-on gave it.
  final StremioMeta meta;

  /// The add-on that answered: an enabled one, or the built-in Cinemeta.
  final StremioAddon addon;

  /// The add-on whose list the title was opened from, where that is known and it is
  /// still there. It can be another one than [addon].
  final StremioAddon? listedBy;

  /// Equal for the same meta, by identity, from the same add-ons, by their ids:
  /// neither type has a value equality of its own.
  @override
  bool operator ==(Object other) =>
      other is StremioOrigin &&
      identical(other.meta, meta) &&
      other.addon.id == addon.id &&
      other.listedBy?.id == listedBy?.id;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(meta), addon.id, listedBy?.id);

  /// The add-on by its label, never its address, which can hold a key; and
  /// every address in the meta's id cut to its host.
  @override
  String toString() => redactAddresses(
    'StremioOrigin(${meta.type}, ${meta.id}, ${addon.id.label})',
  );
}

/// A TMDB title's origin (plan 3K, Ruling 3K-4): the film or the series [id],
/// of [kind], and the seasons its page lists.
///
/// It names no extension: a TMDB title's sources are asked of Stremio's
/// add-ons and Nuvio's scrapers by its ids (Ruling 3K-10).
final class TmdbOrigin extends TitleOrigin {
  const TmdbOrigin({
    required this.kind,
    required this.id,
    this.seasons = const [],
  });

  /// A film or a series.
  final TmdbKind kind;

  /// The title's TMDB id, of its [kind].
  final int id;

  /// The seasons of a series, each once (`tmdbSeasonsOf`): from 1, ascending,
  /// then the Specials, season 0, last. An announced season of no episodes
  /// isn't among them, nor is one past the history keys' range. None for a
  /// film. The page asks each one's episodes when it shows it.
  final List<int> seasons;

  /// Equal by the kind, the id and the seasons, in their order.
  @override
  bool operator ==(Object other) =>
      other is TmdbOrigin &&
      other.kind == kind &&
      other.id == id &&
      listEquals(other.seasons, seasons);

  @override
  int get hashCode =>
      Object.hash(TmdbOrigin, kind, id, Object.hashAll(seasons));

  /// The kind and the id: nothing of TMDB's answer, and never a key.
  @override
  String toString() => 'TmdbOrigin(${kind.name} $id)';
}

/// Why an AniList title shown from AniList's own details has nothing to play
/// (plan 3K, Rulings 3K-4 and 3K-9): its page says which, where a film's Play
/// would be.
enum AniListNoSources {
  /// ani.zip links it to no TMDB title, or to one that neither TMDB nor
  /// TMDB's `/find` of its IMDb id places: its sources are found by TMDB's
  /// ids, so none can be.
  notLinked,

  /// There is no TMDB key to check the title it links to with.
  needsTmdbKey,

  /// TMDB refused the key.
  tmdbKeyRefused,

  /// TMDB answered a 403 that is no bot check, a network or a region refusing
  /// TMDB (`TmdbBlocked`; plan 3F, Ruling 3F-35), so it couldn't be reached
  /// and no sources can be found.
  tmdbUnreachable,
}

/// An AniList title's origin when it is shown from AniList's own details
/// (plan 3K, Ruling 3K-4): the title [id], and [why] it has nothing to play.
///
/// An AniList title that TMDB confirms its link for opens as that TMDB
/// title, with a [TmdbOrigin]. This is the fallback's origin: it names no
/// extension, and its item holds no id a source is asked by, so its panel
/// gathers nothing (Ruling 3K-10).
final class AniListOrigin extends TitleOrigin {
  const AniListOrigin({required this.id, required this.why});

  /// The title's AniList id.
  final int id;

  /// Why the title has nothing to play.
  final AniListNoSources why;

  /// Equal by the id and why.
  @override
  bool operator ==(Object other) =>
      other is AniListOrigin && other.id == id && other.why == why;

  @override
  int get hashCode => Object.hash(AniListOrigin, id, why);

  /// The id and why: nothing of AniList's answer.
  @override
  String toString() => 'AniListOrigin($id, ${why.name})';
}

/// The origin of a title that nobody could be asked for: its item is what the
/// downloads of [target] kept, and its page shows it for as long as the title itself
/// doesn't come. What isn't saved can't be played from it, and it is asked nobody
/// for: no link, no addition, no picture.
final class SavedOrigin extends TitleOrigin {
  const SavedOrigin(this.target, {this.episodes = const []});

  /// The title that it stands for.
  final TitleTarget target;

  /// The entries of the title that are saved, in its order: all that its page lists.
  /// The item has the whole list, by which its downloads are known.
  final List<Episode> episodes;

  @override
  bool operator ==(Object other) =>
      other is SavedOrigin &&
      other.target == target &&
      listEquals(other.episodes, episodes);

  @override
  int get hashCode =>
      Object.hash(SavedOrigin, target, Object.hashAll(episodes));

  @override
  String toString() => 'SavedOrigin(${episodes.length} episodes)';
}

/// A title as its page loaded it.
@immutable
final class LoadedTitle {
  const LoadedTitle(this.item, this.origin, {this.facts});

  /// The title, stamped for the player and 2I (Ruling 2J-9):
  /// - a SkyStream title's provider is its package's name, or
  ///   `<package>::<sub-provider id>` for a sub-provider (v2's convention);
  /// - a CloudStream title's is its provider's id, as the runtime gave it;
  /// - a Stremio title is the meta's `toMultimediaItem`, with the address and
  ///   the name of the add-on that answered;
  /// - a TMDB title is its page's item (`tmdbPageItemOf`): its address its
  ///   history key, its `source` `tmdb`, with no provider stamp and no
  ///   episodes (Rulings 3K-3, 3K-6);
  /// - an AniList title is the item of the TMDB title its link opens, with
  ///   `syncData` `{'anilist': '<id>'}` when the id fits that title
  ///   (`aniListIdFits`; plan 3F, Ruling 3F-5), else with none, or, shown
  ///   from AniList's own details, AniList's item (`aniListItemOf`),
  ///   addressed `anilist:<id>` (Ruling 3K-9), with the episodes ani.zip names
  ///   (`aniListEpisodesOf`), which have no address: nothing plays from here;
  /// - one that stands in for a title that didn't come is what was kept with its
  ///   downloads ([SavedOrigin]).
  final MultimediaItem item;

  /// Where it came from.
  final TitleOrigin origin;

  /// What is known of it beyond [item], or null for a provider's title.
  final TitleFacts? facts;

  @override
  bool operator ==(Object other) =>
      other is LoadedTitle &&
      other.item == item &&
      other.origin == origin &&
      other.facts == facts;

  @override
  int get hashCode => Object.hash(item, origin, facts);

  /// The title's name and its origin, every address cut to its host.
  @override
  String toString() => redactAddresses('LoadedTitle(${item.title}, $origin)');
}

/// Where a title stands in the searchable-providers view: what its page can
/// do now. Named `Resolution*`, apart from the page's view states, which a
/// screen imports beside them.
@immutable
sealed class TitleResolution {
  const TitleResolution();
}

/// The title can be loaded, from [provider] or with [addon].
final class ResolutionReady extends TitleResolution {
  const ResolutionReady({this.provider, this.addon});

  /// A provider title's provider: its ready entry in the view. Null for a
  /// Stremio title.
  final SearchableProvider? provider;

  /// A Stremio title's add-on: the enabled add-on whose ref is the title's,
  /// or null when none is, or for a provider title.
  final StremioAddon? addon;

  @override
  bool operator ==(Object other) =>
      other is ResolutionReady &&
      other.provider == provider &&
      other.addon?.id == addon?.id;

  @override
  int get hashCode => Object.hash(ResolutionReady, provider, addon?.id);

  /// The provider, or the add-on by its label, never its address.
  @override
  String toString() =>
      'ResolutionReady(${provider ?? addon?.id.label ?? 'no add-on'})';
}

/// The title's extension is installed and switched on, and still loading:
/// the page waits for it.
final class ResolutionWaiting extends TitleResolution {
  const ResolutionWaiting();

  @override
  bool operator ==(Object other) => other is ResolutionWaiting;

  @override
  int get hashCode => (ResolutionWaiting).hashCode;

  @override
  String toString() => 'ResolutionWaiting()';
}

/// The title's extension can't be asked: it is missing (not installed,
/// switched off, or its system is), or the view marks it failed, since it
/// couldn't load ([failedToLoad]).
final class ResolutionUnavailable extends TitleResolution {
  const ResolutionUnavailable({required this.failedToLoad});

  /// Whether the extension is there and couldn't load, rather than missing.
  final bool failedToLoad;

  @override
  bool operator ==(Object other) =>
      other is ResolutionUnavailable && other.failedToLoad == failedToLoad;

  @override
  int get hashCode => Object.hash(ResolutionUnavailable, failedToLoad);

  @override
  String toString() =>
      'ResolutionUnavailable(${failedToLoad ? 'failed to load' : 'missing'})';
}

/// This launch leaves extensions out (safe start): the page asks nothing.
final class ResolutionOff extends TitleResolution {
  const ResolutionOff();

  @override
  bool operator ==(Object other) => other is ResolutionOff;

  @override
  int get hashCode => (ResolutionOff).hashCode;

  @override
  String toString() => 'ResolutionOff()';
}

/// A Stremio add-on that is asked for a title's details, and its name.
typedef AskedAddon = ({ExtensionId id, String name});

/// What a title page asks of the extensions, TMDB and AniList: where its
/// title stands, the title itself, and a TMDB series' episodes, a season at a
/// time.
abstract interface class TitleService {
  /// Where [target] stands in [providers], the searchable-providers view:
  /// - under safe start, [ResolutionOff], for every kind: the runtimes that
  ///   give every source are left out;
  /// - a [ProviderTitle] by its plugin's entry for its provider
  ///   (`SearchableProviders.entryFor`): [ResolutionReady] with that entry
  ///   when it is ready, [ResolutionWaiting] while it is pending, and
  ///   [ResolutionUnavailable] when it failed, or when the view has none, as
  ///   for a provider that a ready plugin no longer serves (Ruling 2J-40): it
  ///   is missing, and no other provider stands in for it;
  /// - a [StremioTitle] waits while some Stremio add-on row is pending
  ///   (`stremioPending`), and is ready otherwise, with the enabled add-on
  ///   whose ref is the title's, or none: a Stremio title is never missing
  ///   (Ruling 2J-19);
  /// - a [TmdbTitle] or an [AniListTitle] is ready at once, with neither a
  ///   provider nor an add-on: its details need no extension, and its
  ///   sources are asked of the runtimes when its panel opens (Ruling 3K-5).
  TitleResolution resolve(TitleTarget target, SearchableProviders providers);

  /// Loads [target] from what [ready] names, under [scope], an extension's
  /// load at `onScreen`:
  /// - SkyStream: the namespace's provider's `load` of the address, its item
  ///   stamped with the package's name, or `<package>::<sub-provider id>`;
  /// - CloudStream: its provider's `load` of the address, its item stamped by
  ///   the runtime with the provider's id;
  /// - Stremio: `meta` with the matched add-on's address, or with none, its
  ///   meta made the item with the address and the name of the add-on that
  ///   answered. Null when no add-on had the meta;
  /// - TMDB: the title's page (`TmdbClient.page`) in the app's language, with
  ///   the logo in Explore's (plan 4D, 4D-R2); made the item by
  ///   `tmdbPageItemOf`, with a [TmdbOrigin] of the seasons `tmdbSeasonsOf`
  ///   keeps (Ruling 3K-6). An app in another language than English asks for
  ///   the details in English at the same time, the stored answer 3H's posters
  ///   share, for the title's name and whatever else the page lacks. When one
  ///   of the two fails the title is what the other says. The client is read at
  ///   the call, never kept, and each request has a token of its own that
  ///   [scope] cancels (`withScopeToken`; Ruling 3K-8);
  /// - AniList (Ruling 3K-9): AniList's details and ani.zip's mapping, asked
  ///   at once. The TMDB title they first guess (`tmdbTitleOfAniList`) is
  ///   loaded as a TMDB title is, and opens when TMDB's own IMDb id agrees
  ///   with ani.zip's, or ani.zip gives none. When the two differ, or TMDB
  ///   lacks the guess, TMDB's `/find` of ani.zip's IMDb id decides: the
  ///   title it names opens, else the guess as it loaded. The title opens as
  ///   that TMDB title, with TMDB's own IMDb id, never ani.zip's, its item
  ///   with `syncData` `{'anilist': '<id>'}` only when the id fits that title
  ///   (`aniListIdFits`, 3K's gate; plan 3F, Ruling 3F-5), else with none,
  ///   as the title opens from anywhere else. With no guess, a guess neither
  ///   TMDB nor `/find` places, no TMDB key, a refused one, or TMDB's 403
  ///   that is no bot check (`TmdbBlocked`; Ruling 3F-35), it is AniList's
  ///   own details (`aniListItemOf`), with an [AniListOrigin] that says why,
  ///   and the episodes ani.zip names, whose failure costs only their names.
  ///   Each client is read at its call, and each request has a token of its
  ///   own that [scope] cancels.
  ///
  /// It fails with the runtime's `ExtensionFailure`. A provider its runtime
  /// no longer serves fails `ExtensionCancelled`, as a call its runtime ended
  /// does. A TMDB title fails with TMDB's `TmdbFailure`, `TmdbNoKey` asking
  /// nothing, or with `MetadataCancelled` when [scope] is cancelled, a scope
  /// already cancelled asking nothing. When both of a TMDB title's requests
  /// fail it is by the page's failure, except that no key and a refused one end
  /// the load at once. An AniList title fails with AniList's
  /// `AniListFailure`, the details' before the mapping's; with a TMDB failure
  /// other than `TmdbNoKey`, `TmdbRefused`, `TmdbBlocked` and `TmdbNotFound`,
  /// which it shows as its fallbacks, so an outage still fails it as
  /// `TmdbOffline` (Ruling 3K-14); or with `MetadataCancelled` as a TMDB
  /// title does.
  Future<LoadedTitle?> load(
    TitleTarget target,
    ResolutionReady ready, {
    required CallScope scope,
  });

  /// The add-ons that [load] asks for the details of [target] from what
  /// [ready] names, one after the other until one has them. Empty when the
  /// Stremio runtime can't be built: the load then fails, and says so.
  List<AskedAddon> askedAddons(StremioTitle target, ResolutionReady ready);

  /// Season [season] of [title], a TMDB series as [load] gave it (plan 3K,
  /// Ruling 3K-7): TMDB's season (`TmdbClient.season`) in the app's language,
  /// and in English beside it as a title's page is ([load]), its episodes in
  /// TMDB's order, made the app's by `tmdbEpisodesOf`. An episode without a
  /// name or a text in the app's language has the English one
  /// (`tmdbSeasonWithEnglish`). Each is addressed by its history key
  /// (`tmdbEpisodeKey`), which the player writes its row under, of its own
  /// season and number; an episode numbered outside the keys' range is left
  /// out. A page asks one season at a time, as it shows it. The client is
  /// read at the call, never kept, and the request has a token of its own
  /// that [scope] cancels (`withScopeToken`; Ruling 3K-8).
  ///
  /// A title that is no TMDB series, its origin no [TmdbOrigin] of
  /// [TmdbKind.tv], is the caller's error: an [ArgumentError], asking
  /// nothing. It fails with TMDB's `TmdbFailure`, `TmdbNoKey` asking nothing
  /// and a season TMDB lacks `TmdbNotFound`, or with `MetadataCancelled` when
  /// [scope] is cancelled, a scope already cancelled asking nothing.
  Future<List<Episode>> episodes(
    LoadedTitle title,
    int season, {
    required CallScope scope,
  });

  /// Season [season] of [target], a TMDB series: what [episodes] gives, for a
  /// page that asks for it together with its title (plan 4D, 4D-R3). Any other
  /// target is the caller's error, as there.
  Future<List<Episode>> seasonOf(
    TmdbTitle target,
    int season, {
    required CallScope scope,
  });

  /// The videos to show of [title], in their order: its own
  /// (`TitleFacts.trailers`), or, where TMDB's page in another language than
  /// English brought no trailer, those with the English ones (plan 4D, 4D-R2).
  /// Only the latter asks anything: `TmdbClient.videos`, once, under [scope].
  /// It fails as [episodes] does.
  Future<List<TitleTrailer>> trailers(
    LoadedTitle title, {
    required CallScope scope,
  });

  /// Whether there is a TMDB key, so that [addition] can bring anything.
  bool get mayAdd;

  /// What TMDB knows of [title], an extension's film or series, beside what the
  /// extension sent (plan 4D, 4D-R8; plan 4G), under [scope]. Null for TMDB's and
  /// AniList's own titles, and when nothing says for certain which title of TMDB's
  /// it is. It fails as [load] does for a TMDB title, with nothing asked where there
  /// is no key.
  ///
  /// - **A Stremio add-on's** is looked up by the TMDB id it gave, else by the IMDb
  ///   id, and by nothing else. What TMDB has then has to be the title
  ///   (`additionOf`).
  /// - **A provider's** is looked up in the same way, then by the AniList id of an
  ///   anime, and then by its name, its kind and its year (4G-R3). Whether its
  ///   provider may be asked for is the caller's to know (4G-R1).
  Future<TmdbAddition?> addition(LoadedTitle title, {required CallScope scope});

  /// Season [season] of TMDB's series [tmdbId] as TMDB has it, under [scope], for
  /// the scores of an extension's episodes. One request, in English: a score has no
  /// language, and that is the answer [episodes] stores too. It fails as [episodes]
  /// does.
  Future<TmdbSeasonDetails> tmdbSeason(
    int tmdbId,
    int season, {
    required CallScope scope,
  });
}

/// [TitleService] over the app's runtimes, its metadata clients, TMDB's and
/// AniList's, and the person's languages, each read at each call, so a runtime
/// or a client built again is the one asked.
final class AppTitleService implements TitleService {
  /// A service over the runtimes [skyStream], [cloudStream] and [stremio]
  /// give, and the metadata clients [tmdb] and [aniList] give. TMDB's texts are
  /// in [locale]'s language, its logos in [logoLanguage], one of TMDB's codes,
  /// and the certificate is [country]'s, a code such as `IN`, or null when the
  /// device names none. An anime that isn't linked is named in
  /// [animeLanguage]. Each is read at each call.
  AppTitleService({
    required SkyStreamRuntime Function() skyStream,
    required CloudStreamRuntime Function() cloudStream,
    required StremioRuntime Function() stremio,
    required TmdbClient Function() tmdb,
    required AniListClient Function() aniList,
    required Locale Function() locale,
    required String Function() logoLanguage,
    required String? Function() country,
    required AniListTitleLanguage Function() animeLanguage,
  }) : _skyStream = skyStream,
       _cloudStream = cloudStream,
       _stremio = stremio,
       _tmdb = tmdb,
       _aniList = aniList,
       _locale = locale,
       _logoLanguage = logoLanguage,
       _country = country,
       _animeLanguage = animeLanguage;

  final SkyStreamRuntime Function() _skyStream;
  final CloudStreamRuntime Function() _cloudStream;
  final StremioRuntime Function() _stremio;

  /// TMDB's client, read at each call and never kept: one kept past its
  /// provider's rebuild fails every call as unreadable (Ruling 3K-8).
  final TmdbClient Function() _tmdb;

  /// AniList's client, which asks ani.zip too, read at each call and never
  /// kept, as TMDB's is (Ruling 3K-8).
  final AniListClient Function() _aniList;

  final Locale Function() _locale;
  final String Function() _logoLanguage;
  final String? Function() _country;
  final AniListTitleLanguage Function() _animeLanguage;

  /// The code TMDB has for the app's language, or null for English.
  String? get _language {
    final code = exploreGenreLanguageOf(_locale());
    return code.split('-').first == 'en' ? null : code;
  }

  @override
  TitleResolution resolve(TitleTarget target, SearchableProviders providers) {
    if (providers.safeStart) return const ResolutionOff();
    switch (target) {
      case ProviderTitle(:final plugin, :final provider):
        final entry = providers.entryFor(plugin, provider: provider);
        return switch (entry?.state) {
          null => const ResolutionUnavailable(failedToLoad: false),
          SearchableState.ready => ResolutionReady(provider: entry),
          SearchableState.pending => const ResolutionWaiting(),
          SearchableState.failed => const ResolutionUnavailable(
            failedToLoad: true,
          ),
        };
      case StremioTitle(:final addonRef):
        if (providers.stremioPending) return const ResolutionWaiting();
        return ResolutionReady(addon: _addonOf(addonRef));
      case TmdbTitle() || AniListTitle():
        return const ResolutionReady();
    }
  }

  /// The enabled add-on whose ref is [ref], or null when none is. A Stremio
  /// runtime that can't be built matches none: its `meta` fails as the page
  /// loads, and says so.
  StremioAddon? _addonOf(String? ref) {
    if (ref == null) return null;
    final List<StremioAddon> enabled;
    try {
      enabled = _stremio().enabledAddons;
    } on Object {
      return null;
    }
    for (final addon in enabled) {
      if (stremioAddonRef(addon.id) == ref) return addon;
    }
    return null;
  }

  /// A provider title loads from the provider [servedProviderOf] finds: the
  /// one the sources panel asks for its links. A TMDB title loads from the
  /// client [_tmdb] gives at the call, and an AniList title from the clients
  /// [_aniList] and [_tmdb] give at each of its calls.
  @override
  Future<LoadedTitle?> load(
    TitleTarget target,
    ResolutionReady ready, {
    required CallScope scope,
  }) async {
    switch (target) {
      case ProviderTitle(:final plugin, :final address):
        final entry = ready.provider;
        if (entry == null || entry.plugin != plugin) {
          throw ArgumentError.value(ready, 'ready', "not the title's provider");
        }
        final provider = entry.provider;
        final origin = ProviderOrigin(plugin: plugin, provider: provider);
        switch (servedProviderOf(
          origin,
          skyStream: _skyStream,
          cloudStream: _cloudStream,
        )) {
          case ServedSkyStream(provider: final served):
            final item = await served.load(
              address,
              scope: scope,
              priority: CallPriority.onScreen,
            );
            return LoadedTitle(
              item.copyWith(
                provider: provider == null
                    ? plugin.id
                    : '${plugin.id}::$provider',
              ),
              origin,
            );
          case ServedCloudStream(provider: final served):
            final item = await served.load(
              address,
              scope: scope,
              priority: CallPriority.onScreen,
            );
            return LoadedTitle(item, origin);
        }
      case StremioTitle(:final type, :final id, :final addonRef):
        final runtime = _stremio();
        final found = await runtime.meta(
          type,
          id,
          addonUrl: ready.addon?.manifestUrl,
          scope: scope,
          priority: CallPriority.onScreen,
        );
        if (found == null) return null;
        final (:meta, :addon) = found;
        return LoadedTitle(
          meta.toMultimediaItem(
            addonUrl: addon.manifestUrl,
            addonName: addon.name,
          ),
          StremioOrigin(
            meta: meta,
            addon: addon,
            listedBy: addonRef == null
                ? null
                : stremioAddonByRef(runtime.enabledAddons, addonRef),
          ),
          facts: stremioFactsOf(meta, addonName: addon.name),
        );
      case TmdbTitle(:final kind, :final id):
        return _tmdbLoaded(await _tmdbPage(kind, id, scope));
      case AniListTitle(:final id):
        return _aniListLoaded(id, scope);
    }
  }

  @override
  List<AskedAddon> askedAddons(StremioTitle target, ResolutionReady ready) {
    try {
      return [
        for (final addon in _stremio().metaSourcesOf(
          target.type,
          target.id,
          addonUrl: ready.addon?.manifestUrl,
        ))
          (id: addon.id, name: addon.name),
      ];
    } on Object {
      return const [];
    }
  }

  /// A TMDB series' season from the client [_tmdb] gives at the call, its
  /// requests under tokens of their own that [scope] cancels, as a TMDB title's
  /// are (Rulings 3K-7 and 3K-8). Any other title is refused before the client
  /// is read.
  @override
  Future<List<Episode>> episodes(
    LoadedTitle title,
    int season, {
    required CallScope scope,
  }) async {
    final TmdbOrigin(:id) = switch (title.origin) {
      final TmdbOrigin origin when origin.kind == TmdbKind.tv => origin,
      _ => throw ArgumentError.value(title, 'title', 'not a TMDB series'),
    };
    return _season(id, season, scope);
  }

  @override
  Future<List<Episode>> seasonOf(
    TmdbTitle target,
    int season, {
    required CallScope scope,
  }) async {
    if (target.kind != TmdbKind.tv) {
      throw ArgumentError.value(target, 'target', 'not a TMDB series');
    }
    return _season(target.id, season, scope);
  }

  Future<List<Episode>> _season(int id, int season, CallScope scope) async =>
      tmdbEpisodesOf(
        await _inBoth(
          scope,
          (scope, language) => withScopeToken(
            scope,
            (token) => _tmdb().season(
              id,
              season,
              language: language,
              cancelToken: token,
            ),
          ),
          (scope) => withScopeToken(
            scope,
            (token) => _tmdb().season(id, season, cancelToken: token),
          ),
          both: tmdbSeasonWithEnglish,
          fromEnglish: (english) => english,
        ),
      );

  @override
  Future<TmdbSeasonDetails> tmdbSeason(
    int tmdbId,
    int season, {
    required CallScope scope,
  }) => withScopeToken(
    scope,
    (token) => _tmdb().season(tmdbId, season, cancelToken: token),
  );

  @override
  Future<List<TitleTrailer>> trailers(
    LoadedTitle title, {
    required CallScope scope,
  }) async {
    final own = title.facts?.trailers ?? const <TitleTrailer>[];
    bool isTrailer(TitleTrailer video) => video.kind == TrailerKind.trailer;
    final origin = title.origin;
    if (origin is! TmdbOrigin || _language == null || own.any(isTrailer)) {
      return own;
    }
    final english = tmdbTrailersOf(
      await withScopeToken(
        scope,
        (token) => _tmdb().videos(origin.kind, origin.id, cancelToken: token),
      ),
    );
    final seen = <String>{};
    return List.unmodifiable([
      for (final video in [...english.where(isTrailer), ...own, ...english])
        if (seen.add(video.key)) video,
    ]);
  }

  @override
  bool get mayAdd => _tmdb().hasKey;

  @override
  Future<TmdbAddition?> addition(
    LoadedTitle title, {
    required CallScope scope,
  }) async {
    switch (title.origin) {
      case StremioOrigin():
        final kind = stremioTmdbKindOf(title);
        return kind == null
            ? null
            : await _numberedAddition(title, kind, kind, scope);
      case ProviderOrigin():
        final item = title.item;
        if (item.contentType == MultimediaContentType.livestream) return null;
        // AniList and ani.zip aren't asked either, for nothing.
        if (!mayAdd) throw const TmdbNoKey();
        final kind = numberedTmdbKindOf(title);
        if (sentImdbIdOf(item) != null || item.tmdbId != null && kind != null) {
          return _numberedAddition(title, kind, kind ?? TmdbKind.tv, scope);
        }
        if (aniListIdIn(item) case final aniListId?) {
          return _aniListAddition(title, aniListId, scope);
        }
        return _namedAddition(title, scope);
      case TmdbOrigin() || AniListOrigin() || SavedOrigin():
        return null;
    }
  }

  /// What TMDB has of [title] by the numbers its extension gave: TMDB's own, which
  /// is of [kind], else IMDb's, which says the kind itself, [prefer]'s first.
  Future<TmdbAddition?> _numberedAddition(
    LoadedTitle title,
    TmdbKind? kind,
    TmdbKind prefer,
    CallScope scope,
  ) async {
    final tmdbId = title.item.tmdbId;
    final imdbId = sentImdbIdOf(title.item);
    final found = tmdbId != null && kind != null
        ? TmdbRef(kind, tmdbId)
        : imdbId == null
        ? null
        : await _found(imdbId, prefer, scope);
    if (found == null) return null;
    final page = await _tmdbPageIfFound(found.kind, found.id, scope);
    return page == null ? null : additionOf(title, page);
  }

  /// What TMDB has of [title], an anime whose provider gave its AniList id: only when
  /// AniList calls it as the provider does, which can send a wrong number.
  Future<TmdbAddition?> _aniListAddition(
    LoadedTitle title,
    int aniListId,
    CallScope scope,
  ) async {
    final (details, (mapping, _)) = await _aniListAndMapping(aniListId, scope);
    final AniListDetails(:titleEnglish, :titleRomaji, :titleNative) = details;
    final names = [?titleRomaji, ?titleEnglish, ?titleNative];
    final isIt =
        names.isNotEmpty &&
        nameIn(
              title.item.title,
              TitleNames(
                names.first,
                others: names.sublist(1),
                isFilm: details.format == 'MOVIE',
              ),
            ) !=
            null;
    if (!isIt) return null;
    final page = await _linkedPage(details, mapping, scope);
    return page != null &&
            isPageOfAnime(
              page,
              names,
              year: details.startYear,
              imdbId: mapping.imdbId,
            )
        ? linkedAdditionOf(page, season: seasonOfEntry(details, page.details))
        : null;
  }

  /// What TMDB has of [title], a provider's, by its name, its kind and its year
  /// (4G-R3): by TMDB's names in English, the original ones and those in the app's
  /// language. Two that have it in any of them end the search: it isn't clear then
  /// which of them it is.
  Future<TmdbAddition?> _namedAddition(
    LoadedTitle title,
    CallScope scope,
  ) async {
    final item = title.item;
    final kind = namedTmdbKindOf(title);
    if (kind == null) return null;
    final year = yearOf(item, kind: kind);
    final name = bareNameOf(item.title, isFilm: kind == TmdbKind.movie);
    if (year == null || name.isEmpty) return null;
    final alike = <int>{};
    var isAll = true;
    for (final language in {_english, _language ?? _english}) {
      final found = await withScopeToken(
        scope,
        (token) => _tmdb().named(
          kind,
          name,
          year: year,
          language: language,
          cancelToken: token,
        ),
      );
      isAll = isAll && !found.hasMore;
      alike.addAll([
        for (final one in namedAlike(found.items, item, kind: kind, year: year))
          one.id,
      ]);
      if (alike.length > 1) return null;
    }
    final id = alike.firstOrNull;
    if (id == null) return null;
    final page = await _tmdbPageIfFound(kind, id, scope);
    return page == null ? null : namedAdditionOf(title, page, isOnlyOne: isAll);
  }

  /// The page of [kind]'s title [id] (4D-R2): in the app's language, with the
  /// details in English beside it when that is another one. The client is read
  /// in each call, at each load, and each request has a token of its own that
  /// [scope] cancels.
  Future<TmdbTitlePage> _tmdbPage(TmdbKind kind, int id, CallScope scope) =>
      _inBoth(
        scope,
        (scope, language) => withScopeToken(
          scope,
          (token) => _tmdb().page(
            kind,
            id,
            language: language,
            imageLanguage: _logoLanguage(),
            cancelToken: token,
          ),
        ),
        // With the client's defaults, whose stored answer 3H's posters share.
        (scope) => withScopeToken(
          scope,
          (token) => _tmdb().details(kind, id, cancelToken: token),
        ),
        both: tmdbPageWithEnglish,
        fromEnglish: (details) => TmdbTitlePage(details: details),
      );

  /// What [own] gives in the app's language. When that isn't English, [english]
  /// is asked at the same time, and what comes is [both]'s; [fromEnglish]'s when
  /// only that one came; or [own]'s alone. When neither came it fails as [own]
  /// did.
  ///
  /// A missing key, a refused one and a cancel would end both the same way, so
  /// the first of these ends the call at once. The other request is then
  /// cancelled, and its failure is nobody's.
  Future<T> _inBoth<T, E>(
    CallScope scope,
    Future<T> Function(CallScope scope, String language) own,
    Future<E> Function(CallScope scope) english, {
    required T Function(T own, E english) both,
    required T Function(E english) fromEnglish,
  }) async {
    final language = _language;
    if (language == null) return own(scope, _english);
    final pair = CallScope(parent: scope);
    try {
      final [inOwn, inEnglish] = await Future.wait<_Answer<Object?>>([
        _answerOf<T>(own(pair, language)),
        _answerOf<E>(english(pair)),
      ], eagerError: true);
      return switch ((inOwn, inEnglish)) {
        (_Came<T>(value: final said), _Came<E>(value: final known)) => both(
          said,
          known,
        ),
        (_Came<T>(value: final said), _) => said,
        (_, _Came<E>(value: final known)) => fromEnglish(known),
        (_Failed(:final failure, :final trace), _) => Error.throwWithStackTrace(
          failure,
          trace,
        ),
        _ => throw StateError('an answer came or it failed'),
      };
    } finally {
      pair.cancel();
    }
  }

  static const _english = 'en-US';

  /// [asked]'s answer, or TMDB's failure of it. One that would end every other
  /// request too is thrown, and so is a cancel.
  static Future<_Answer<A>> _answerOf<A>(Future<A> asked) async {
    try {
      return _Came(await asked);
    } on TmdbNoKey {
      rethrow;
    } on TmdbRefused {
      rethrow;
    } on TmdbFailure catch (failure, trace) {
      return _Failed(failure, trace);
    }
  }

  /// [_tmdbPage], or null when TMDB lacks the title (`TmdbNotFound`): what an
  /// AniList title's check reads as no link, or as a guess for `/find` to
  /// place.
  Future<TmdbTitlePage?> _tmdbPageIfFound(
    TmdbKind kind,
    int id,
    CallScope scope,
  ) async {
    try {
      return await _tmdbPage(kind, id, scope);
    } on TmdbNotFound {
      return null;
    }
  }

  /// [page] as a loaded TMDB title (Ruling 3K-6): `tmdbPageItemOf`'s item and a
  /// [TmdbOrigin] of the seasons `tmdbSeasonsOf` keeps. Opened as the AniList
  /// [entry], it has that one's names, season and next airing beside TMDB's,
  /// and its id in `syncData` when it fits this title.
  LoadedTitle _tmdbLoaded(TmdbTitlePage page, {AniListDetails? entry}) {
    final details = page.details;
    final item = tmdbPageItemOf(
      page,
      country: _country(),
      airsAt: entry?.nextAiringAt,
    );
    return LoadedTitle(
      // 3K's gate (plan 3F, Ruling 3F-5): the AniList id goes with the title
      // only when it fits it, else the title opens as it does from anywhere.
      entry != null && aniListIdFits(entry, details)
          ? item.copyWith(syncData: {'anilist': '${entry.id}'})
          : item,
      TmdbOrigin(
        kind: details.kind,
        id: details.id,
        seasons: tmdbSeasonsOf(details),
      ),
      facts: tmdbFactsOf(
        page,
        entry: entry == null ? null : animeNamesOf(entry),
        opensAt: entry == null ? null : seasonOfEntry(entry, details),
      ),
    );
  }

  /// The AniList title [id], loaded (Ruling 3K-9).
  ///
  /// 1. AniList's details and ani.zip's mapping, asked at once
  ///    ([_aniListAndMapping]).
  /// 2. The first guess, `tmdbTitleOfAniList`: none is not linked.
  /// 3. The guess's TMDB load ([_tmdbPage]), confirmed when its own IMDb
  ///    id is ani.zip's, or ani.zip gives none: it opens.
  /// 4. When the two IMDb ids differ, or TMDB's is missing, or TMDB lacks
  ///    the guess, TMDB's `/find` of ani.zip's IMDb id decides ([_found]):
  ///    another title it names opens by its own load; the guess, or none,
  ///    leaves the guess as it loaded, with no second load, since the HTTP
  ///    cache may not have stored its answer yet (R3). A guess TMDB lacks,
  ///    with no IMDb id from ani.zip to place it by, or that `/find` places
  ///    nowhere else, is not linked; and so is a title `/find` names that
  ///    TMDB lacks too.
  ///
  /// The title opens as the TMDB title it is linked to, with TMDB's own IMDb
  /// id: ani.zip's never joins it. Its item takes `syncData`
  /// `{'anilist': '<id>'}`, for the player's skip lookup and the AniList
  /// tracker, only when the id fits that title (`aniListIdFits`, 3K's gate;
  /// plan 3F, Ruling 3F-5), so no id it doesn't fit reaches the player; else
  /// it opens as that title does elsewhere, and the trackers look its ids up at
  /// Simkl (`TrackerTeller`). Otherwise it is shown from AniList's own details
  /// ([_unlinked]), with an [AniListOrigin] that says why: not linked; needing
  /// a TMDB key, or the key refused, when any TMDB call meets `TmdbNoKey` or
  /// `TmdbRefused`, so that neither reaches the page (Ruling 3K-14); or TMDB
  /// unreachable, when one meets TMDB's 403 that is no bot check,
  /// `TmdbBlocked`, a network or a region refusing TMDB, where an offline
  /// page's Retry would never clear (Ruling 3F-35). Any other TMDB failure is
  /// thrown, as is a cancel: an outage is no "not linked", so any other
  /// `TmdbOffline` still fails the load (Ruling 3K-14).
  Future<LoadedTitle> _aniListLoaded(int id, CallScope scope) async {
    final (details, (mapping, episodes)) = await _aniListAndMapping(id, scope);
    Future<LoadedTitle> unlinked(AniListNoSources why) =>
        _unlinked(details, why, scope, episodes);
    LoadedTitle opened(TmdbTitlePage page) => _tmdbLoaded(page, entry: details);

    try {
      final page = await _linkedPage(details, mapping, scope);
      return page == null
          ? await unlinked(AniListNoSources.notLinked)
          : opened(page);
    } on TmdbNoKey {
      return await unlinked(AniListNoSources.needsTmdbKey);
    } on TmdbRefused {
      return await unlinked(AniListNoSources.tmdbKeyRefused);
    } on TmdbBlocked {
      return await unlinked(AniListNoSources.tmdbUnreachable);
    }
  }

  /// TMDB's page of the title that [mapping] links the AniList title of [details] to,
  /// or null when none is for certain: steps 2 to 4 of [_aniListLoaded].
  Future<TmdbTitlePage?> _linkedPage(
    AniListDetails details,
    AniZipMapping mapping,
    CallScope scope,
  ) async {
    final guess = tmdbTitleOfAniList(details.id, details.format, mapping);
    if (guess == null) return null;
    final imdbId = mapping.imdbId;
    final guessed = await _tmdbPageIfFound(guess.kind, guess.id, scope);
    if (guessed != null &&
        (imdbId == null || guessed.details.imdbId == imdbId)) {
      return guessed;
    }
    // TMDB lacks the guess, or its own IMDb id is not ani.zip's: ani.zip's
    // decides, when it gives one.
    if (imdbId == null) return null;
    final found = await _found(imdbId, guess.kind, scope);
    return found == null || found.kind == guess.kind && found.id == guess.id
        ? guessed
        : await _tmdbPageIfFound(found.kind, found.id, scope);
  }

  /// The AniList title of [details] as AniList alone describes it, with
  /// nothing to play and [why] (4D-R12): named in the language Explore names
  /// anime in, with the episodes ani.zip names of it.
  ///
  /// [read] gives those of the answer that held the mapping. They are read last,
  /// since only now they are wanted, and asked for only when the mapping came
  /// from the client's memo. When that fails, the episodes AniList counts have
  /// their numbers alone; only a cancel ends the load. A film has none.
  Future<LoadedTitle> _unlinked(
    AniListDetails details,
    AniListNoSources why,
    CallScope scope,
    List<AniZipEpisode> Function()? read,
  ) async {
    var named = const <AniZipEpisode>[];
    if (details.isMovie) {
      // It has none.
    } else if (read != null) {
      named = read();
    } else {
      try {
        named = await withScopeToken(
          scope,
          (token) => _aniList().episodes(details.id, cancelToken: token),
        );
      } on AniListFailure {
        // The page can do without their names.
      }
    }
    return LoadedTitle(
      aniListItemOf(
        details,
        _animeLanguage(),
        episodes: aniListEpisodesOf(details, named),
      ),
      AniListOrigin(id: details.id, why: why),
      facts: aniListFactsOf(details),
    );
  }

  /// AniList's details of the title [id] and ani.zip's mapping of it, asked
  /// at once, AniList's through its client's queue and ani.zip's through its
  /// own, each with a token of its own that [scope] cancels (Ruling 3K-9).
  /// The client is read at each call.
  ///
  /// A failure is the details' first, then the mapping's, each thrown as it
  /// was. Both calls are awaited to their end, so when both fail the
  /// mapping's failure is taken in, never left uncaught (M9).
  ///
  /// With the mapping comes a reading of the episodes in the same answer
  /// (`AniListClient.mappingAndEpisodes`).
  Future<(AniListDetails, (AniZipMapping, List<AniZipEpisode> Function()?))>
  _aniListAndMapping(int id, CallScope scope) async {
    try {
      return await (
        withScopeToken(
          scope,
          (token) => _aniList().details(id, cancelToken: token),
        ),
        withScopeToken(
          scope,
          (token) => _aniList().mappingAndEpisodes(id, cancelToken: token),
        ),
      ).wait;
    } on async.ParallelWaitError<
      Object?,
      (async.AsyncError?, async.AsyncError?)
    > catch (both) {
      final (details, mapping) = both.errors;
      final failed = details ?? mapping!;
      Error.throwWithStackTrace(failed.error, failed.stackTrace);
    }
  }

  /// The title TMDB's `/find` names for [imdbId], [prefer]'s kind first
  /// (Ruling 3K-9), or null when it names none: an answer of nothing, or a
  /// `TmdbNotFound`. The client is read in the call, and the request has a
  /// token of its own that [scope] cancels.
  Future<TmdbRef?> _found(
    String imdbId,
    TmdbKind prefer,
    CallScope scope,
  ) async {
    try {
      return await withScopeToken(
        scope,
        (token) => _tmdb().find(imdbId, prefer: prefer, cancelToken: token),
      );
    } on TmdbNotFound {
      return null;
    }
  }
}

/// What a request came to.
sealed class _Answer<A> {
  const _Answer();
}

final class _Came<A> extends _Answer<A> {
  const _Came(this.value);

  final A value;
}

final class _Failed<A> extends _Answer<A> {
  const _Failed(this.failure, this.trace);

  final TmdbFailure failure;
  final StackTrace trace;
}

/// The title pages' service (plan 2J-8): [AppTitleService] over the
/// runtimes' providers, the metadata clients' (plan 3K, Ruling 3K-8), the
/// app's language and the preferences, each read at each call. A test replaces
/// it.
@Riverpod(keepAlive: true)
TitleService titleService(Ref ref) => AppTitleService(
  skyStream: () => ref.read(skyStreamRuntimeProvider),
  cloudStream: () => ref.read(cloudStreamRuntimeProvider),
  stremio: () => ref.read(stremioRuntimeProvider),
  tmdb: () => ref.read(tmdbClientProvider),
  aniList: () => ref.read(aniListClientProvider),
  locale: () => ref.read(appLocaleProvider),
  logoLanguage: () => exploreLanguageOf(
    ref.read(preferencesProvider).peek(PrefKeys.exploreLanguage),
  ),
  // The device's own: the app's language often names no country.
  country: () => WidgetsBinding
      .instance
      .platformDispatcher
      .locales
      .firstOrNull
      ?.countryCode,
  animeLanguage: () => aniListTitleLanguageOf(
    ref.read(preferencesProvider).peek(PrefKeys.exploreAnimeTitleLanguage),
  ),
);
