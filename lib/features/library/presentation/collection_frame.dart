/// What the page of a collection looks like, whoever keeps it: one of the person's own,
/// or their watchlist at TMDB.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show Material, MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        InitialFocus,
        NavChrome,
        NfArtwork,
        NfContext,
        NfEmptyState,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfOwnWay,
        NfPageHeader,
        NfPageHeaderPart,
        RevealPolicy;
import 'package:sky_data/sky_data.dart' show CollectionPoster;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The page of a collection called [name]: its head, then [slivers].
///
/// On a phone held upright the [first] posters stand large behind the name; every other
/// window, and a collection without a poster, has the header that all pages have.
class CollectionFrame extends StatelessWidget {
  const CollectionFrame({
    super.key,
    required this.name,
    String? title,
    this.line,
    this.first = const [],
    this.end,
    required this.entryStop,
    this.place = 'collection',
    this.onBack,
    required this.slivers,
  }) : title = title ?? name;

  /// What a screen reader calls the page.
  final String name;

  /// What its head says, [name] as a rule, and under it [line].
  final String title;
  final String? line;

  final List<CollectionPoster> first;

  /// What stands at the head's end.
  final NfPageHeaderPart? end;

  /// The stop that has focus first.
  final String entryStop;

  /// What the page's place is remembered under.
  final String place;

  /// What Back does in place of closing the page.
  final VoidCallback? onBack;

  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final safe = MediaQuery.viewPaddingOf(context);
    final hasPicture =
        first.isNotEmpty &&
        FormFactor.of(context).navChrome == NavChrome.bottomPill;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: name,
      child: Material(
        color: tokens.colors.base,
        child: PopScope(
          canPop: onBack == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) onBack?.call();
          },
          child: InitialFocus(
            stopId: entryStop,
            child: Padding(
              padding: EdgeInsets.only(left: safe.left, right: safe.right),
              child: CustomScrollView(
                key: PageStorageKey<String>(place),
                slivers: [
                  SliverToBoxAdapter(
                    child: FocusGroup(
                      id: 'collection-header',
                      kind: FocusGroupKind.band,
                      entry: FocusEntry.first,
                      bandReveal: const RevealPolicy.pageStart(),
                      child: hasPicture
                          ? _PictureHead(
                              first: first,
                              title: title,
                              line: line,
                              end: end?.child,
                            )
                          : Padding(
                              padding: EdgeInsets.only(top: safe.top),
                              child: _head(context),
                            ),
                    ),
                  ),
                  ...slivers,
                  SliverToBoxAdapter(
                    child: SizedBox(height: safe.bottom + tokens.spacing.s24),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _head(BuildContext context) {
    final isLarge = context.nf.typography.isLarge(
      MediaQuery.textScalerOf(context),
    );
    return NfPageHeader(
      isBar: true,
      title: title,
      titleLines: isLarge ? 3 : 1,
      subtitle: line,
      onBack: () => unawaited(Navigator.of(context).maybePop()),
      backLabel: MaterialLocalizations.of(context).backButtonTooltip,
      backStopId: 'collection-back',
      end: [?end],
    );
  }
}

/// What stands in a collection without a title: how one gets there.
class CollectionWithout extends StatelessWidget {
  const CollectionWithout({super.key, required this.hint});

  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: context.nf.spacing.gutter,
      vertical: context.nf.spacing.s24,
    ),
    child: NfEmptyState(
      icon: NfIcons.library,
      title: AppLocalizations.of(context)!.collectionTitles(0),
      body: hint,
      claimFocus: false,
    ),
  );
}

/// The head of a collection on a phone held upright: its first posters behind the
/// name, darker towards it, with Back and [end] over them.
class _PictureHead extends StatelessWidget {
  const _PictureHead({
    required this.first,
    required this.title,
    required this.line,
    required this.end,
  });

  final List<CollectionPoster> first;
  final String title;
  final String? line;
  final Widget? end;

  /// How high it is under the system's bar.
  static const double _height = 252;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors, type = tokens.typography;
    final gutter = tokens.spacing.gutter;
    final top = MediaQuery.viewPaddingOf(context).top;
    final way = NfOwnWay.of(context, title);
    return Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final poster in first)
                  Expanded(
                    child: NfArtwork.expand(
                      url: poster.posterUrl,
                      kind: ArtworkKind.poster,
                      marksFailure: false,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.base.withValues(alpha: 0.45),
                  colors.base.withValues(alpha: 0.6),
                  colors.base,
                ],
                stops: const [0, 0.45, 1],
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: top + _height),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(gutter, top + 8, gutter, 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: tokens.spacing.s24,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    NfIconButton(
                      icon: NfIcons.back,
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      style: NfIconButtonStyle.floating,
                      stopId: 'collection-back',
                      onPressed: () =>
                          unawaited(Navigator.of(context).maybePop()),
                    ),
                    ?end,
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      headingLevel: 1,
                      child: Text(
                        title,
                        textDirection: way.textDirection,
                        textAlign: way.textAlign,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: type.titleL.copyWith(color: colors.text1),
                      ),
                    ),
                    if (line case final line?)
                      Text(
                        line,
                        style: type.label.copyWith(color: colors.text2),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
