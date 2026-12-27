/// The grid of one add-on's catalog (plan 3S, Task 3S-9): all of what a
/// catalog's row in Explore begins, as its View all or a link opens it.
library;

import 'dart:async' show Completer;
import 'dart:ui' show Locale;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show StremioCatalogGrid, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        ExtensionNeedsPerson,
        StremioAddon,
        StremioCatalog,
        StremioCatalogPage,
        StremioRuntime;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/kept_place.dart' show titleIdOf;
import 'package:skystream/common/extensions/browsable_catalogs.dart'
    show browsableCatalogOf, stremioAddonIconOf, stremioCatalogTitleOf;
import 'package:skystream/common/extensions/failure_reason.dart'
    show failureReasonOf;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/stremio_addon_place.dart';
import 'package:skystream/common/extensions/stremio_browse_items.dart'
    show stremioBrowseItemOf;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;

/// The source of [target]'s grid, `gridSourceProvider`'s case for a
/// [StremioCatalogGrid], by where its add-on stands
/// ([stremioAddonPlaceProvider]):
/// - **registering:** a wait, whose page loads until the add-on is there;
/// - **on, with the catalog:** a [StremioCatalogGridSource];
/// - **on, without it,** as when a new version of the add-on dropped it:
///   [UnavailableGridSource];
/// - **off, or no longer installed:** [AddonGoneGridSource].
///
/// It is built again as that changes, and a source equal to the last restarts
/// no grid (Ruling 3B-33): only the catalog's own change does, not another
/// catalog's, nor the add-on's new name or icon.
GridSource stremioCatalogGridSourceOf(Ref ref, StremioCatalogGrid target) {
  switch (ref.watch(stremioAddonPlaceProvider(target.addonRef))) {
    case StremioAddonRegistering():
      return const _WaitingCatalogSource();
    case StremioAddonGone():
      return const AddonGoneGridSource();
    case StremioAddonListed(:final addon):
      final catalog = browsableCatalogOf(addon, target.type, target.id);
      if (catalog == null) return const UnavailableGridSource();
      // The container, not this build's ref: a grid goes on with its source
      // when an equal one is built after it, and that build's ref is gone.
      final container = ref.container;
      return StremioCatalogGridSource(
        target: target,
        addon: addon,
        catalog: catalog,
        checks: ref.read(hostChecksProvider),
        runtime: () => container.read(stremioRuntimeProvider),
        locale: () => container.read(appLocaleProvider),
      );
  }
}

/// A catalog's grid.
///
/// - **The header:** the title its row has, in the app's language as it is
///   read, without the add-on's name, which is the subtitle, with the
///   add-on's icon beside it (decision 23, SRCH-23). The genres the catalog
///   lists are the filters, and the target's genre is in force as it opens
///   while it is one of them. Two caption lines: the years under the title.
/// - **A page** is asked by how many entries the add-on has sent so far
///   (decision 25), and only of a catalog that takes `skip`: any other has
///   one page. It leaves out a title the page or the list has already, and
///   counts every entry the add-on sent. The list goes on until a page
///   brings nothing new, an empty one included.
/// - **Page 0** is asked as the catalog's row asks it, so the grid opens from
///   the runtime's kept answer.
/// - **A background page** yields to a person's (rule 11).
/// - **A failure** goes on as it is, an `ExtensionFailure`, but one that a
///   person can clear, by the check of the add-on's site, is a
///   [GridFetchFailed] with that check's host. An add-on that went a moment
///   ago, before the source was built again, is asked nothing:
///   [GridUnavailable].
///
/// It is equal by its target and its catalog. It never prints the add-on,
/// whose address, name and icon can hold the person's key.
final class StremioCatalogGridSource implements AddonGridSource {
  StremioCatalogGridSource({
    required this.target,
    required this._addon,
    required this._catalog,
    required this._checks,
    required this._runtime,
    required this._locale,
  });

  /// The grid's target.
  final StremioCatalogGrid target;

  /// The add-on as it was when the source was built, for the header. A page
  /// asks the one that is registered then.
  final StremioAddon _addon;

  final StremioCatalog _catalog;
  final HostChecks _checks;
  final StremioRuntime Function() _runtime;
  final Locale Function() _locale;

  @override
  String get title => stremioCatalogTitleOf(_catalog, textsIn(_locale()));

  @override
  String get subtitle => _addon.name.trim();

  @override
  String? get addonIcon => stremioAddonIconOf(_addon);

  @override
  late final List<GridFilter> filters = List.unmodifiable([
    for (final genre in _catalog.genres.toSet())
      GridFilter(id: genre, label: genre),
  ]);

  @override
  String? get initialFilter {
    final genre = target.genre;
    return filters.any((filter) => filter.id == genre) ? genre : null;
  }

  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) async {
    if (request.page > 0 && !_catalog.supportsSkip) {
      return const GridBatch(items: [], more: false);
    }
    final runtime = _runtime();
    final addon = stremioAddonByRef(runtime.enabledAddons, target.addonRef);
    if (addon == null) throw const GridUnavailable();
    final StremioCatalogPage page;
    try {
      page = await runtime.catalogPage(
        addon,
        _catalog,
        extra: {
          'genre': ?request.filter,
          if (request.sent > 0) 'skip': '${request.sent}',
        },
        scope: request.scope,
        priority: request.background
            ? CallPriority.background
            : CallPriority.onScreen,
      );
    } on ExtensionNeedsPerson catch (failure) {
      final host = _checks.hostToVerify(failure.extension, null);
      if (host == null) rethrow;
      throw GridFetchFailed(failureReasonOf(failure), host: host);
    }
    final ids = <String>{};
    final items = <BrowseItem>[];
    for (final preview in page.items) {
      final item = stremioBrowseItemOf(preview, addonRef: target.addonRef);
      if (request.holds(item.target)) continue;
      if (ids.add(titleIdOf(item.target))) items.add(item);
    }
    return GridBatch(
      items: List.unmodifiable(items),
      more: _catalog.supportsSkip && items.isNotEmpty,
      sent: page.sent,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StremioCatalogGridSource &&
      other.target == target &&
      sameStremioCatalog(other._catalog, _catalog);

  @override
  int get hashCode =>
      Object.hash(StremioCatalogGridSource, target, _catalog.name);

  @override
  String toString() => redactAddresses('StremioCatalogGridSource($target)');
}

/// A catalog's grid while its add-on registers: nothing is known but the
/// target, whose name is the title. Its page loads, asking nothing, until the
/// grid's source is built again.
final class _WaitingCatalogSource implements GridSource {
  const _WaitingCatalogSource();

  @override
  String? get title => null;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) => Completer<GridBatch>().future;
}
