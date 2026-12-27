/// The Stremio fakes the player's retry test uses (Stremio direct play), over
/// the registry's names (plan 2I, Task 2I-5): an add-on shaped like QRSVerse
/// Bridge, and a stream service that answers an add-on's own links and notes
/// each ask.
library;

import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, StremioManifest;
import 'package:skystream/features/player/data/registry/addon_manifest.dart';
import 'package:skystream/features/player/data/registry/addon_repository.dart';
import 'package:skystream/features/player/data/registry/addon_stream_service.dart';
import 'package:skystream/features/player/data/registry/addon_stream_source.dart';

const kBridgeUrl = 'https://bridge.test/u/a/manifest.json';

/// QRSVerse Bridge's shape: a catalog, its titles' meta and their streams.
class BridgeRepo extends AddonRepository {
  @override
  AddonsState build() => AddonsState(
    addons: [
      ManagedAddon(
        id: ExtensionIds.stremio(kBridgeUrl),
        manifestUrl: kBridgeUrl,
        manifest: StremioManifest.parse({
          'id': 'com.bridge',
          'name': 'Bridge',
          'version': '1.0.0',
          'types': ['movie', 'series', 'other'],
          'idPrefixes': ['cnc:', 'tt'],
          'resources': ['catalog', 'meta', 'stream'],
          'catalogs': <Object>[],
        })!,
      ),
    ],
  );
}

/// Answers each ask of an add-on's own links with [links], and notes each
/// ask's request, whether a person waits on it, and whether it takes no kept
/// answer.
class FakeStreamService implements AddonStreamService {
  FakeStreamService(this.links);

  final List<AddonStreamSource> links;
  final asked = <({AddonStreamRequest request, bool personWaiting})>[];
  final again = <bool>[];

  @override
  Future<List<AddonStreamSource>> ownLinks(
    ManagedAddon addon,
    AddonStreamRequest request, {
    required CallScope scope,
    bool personWaiting = false,
    bool again = false,
  }) async {
    asked.add((request: request, personWaiting: personWaiting));
    this.again.add(again);
    return links;
  }
}
