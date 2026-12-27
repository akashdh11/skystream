/// The registry's providers (plan 2I, Task 2I-3; decision D6; Rulings 2I-3,
/// 2I-4, 2I-5 and 2I-19): v2's `ExtensionManager` and `activeProviderProvider`,
/// by their names, over the SkyStream and CloudStream runtimes, and the parser
/// of the stamps 2J's launches carry (`MultimediaItem.provider`).
library;

import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, StreamResult;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' hide SkyStreamProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin, ServedCloudStream, ServedSkyStream, servedProviderOf;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import 'base_provider.dart';

part 'extension_manager.g.dart';

/// The providers the player can ask for a title's links (Ruling 2I-4): one
/// [SkyStreamProvider] for each provider the runtimes serve, read from their
/// lists at each call.
///
/// - **SkyStream's come first,** in `SkyStreamRuntime.registered`'s order,
///   each plugin's in its own. A provider's stamp is the one 2J puts on its
///   titles: the plugin's package name, or `<package>::<sub-provider id>`.
///   Its name is `SkyStreamServed.name`, and its check source is
///   `js:<namespace>`, the source the runtime files its bot checks under. A
///   dynamic plugin whose list is unread serves nothing yet: the registry
///   asks for no list, since an ask runs the plugin's code.
/// - **CloudStream's follow,** `CloudStreamRuntime.providers()`, while
///   `PrefKeys.cloudStreamEnabled` reads true at the call: its lists read the
///   same whether it is on or off. A provider's stamp and check source are
///   its id, and its name is its `info.name`.
/// - **A runtime that throws as it builds** serves nothing, and the other
///   still does (Ruling 2I-19). CloudStream serves nothing either while the
///   preferences can't be read. Only those three reads are guarded, and only
///   against a provider that failed to build, which Riverpod gives as a
///   `ProviderException`. Anything else that fails, a misuse of Riverpod or
///   a fault in the listing, is no runtime's absence, and isn't hidden as one.
/// - **A provider whose stamp wouldn't name it back** is left out (Ruling
///   2I-27): its `loadStreams` finds its runtime's provider by that stamp, and
///   its runtime finds none by it either, so a title stamped with it ends
///   `noProvider`. A CloudStream provider with a blank name is one. It is
///   warned of once for the registry's life, by its kind alone (Ruling
///   2I-29).
///
/// The runtimes and their lists are read at each call with `ref.read`, never
/// watched or followed (overview §4.12). The player reads the registry and
/// never listens to it, and Riverpod pauses a provider nothing listens to: a
/// list kept here and refreshed on a change would go stale, and a watch would
/// rebuild the registry under the player. No list is kept between calls, so a
/// plugin registered after one lookup is found at the next.
@Riverpod(keepAlive: true)
class ExtensionManager extends _$ExtensionManager {
  /// The providers the runtimes serve as this call reads them (Ruling 2I-4).
  @override
  List<SkyStreamProvider> build() => [..._skyStream(), ..._cloudStream()];

  /// [build] again: the providers served now. A test's subclass that
  /// overrides [build] answers here too.
  List<SkyStreamProvider> getAllProviders() => build();

  /// SkyStream's providers, in its order; none when its runtime can't be
  /// built.
  List<SkyStreamProvider> _skyStream() {
    final runtime = _readOrNull(() => ref.read(skyStreamRuntimeProvider));
    if (runtime == null) return const [];
    return [
      for (final plugin in runtime.registered)
        // Null while a dynamic plugin's list is unread.
        for (final served in plugin.providers ?? const <SkyStreamServed>[])
          ?_served(
            ProviderOrigin(plugin: plugin.plugin, provider: served.subId),
            kind: 'SkyStream',
            stamp: switch (served.subId) {
              null => plugin.plugin.id,
              final subId => '${plugin.plugin.id}::$subId',
            },
            name: served.name,
            checkSource: 'js:${served.namespace}',
          ),
    ];
  }

  /// CloudStream's providers while it is on; none while it is off, or when
  /// its runtime or the preferences can't be read.
  List<SkyStreamProvider> _cloudStream() {
    // The preferences throw until start-up overrides them.
    final on = _readOrNull(
      () => ref.read(preferencesProvider).peek(PrefKeys.cloudStreamEnabled),
    );
    if (on != true) return const [];
    final runtime = _readOrNull(() => ref.read(cloudStreamRuntimeProvider));
    if (runtime == null) return const [];
    return [
      for (final provider in runtime.providers())
        ?_served(
          ProviderOrigin(plugin: provider.plugin, provider: provider.info.name),
          kind: 'CloudStream',
          stamp: provider.id,
          name: provider.info.name,
          checkSource: provider.id,
        ),
    ];
  }

  /// The stamps of the providers left out so far, kept for the registry's
  /// life so that each is warned of once (Ruling 2I-29): the player looks up
  /// on each rebuild while it waits, and on a tick. Held in memory only, and
  /// never logged.
  final _leftOut = <String>{};

  /// The provider of [origin], listed under [stamp]; null when [stamp] would
  /// not parse back to [origin] (Ruling 2I-27). Its skip is warned of the
  /// first time only, by its [kind] alone, never by a name or an address.
  _Served? _served(
    ProviderOrigin origin, {
    required String kind,
    required String stamp,
    required String name,
    required String checkSource,
  }) {
    if (providerOriginOf(stamp) != origin) {
      if (_leftOut.add(stamp)) {
        talker.warning(
          'Registry: a $kind provider is left out, since its stamp would not '
          'name it',
        );
      }
      return null;
    }
    return _Served(
      packageName: stamp,
      name: name,
      checkSource: checkSource,
      skyStream: _skyStreamRuntime,
      cloudStream: _cloudStreamRuntime,
    );
  }

  /// SkyStream's runtime as it stands when a call reads it.
  SkyStreamRuntime _skyStreamRuntime() => ref.read(skyStreamRuntimeProvider);

  /// CloudStream's runtime as it stands when a call reads it.
  CloudStreamRuntime _cloudStreamRuntime() =>
      ref.read(cloudStreamRuntimeProvider);
}

/// [read]'s value, or null when the provider it reads failed to build: a
/// runtime that can't be built, or the preferences before start-up overrides
/// them (Ruling 2I-19). Riverpod gives every such failure as a
/// [ProviderException]. Anything else, such as an `UnmountedRefException`
/// from a misuse, surfaces (Ruling 2I-29).
T? _readOrNull<T>(T Function() read) {
  try {
    return read();
  } on ProviderException {
    return null;
  }
}

/// The provider the player asks for a title that names none, or none it
/// finds: none (Ruling 2I-4). v2's was the one its Home showed, and v3's
/// Home has none, so a stamp that matches nothing ends `noProvider`, never
/// another plugin's links.
@Riverpod(keepAlive: true)
SkyStreamProvider? activeProvider(Ref ref) => null;

/// The origin [stamp] names, or null: a CloudStream provider id, or a
/// SkyStream `<pkg>` or `<pkg>::<subId>` split at its first `::`, since a
/// package name holds no `:`.
ProviderOrigin? providerOriginOf(String stamp) {
  if (stamp.startsWith(CloudStreamProviderId.prefix)) {
    if (CloudStreamProviderId.parse(stamp) case (final plugin, final name)) {
      return ProviderOrigin(plugin: plugin, provider: name);
    }
    return null;
  }
  final split = stamp.indexOf('::');
  final packageName = split < 0 ? stamp : stamp.substring(0, split);
  if (packageName.isEmpty) return null;
  return ProviderOrigin(
    plugin: ExtensionId(ExtensionSystem.skystream, packageName),
    provider: split < 0 ? null : stamp.substring(split + 2),
  );
}

/// A provider a runtime serves, under v2's names: its stamp, its name, and
/// the source its bot checks are filed under.
final class _Served extends SkyStreamProvider {
  _Served({
    required this.packageName,
    required this.name,
    required this.checkSource,
    required SkyStreamRuntime Function() skyStream,
    required CloudStreamRuntime Function() cloudStream,
  }) : _skyStream = skyStream,
       _cloudStream = cloudStream;

  @override
  final String packageName;

  @override
  final String name;

  @override
  final String checkSource;

  final SkyStreamRuntime Function() _skyStream;
  final CloudStreamRuntime Function() _cloudStream;

  /// The links of [url] from the runtime's provider of [packageName], found
  /// at this call (`servedProviderOf`): a runtime built again since the
  /// lookup answers with its own, and one that no longer serves it ends
  /// `ExtensionCancelled`. The call runs under [scope], bounded by its
  /// runtime's own timeout.
  ///
  /// CloudStream's links come as they are, but a plugin's own screen that
  /// took Play and left none ends [ExtensionScreenEnded] (Ruling 2I-5). Any
  /// other failure passes as it is, `ExtensionCancelled` among them.
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => _links(url, scope: scope, priority: CallPriority.sources);

  /// At [CallPriority.background] nobody counts as waiting, in either runtime:
  /// neither a check nor a screen of the plugin's comes up.
  @override
  Future<List<StreamResult>?> loadStreamsAhead(
    String url, {
    required CallScope scope,
  }) => _links(url, scope: scope, priority: CallPriority.background);

  Future<List<StreamResult>> _links(
    String url, {
    required CallScope scope,
    required CallPriority priority,
  }) async {
    switch (servedProviderOf(
      providerOriginOf(packageName)!,
      skyStream: _skyStream,
      cloudStream: _cloudStream,
    )) {
      case ServedSkyStream(:final provider):
        return provider.loadStreams(url, scope: scope, priority: priority);
      case ServedCloudStream(:final provider):
        final links = await provider.loadStreams(
          url,
          scope: scope,
          priority: priority,
        );
        if (links.screenTookPlay && links.streams.isEmpty) {
          throw const ExtensionScreenEnded();
        }
        return links.streams;
    }
  }
}
