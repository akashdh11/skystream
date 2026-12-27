import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfButtonSize, NfButtonStyle, NfContext, NfIcons;
import 'package:sky_core/sky_core.dart' show ProviderTitle;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_trailers.dart';
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/domain/title_extras.dart'
    show trailersOf;
import 'package:skystream/features/title/presentation/download_control.dart'
    show downloadButtonOf;
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart'
    show TitleSizes;
import 'package:skystream/features/title/presentation/title_trailers.dart'
    show openTrailer;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Trailer among the page's buttons.
const String titleTrailerStop = 'title-trailer';

/// Trailer and Download, the last of a title's buttons in a wide window and on a TV.
///
/// Both are known only after the others, and in either order. Download stands
/// before Trailer unless Trailer was there first: neither moves as the other comes,
/// and the room of a trailer that there isn't is no gap between two buttons. When a
/// person deletes the one copy of a title that nobody finds links for, its Download
/// goes, and Trailer comes into its place.
///
/// On a provider's page Trailer is always the last: Download's room is there with the
/// title.
///
/// The state of the buttons' line keeps one of these for as long as it lives.
class LastButtons {
  /// Null while neither is known.
  bool? _isDownloadFirst;

  /// The two as they stand. Their orders come after Bookmark's and "Remove from
  /// history"'s, up to 7. There is no Trailer where the line has no room for it
  /// ([hasRoom]), and Download is a disc there where it hasn't its word ([hasWords]).
  List<Widget> of(
    WidgetRef ref,
    TitlePageKey page, {
    required TitleSizes sizes,
    bool hasRoom = true,
    bool hasWords = true,
  }) {
    if (!hasRoom) {
      return [
        ?downloadButtonOf(ref, page, sizes: sizes, order: 5, hasWord: hasWords),
      ];
    }
    final hasTrailer = _trailerOf(ref, page) != null;
    // Its room alone settles nothing: on a film that only AniList has it is never
    // more than that.
    final hasDownload = ref.watch(
      page.ownSave.select((it) => it?.shown != null),
    );
    if (hasDownload || hasTrailer) {
      _isDownloadFirst ??= hasDownload || page.target is ProviderTitle;
    }
    final isDownloadFirst = _isDownloadFirst ?? false;
    final trailer = TitleTrailerButton(page: page);
    final download = downloadButtonOf(
      ref,
      page,
      sizes: sizes,
      order: isDownloadFirst ? 5 : 7,
      hasWord: hasWords,
    );
    return isDownloadFirst ? [?download, trailer] : [trailer, ?download];
  }
}

/// The address of the first trailer of [page]'s title, an official one where there is
/// one, or null while none is known: the provider's own, else a video of
/// [titleTrailersProvider].
String? _trailerOf(WidgetRef ref, TitlePageKey page) {
  final own = ref.watch(
    page.load.select(
      (load) => switch (load) {
        TitleLoaded(
          title: LoadedTitle(origin: ProviderOrigin(), :final item),
        ) =>
          trailersOf(item.trailers).firstOrNull?.address,
        _ => null,
      },
    ),
  );
  final video = ref.watch(
    titleTrailersProvider(page.target, page.routeKey).select(
      (trailers) =>
          (trailers.where((it) => it.official).firstOrNull ??
                  trailers.firstOrNull)
              ?.key,
    ),
  );
  return own ??
      (video == null
          ? null
          : Uri.https('www.youtube.com', '/watch', {'v': video}).toString());
}

/// How wide Trailer is.
double titleTrailerWidthOf(BuildContext context) => NfButton.widthOf(
  context,
  AppLocalizations.of(context)!.titleTrailer,
  size: NfButtonSize.l,
  icon: true,
);

/// Opens the title's first trailer outside the app, and is there once that is known.
/// Its room is there from the start, and stays when there is no trailer: Download can
/// stand after it, and on a TV it may begin a line of its own, under which all would
/// move.
class TitleTrailerButton extends ConsumerWidget {
  const TitleTrailerButton({super.key, required this.page});

  final TitlePageKey page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final address = _trailerOf(ref, page);
    if (address == null) {
      return SizedBox(
        width: titleTrailerWidthOf(context),
        height: context.nf.sizes.buttonL,
      );
    }
    return NfButton(
      label: AppLocalizations.of(context)!.titleTrailer,
      icon: NfIcons.film,
      style: NfButtonStyle.tonal,
      size: NfButtonSize.l,
      onPressed: ref
          .watch(titleSecondPressProvider(page))
          .guard(() => unawaited(openTrailer(context, address))),
      stopId: titleTrailerStop,
      // Between the two places of Download ([LastButtons]).
      order: 6,
    );
  }
}
