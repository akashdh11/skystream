/// What opens a title that somebody has pressed under Library, or asked for the
/// menu of: the same for a bookmark, for the history and for a download.
library;

import 'dart:async' show Completer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;

/// How long a press waits for the installed providers, which take a moment after
/// the app has started.
const Duration _patience = Duration(seconds: 1);

/// What opens a title, null for nothing or for nothing so far
/// ([waitsForProviders] of the view), and the installed providers as they were
/// known by then.
typedef TitleLookup = ({TitleTarget? target, SearchableProviders? view});

/// Finds what opens [saved].
///
/// Some of v2's titles are saved under a provider's name, so the installed ones
/// have to be known. They nearly always are; when an extension still loads, this
/// waits for it, but no longer than [_patience].
///
/// [ref] is a mounted widget's.
Future<TitleLookup> lookUpTitle(WidgetRef ref, SavedTitle saved) async {
  var view = ref.read(searchableProvidersProvider).value;
  if (waitsForProviders(saved, view) && !(view?.safeStart ?? false)) {
    view = await _viewFor(ref, saved);
  }
  return (
    target: waitsForProviders(saved, view)
        ? null
        : savedTitleTarget(saved, view: view),
    view: view,
  );
}

/// The installed providers once they say what opens [saved], or as they are
/// known after [_patience].
Future<SearchableProviders?> _viewFor(WidgetRef ref, SavedTitle saved) async {
  final known = Completer<void>();
  SearchableProviders? view;
  // Listened to, since a provider that nobody listens to stands still.
  final views = ref.listenManual(searchableProvidersProvider, (_, next) {
    view = next.value ?? view;
    if (!known.isCompleted &&
        (next.hasError || !waitsForProviders(saved, view))) {
      known.complete();
    }
  }, fireImmediately: true);
  await known.future.timeout(_patience, onTimeout: () {});
  views.close();
  return view;
}
