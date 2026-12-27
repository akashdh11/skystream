/// What the player asks of a title's provider (plan 2I, Task 2I-3; decision
/// D6; Ruling 2I-3): v2's `SkyStreamProvider` and `ExtensionScreenEnded`, by
/// their names, with only the members the player calls. The registry
/// (`extension_manager.dart`) serves one for each provider the runtimes serve.
library;

import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;

/// What the player asks for a title's links: v2's name, with the
/// members the player calls (Ruling 2I-3).
abstract class SkyStreamProvider {
  /// The stamp the provider's titles carry (`MultimediaItem.provider`): a
  /// SkyStream plugin's package name, `<package>::<sub-provider id>` for one
  /// of its sub-providers, or a CloudStream provider's `cs3:` id.
  String get packageName;

  /// Its name, which the player's status line shows.
  String get name;

  /// What the runtime files a bot check met by the provider's requests under,
  /// so the player's check line can tell whose it is. Null when its requests
  /// can't be told apart.
  String? get checkSource => null;

  /// The links of [url], an episode's address or a film's, asked under
  /// [scope]: once that is cancelled nobody waits for them any more.
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  });

  /// The links of [url], an episode that nobody has asked to see yet: the one
  /// before it still plays, and nothing may come up over that. No site's
  /// check, no captcha, no dialog and no screen of the extension's own.
  ///
  /// Null from a provider that can't promise it, which is then asked once the
  /// episode is to play.
  Future<List<StreamResult>?> loadStreamsAhead(
    String url, {
    required CallScope scope,
  }) async => null;
}

/// A provider's own full-screen screen (a game an extension opens on Play)
/// took the person's Play and left nothing to play after it: the player
/// leaves quietly instead of saying no streams were found (Phase 7c's §4).
class ExtensionScreenEnded implements Exception {
  const ExtensionScreenEnded();

  @override
  String toString() => 'The extension showed its own screen instead of links.';
}
