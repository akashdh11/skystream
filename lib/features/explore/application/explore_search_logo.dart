/// The logo of the first result of Explore's search in a wide window.
library;

import 'dart:async' show Completer, Timer;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbTitle;
import 'package:sky_data/sky_data.dart' show PrefKeys, TmdbFailure;
import 'package:skystream/common/metadata/explore_words.dart'
    show exploreLanguageOf, kExploreDefaultLanguage;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/net/ref_cancel_token.dart';
import 'package:skystream/common/settings/settings.dart'
    show storedPrefProvider;

part 'explore_search_logo.g.dart';

/// How long a first result has to stay before its logo is asked for: longer than
/// the pause between two letters.
const Duration kSearchLogoRest = Duration(milliseconds: 600);

/// How long an answer is kept once nobody shows it: the next letters often leave the
/// same title first.
const Duration kSearchLogoKept = Duration(minutes: 1);

/// The address of [title]'s logo as TMDB has it, in the language of Explore's
/// pictures, or null for none, and for one that can't be had: the title's name says
/// what it is then.
///
/// It is one request, the hero's own for a slide, made [kSearchLogoRest] after the
/// first watch and ended with the last. What it answers stays [kSearchLogoKept] after
/// that; a failure is asked again, and so is another language.
@riverpod
Future<String?> exploreSearchLogo(Ref ref, TmdbTitle title) async {
  final language = ref.watch(
    storedPrefProvider(PrefKeys.exploreLanguage).select(exploreLanguageOf),
  );
  final token = ref.cancelToken();
  final rested = Completer<void>();
  final timer = Timer(kSearchLogoRest, rested.complete);
  ref.onDispose(timer.cancel);
  await rested.future;
  if (!ref.mounted) return null;
  try {
    final details = await ref
        .read(tmdbClientProvider)
        .details(
          title.kind,
          title.id,
          language: kExploreDefaultLanguage,
          imageLanguage: language,
          cancelToken: token,
        );
    if (!ref.mounted) return null;
    final kept = ref.keepAlive();
    Timer? over;
    ref
      ..onCancel(() => over = Timer(kSearchLogoKept, kept.close))
      ..onResume(() => over?.cancel())
      ..onDispose(() => over?.cancel());
    return details.logoUrl;
  } on TmdbFailure {
    return null;
  }
}
