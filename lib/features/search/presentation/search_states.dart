/// Search's states over the results (plan 3G, Task 3G-13; Rulings 3G-17,
/// 3G-65, 3G-87 and 3G-90; R3-62): none, failed and offline, each the kit's
/// empty state, drawn in the results in place of the sections: under the
/// chips band and the summary while a section is in scope, and under the
/// check section while a row stands.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfAction, NfEmptyState, NfIcons;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Search all providers, while the query is narrowed to one
/// provider: none's primary, and failed's second.
const String _allStop = 'search-all';

/// The stop of failed's and offline's Retry.
const String _againStop = 'search-again';

/// The stop of the button to the Wi-Fi's sign-in, with Retry beside it
/// ([WifiSignInOr]).
const String _signInStop = '$_againStop$kSignInStop';

/// The stops of the states' buttons, Search all providers, Retry and the way to
/// a sign-in: the results move focus on from one that goes under focus, as the
/// state goes or the list it is in does (Ruling 3G-120).
const Set<String> searchStateStops = {_againStop, _signInStop, _allStop};

/// Whether one of the results' states shows for [state] (Ruling 3G-65(5)):
/// none, failed or offline, while no section stands. A section that stands,
/// searching, with results or cut short with hits, is shown instead.
bool searchStateShows(SearchViewState state) => switch (state.phase) {
  SearchPhase.none ||
  SearchPhase.failed ||
  SearchPhase.offline => state.shown.isEmpty,
  _ => false,
};

/// The stops that the state that shows for [state] can have (Ruling 3G-65(6)):
/// none narrowed to one provider has `search-all`; failed `search-again`, and
/// narrowed `search-all` after it; offline `search-again`. None and failed have
/// `search-again` and the way to a sign-in while the Wi-Fi wants one. There are
/// none while no state shows ([searchStateShows]). While the state waits for a
/// site check, narrowed has `search-all` alone. No TV's
/// first focus lands on one since plan 3T, whose first focus is the field
/// (Ruling 3T-8).
///
/// Constants, so that a watch of them tells only of a change.
Set<String> searchStateStopsOf(SearchViewState state) {
  if (!searchStateShows(state)) return const {};
  final narrowed = state.choice.only != null;
  if (state.waitsForCheck) return narrowed ? const {_allStop} : const {};
  return switch (state.phase) {
    SearchPhase.offline => const {_againStop},
    _ => narrowed ? searchStateStops : const {_againStop, _signInStop},
  };
}

/// What the state reads of the view state: its [phase], or null while no
/// state shows; whether it [waits] for a site check; the [query]; whether the
/// query is narrowed to one provider ([scoped]); whether a failed or cut-short
/// section in scope can be asked again ([askable]); and the failed state's
/// [body], or null.
typedef _Shown = ({
  SearchPhase? phase,
  bool waits,
  String query,
  bool scoped,
  bool askable,
  String? body,
});

/// The state that shows over the results, if any (Rulings 3G-17 and 3G-65),
/// each an `NfEmptyState` that claims no focus of its own: on a TV the
/// D-pad reaches its buttons ([searchStateStopsOf]) from the pills or the
/// letter grid, and the screen's first focus is the field (plan 3T, Ruling
/// 3T-8).
///
/// - **none:** "No results for “q”"; narrowed to one provider, its primary
///   Search all providers (`search-all`) asks them all again, of the kind
///   chosen before.
/// - **none or failed, while the Wi-Fi wants a sign-in** ([WifiSignInOr]): that
///   it does, with the way there and the Retry of failed.
/// - **failed:** "Search didn't work", its body the line every failed or
///   cut-short section in scope gives (`extensionFailureText`), the same
///   reason or every one cut short, else none, as the chips name each; its
///   primary Retry (`search-again`) runs the failed sections again
///   (`retryFailed`) while one of them can be asked, its provider not away
///   (Ruling 3G-90). Else, with every one away, which `retryFailed` would
///   not ask (Ruling 3G-42), or with no section in scope, as after a view
///   that failed before it gave any (Ruling 3G-56), it submits the query
///   again through the screen's [onSubmit], so the field's kept query, the
///   focus memory and the history act as at any submit. Narrowed to one
///   provider, its second button is Search all providers (plan 3I, Task 3I-7c).
/// - **none or failed, while a site needs the person**
///   (`SearchViewState.waitsForCheck`): "Waiting for a site check", no error.
///   The box above has the sites and Verify, and a Retry could not help before
///   the check; a section that failed for another reason has its own in its
///   chip. Narrowed to one provider, its primary is Search all providers.
/// - **offline:** Home's (`home_states.dart`): "You're offline", with the
///   same Retry (`search-again`), and no way to the other providers, which
///   would answer no better.
///
/// It draws nothing while no state shows ([searchStateShows]). It watches
/// what it reads alone (`select`), so an answer that changes nothing of it
/// builds nothing here.
class SearchStateView extends ConsumerWidget {
  const SearchStateView({super.key, required this.onSubmit});

  /// Submits a query as the screen's field does.
  final void Function(String query) onSubmit;

  /// What the state reads of [state], its body in [l10n]'s words.
  static _Shown _shownOf(SearchViewState state, AppLocalizations l10n) {
    final phase = searchStateShows(state) ? state.phase : null;
    return (
      phase: phase,
      waits: state.waitsForCheck,
      query: state.query,
      scoped: state.choice.only != null,
      askable: _askable(state),
      body: phase == SearchPhase.failed ? _bodyOf(state, l10n) : null,
    );
  }

  /// Whether Retry can run a section of [state] again (Ruling 3G-90): a
  /// failed or cut-short section in scope whose provider is not away
  /// (Ruling 3G-62).
  static bool _askable(SearchViewState state) => state.sections.any(
    (section) =>
        (section.status == SearchSectionStatus.failed ||
            section.status == SearchSectionStatus.cutShort) &&
        !state.away.contains(section.provider.id),
  );

  /// The failed state's body (Ruling 3G-65(2)): the line each failed or
  /// cut-short section in scope gives, when they all give one; else null.
  static String? _bodyOf(SearchViewState state, AppLocalizations l10n) {
    String? body;
    for (final section in state.sections) {
      final cutShort = section.status == SearchSectionStatus.cutShort;
      if (!cutShort && section.status != SearchSectionStatus.failed) continue;
      final line = extensionFailureText(
        l10n,
        section.failure,
        cutShort: cutShort,
      );
      if (body != null && body != line) return null;
      body = line;
    }
    return body;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final shown = ref.watch(
      searchScreenControllerProvider.select((state) => _shownOf(state, l10n)),
    );
    final controller = ref.read(searchScreenControllerProvider.notifier);
    final retry = NfAction(
      label: l10n.retry,
      onPressed: shown.askable
          ? controller.retryFailed
          : () => onSubmit(shown.query),
      stopId: _againStop,
    );
    final all = shown.scoped
        ? NfAction(
            label: l10n.searchAllProviders,
            onPressed: () => controller.chooseProvider(null),
            stopId: _allStop,
          )
        : null;
    return switch (shown.phase) {
      SearchPhase.none || SearchPhase.failed when shown.waits => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.shieldCheck,
        title: l10n.searchOneSiteCheck,
        primary: all,
      ),
      SearchPhase.none => WifiSignInOr(
        claimFocus: false,
        retry: retry,
        child: NfEmptyState(
          claimFocus: false,
          icon: NfIcons.search,
          title: l10n.searchNoResultsFor(shown.query),
          primary: all,
        ),
      ),
      SearchPhase.failed => WifiSignInOr(
        claimFocus: false,
        retry: retry,
        child: NfEmptyState(
          claimFocus: false,
          error: true,
          icon: NfIcons.alert,
          title: l10n.searchFailedTitle,
          body: shown.body,
          primary: retry,
          secondary: all,
        ),
      ),
      SearchPhase.offline => NfEmptyState(
        claimFocus: false,
        error: true,
        icon: NfIcons.wifiOff,
        title: l10n.youreOffline,
        primary: retry,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
