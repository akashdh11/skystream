import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show ImportMissing, ImportStep;
import 'package:skystream/common/data/data_providers.dart'
    show v2ImporterProvider;

part 'left_in_v2.g.dart';

/// Asks what the import from version 2 couldn't bring over, in a report's words
/// (plan 7A, R8): names of parts and counts, and nothing of what was in them.
///
/// It stands here and not beside the report's writer, which knows no place where
/// a sign-in may lie (plan 6F, R4).
@Riverpod(keepAlive: true)
Future<List<String>> Function() leftInV2(Ref ref) =>
    () async => wordsForMissing(await ref.read(v2ImporterProvider).missing());

/// [missing] in a report's words, always in English.
List<String> wordsForMissing(ImportMissing missing) => [
  for (final part in ImportStep.values)
    if (missing.steps.contains(part))
      switch (part) {
        ImportStep.settings => 'settings',
        ImportStep.secrets => 'sign-ins',
        ImportStep.history => 'watch history',
        ImportStep.library => 'bookmarks',
        ImportStep.downloads => 'downloads',
        ImportStep.extensionData => 'what extensions had saved',
        ImportStep.extensions => 'extensions',
      },
  if (missing.extensionsToInstall > 0)
    'extensions to install again: ${missing.extensionsToInstall}',
  if (missing.signInsLost) 'sign-ins that the system had lost',
];
