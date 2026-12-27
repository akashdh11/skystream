import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, ProviderTitle, StremioTitle, TitleTarget;
import 'package:skystream/common/extensions/failure_reason.dart'
    show ExtensionProblemKind;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableState;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/title_service.dart' show AskedAddon;
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_checks.g.dart';

/// The site checks one page's load has met: a row a site, and whether the rows
/// show.
typedef TitleChecksState = ({List<SearchCheck> rows, bool isOpen});

/// Whether the site of [row] keeps the app out, and no check shown to a person
/// would change that: it refuses, can't be reached, sends the app elsewhere, or
/// wants a newer browser, for which its row has an Update.
bool isShut(SearchCheck row) =>
    !row.wantsPerson && !row.pending && row.state != HostCheckState.cleared;

/// The first of [rows] that [load] ended at, or null when it ended in something
/// else: a load that took too long did so for its site's check, while that is
/// under way or wants a person.
SearchCheck? checkEndedAt(TitleViewState load, List<SearchCheck> rows) =>
    load is TitleFailed &&
        !load.isOffline &&
        load.problem.kind == ExtensionProblemKind.tooSlow
    ? rows.where((row) => row.wantsPerson || row.pending).firstOrNull
    : null;

/// The key of a provider title's one section in [SearchCheck.sectionIds].
const titleChecksSection = 'title';

/// The key of [addon]'s section there, which tells nothing of its address.
String _sectionOf(AskedAddon addon) =>
    '${ExtensionSystem.stremio.name}:${stremioAddonRef(addon.id)}';

/// The bot checks that stand between a title page and its title (plan 4B, Task
/// 4B-6): the app's one way to follow such checks, [SearchChecks], over the
/// title's own provider, or the add-ons that a Stremio title's details are asked
/// from. A TMDB or an AniList title has none here.
///
/// Another add-on may still bring a Stremio title while one is at a check, and
/// nothing on the page moves for a check that it turns out not to need. So
/// while the title loads, only the add-on that is asked last has a row.
///
/// The rows open by themselves once the load has ended at a check, or at a site
/// that refuses the app whatever anybody does ([isShut]). When the
/// site clears, by whoever's hand, a page that waits for it loads by itself
/// ([TitleLoad.retry]), once a clear; a load that still runs goes on. While the
/// page is covered nothing is followed, and what cleared meanwhile is heard as
/// it shows again.
@riverpod
class TitleChecks extends _$TitleChecks {
  SearchChecks? _checks;

  /// Whether the rows have opened by themselves for the load that failed last. A
  /// person who closes them is not asked again before the next one.
  bool _hasOpened = false;

  /// Whether another page covers this one.
  bool _isCovered = false;

  TitleLoad get _load => ref.read(titleLoadProvider(target, routeKey).notifier);

  @override
  TitleChecksState build(TitleTarget target, Object routeKey) {
    if (target is! ProviderTitle && target is! StremioTitle) {
      return (rows: const [], isOpen: false);
    }
    var isBuilding = true;
    void tell() {
      if (isBuilding || !ref.mounted) return;
      _openAtCheck();
      state = _shown;
    }

    _hasOpened = _isCovered = false;
    final checks = _checks = SearchChecks(
      checks: ref.watch(hostChecksProvider),
      since: _load.whenAsked() ?? clock.now(),
      sections: _sections,
      askAgain: (_) {
        _load.retry();
        return true;
      },
      onChange: tell,
    );
    ref
      ..onDispose(checks.end)
      ..onCancel(() {
        _isCovered = true;
        checks.leave();
      })
      ..onResume(() {
        _isCovered = false;
        // Not in a life-cycle's turn, in which no state may change.
        scheduleMicrotask(() {
          if (ref.mounted) checks.follow();
        });
      })
      ..listen(titleLoadProvider(target, routeKey), (_, _) => _loadChanged());
    checks.follow();
    _loadChanged();
    isBuilding = false;
    return _shown;
  }

  TitleChecksState get _shown {
    final checks = _checks;
    return (rows: checks?.rows ?? const [], isOpen: checks?.open ?? false);
  }

  void _loadChanged() {
    _checks?.sectionsChanged();
    _openAtCheck();
  }

  /// Opens the rows once the load has ended at one. That a site refuses the app
  /// can be known a moment after the load has failed.
  void _openAtCheck() {
    final checks = _checks;
    if (checks == null) return;
    final load = ref.read(titleLoadProvider(target, routeKey)).ofLoad;
    if (load is! TitleFailed) {
      _hasOpened = false;
    } else if (!_hasOpened &&
        (load.problem.kind == ExtensionProblemKind.siteCheck ||
            checkEndedAt(load, checks.rows) != null ||
            !load.isOffline && checks.rows.any(isShut))) {
      _hasOpened = checks.open = true;
    }
  }

  /// The title's provider, or the add-ons it may come from, as a search's
  /// sections.
  Iterable<SearchSection> _sections() {
    final load = ref.read(titleLoadProvider(target, routeKey)).ofLoad;
    final status = switch (load) {
      TitleLoading() || TitleWaiting() => SearchSectionStatus.searching,
      TitleLoaded() => SearchSectionStatus.results,
      _ => SearchSectionStatus.failed,
    };
    if (target case ProviderTitle(:final plugin, :final provider)) {
      return [
        SearchSection(
          provider: SearchableProvider(
            id: titleChecksSection,
            system: plugin.system,
            plugin: plugin,
            provider: provider,
            name: '',
            state: SearchableState.ready,
          ),
          status: status,
        ),
      ];
    }
    final addons = _load.askedAddons();
    return [
      for (final addon
          in load is TitleLoading ? addons.reversed.take(1) : addons)
        SearchSection(
          provider: SearchableProvider(
            id: _sectionOf(addon),
            system: ExtensionSystem.stremio,
            plugin: addon.id,
            name: addon.name,
            state: SearchableState.ready,
          ),
          status: status,
        ),
    ];
  }

  /// The names of a Stremio title's add-ons, by the ids that
  /// [SearchCheck.sectionIds] has for them.
  Map<String, String> addonNames() => {
    for (final addon in _load.askedAddons()) _sectionOf(addon): addon.name,
  };

  /// Shows the rows, or hides them.
  void open(bool isOpen) => _checks?.open = isOpen;

  /// Shows [host]'s check to the person, unless they have left the page before
  /// it comes.
  Future<void> verify(String host) async {
    if (_checks case final checks?
        when checks.rows.any((row) => row.host == host)) {
      await checks.verify(host);
      return;
    }
    // One that no row stands for: the page alone hears that it cleared.
    final isCleared = await ref
        .read(hostChecksProvider)
        .verify(host, stillWanted: () => ref.mounted && !_isCovered);
    if (isCleared && ref.mounted) _load.retry();
  }

  /// Shows each check that needs the person, one after the other, while the
  /// page [stands].
  void verifyAll({required Future<bool> Function() stands}) =>
      unawaited(_checks?.verifyAll(stands: stands));

  /// Takes back that [host]'s check is not to open by itself.
  void unsilence(String host) => _checks?.unsilence(host);
}
