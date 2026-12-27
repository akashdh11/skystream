import 'dart:async' show Timer, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/titles_for_all.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show onTmdbKeyChange;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/title_extras.dart'
    show lacksParts, lacksScores;

part 'title_addition.g.dart';

/// What TMDB adds to one page's title, or null while there is nothing; whether it
/// [isDue]: asked for, and likely to come in a moment; and whether it [isRefused]: the
/// title's extension brings titles for adults, or hasn't said that it doesn't, so
/// that nothing is asked and nothing will come.
typedef TitleAdded = ({TmdbAddition? addition, bool isDue, bool isRefused});

/// How long TMDB's answer is due. It comes within a second or not soon: on a
/// network that swallows it, it takes half a minute to know that.
const Duration _due = Duration(seconds: 3);

/// What TMDB knows of one page's title that its extension didn't send (plan 4D,
/// 4D-R8; plan 4G): nothing for TMDB's and AniList's own titles, without a key, and
/// when it can't be asked.
///
/// A provider's title is asked for only where it came without people, trailers or
/// similar titles, or with an episode that has no score (`TitleScores`). A title for
/// adults never is, nor one of an extension that brings
/// those, or of a provider that has said nothing of it (4G-R1).
///
/// It is asked for once, in the background, when the title has loaded. The page
/// is whole without it, and nothing says that it is missing. Only what stands
/// beside the text of a very wide page waits for it, or it would change there
/// before one's eyes: for as long as it is due ([_due]), and no longer. What
/// comes later still counts. A provider's page waits for nothing.
///
/// While the same title loads again, and until that is answered, it stays what it
/// was.
///
/// The page holds this. While another page or the player lies over it nothing is
/// asked: what runs ends, and is asked again on the way back. So is a title that
/// TMDB has added nothing to when there is another key.
@Riverpod(retry: neverRetry)
class TitleAddition extends _$TitleAddition {
  @override
  TitleAdded build(TitleTarget target, Object routeKey) {
    // What came last, of this same title.
    var last = stateOrNull?.addition;
    final wasRefused = stateOrNull?.isRefused ?? false;
    final title = ref
        .watch(
          titleLoadProvider(
            target,
            routeKey,
          ).select((load) => load is TitleLoaded ? load : null),
        )
        ?.title;
    if (title == null || !mayCome(title)) {
      return (addition: last, isDue: false, isRefused: wasRefused);
    }
    final origin = title.origin;
    var scope = CallScope();
    var isDone = false;
    Timer? due;

    Future<void> ask() async {
      final own = scope;
      // A provider can't be read yet where a page comes back.
      await null;
      if (own.isCancelled || !ref.mounted) return;
      if (state.isDue) {
        due = Timer(
          _due,
          () => state = (addition: last, isDue: false, isRefused: false),
        );
      }
      TmdbAddition? came;
      // An extension that can't say whether it is for adults counts as one.
      var isRefused = true;
      try {
        isRefused = !await isForAll(title, ref.read(adultCheckProvider));
        if (own.isCancelled || !ref.mounted) return;
        if (!isRefused) {
          final service = ref.read(titleServiceProvider);
          came = await service.addition(title, scope: own);
        }
      } on Object {
        // The page has what the extension said. TMDB's client logs why.
      }
      if (own.isCancelled || !ref.mounted) return;
      due?.cancel();
      isDone = true;
      state = (
        addition: last = came ?? last,
        isDue: false,
        isRefused: isRefused,
      );
    }

    void end() {
      due?.cancel();
      scope.cancel();
    }

    void resume() {
      if (isDone || !scope.isCancelled) return;
      scope = CallScope();
      unawaited(ask());
    }

    ref
      ..onCancel(end)
      ..onResume(resume)
      ..onDispose(end);
    onTmdbKeyChange(ref, () {
      if (last != null) return;
      end();
      isDone = false;
      if (!ref.isPaused) resume();
    });
    unawaited(ask());
    return (
      addition: last,
      isDue: last == null && origin is StremioOrigin,
      isRefused: wasRefused,
    );
  }

  /// Whether TMDB can have anything to add to [title], by what came with it.
  static bool mayCome(LoadedTitle title) =>
      seemsForAll(title) &&
      switch (title.origin) {
        StremioOrigin() => true,
        ProviderOrigin() => lacksParts(title) || lacksScores(title),
        TmdbOrigin() || AniListOrigin() || SavedOrigin() => false,
      };
}
