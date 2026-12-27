import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, MultimediaItem, ProviderTitle, StremioTitle, TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioAddon, StremioBuiltIns, StremioStreamRequest;
import 'package:skystream/app/discord/discord_activity.dart'
    show filmFileEndings;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle, savedTitleTarget;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show AdultCheck, adultCheckProvider;
import 'package:skystream/common/extensions/adult_types.dart' show isAdultType;
import 'package:skystream/common/extensions/provider_labels.dart'
    show isPlaceholderStamp, providerOriginOfStamp;
import 'package:skystream/common/extensions/stremio_addon_place.dart'
    show stremioAddonByRef;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/titles_for_all.dart'
    show isAddonForAll;

part 'discord_titles.g.dart';

/// Tells whether friends on Discord may see a title. A failure means no.
typedef DiscordTitleCheck = Future<bool> Function(MultimediaItem item);

/// The app's [DiscordTitleCheck].
@Riverpod(keepAlive: true)
DiscordTitleCheck discordTitleCheck(Ref ref) =>
    (item) => isForDiscord(
      item,
      check: ref.read(adultCheckProvider),
      addons: () async {
        if (ref.read(safeStartDecisionProvider).skipExtensions) return null;
        final runtime = ref.read(stremioRuntimeProvider);
        await runtime.whenRegistryReady;
        return runtime.addons;
      },
      nameOf: (plugin) async =>
          (await ref.read(extensionPluginStoreProvider).get(plugin))?.name,
    );

/// Whether friends on Discord may see [item]: one that has a page of its own, which
/// a title that only a file or a pasted link has hasn't got, and that is certainly
/// for everybody (plan 4G, 4G-R1). Not sure means no.
///
/// [check] says it of an extension, and [nameOf] is what one is called, or null when
/// that isn't known. [addons] are all of Stremio's that are here, or null when that can't
/// be said.
Future<bool> isForDiscord(
  MultimediaItem item, {
  required AdultCheck check,
  required Future<List<StremioAddon>?> Function() addons,
  required Future<String?> Function(ExtensionId plugin) nameOf,
}) async {
  if (item.isAdult || _isFile.hasMatch(item.url)) return false;
  switch (savedTitleTarget(SavedTitle.ofItem(item))) {
    case TmdbTitle():
      // An extension can call its own title one of TMDB's.
      final stamp = item.provider;
      return isPlaceholderStamp(stamp) ||
          await _isForAll(providerOriginOfStamp(stamp!)?.plugin, check);
    case ProviderTitle(:final plugin, :final provider):
      final name = await nameOf(plugin);
      return name != null &&
          !_holds(item.title, name) &&
          !_holds(item.title, provider) &&
          await _isForAll(plugin, check);
    case StremioTitle(:final type, :final id, :final addonRef):
      // One that only the add-on knows can be a file in somebody's own store.
      if (isAdultType(type) ||
          StremioStreamRequest(type: type, contentId: id).hasOpaqueContentId) {
        return false;
      }
      final here = await addons();
      // Another add-on than the one that described it can have listed it, and which
      // one isn't kept. So with one for adults among them, or one that says nothing
      // of itself, no add-on's title is shown.
      if (here == null ||
          !here.every((it) => it.manifest != null && isAddonForAll(it))) {
        return false;
      }
      final describedBy = addonRef == null
          ? null
          : stremioAddonByRef([...here, StremioBuiltIns.cinemeta], addonRef);
      final manifest = describedBy?.manifest;
      return manifest != null && !_holds(item.title, manifest.name);
    // AniList's own among them: it isn't asked whether one is for adults, and those
    // that play are TMDB's.
    default:
      return false;
  }
}

/// Only a clear no to titles for adults counts.
Future<bool> _isForAll(ExtensionId? plugin, AdultCheck check) async =>
    plugin != null && await check(plugin) == false;

/// Whether [title] has [name] in it, which some extensions put behind each of
/// theirs.
bool _holds(String title, String? name) {
  final words = name?.trim().toLowerCase() ?? '';
  return words.length > 2 && title.toLowerCase().contains(words);
}

/// A file, a torrent, or the address of one.
final RegExp _isFile = RegExp(
  r'^\s*((file|content|magnet|data|v2):|[/\\]|[a-z]:[/\\])|'
  '\\.($filmFileEndings)([?#]|\$)',
  caseSensitive: false,
);
