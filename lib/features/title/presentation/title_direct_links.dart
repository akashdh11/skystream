import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfBadge,
        NfButton,
        NfButtonSize,
        NfContext,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfRingPlacement,
        NfTintedGround,
        nfCaps,
        tvPx;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources;
import 'package:skystream/common/widgets/text_size.dart';
import 'package:skystream/features/title/application/title_finders.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the card: its button, and on a TV all of it.
const String titleDirectLinksStop = 'title-direct-links';

/// Why a title has no direct links, in a sentence.
String noDirectLinksText(AppLocalizations l10n, AniListNoSources why) =>
    switch (why) {
      AniListNoSources.notLinked => l10n.titleNoDirectNotLinked,
      AniListNoSources.needsTmdbKey => l10n.titleNoDirectNeedsKey,
      AniListNoSources.tmdbKeyRefused => l10n.titleNoDirectKeyRefused,
      AniListNoSources.tmdbUnreachable => l10n.titleNoDirectUnreachable,
    };

/// What stands for a title's direct links after its Available Sources (plan 4D,
/// 4D-R8; Task 4D-5): the card that says who looks for them, with the button that
/// asks; why this title has none, in a sentence, or in such a card where a TMDB key
/// would help; or its place, empty, until it is known which. It asks nobody by
/// itself.
///
/// It is as high in every state, [heightOf], and at least as high where it
/// stands [isBeside] the cards.
class TitleDirectLinks extends ConsumerWidget {
  const TitleDirectLinks({
    super.key,
    required this.page,
    required this.isBeside,
    required this.onFilm,
    required this.onEpisode,
    required this.onKey,
  });

  final TitlePageKey page;

  /// Whether it stands beside the cards, [widthBeside], else under them over the
  /// full width.
  final bool isBeside;

  /// Looks for the film's links.
  final VoidCallback onFilm;

  /// Asks for the episode whose links are wanted.
  final VoidCallback onEpisode;

  /// Asks for a TMDB key.
  final VoidCallback onKey;

  static double widthBeside(BuildContext context) =>
      context.nf.device == DeviceClass.tv ? tvPx(496) : 330;

  /// How high it is at least, [width] wide, whatever it says.
  static double heightOf(
    BuildContext context,
    double width, {
    required bool isBeside,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final room = width - 2 * _roomOf(context);
    final card = [
      for (final says in [
        _Says.of(l10n, addons: 88),
        _Says.of(l10n, scrapers: 88),
        _Says.of(l10n, addons: 88, scrapers: 88),
        for (final why in const [
          AniListNoSources.needsTmdbKey,
          AniListNoSources.tmdbKeyRefused,
        ])
          _Says(l10n.titleDirectLinks, const [], noDirectLinksText(l10n, why)),
      ])
        says.heightOf(context, room),
    ].reduce(math.max);
    final line = [
      for (final why in AniListNoSources.values)
        textSizeOf(
          context,
          noDirectLinksText(l10n, why),
          _styleOf(context),
          room,
        ).height,
    ].reduce(math.max);
    return (2 * _roomOf(context) +
            math.max(
              card + spacing.s12 + buttonHeightOf(context, _sizeOf(isBeside)),
              line,
            ))
        .ceilToDouble();
  }

  static NfButtonSize _sizeOf(bool isBeside) =>
      isBeside ? NfButtonSize.s : NfButtonSize.m;

  /// What lies between its edge and what it says.
  static double _roomOf(BuildContext context) =>
      context.nf.device == DeviceClass.tv ? tvPx(24) : context.nf.spacing.s16;

  static TextStyle _styleOf(BuildContext context) =>
      context.nf.typography.caption.copyWith(color: context.nf.colors.text2);

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(page.directLinks)) {
        null || DirectLinksPlace() => const SizedBox.expand(),
        DirectLinksMissing(:final why, asksForKey: true) => _keyCard(
          context,
          ref,
          why,
        ),
        DirectLinksMissing(:final why) => _Box(
          isFilled: false,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              noDirectLinksText(AppLocalizations.of(context)!, why),
              key: const ValueKey<String>('title-no-direct-links'),
              style: _styleOf(context),
            ),
          ),
        ),
        final DirectLinksCard card => _linksCard(context, ref, card),
      };

  Widget _keyCard(BuildContext context, WidgetRef ref, AniListNoSources why) {
    final l10n = AppLocalizations.of(context)!;
    return _card(
      context,
      ref,
      says: _Says(
        l10n.titleDirectLinks,
        const [],
        noDirectLinksText(l10n, why),
      ),
      label: l10n.accountTmdbEnter,
      glyph: NfIcons.key,
      press: onKey,
    );
  }

  Widget _linksCard(BuildContext context, WidgetRef ref, DirectLinksCard card) {
    final l10n = AppLocalizations.of(context)!;
    final isFilm = card.ask == DirectLinksAsk.film;
    // Play says so itself, where it stands.
    final isOpening =
        isFilm &&
        ref.watch(page.opensPlay) &&
        !(ref.watch(page.first)?.hasPlay ?? false);
    final label = isOpening
        ? l10n.titleOpening
        : isFilm
        ? l10n.nuvioSearchForStreams
        : l10n.nuvioChooseEpisode;
    return _card(
      context,
      ref,
      says: _Says.of(l10n, addons: card.addons, scrapers: card.scrapers),
      label: label,
      glyph: isFilm ? NfIcons.search : NfIcons.grid,
      press: isFilm ? onFilm : onEpisode,
    );
  }

  Widget _card(
    BuildContext context,
    WidgetRef ref, {
    required _Says says,
    required String label,
    required IconData glyph,
    required VoidCallback press,
  }) {
    if (context.nf.device == DeviceClass.tv) {
      return _TvCard(
        says: says,
        label: label,
        glyph: glyph,
        onPressed: ref.watch(titleSecondPressProvider(page)).guard(press),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: _Box(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(child: _Words(says)),
            const Spacer(),
            LayoutBuilder(
              builder: (context, room) {
                final size = _sizeOf(isBeside);
                double widthWith({required bool icon}) =>
                    NfButton.widthOf(context, label, size: size, icon: icon);
                final button = NfButton(
                  label: label,
                  // Large text on a narrow phone: its glyph goes first, and then
                  // the button is drawn smaller. Its words are never cut.
                  icon: widthWith(icon: true) <= room.maxWidth ? glyph : null,
                  size: size,
                  onPressed: press,
                  stopId: titleDirectLinksStop,
                  // After the cards, where it stands beside them.
                  order: 1,
                );
                final width = widthWith(icon: false);
                return width <= room.maxWidth
                    ? button
                    : FittedBox(
                        child: SizedBox(width: width, child: button),
                      );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Who looks for the links, how many they are, and how.
@immutable
class _Says {
  const _Says(this.heading, this.badges, this.sentence);

  factory _Says.of(AppLocalizations l10n, {int addons = 0, int scrapers = 0}) =>
      _Says(
        scrapers == 0
            ? l10n.stremioAddons
            : addons == 0
            ? l10n.nuvioPlugins
            : l10n.titleDirectLinks,
        [
          if (addons > 0) l10n.stremioAddonCount(addons),
          if (scrapers > 0) l10n.nuvioScraperCount(scrapers),
        ],
        scrapers == 0
            ? l10n.titleDirectFromAddons
            : addons == 0
            ? l10n.titleDirectFromScrapers
            : l10n.titleDirectFromBoth,
      );

  final String heading;
  final List<String> badges;
  final String sentence;

  static TextStyle headingStyleOf(BuildContext context) =>
      context.nf.typography.titleM.copyWith(color: context.nf.colors.text1);

  static double gapOf(BuildContext context) => context.nf.spacing.s8;

  static double lineGapOf(BuildContext context) => context.nf.spacing.s4;

  /// How high it is, [width] wide: the heading and the badges in as many lines as
  /// a [Wrap] makes of them, and the sentence.
  double heightOf(BuildContext context, double width) {
    final parts = [
      textSizeOf(context, heading, headingStyleOf(context), width),
      for (final badge in badges)
        Size(
          math.min(
            width,
            textSizeOf(
                  context,
                  nfCaps(badge, locale: Localizations.maybeLocaleOf(context)),
                  context.nf.typography.caption.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ).width +
                context.nf.spacing.s16,
          ),
          NfBadge.heightOf(context),
        ),
    ];
    var height = 0.0, line = 0.0, along = 0.0;
    for (final part in parts) {
      final next = along == 0 ? 0 : along + gapOf(context);
      if (along > 0 && next + part.width > width) {
        height += line + lineGapOf(context);
        along = part.width;
        line = part.height;
      } else {
        along = next + part.width;
        line = math.max(line, part.height);
      }
    }
    return height +
        line +
        gapOf(context) +
        textSizeOf(
          context,
          sentence,
          TitleDirectLinks._styleOf(context),
          width,
        ).height;
  }
}

class _Words extends StatelessWidget {
  const _Words(this.says);

  final _Says says;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        spacing: _Says.gapOf(context),
        runSpacing: _Says.lineGapOf(context),
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            headingLevel: 3,
            child: Text(says.heading, style: _Says.headingStyleOf(context)),
          ),
          for (final badge in says.badges) NfBadge(label: badge),
        ],
      ),
      SizedBox(height: _Says.gapOf(context)),
      Text(says.sentence, style: TitleDirectLinks._styleOf(context)),
    ],
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.isFilled = true});

  final Widget child;
  final bool isFilled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Container(
      padding: EdgeInsets.all(TitleDirectLinks._roomOf(context)),
      decoration: BoxDecoration(
        color: isFilled
            ? NfTintedGround.fillIn(context, tokens.colors.surface1)
            : null,
        borderRadius: BorderRadius.circular(tokens.radii.group),
      ),
      // Over the box, so its line takes no room of its own.
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: tokens.colors.hairline,
          width: tokens.sizes.hairline,
        ),
        borderRadius: BorderRadius.circular(tokens.radii.group),
      ),
      child: child,
    );
  }
}

/// The card on a TV, one stop: what its button says is drawn on it.
class _TvCard extends StatelessWidget {
  const _TvCard({
    required this.says,
    required this.label,
    required this.glyph,
    required this.onPressed,
  });

  final _Says says;
  final String label;
  final IconData glyph;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final radius = BorderRadius.circular(tokens.radii.group);
    final style = tokens.typography.buttonS.copyWith(
      color: tokens.colors.text1,
    );
    return NfInteractive(
      kind: NfInteractionKind.artwork,
      stopId: titleDirectLinksStop,
      order: 1,
      onTap: onPressed,
      semanticLabel: [
        says.heading,
        ...says.badges,
        says.sentence,
        label,
      ].join(', '),
      builder: (context, state) => ExcludeSemantics(
        child: NfFocusRing(
          visible: state.artworkRing,
          shape: RoundedRectangleBorder(borderRadius: radius),
          placement: NfRingPlacement.artwork,
          child: _Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Words(says),
                const Spacer(),
                Container(
                  height: buttonHeightOf(context),
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: NfTintedGround.fillIn(
                      context,
                      tokens.colors.surface3,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: tvPx(12),
                    children: [
                      Icon(glyph, size: tvPx(32), color: tokens.colors.text1),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
