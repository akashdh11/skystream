/// What a CloudStream extension brings (plan 6D-5): the providers a person
/// sees on Home and in the provider list, and which of them came with which
/// extension. A hub shows the names on an extension's row and finds the
/// extension by them.
///
/// They stand with what the runtime has registered, and not on the shelf: the
/// runtime reads them at start-up, hears of each load that tells others, and
/// keeps them while CloudStream is switched off.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamPluginSource, CloudStreamRuntime, shelfText;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;

part 'extension_contents.g.dart';

/// The most providers that are named of one extension, and how much of a name.
const int _mostNames = 500;
const int _nameLength = 80;

/// What one extension brings, as its last load told.
@immutable
final class ExtensionContents {
  const ExtensionContents({this.providers = const [], this.isUtility = false});

  /// The names of its providers, in its own order: a stranger's texts, each on
  /// one line and cut as the shelf's are.
  final List<String> providers;

  /// Whether it brings neither a provider nor links of its own: it adds
  /// repositories, or has nothing but settings.
  final bool isUtility;

  @override
  bool operator ==(Object other) =>
      other is ExtensionContents &&
      other.isUtility == isUtility &&
      listEquals(other.providers, providers);

  @override
  int get hashCode => Object.hash(isUtility, Object.hashAll(providers));

  @override
  String toString() =>
      'ExtensionContents(${providers.length} providers, utility: $isUtility)';
}

/// What each of CloudStream's extensions brings, for those a load has told of.
/// One that was never loaded isn't there, nor is one that is switched off: the
/// runtime has neither. It asks no engine, and loads nothing.
@riverpod
Map<ExtensionId, ExtensionContents> cloudStreamContents(Ref ref) {
  final CloudStreamRuntime runtime;
  try {
    runtime = ref.watch(cloudStreamRuntimeProvider);
  } on Object {
    // It couldn't be built, which start-up says.
    return const {};
  }
  final changes = runtime.registryChanged.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return Map.unmodifiable({
    for (final source in runtime.sources)
      if (_wasTold(source))
        source.id: _contents[source] ??= _contentsOf(source),
  });
}

/// What was made of each source. Every load that tells something new changes
/// the registry, and all the others' sources are the very ones of before.
final Expando<ExtensionContents> _contents = Expando('extension contents');

/// Whether a load ever told what [source] brings. A fresh install's details
/// name none of these.
bool _wasTold(CloudStreamPluginSource source) =>
    source.providers.isNotEmpty ||
    source.extractors > 0 ||
    source.hasSettings != null;

ExtensionContents _contentsOf(CloudStreamPluginSource source) =>
    ExtensionContents(
      providers: List.unmodifiable({
        for (final provider in source.providers.take(_mostNames))
          ?shelfText(provider.name, max: _nameLength),
      }),
      isUtility: source.utility,
    );
