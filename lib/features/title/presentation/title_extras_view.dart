import 'dart:async' show unawaited;

import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget;
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, FocusGroup, FocusGroupKind;
import 'package:sky_core/sky_core.dart' show Trailer;
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/extensions/title_facts.dart' show TitleTrailer;
import 'package:skystream/common/extensions/title_kind.dart' show titleKindOf;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/widgets/lazy_fixed_extent_list.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_trailers.dart';
import 'package:skystream/features/title/domain/title_extras.dart';
import 'package:skystream/features/title/presentation/first_picture.dart';
import 'package:skystream/features/title/presentation/held_extent_sliver.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/features/title/presentation/title_detail_words.dart';
import 'package:skystream/features/title/presentation/title_details_list.dart';
import 'package:skystream/features/title/presentation/title_more.dart';
import 'package:skystream/features/title/presentation/title_parts.dart';
import 'package:skystream/features/title/presentation/title_production.dart';
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/features/title/presentation/title_trailers.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What stands under a title's episodes, or right under its text for a film, a
/// sliver: who is in it, its trailers, who produced it, what else is known of it,
/// and what is like it (plan 4C, Task 4C-4, 4C-R9; plan 4D, Task 4D-6, 4D-R1). A
/// section with nothing to show isn't there, nor the gap over it.
///
/// A section is built as it comes near the view, so a page that opens asks for no
/// picture of these. It has its place from the first frame.
class TitleExtrasView extends ConsumerStatefulWidget {
  const TitleExtrasView({
    super.key,
    required this.page,
    required this.title,
    required this.sizes,
    required this.inset,
    required this.isBroad,
    this.hasAside = false,
  });

  final TitlePageKey page;
  final LoadedTitle title;
  final TitleRowSizes sizes;

  /// What the window keeps free at its sides, before the page's gutter.
  final EdgeInsetsDirectional inset;

  /// Whether the page is a TV's, or as wide as a desktop's: what else is known of
  /// the title then stands in one panel.
  final bool isBroad;

  /// Whether a part of it stands beside the title's text (`TitleAside`), and so
  /// not here.
  final bool hasAside;

  /// Whether [title], opened as [page], has anything to show here by itself. One with
  /// facts nearly always has: its details, and trailers may still come.
  static bool hasAny(LoadedTitle title, TitlePageKey page) =>
      title.facts != null ||
      castOf(title.item.cast, roleOf: (_) => null).isNotEmpty ||
      trailersOf(title.item.trailers).isNotEmpty ||
      similarTitlesOf(title, page.target).isNotEmpty;

  @override
  ConsumerState<TitleExtrasView> createState() => _TitleExtrasViewState();
}

class _TitleExtrasViewState extends ConsumerState<TitleExtrasView>
    with TitlePartsReader<TitleExtrasView> {
  List<ShownTrailer> _trailers = const [];

  /// What those were made of.
  (List<Trailer>?, List<TitleTrailer>?)? _madeOf;

  /// The sections in the order they stand in on this page. It is the usual one until
  /// one comes late ([_place]).
  final List<_Section> _order = [..._Section.values];

  /// Those that are there, as they were built last; null before the first time.
  Set<_Section>? _there;

  late final Map<_Section, GlobalKey> _keys = {
    for (final section in _Section.values)
      section: GlobalKey(debugLabel: 'title-extras.${section.name}'),
  };

  /// Whether [section] was in the window at the last layout.
  bool _isInView(_Section section) =>
      switch (_keys[section]!.currentContext?.findRenderObject()) {
        RenderSliver(:final geometry?) => geometry.paintExtent > 0,
        _ => false,
      };

  /// Finds a place for each of [now] that wasn't there before. It is its usual one,
  /// unless something that stands under that is in the window: it would push that
  /// down before one's eyes, or from under a finger. Then it goes behind the last
  /// section in the window, and stays there (plan 4G, 4G-R5). Several at once keep
  /// their order.
  void _place(Set<_Section> now) {
    final before = _there;
    _there = now;
    if (before == null) return;
    for (final section in _Section.values.reversed) {
      if (!now.contains(section) || before.contains(section)) continue;
      final last = _order.lastIndexWhere(
        (other) => before.contains(other) && _isInView(other),
      );
      final own = _order.indexOf(section);
      if (last > own) {
        _order
          ..removeAt(own)
          ..insert(last, section);
      }
    }
  }

  /// The trailers of the title, which [sent] some, or the videos TMDB has.
  void _makeTrailers(List<Trailer>? sent) {
    final TitleExtrasView(:title, :page) = widget;
    final own = trailersOf(sent);
    final videos =
        title.facts == null &&
            (title.origin is! ProviderOrigin || own.isNotEmpty)
        ? null
        : ref.watch(titleTrailersProvider(page.target, page.routeKey));
    final of = (sent, videos);
    if (_madeOf == of) return;
    _madeOf = of;
    _trailers = videos == null ? own : videosOf(videos);
  }

  void _openTrailer(ShownTrailer trailer) =>
      unawaited(openTrailer(context, trailer.address));

  /// Opens [seed]'s page over this one. What waits to play here goes: it would
  /// come up over that title.
  void _open(TitleSeed seed) {
    final page = widget.page;
    ref.read(page.press.notifier).drop();
    ref.read(titleSeedsProvider).put(seed);
    unawaited(ref.read(appNavigatorProvider).openTitle(seed.item.target));
  }

  /// [content], [section]'s, built once it is near the view. Its [height] is known
  /// before. It is a band under the episodes, for the keys.
  Widget _lazily(_Section section, double height, Widget content) => FocusGroup(
    id: 'title-extras.${section.name}',
    kind: FocusGroupKind.band,
    // After the seasons, the tools and the episodes.
    order: 3 + _order.indexOf(section),
    child: LazyFixedExtentList(
      itemExtent: height,
      delegate: SliverChildBuilderDelegate(
        (_, _) => content,
        childCount: 1,
        addAutomaticKeepAlives: false,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final TitleParts(
      :trailers,
      :people,
      :companies,
      :tagline,
      :details,
      :similar,
      :aside,
    ) = partsOf(
      context,
      widget.title,
      widget.page,
      hasCredits: widget.sizes == TitleRowSizes.tv,
    );
    _makeTrailers(trailers);
    // What stands beside the text isn't shown again.
    final beside = widget.hasAside ? aside : null;
    final TitleExtrasView(:sizes, :inset, title: LoadedTitle(:item)) = widget;
    final backdrop = givenAddress(item.bannerUrl);
    final isAside =
        beside == AsidePart.cast ||
        beside == AsidePart.names ||
        beside == AsidePart.due;
    final hasDetails =
        (details.isNotEmpty || tagline != null) &&
        beside != AsidePart.details &&
        beside != AsidePart.due;
    _place({
      if (people.isNotEmpty && !isAside) _Section.people,
      if (_trailers.isNotEmpty) _Section.trailers,
      if (companies.isNotEmpty) _Section.companies,
      if (hasDetails) _Section.details,
      if (similar.isNotEmpty) _Section.similar,
    });
    Widget contentOf(_Section section) => switch (section) {
      _Section.people =>
        TitleCast.hasPictures(people)
            ? _lazily(
                section,
                TitleCast.heightOf(context, people, sizes),
                TitleCast(people: people, sizes: sizes, inset: inset),
              )
            : SliverToBoxAdapter(
                child: TitleCastLine(people: people, inset: inset),
              ),
      _Section.trailers => _lazily(
        section,
        TitleTrailerRow.heightOf(context, _trailers, sizes),
        TitleTrailerRow(
          trailers: _trailers,
          backdrop: backdrop == null
              ? null
              : (
                  url: backdrop,
                  kind: ArtworkKind.backdrop,
                  headers: item.headers,
                ),
          sizes: sizes,
          inset: inset,
          onOpen: _openTrailer,
        ),
      ),
      _Section.companies => _lazily(
        section,
        TitleProduction.heightOf(context),
        TitleProduction(companies: companies, sizes: sizes, inset: inset),
      ),
      _Section.details => SliverToBoxAdapter(
        child: TitleDetailsList(
          heading: detailsHeadingOf(titleKindOf(widget.title), l10n),
          tagline: tagline,
          details: details,
          isGrid: widget.isBroad,
          inset: inset,
        ),
      ),
      _Section.similar => _lazily(
        section,
        TitleMore.heightOf(context),
        TitleMore(items: similar, inset: inset, onOpen: _open),
      ),
    };
    // Each has its place, also while there is nothing in it: a section can come
    // late, and one that grows must not take what is read under it away.
    return SliverMainAxisGroup(
      slivers: [
        for (final section in _order)
          HeldSliver(
            key: _keys[section],
            sliver: !_there!.contains(section)
                ? const SliverToBoxAdapter()
                : SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: SizedBox(height: sizes.between),
                      ),
                      contentOf(section),
                    ],
                  ),
          ),
      ],
    );
  }
}

/// The sections, in their usual order.
enum _Section { people, trailers, companies, details, similar }
