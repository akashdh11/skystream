import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget;
import 'package:sky_core/sky_core.dart' show Trailer;
import 'package:sky_data/sky_data.dart' show TmdbListItem;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/title_facts.dart' show CompanyFacts;
import 'package:skystream/common/extensions/title_kind.dart' show titleKindOf;
import 'package:skystream/common/extensions/title_service.dart'
    show
        AniListOrigin,
        LoadedTitle,
        ProviderOrigin,
        SavedOrigin,
        StremioOrigin,
        TmdbOrigin;
import 'package:skystream/common/metadata/explore_items.dart'
    show tmdbBrowseItemOf;
import 'package:skystream/features/title/application/title_addition.dart'
    show TitleAdded;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/domain/title_extras.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/features/title/presentation/title_detail_words.dart';
import 'package:skystream/features/title/presentation/title_production.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Which part of a title stands beside its text in a wide window.
enum AsidePart {
  /// Its cast, with pictures.
  cast,

  /// What else is known of it, in one panel.
  details,

  /// Its cast, a line of names.
  names,

  /// Nobody knows yet: TMDB may still send the pictures of an add-on's cast. Till
  /// then nothing stands there, nor further down what may come to stand there.
  due,
}

/// What a page shows of a title beside its text and under its episodes, as it is
/// shown there. Its [trailers] may have an answer of their own to wait for.
@immutable
final class TitleParts {
  const TitleParts._({
    required this.trailers,
    required this.people,
    required this.companies,
    required this.tagline,
    required this.details,
    required this.similar,
    required this.isDue,
  });

  /// Those that came with the title.
  final List<Trailer>? trailers;
  final List<CastPerson> people;
  final List<CompanyFacts> companies;

  /// Its one line, or null for none.
  final String? tagline;
  final List<TitleDetail> details;

  /// What is like it.
  final List<BrowseItem> similar;

  /// Whether TMDB may still add to it.
  final bool isDue;

  /// The part that stands beside the text where the window has room for one, the
  /// first the title has: it isn't shown further down then. Null for none.
  AsidePart? get aside {
    if (people.isNotEmpty && TitleCast.hasPictures(people)) {
      return AsidePart.cast;
    }
    if (isDue) return AsidePart.due;
    if (details.isNotEmpty) return AsidePart.details;
    return people.isEmpty ? null : AsidePart.names;
  }
}

/// Reads a title's [TitleParts], and makes them anew only when the title, or what
/// TMDB adds to an extension's, has changed.
mixin TitlePartsReader<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  TitleParts? _parts;

  /// What those were made of.
  (LoadedTitle, TitleAdded?, AppLocalizations)? _partsOf;

  /// The parts of [sent], opened as [page]. With [hasCredits] its details say who
  /// made it. Only in a build.
  TitleParts partsOf(
    BuildContext context,
    LoadedTitle sent,
    TitlePageKey page, {
    bool hasCredits = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final added = switch (sent.origin) {
      StremioOrigin() || ProviderOrigin() => ref.watch(page.addition),
      TmdbOrigin() || AniListOrigin() || SavedOrigin() => null,
    };
    final of = (sent, added, l10n);
    if (_parts case final parts? when _partsOf == of) return parts;
    _partsOf = of;
    final title = added?.addition?.on(sent) ?? sent;
    final LoadedTitle(:item, :facts) = title;
    final kind = titleKindOf(title);
    final tagline = facts?.tagline?.trim() ?? '';
    return _parts = TitleParts._(
      trailers: item.trailers,
      people: castOf(
        item.cast,
        roleOf: (role) => switch (role) {
          'Main' => l10n.actorRoleMain,
          'Supporting' => l10n.actorRoleSupporting,
          'Background' => l10n.actorRoleBackground,
          _ => null,
        },
      ),
      companies: facts == null
          ? const []
          : TitleProduction.shownOf(facts.companies),
      tagline: tagline.isEmpty ? null : tagline,
      details: facts == null
          ? const []
          : titleDetailsOf(
              facts,
              item,
              l10n,
              kind: kind,
              languageName: ref.read(subtitleLanguageNameProvider),
              credits: hasCredits
                  ? creditsOf(facts, l10n, kind: kind)
                  : const [],
            ),
      similar: switch (similarTitlesOf(title, page.target)) {
        [] => [
          for (final item
              in (facts ?? added?.addition?.facts)?.similar ??
                  const <TmdbListItem>[])
            tmdbBrowseItemOf(item),
        ],
        final own => own,
      },
      isDue: added?.isDue ?? false,
    );
  }
}
