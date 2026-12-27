/// v2's `ownPlayableLinks` (plan 2I, Task 2I-5; Rulings 2I-3, 2I-6 and
/// 2I-11): a Stremio title's own add-on's playable links, asked through the
/// registry's stream service.
library;

import 'package:sky_extensions/sky_extensions.dart' show CallScope;

import 'addon_manifest.dart';
import 'addon_stream_service.dart';
import 'addon_stream_source.dart';

/// [addon]'s playable links for [request], best first: direct links and
/// torrents, not what only opens elsewhere, as [service] asks the runtime
/// (`StremioRuntime.ownLinks`, v2's rules: by the ids the add-on published,
/// then by the IMDb or TMDB id, never by a title).
///
/// A person waits on it while [personWaiting], as the player's retry and
/// next episode do, and nobody does any more once [scope] is cancelled. Empty
/// on any failure, that cancel among them, as v2's was (Ruling 2I-11): the
/// player then says no streams were found. Debrid is the caller's
/// (`viaDebrid`).
///
/// [again] is for links that have run out: a kept answer would hold the same.
Future<List<AddonStreamSource>> ownPlayableLinks(
  AddonStreamService service,
  ManagedAddon addon,
  AddonStreamRequest request, {
  required CallScope scope,
  bool personWaiting = false,
  bool again = false,
}) async {
  try {
    return await service.ownLinks(
      addon,
      request,
      scope: scope,
      personWaiting: personWaiting,
      again: again,
    );
  } on Object {
    return const [];
  }
}
