/// The provider-section grid's source (plan 3E, Ruling 3E-16): a section of
/// a provider's home in a grid of its own, a View all, over Home's sources.
library;

import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        ExtensionCancelled,
        ExtensionFailed,
        ExtensionNeedsPerson,
        kCloudStreamMaxItems,
        kHomeFeedMaxItems;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/kept_place.dart' show titleIdOf;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/home/home_providers.dart' show HomeProvider;
import 'package:skystream/common/home/home_sources.dart' show HomeSources;
import 'package:skystream/common/home/section_paging.dart';

/// How many titles of a section's first page each page of its grid gives (Ruling
/// 3E-16): local pages of what the provider answered at once.
const int kProviderSectionPageSize = 40;

/// How far apart the first titles of two pages of a section are in a grid's count
/// ([GridBatch.sent]): more than a page can hold, so that the count alone tells
/// the page and the title in it.
const int _pageSpan = kCloudStreamMaxItems * 2;

/// The source of a provider section's grid (Ruling 3E-16): [provider]'s
/// section [section], titled [name], over [HomeSources.section].
///
/// - **Page 0** is the [seed] Home handed over when it has one, the titles its
///   rail held. More may come when it holds [kHomeFeedMaxItems], the feed's cut,
///   or when the section goes on ([paging]). With none, as for a restored grid
///   or one whose page came back from the kept lists, it is the section's first
///   page, read once, its first [kProviderSectionPageSize] titles.
/// - **A later page** first gives what is left of the section's first page, as
///   many again each time. That page is read once, when it is first needed, and
///   kept for the source's life. A SkyStream section ends there.
/// - **Then CloudStream's own pages,** each as its extension gives it, one call
///   for one page of the grid, while it says that another follows. Most
///   extensions say nothing about that, which counts as a yes, and many give
///   their first page again for every other. So a page with nothing new is the
///   last, and so is a second page that the extension fails at by an error of its
///   own: it has none. Any other failure is the page's, with Retry.
/// - **What the list has already** is left out: sites move titles from one page
///   to the next.
/// - **Where a page starts** is counted in [GridRequest.sent], by [_pageSpan], so
///   a list that comes back goes on where it was. A read that fails keeps
///   nothing, so the next page asks again.
/// - **The read** is `HomeSources.section` under the request's own scope,
///   which nothing here cancels, at [CallPriority.background] for a request
///   with [GridRequest.background] set, so a stale refresh yields to a
///   person's taps, and at [CallPriority.onScreen] for one a person asked
///   for (M9).
/// - **A section gone:** one [provider] no longer lists is [GridUnavailable]
///   at page 0, the grid unavailable; at a later page, as a seeded grid's
///   first read or a grid's back from the kept lists, it is the end of the
///   list, an empty batch with no more, so the grid ends at what it shows,
///   with no failure, no Retry that could never work and nothing logged
///   (Ruling 3E-48).
/// - **Its failures** pass as the runtime typed them, but one that a person can
///   clear, by the check of the provider's site, is a [GridFetchFailed] with
///   that check's host. Few runtimes type that one, so any failure counts, and
///   a read that came back with nothing, if the check was met meanwhile, as on
///   Home itself.
/// - **Its cards** take the [shape] of the section's row on Home (plan 3I,
///   decision 24): in a wide one every title it gives is a landscape one
///   ([BrowseItem.landscape]), which the page draws as a wide card.
///
/// A CloudStream View all walks every request before its section, up to 30 s
/// each on a TV stick's one slot (Ruling 3D-42(g)), where Home already holds
/// the section's first 40 at the tap: the seed spares that wait. Page 0 then
/// shows the feed's copy of the section, which the provider may have changed
/// since, and page 1 reads afresh.
///
/// It is equal by [provider], [section], [name] and [seed], so a grid's source
/// built again over the same entry is the same one to its page; the section it
/// read is no part of that, nor its [paging], nor its shape, which only tells how
/// the page draws what it gives. Its [toString] names them, and counts the seed,
/// any address cut to its host.
final class ProviderSectionGridSource implements GridSource {
  /// [provider]'s section [section], titled [name], over [sources]: page 0
  /// from [seed] when given, its cards in [shape], or posters.
  ProviderSectionGridSource({
    required this.provider,
    required this.section,
    this.name,
    List<BrowseItem>? seed,
    this.paging,
    this.shape,
    required HomeSources sources,
    required HostChecks checks,
  }) : seed = seed == null ? null : List.unmodifiable(seed),
       _sources = sources,
       _checks = checks;

  /// The ready entry of the Home-providers view whose home holds the section.
  final HomeProvider provider;

  /// The section's key, as the grid's target names it: any leading U+FEFF
  /// taken off, which [HomeSources.section] matches either way.
  final String section;

  /// The grid's own title, the target's name, or null for [section].
  final String? name;

  /// The titles Home's rail held, page 0's, or null for none.
  final List<BrowseItem>? seed;

  /// Where the section goes on after the page that the [seed] is from, as Home
  /// heard it, or null when nobody has said.
  final SectionPaging? paging;

  /// The shape of the cards, once it is known (`providerSectionShapeProvider`),
  /// or null for posters.
  final Future<RowShape>? shape;

  final HomeSources _sources;
  final HostChecks _checks;

  /// The section's first page, once a read has given it, kept for the source's
  /// life; null before then.
  HomeSectionPage? _first;

  /// The request of the provider's home that gives the section, once anything
  /// has said it.
  late int? _place = paging?.request;

  /// The target's name, else its section.
  @override
  String? get title => name ?? section;

  /// The provider's name.
  @override
  String? get subtitle => provider.name;

  /// No filter: a section is one list.
  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  /// One caption line, as Home's rails show the titles (R3-25).
  @override
  int get captionLines => 1;

  @override
  Future<GridBatch> fetch(GridRequest request) async {
    final seed = this.seed;
    if (request.page == 0 && seed != null) return _seeded(seed);
    final from = request.page == 0 ? 0 : request.sent;
    var at = from;
    while (true) {
      final page = at ~/ _pageSpan + 1;
      final HomeSectionPage? read;
      try {
        read = page == 1 && _first != null
            ? _first
            : await _read(request, page);
      } on ExtensionFailed {
        // Its own error at the first page that Home never showed: it has none.
        if (page != 2) rethrow;
        return const GridBatch(items: [], more: false);
      }
      if (read == null) {
        // The provider no longer lists the section. Page 0 says the grid can't
        // be shown; a later page ends the list at what the grid shows, as
        // nothing more is there and nothing failed (Ruling 3E-48).
        if (request.page == 0) throw const GridUnavailable();
        return const GridBatch(items: [], more: false);
      }
      final whole = read.items;
      final start = math.min(at % _pageSpan, whole.length);
      final end = page == 1
          ? math.min(start + kProviderSectionPageSize, whole.length)
          : whole.length;
      final isRead = end == whole.length;
      at = isRead ? page * _pageSpan : end;
      final ids = <String>{};
      final items = [
        for (final item in whole.getRange(start, end))
          if (!request.holds(item.target) && ids.add(titleIdOf(item.target)))
            item,
      ];
      final more = !isRead || (read.paging?.hasNext ?? false);
      if (items.isEmpty && more && page == 1) continue;
      return GridBatch(
        items: await _shaped(List.unmodifiable(items)),
        more: more && items.isNotEmpty,
        sent: at - from,
      );
    }
  }

  /// Page 0 from the titles that Home's rail held.
  Future<GridBatch> _seeded(List<BrowseItem> seed) async {
    // Home cuts a section there, so its first page may hold more.
    final isCut = seed.length >= kHomeFeedMaxItems;
    // A stored rail doesn't say, and only the extension can.
    final goesOn =
        paging?.hasNext ??
        provider.plugin.system == ExtensionSystem.cloudstream;
    return GridBatch(
      items: await _shaped(seed),
      more: isCut || goesOn,
      // Its first page is done only when Home heard it whole.
      sent: isCut || paging == null ? seed.length : _pageSpan,
    );
  }

  /// [items] as a grid of [shape] shows them.
  Future<List<BrowseItem>> _shaped(List<BrowseItem> items) async =>
      await shape == RowShape.wide
      ? List.unmodifiable([for (final item in items) item.inLandscape()])
      : items;

  /// The section's [page], from 1, read under [request]'s scope at its priority.
  /// The first is kept: the one that a read gave first, should two pages' reads
  /// overlap. Null when [provider] no longer lists the section.
  Future<HomeSectionPage?> _read(GridRequest request, int page) async {
    final began = clock.now();
    final HomeSectionPage? read;
    try {
      read = await _sources.section(
        provider,
        section,
        page: page,
        request: _place,
        scope: request.scope,
        priority: request.background
            ? CallPriority.background
            : CallPriority.onScreen,
      );
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionNeedsPerson {
      _failForCheck();
      rethrow;
    } on Object {
      _failForCheck(began: began);
      rethrow;
    }
    if (read == null || read.items.isEmpty) _failForCheck(began: began);
    if (read == null) return null;
    _place ??= read.paging?.request;
    return page == 1 ? _first ??= read : read;
  }

  /// Fails the page for a check of the provider's site that a person can pass,
  /// met since [began], or at any time for none; does nothing without one.
  void _failForCheck({DateTime? began}) {
    final host = _checks.hostToVerify(
      provider.plugin,
      provider.provider,
      began: began,
    );
    if (host != null) {
      throw GridFetchFailed(FailureReason.needsCheck, host: host);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ProviderSectionGridSource &&
      other.provider == provider &&
      other.section == section &&
      other.name == name &&
      listEquals(other.seed, seed);

  @override
  int get hashCode {
    final seed = this.seed;
    return Object.hash(
      provider,
      section,
      name,
      seed == null ? null : Object.hashAll(seed),
    );
  }

  @override
  String toString() {
    final seed = this.seed;
    return redactAddresses(
      'ProviderSectionGridSource(${provider.id}, $section'
      '${name == null ? '' : ', name: $name'}'
      '${seed == null ? '' : ', seed: ${seed.length}'})',
    );
  }
}
