import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Why an AniList title shown from AniList's own details has no sources
/// (Ruling 3K-16): said on its page where its Play would be, and in its
/// sources panel where the links would be.
String aniListNoSourcesText(AppLocalizations l10n, AniListNoSources why) =>
    switch (why) {
      AniListNoSources.notLinked => l10n.titleNotLinked,
      AniListNoSources.needsTmdbKey => l10n.titleNeedsTmdbKey,
      AniListNoSources.tmdbKeyRefused => l10n.titleTmdbKeyRefused,
      AniListNoSources.tmdbUnreachable => l10n.titleTmdbUnreachable,
    };
