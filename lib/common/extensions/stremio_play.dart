/// The one mapping of a Stremio play (Ruling 2I-6), which 2J's sources panel
/// and the player's registry both use, so that the first play from the panel
/// and a retry or a next episode agree: the player's language table names
/// the subtitles, and debrid gives the stream that plays first
/// (Ruling 2I-7).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, StremioStream, stremioStreamResults;
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridDirect,
        DebridLink,
        DebridProgress,
        debridServiceProvider,
        debridSettingsProvider;

part 'stremio_play.g.dart';

/// The English name of the language a subtitle's [code] stands for, or null
/// for one the table does not know.
typedef SubtitleLanguageName = String? Function(String code);

/// The player's language table (2G's `languageName`): its `languageNameOf`,
/// which start-up gives.
///
/// `lib/common/` may not import the player, so start-up overrides this
/// provider with it, as it does `workerErrorReporterProvider`. Until then the
/// provider throws an [UnimplementedError], which a reader gets wrapped in
/// Riverpod's `ProviderException`. The registry, which is the player's, passes
/// `languageNameOf` itself.
@Riverpod(keepAlive: true)
SubtitleLanguageName subtitleLanguageName(Ref ref) => throw UnimplementedError(
  'subtitleLanguageNameProvider is overridden at start-up',
);

/// [streams] as the player's results, [selected] first:
/// `stremioStreamResults`, with the player's table, [languageName], which a
/// caller must give, so a subtitle is named as the player names languages.
List<StreamResult> stremioPlayResults(
  List<StremioStream> streams, {
  StremioStream? selected,
  required SubtitleLanguageName languageName,
}) => stremioStreamResults(
  streams,
  selected: selected,
  languageName: languageName,
);

/// [source] through debrid, when it is a torrent and debrid is set up: the
/// same file as a direct link, v2's `viaDebrid` (Rulings 2I-6 and 2I-20).
/// Otherwise, and on any failure or when debrid has no link, [source] itself.
/// An empty or blank link is no link: a copy at it would have no address,
/// which the one mapping maps to no source (2I-6's concern 1).
///
/// - **A stream that is no torrent** comes back before anything is [read]
///   (Ruling 2I-23, I1).
/// - **The credentials' first read** is waited for
///   (`debridSettingsProvider.future`), so the first resolve after a launch
///   goes through debrid too. A store that fails to read gives debrid off at
///   once (Ruling 2I-23, I5).
/// - **The copy** keeps what v2's kept: the add-on, its name and manifest id,
///   the name, title, description, binge group and subtitles, and the size
///   and file name from the link, else the stream's. It drops `infoHash`, so
///   it plays as a direct link, with the file index and trackers only a
///   torrent uses, and the proxy headers meant for the add-on's own host.
///   What debrid was asked for stays with it (`madeFrom`), for the player to
///   ask again once the link has run out.
///
/// - **Whoever waits can stop** by cancelling [scope] (Ruling 4A-R8): what
///   debrid is asked ends with it, and [source] comes back at once. It is no
///   answer then: whoever stopped plays nothing.
/// - **Where the torrent is** on its way is told to [onStep], as
///   `DebridService.unrestrict` says; that needs a [scope]. So does the word that
///   it is an episode's ([isEpisode]).
Future<StremioStream> viaDebrid(
  T Function<T>(ProviderListenable<T> provider) read,
  StremioStream source, {
  CallScope? scope,
  bool isEpisode = false,
  void Function(DebridProgress progress)? onStep,
}) async {
  assert(
    scope != null || onStep == null && !isEpisode,
    'the steps, and the word that it is an episode, need a scope',
  );
  if (!source.isTorrent) return source;
  final magnet = source.magnetUri ?? '';
  try {
    final DebridLink? link;
    if (scope != null) {
      final answer = await read(debridServiceProvider).unrestrict(
        magnet,
        fileName: source.filename,
        isEpisode: isEpisode,
        scope: scope,
        onStep: onStep,
      );
      link = answer is DebridDirect ? answer.link : null;
    } else {
      final config = await read(debridSettingsProvider.future);
      if (!config.isConfigured) return source;
      link = await read(debridServiceProvider)
          .resolveMagnet(magnet, preferredFilename: source.filename);
    }
    if (link == null || link.url.trim().isEmpty) return source;
    return StremioStream(
      addon: source.addon,
      addonName: source.addonName,
      manifestId: source.manifestId,
      url: link.url,
      name: source.name,
      title: source.title,
      description: source.description,
      bingeGroup: source.bingeGroup,
      videoSize: link.sizeBytes ?? source.videoSize,
      filename: link.filename ?? source.filename,
      subtitles: source.subtitles,
      madeFrom: (magnet: magnet, filename: source.filename),
    );
  } on Object {
    // The torrent plays as it is, as the sources sheet always did.
    return source;
  }
}

/// The direct link that debrid has now for what an earlier one was
/// [madeFrom], or null when it has none, or no longer is set up: such a link
/// runs out. Cancelling [scope] ends it, with null.
Future<String?> debridLinkAgain(
  T Function<T>(ProviderListenable<T> provider) read,
  ({String magnet, String? filename}) madeFrom, {
  required CallScope scope,
}) async {
  final answer = await read(debridServiceProvider)
      .unrestrict(madeFrom.magnet, fileName: madeFrom.filename, scope: scope);
  return answer is DebridDirect ? answer.link.url : null;
}
