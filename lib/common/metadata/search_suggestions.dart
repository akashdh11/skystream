/// Suggestions as a person types (plan 3G, Ruling 3G-10; R3-54): TMDB's
/// titles for the field's text, a member a text, asked 350 ms after the
/// member is made, and kept in memory alone.
library;

import 'dart:async' show Completer, Timer, unawaited;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/net/ref_cancel_token.dart';

part 'search_suggestions.g.dart';

/// How long a member waits before it asks TMDB (Ruling 3G-10): a person who
/// types on before it ends has closed the member, its wait with it, so typing
/// fast asks once, for the last text.
const Duration kSearchSuggestionDelay = Duration(milliseconds: 350);

/// The fewest characters, trimmed, that a text is suggested for (Ruling
/// 3G-10), as TMDB's client asks from (Ruling 3A-16).
const int kSearchSuggestionMinChars = 2;

/// TMDB's titles to suggest for [text], the field's text as a person types
/// it (Ruling 3G-10): a member a text, auto-dispose. Search's controller
/// listens to the field's text's member and closes the last text's, which
/// disposes it, its wait and its token, so only the last key's text is asked.
///
/// - **None at once, nothing sent,** for a text under
///   [kSearchSuggestionMinChars] characters trimmed, or while TMDB has no key
///   (`TmdbClient.hasKey`, read as the member is made).
/// - **Else it waits** [kSearchSuggestionDelay] on a plain [Timer] made as
///   the member is made, then asks TMDB's client: its `suggestions(text)`,
///   `en-US` (the client's default), at most 10 in TMDB's order, which the
///   client keeps to (Ruling 3A-16). It asks once.
/// - **The wait stops** at `onCancel` and at dispose, so none runs while the
///   member's listener is paused, as under a page that covers Search, and
///   nothing is asked then (rule 6). It is made again, a fresh 350 ms, in the
///   `onResume` callback itself, while the member has not asked yet.
///   - A lifecycle callback may read, set or invalidate nothing (riverpod
///     asserts it, `ref.dart:231-243`). A timer touches neither `ref` nor the
///     state, and its fire, later, calls no `ref` either: it asks with what
///     the build took, the client and the token.
///   - riverpod brings `onResume` only to a member cancelled since it was
///     built (`element.dart:1191`). One built under an active listen starts
///     its wait as it is built; one built by a read is cancelled as the read
///     ends, and so stops it. A provider that listens while it is itself
///     paused makes an active listen, which would start the wait: Search's
///     controller listens only while it is watched.
/// - **The token** is `ref.cancelToken()`, taken as the member is built and
///   cancelled at its dispose, so a member disposed while TMDB answers cancels
///   its request.
/// - **A failure or a cancel is none,** logged by its kind by TMDB's client
///   alone: no key, query or address is in a failure (Ruling 3A-7).
/// - **In memory alone:** the client keeps an answer a day in its bounded
///   memo, emptied at a critical warning (Ruling 3A-11). Nothing of a
///   suggestion reaches drift (D1).
@riverpod
Future<List<String>> searchSuggestions(Ref ref, String text) {
  if (text.trim().length < kSearchSuggestionMinChars) return _none();
  final client = ref.watch(tmdbClientProvider);
  if (!client.hasKey) return _none();
  final token = ref.cancelToken();
  final answer = Completer<List<String>>();
  Timer? wait;
  var asked = false;

  // The fire: what the build took, and no ref.
  void ask() {
    wait = null;
    asked = true;
    unawaited(
      client
          .suggestions(text, cancelToken: token)
          .then(answer.complete, onError: (Object _) => answer.complete([])),
    );
  }

  void stop() {
    wait?.cancel();
    wait = null;
  }

  wait = Timer(kSearchSuggestionDelay, ask);
  ref
    ..onCancel(stop)
    ..onResume(() {
      if (asked) return;
      stop();
      wait = Timer(kSearchSuggestionDelay, ask);
    })
    ..onDispose(stop);
  return answer.future;
}

/// No suggestion, at once: the member's value as it is built.
Future<List<String>> _none() => SynchronousFuture(const []);
