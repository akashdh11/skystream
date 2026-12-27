/// A torrent of a sources list through debrid, to play it (phase 4, 4A-9b;
/// 4A-R8) and to save it (4E-14; 4E-R15).
library;

import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridDirect,
        DebridNothing,
        DebridProgress,
        DebridWhy,
        debridServiceProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show SubtitleLanguageName, stremioPlayResults, viaDebrid;
import 'package:skystream/common/sources/source_link.dart';

/// What the player gets for [link], a torrent, through the person's debrid
/// service: the same file at a direct address. Null when debrid is off or has
/// nothing for it, and when whoever waits has cancelled [scope].
///
/// The one place where a list's torrent becomes debrid's link, whichever system
/// it is from: in one list nobody can see which it is, and whoever pays for
/// debrid doesn't want their address in a swarm. It keeps the height its row
/// shows, who found it and its binge group, says what it was made from
/// (`StreamResult.madeFrom`), and drops what only the torrent needs.
///
/// [isEpisode], [onStep] and how long it takes: `DebridService.unrestrict`.
Future<StreamResult?> debridLinkOf(
  T Function<T>(ProviderListenable<T> provider) read,
  SourceLink link, {
  required bool isEpisode,
  required CallScope scope,
  required SubtitleLanguageName languageName,
  void Function(DebridProgress progress)? onStep,
}) async {
  if (link.stremio case final torrent?) {
    final direct = await viaDebrid(
      read,
      torrent,
      isEpisode: isEpisode,
      scope: scope,
      onStep: onStep,
    );
    return identical(direct, torrent)
        ? null
        : stremioPlayResults(
            [direct],
            languageName: languageName,
          ).firstOrNull?.copyWith(quality: link.facts.height);
  }
  final torrent = link.toStreamResult();
  if (torrent == null) return null;
  // A magnet's name is its torrent's, and not a file's.
  final magnet = torrent.url;
  final answer = await read(debridServiceProvider)
      .unrestrict(magnet, isEpisode: isEpisode, scope: scope, onStep: onStep);
  return answer is DebridDirect
      ? torrent.copyWith(
          url: answer.link.url,
          // Its scraper's, for its scraper's own host.
          headers: const {},
          madeFrom: (magnet: magnet, filename: null),
        )
      : null;
}

/// What debrid has of a torrent that is to be saved: the [link] to its file, or
/// [why] there is none. Without either it is about this torrent, and to ask once
/// more for it changes nothing.
typedef DebridToSave = ({StreamResult? link, DebridWhy? why});

/// The file of [torrent], a magnet, at debrid's direct address, to be saved from
/// there. [fileName] is the file's in the torrent, where its finder named it.
///
/// Asked as a download asks (`DebridService.unrestrictForDownload`): a torrent
/// that the account has isn't added once more, and with [wantsSeason] the whole
/// season comes with a new one, for the episodes that are saved after this.
///
/// The link says what it was made from (`StreamResult.madeFrom`), by which the
/// download asks again when it has run out. It is written into no log.
Future<DebridToSave> debridFileOf(
  T Function<T>(ProviderListenable<T> provider) read,
  StreamResult torrent, {
  String? fileName,
  required bool isEpisode,
  required bool wantsSeason,
  required CallScope scope,
  void Function(DebridProgress progress)? onStep,
}) async {
  final answer = await read(debridServiceProvider).unrestrictForDownload(
    torrent.url,
    fileName: fileName,
    isEpisode: isEpisode,
    wantsSeason: wantsSeason,
    // Somebody has just pressed Save.
    isAsked: true,
    scope: scope,
    onStep: onStep,
  );
  return switch (answer) {
    DebridDirect(:final link) when link.url.trim().isNotEmpty => (
      link: torrent.copyWith(
        url: link.url,
        // Its finder's, for its finder's own host.
        headers: const {},
        madeFrom: (magnet: torrent.url, filename: fileName),
      ),
      why: null,
    ),
    DebridNothing(:final why) => (link: null, why: why),
    _ => (link: null, why: null),
  };
}
