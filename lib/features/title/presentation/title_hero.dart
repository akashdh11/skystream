import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        InputModality,
        NfArtGround,
        NfArtwork,
        NfButtonSize,
        NfContext,
        NfFactsRow,
        NfOverArt,
        NfOwnWay,
        NfSkeleton,
        NfTintedGround,
        NfTitleHero,
        NfToast,
        NfToastKind,
        NfToasts;
import 'package:sky_core/sky_core.dart'
    show LaunchLogo, MultimediaItem, TitleTarget;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/text_size.dart'
    show buttonHeightOf, textHeightOf;
import 'package:skystream/features/title/presentation/first_picture.dart';
import 'package:skystream/features/title/presentation/title_facts.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The poster beside a phone's words.
const Size _posterSize = Size(100, 150);

/// The room a title's logo has at the least, beside a phone's poster and on a
/// wider page.
const double _logoRoom = 50;
const double _logoRoomWide = 64;

/// From how wide on the facts of a title lie in one line.
const double _oneLineOfFacts = 600;

/// From how high a window on a name has one line more with large text.
const double _roomForLarge = 640;

/// Under how wide the words beside a title's episodes have [_narrowLines] for its
/// name.
const double _narrowWords = 460;
const int _narrowLines = 5;

/// The top of the title page: the title's picture with one column, its poster on
/// a phone, its name or its logo, and its facts, with [story] under them (plan
/// 4B, Tasks 4B-4 and 4B-7; the kit's [NfTitleHero] lays it out). Off one column
/// the picture lies behind the page, and isn't the hero's.
///
/// It stands from the first frame on what the page's [card] knew. The [title]
/// fills what that left open as it lands, and nothing that shows moves or is
/// taken for another (4B-R3): the card's pictures stay, and the title's own are
/// drawn where the card had none, or once the card's failed.
class TitleHero extends StatelessWidget {
  const TitleHero({
    super.key,
    required this.target,
    required this.name,
    required this.nameKey,
    required this.card,
    required this.title,
    required this.isLoading,
    required this.layout,
    required this.art,
    required this.poster,
    required this.onPosterFailed,
    required this.onPosterShown,
    required this.onLogoShown,
    required this.ground,
    required this.isOnArt,
    required this.gutter,
    required this.clearTop,
    required this.story,
  });

  final TitleTarget target;

  /// The page's name for the title, or null for none yet.
  final String? name;

  /// The key of the name, for who asks where it stands.
  final GlobalKey nameKey;

  final BrowseItem? card;

  /// Null until it has loaded. While it loads again, the title as it was.
  final LoadedTitle? title;

  /// Whether the title may still come. What isn't known then has a grey place,
  /// and later none.
  final bool isLoading;

  /// How the page lies in its window. Only a phone's has a poster.
  final TitleLayout layout;

  /// The title's picture ([titleArtOf]), on a page of one column, or null.
  final Widget? art;

  /// The poster beside the words of a phone's page, or null for none there. It has
  /// failed once [onPosterFailed] is told, and is drawn, in its size, once
  /// [onPosterShown] is.
  final TitlePicture? poster;
  final VoidCallback onPosterFailed;
  final void Function(TitlePicture picture, Size size) onPosterShown;

  /// See [TitleName.onLogoShown].
  final ValueChanged<LaunchLogo> onLogoShown;

  /// The colour that the page has under the picture, which that goes into.
  final ValueListenable<Color> ground;

  /// Whether a picture lies behind the words, here or behind the page. It is seen
  /// through the name of who has the title.
  final bool isOnArt;

  final EdgeInsetsDirectional gutter;

  /// How far down the page nothing may stand but the art: the foot of the
  /// header that floats there.
  final double clearTop;

  /// What stands under the facts.
  final Widget story;

  /// How many lines the name has at the most. It stands whole nowhere else, so
  /// one of fifty letters has to fit (7C-R5): with large text, when a word or two
  /// fill a line, there is one line more for it, but not in a window so low that
  /// Play would leave it. Beside a phone's poster there are as many at any size.
  ///
  /// Where the episodes stand beside it, or would if the title had any, it has one
  /// line more again, and in the narrowest of those windows five, and six once it
  /// grows: as many of them as leave Play in the window, whose header ends at
  /// [clearTop], but never fewer than elsewhere. A film has the same there as a
  /// series: a card may take one for the other, and the name stays as it is.
  ///
  /// With [nameScalerOf] they are no higher than fewer were at twice the size, so
  /// a scraped name of 200 characters still leaves Play and the first episode on
  /// a phone's screen.
  static int nameLinesOf(
    BuildContext context,
    TitleLayout layout, {
    required double clearTop,
  }) {
    final TitleLayout(:sizes) = layout;
    if (sizes == TitleSizes.narrow) return sizes.nameLines;
    final scaler = MediaQuery.textScalerOf(context);
    final height = MediaQuery.sizeOf(context).height;
    final isLarge = context.nf.typography.isLarge(scaler);
    if (sizes != TitleSizes.wide || layout.paneStart <= 0) {
      return sizes.nameLines + (isLarge && height >= _roomForLarge ? 1 : 0);
    }
    final size = _nameStyleOf(context, sizes).fontSize!;
    final wanted = layout.wordsWidth < _narrowWords
        ? _narrowLines + (scaler.scale(size) > size ? 1 : 0)
        : sizes.nameLines + (isLarge ? 2 : 1);
    final spacing = context.nf.spacing;
    // As many as the facts of most titles have there.
    final facts = isLarge ? 3 : 2;
    final free =
        height -
        MediaQuery.viewPaddingOf(context).bottom -
        clearTop -
        spacing.s12 -
        NfFactsRow.heightOf(context, facts) -
        spacing.s24 -
        buttonHeightOf(context, NfButtonSize.l);
    return math.min(
      wanted,
      math.max(sizes.nameLines, free ~/ nameLineOf(context, sizes)),
    );
  }

  /// How high [name] is over its picture, on a page of [layout] whose header ends
  /// at [clearTop]. Lines whose letters come from another font than the app's may
  /// be higher than [nameLineOf].
  static double nameHeightOf(
    BuildContext context,
    String name,
    TitleLayout layout, {
    required double clearTop,
  }) => textHeightOf(
    context,
    inOwnDirection(context, name),
    _nameStyleOf(context, layout.sizes),
    layout.wordsWidth,
    lines: nameLinesOf(context, layout, clearTop: clearTop),
    scaler: nameScalerOf(context),
  );

  /// How the name grows with the person's text size: by 30 % at the most
  /// ([nameScaleMost]). It is the page's largest text already, and larger still a
  /// film's name would be cut. Android scales large text less by itself, and so do
  /// the titles of iOS.
  static TextScaler nameScalerOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: nameScaleMost);
  static const double nameScaleMost = 1.3;

  /// How high a line of the name is.
  static double nameLineOf(BuildContext context, TitleSizes sizes) =>
      scaledLineHeight(nameScalerOf(context), _nameStyleOf(context, sizes));

  static TextStyle _nameStyleOf(BuildContext context, TitleSizes sizes) =>
      sizes.isWide
      ? context.nf.typography.display
      : context.nf.typography.titleL;

  /// How high its picture is, where its facts begin, null for the hero's own place,
  /// and what room they have, on a page of [layout] whose story keeps [gutter] free at
  /// its sides.
  static ({double artHeight, double? factsTop, double factsRoom}) placesOf(
    BuildContext context,
    TitleLayout layout,
    EdgeInsetsDirectional gutter,
  ) {
    final tokens = context.nf;
    final window = MediaQuery.sizeOf(context);
    final isNarrow = layout.sizes == TitleSizes.narrow;
    final isColumn = layout.shape == TitleShape.column;
    final words = math.min(layout.wordsWidth, window.width - gutter.horizontal);
    // The room for facts from the start, for all that usually comes with the
    // title to push nothing: three lines beside a poster, which is as high as
    // that under a name of one line or two, and two where they may not lie in
    // one.
    final line = NfFactsRow.lineHeightOf(context);
    final lines = isNarrow
        ? 3
        : words < _oneLineOfFacts
        ? 2
        : 1;
    final factsRoom = NfFactsRow.heightOf(context, lines);
    // In one column the page's half, and the facts nearly two thirds down it.
    final half = (window.height / 2).clamp(320.0, 600.0);
    final factsTop = !isColumn
        ? layout.factsFoot - line
        : isNarrow
        ? null
        : half * .64;
    final artHeight = !isColumn
        ? 0.0
        : factsTop == null
        ? (window.width * .92).clamp(330.0, 360.0)
        // It ends with the big buttons at the latest: what follows them is to be
        // read, on the page's own ground.
        : math.min(
            half,
            factsTop +
                factsRoom +
                2 * tokens.spacing.s24 +
                buttonHeightOf(context, NfButtonSize.l),
          );
    return (artHeight: artHeight, factsTop: factsTop, factsRoom: factsRoom);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final window = MediaQuery.sizeOf(context);
    final item = title?.item;
    final sizes = layout.sizes;
    final isNarrow = sizes == TitleSizes.narrow;
    final (:artHeight, :factsTop, :factsRoom) = placesOf(
      context,
      layout,
      gutter,
    );
    return NfTitleHero(
      art: art,
      ground: ground,
      artHeight: artHeight,
      // Beside the episodes the words end where the layout says, as a film's do
      // that has none: the page's own gutter would come on top of the list's.
      gutter: layout.shape != TitleShape.panes
          ? gutter
          : EdgeInsetsDirectional.only(
              start: gutter.start,
              end: math.max(
                0,
                layout.storyWidth - gutter.start - layout.wordsWidth,
              ),
            ),
      clearTop: clearTop,
      factsTop: factsTop,
      factsRoom: factsRoom,
      storyGap: switch (sizes) {
        TitleSizes.low => tokens.spacing.s16,
        TitleSizes.narrow when window.width <= 360 => 20,
        _ => 24,
      },
      wordsWidth: layout.wordsWidth,
      storyWidth: layout.wordsWidth + layout.spareWidth,
      bar: MediaQuery.viewPaddingOf(context).top,
      poster: !isNarrow
          ? null
          : ClipRRect(
              key: const ValueKey<String>('title-poster'),
              borderRadius: BorderRadius.circular(tokens.radii.card),
              child: NfArtwork(
                url: poster?.url,
                kind: ArtworkKind.poster,
                width: _posterSize.width,
                height: _posterSize.height,
                headers: poster?.headers,
                // The name stands there only once it is known that the title
                // has no picture.
                fallbackTitle: isLoading && item == null ? null : name,
                onFailed: onPosterFailed,
                onShape: (_) => onPosterShown(poster!, _posterSize),
              ),
            ),
      name: TitleName(
        key: nameKey,
        name: name,
        isLoading: isLoading,
        sizes: sizes,
        lines: nameLinesOf(context, layout, clearTop: clearTop),
        logos: titlePicturesOf(
          ArtworkKind.logo,
          card?.logoUrl,
          item?.logoUrl,
          card: card,
          item: item,
        ),
        onLogoShown: onLogoShown,
      ),
      facts: NfTintedGround(
        child: NfArtGround(
          color: isOnArt ? NfOverArt.control : null,
          child: TitleFacts(
            target: target,
            card: card,
            title: title,
            isLoading: isLoading,
            isSourceBelow: sizes == TitleSizes.narrow,
          ),
        ),
      ),
      story: story,
    );
  }
}

/// What may stand as the title's picture at the top of its page, in the order it is
/// wanted: its backdrops, and on a page without the poster beside its words
/// ([hasPoster]) that where none is drawn, once it is known that no backdrop comes.
List<TitlePicture> titleArtOf(
  BrowseItem? card,
  MultimediaItem? item, {
  required bool isLoading,
  required bool hasPoster,
}) => [
  ...titleBackdropsOf(card, item),
  if (!hasPoster && !(isLoading && item == null)) ...titlePostersOf(card, item),
];

/// The [card]'s picture and the title's own, those there are, in the order they
/// are wanted.
List<TitlePicture> titlePicturesOf(
  ArtworkKind kind,
  String? cards,
  String? own, {
  required BrowseItem? card,
  required MultimediaItem? item,
}) {
  final first = givenAddress(cards), second = givenAddress(own);
  final ofCard = first == null
      ? null
      : (url: first, kind: kind, headers: card?.artHeaders);
  final ofTitle = second == null
      ? null
      : (url: second, kind: kind, headers: item?.headers);
  return [
    ?ofCard,
    if (ofTitle != null && (ofCard == null || !isSamePicture(ofCard, ofTitle)))
      ofTitle,
  ];
}

/// The wide pictures of a title, in the order they are wanted. A wide card's
/// ([BrowseItem.landscape]) is the last: it is often a small one, so it stands
/// only until the title's own is known.
List<TitlePicture> titleBackdropsOf(BrowseItem? card, MultimediaItem? item) => [
  ...titlePicturesOf(
    ArtworkKind.backdrop,
    card?.backdropUrl,
    item?.bannerUrl,
    card: card,
    item: item,
  ),
  if (card != null && card.landscape)
    ...titlePicturesOf(
      ArtworkKind.backdrop,
      card.posterUrl,
      null,
      card: card,
      item: item,
    ),
];

/// The posters of a title, in the order they are wanted. A wide card's picture
/// would be cut to the poster's shape, so it only stands in for one the title
/// turns out not to have, or that failed.
List<TitlePicture> titlePostersOf(BrowseItem? card, MultimediaItem? item) {
  List<TitlePicture> of(String? cards, String? own) =>
      titlePicturesOf(ArtworkKind.poster, cards, own, card: card, item: item);
  return card == null || !card.landscape
      ? of(card?.posterUrl, item?.posterUrl)
      : [
          if (item != null) ...[
            ...of(null, item.posterUrl),
            ...of(card.posterUrl, null),
          ],
        ];
}

/// The title's name, or its logo in the name's very place, once that has its
/// picture: at the start of it and at its foot. Without one, and while it isn't
/// there, the name stands.
///
/// Either is the page's heading, by the title's name. A long press of a finger
/// copies the name.
class TitleName extends StatefulWidget {
  const TitleName({
    super.key,
    required this.name,
    required this.isLoading,
    required this.sizes,
    required this.lines,
    this.logoWidth,
    required this.logos,
    required this.onLogoShown,
  });

  final String? name;
  final bool isLoading;
  final TitleSizes sizes;

  /// How many lines it has at the most.
  final int lines;

  /// How wide a logo is at the most, or null for as wide as the name's place.
  final double? logoWidth;

  final List<TitlePicture> logos;

  /// Told of each logo as it has its picture. A player that opens from the page
  /// goes on with it (`TitleLaunch.namesWith`).
  final ValueChanged<LaunchLogo> onLogoShown;

  @override
  State<TitleName> createState() => _NameState();
}

class _NameState extends State<TitleName> {
  /// The address of the logo whose picture is there, or null.
  String? _drawn;

  Future<void> _copy(String name) async {
    final toasts = NfToasts.of(context);
    final said = AppLocalizations.of(context)!.titleNameCopied;
    final title = inOwnDirection(context, name);
    unawaited(HapticFeedback.lightImpact());
    await Clipboard.setData(ClipboardData(text: name));
    toasts.show(NfToast(said, title: title, kind: NfToastKind.success));
  }

  @override
  Widget build(BuildContext context) {
    final TitleName(:name, :isLoading, :sizes, :logos) = widget;
    final isWide = sizes.isWide;
    final room = BoxConstraints(minHeight: isWide ? _logoRoomWide : _logoRoom);
    if (name == null) {
      return ConstrainedBox(
        constraints: room,
        child: isLoading
            ? const Align(
                alignment: AlignmentDirectional.bottomStart,
                heightFactor: 1,
                child: NfSkeleton.text(width: 200),
              )
            : null,
      );
    }
    return Semantics(
      container: true,
      header: true,
      headingLevel: 1,
      label: name,
      excludeSemantics: true,
      // The long press, for whoever can't see that there is one. A TV has nowhere to
      // paste.
      customSemanticsActions: InputModality.televisionOf(context)
          ? null
          : {
              CustomSemanticsAction(
                label: AppLocalizations.of(context)!.sourcesCopy,
              ): () =>
                  unawaited(_copy(name)),
            },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        supportedDevices: const {PointerDeviceKind.touch},
        onLongPress: () => unawaited(_copy(name)),
        child: ConstrainedBox(
          constraints: room,
          child: FirstPicture(
            logos,
            isLoading: isLoading,
            builder: (logo, onFailed) => _nameOr(logo, name, onFailed),
          ),
        ),
      ),
    );
  }

  /// [name], and [logo] over it once that has its picture.
  Widget _nameOr(TitlePicture? logo, String name, VoidCallback onFailed) {
    final hasLogo = logo != null && logo.url == _drawn;
    final shown = inOwnDirection(context, name);
    final way = NfOwnWay.of(context, shown);
    return Stack(
      alignment: AlignmentDirectional.bottomStart,
      children: [
        _Kept(
          isShown: !hasLogo,
          child: Text(
            shown,
            key: const ValueKey<String>('title-name'),
            textDirection: way.textDirection,
            textAlign: way.textAlign,
            maxLines: widget.lines,
            overflow: TextOverflow.ellipsis,
            textScaler: TitleHero.nameScalerOf(context),
            style: TitleHero._nameStyleOf(
              context,
              widget.sizes,
            ).copyWith(color: context.nf.colors.text1),
          ),
        ),
        if (logo != null)
          PositionedDirectional(
            start: 0,
            end: widget.logoWidth == null ? 0 : null,
            width: widget.logoWidth,
            top: 0,
            bottom: 0,
            child: _Kept(
              isShown: hasLogo,
              child: NfArtwork.expand(
                key: const ValueKey<String>('title-logo'),
                url: logo.url,
                kind: ArtworkKind.logo,
                headers: logo.headers,
                fit: BoxFit.contain,
                alignment: AlignmentDirectional.bottomStart.resolve(
                  Directionality.of(context),
                ),
                onFailed: onFailed,
                onShape: (shape) => widget.onLogoShown(
                  LaunchLogo(
                    url: logo.url,
                    headers: logo.headers,
                    width: widget.logoWidth ?? context.size!.width,
                    shape: shape,
                  ),
                ),
                onPicture: (isThere) =>
                    setState(() => _drawn = isThere ? logo.url : null),
              ),
            ),
          ),
      ],
    );
  }
}

/// [child] in its place, drawn only while it [isShown]: a logo loads unseen,
/// and the name keeps its room under the logo.
class _Kept extends StatelessWidget {
  const _Kept({required this.isShown, required this.child});

  final bool isShown;
  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: isShown,
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: child,
  );
}
