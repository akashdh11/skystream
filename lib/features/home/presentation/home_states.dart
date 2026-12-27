import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAction,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfEmptyState,
        NfIcons;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, updateBrowser;
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/l10n/site_check_text.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

// The stops of the states' buttons (Ruling 3E-13). homeEntryStopOf names each
// state's primary as a TV's first focus.
const String _addRepositoryStop = 'home-add-repository';
const String _extensionsStop = 'home-go-extensions';
const String _selectStop = 'home-select-provider';
const String _exploreStop = 'home-explore-titles';
const String _chooseStop = 'home-choose-provider';
const String _retryStop = 'home-retry';
const String _downloadsStop = 'home-go-downloads';
const String _verifyStop = 'home-verify';

/// The stop of a check's Update, for a browser too old to pass it.
const String _updateStop = 'home-update-browser';

/// The key of first run's steps.
const ValueKey<String> _stepsKey = ValueKey<String>('home.steps');

/// What a state shows of Home's state: its body, none for rows, which are no
/// state; whether Continue watching has rows; and whether the synced row's
/// slot shows, its rows or its reservation (plan 3H, Ruling 3H-10): None
/// gives way to either.
typedef _Shown = ({HomeBody? body, bool watching, bool synced});

_Shown _shownOf(HomeViewState view) => (
  body: view.body is HomeRowsBody ? null : view.body,
  watching: view.continueWatching.isNotEmpty,
  synced: view.synced.isNotEmpty || view.syncedReserved,
);

/// Home's bodies but rows (plan 3E, Ruling 3E-13): each an [NfEmptyState]
/// centred in the room left under the header, Continue watching and the
/// synced row (plan 3H), inside the gutters, at the kit's width (R3-69), and
/// at least 24 dp under those rows, or 16 under the header, however low the
/// window is.
///
/// - **First run** (nothing installed, nothing chosen): "Add a provider to
///   start watching", its explainer, then the two steps as a static
///   numbered list with no stop, then Add repository (the primary,
///   `home-add-repository`) and Go to Extensions (`home-go-extensions`).
/// - **All off** (the person switched every provider off): that they are, and Go
///   to Extensions (the primary), where one is switched on.
/// - **Select** (providers installed, none chosen): "Select a provider to
///   start watching", its line, Select provider (the primary,
///   `home-select-provider`), which opens the picker, and Go to Extensions.
/// - **None** with no Continue watching row and no synced row: "Nothing on
///   Home", a line that claims no choice (3D's M16(a)), Explore titles (the
///   primary, `home-explore-titles`) and Choose provider
///   (`home-choose-provider`). With Continue watching's rows, or the synced
///   row's, the rows show alone (R3-67; plan 3H, Ruling 3H-10), and this
///   draws nothing. Beside the synced row's reserved slot it draws nothing
///   either, and waits (M16): a list that lands with rows shows them alone,
///   and one that lands empty, or a feed that signs out or fails, brings it.
/// - **No page** (nothing chosen, and nothing installed has a page for Home, as
///   with Stremio add-ons alone): the same heading, its line, Explore titles
///   (the primary) and Go to Extensions. The rows show alone, as with None.
/// - **Off** (safe start): that extensions are off for this launch, with no
///   action.
/// - **Not available:** the provider named, its line, Choose provider (the
///   primary) and Go to Extensions.
/// - **Empty:** the provider named as having nothing to show, with Choose
///   provider; or that the Wi-Fi wants a sign-in, as below.
/// - **Failed with nothing shown:** offline says so, with Retry (the primary,
///   `home-retry`) and Go to Downloads (`home-go-downloads`), which play with
///   no network (plan 5A, 5A-R20); any other failure names the provider and its
///   reason's line, with Retry (the primary) and Choose provider, or says that
///   the Wi-Fi wants a sign-in ([WifiSignInOr]). The failures take the error
///   tone.
/// - **A site's check** in the way ([_CheckState]): what goes on with it, or
///   how it ended, with Verify (`home-verify`) where a person can clear it, and
///   Retry.
///
/// Choose provider and Select provider call [onChoose], which opens the
/// picker, and Go to Downloads the app's navigator; every other button calls
/// [HomeController]. On a TV the state's primary takes first focus (R3-69),
/// through Home's own `InitialFocus`, which names it (`homeEntryStopOf`). The
/// empty states claim none of their own (`claimFocus: false`): a state that
/// lands after the skeleton would otherwise bring back the pill, which the
/// shell's entry focused while Home loaded, over Home's choice (Ruling 3E-38,
/// I1).
///
/// It watches the state through `select`, its body but rows, whether
/// Continue watching has rows, and whether the synced row's slot shows: a
/// rail that lands builds no state again.
class HomeStates extends ConsumerWidget {
  /// The states, whose Choose provider and Select provider call [onChoose].
  const HomeStates({super.key, required this.onChoose});

  /// Opens the provider picker.
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(homeControllerProvider.select(_shownOf));
    final state = switch (shown.body) {
      null || HomeLoadingBody() => null,
      HomeNothingBody() ||
      HomeNoPageBody() when shown.watching || shown.synced => null,
      final HomeBody body => _stateOf(context, ref, body),
    };
    if (state == null) return const SizedBox.shrink();
    final spacing = context.nf.spacing;
    final gutter = spacing.gutter;
    // Clear of the chrome and the view's padding at the sides (Task 3F-13c).
    final sides = ShellInsets.sidesOf(context);
    // Off the rows above it, or the shell's pill on a phone held sideways, where
    // the window is too low to leave room between them; as much below it, so that
    // it stays in the middle of a higher one.
    final air = shown.watching || shown.synced ? spacing.s24 : spacing.s16;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: sides.start + gutter,
        end: sides.end + gutter,
        top: air,
        bottom: air,
      ),
      child: Center(child: state),
    );
  }

  /// The state of [body].
  Widget _stateOf(BuildContext context, WidgetRef ref, HomeBody body) {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(homeControllerProvider.notifier);
    final choose = NfAction(
      label: l10n.chooseProvider,
      onPressed: onChoose,
      stopId: _chooseStop,
    );
    final extensions = NfAction(
      label: l10n.goToExtensions,
      onPressed: controller.openExtensions,
      stopId: _extensionsStop,
    );
    final explore = NfAction(
      label: l10n.exploreTitles,
      onPressed: controller.exploreTitles,
      stopId: _exploreStop,
    );
    final retry = NfAction(
      label: l10n.retry,
      onPressed: controller.retry,
      stopId: _retryStop,
    );
    final downloads = NfAction(
      label: l10n.goToDownloads,
      onPressed: () =>
          ref.read(appNavigatorProvider).openLibrary(LibraryTab.downloads),
      stopId: _downloadsStop,
    );
    return switch (body) {
      HomeFirstRunBody() => _FirstRun(
        onAddRepository: controller.addRepository,
        onExtensions: controller.openExtensions,
      ),
      HomeAllOffBody() => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.puzzle,
        title: l10n.providersAllOff,
        body: l10n.providersAllOffBody,
        primary: NfAction(
          label: l10n.goToExtensions,
          onPressed: controller.openSwitches,
          stopId: _extensionsStop,
        ),
      ),
      HomeSelectBody() => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.home,
        title: l10n.selectProviderToStart,
        body: l10n.homeSelectBody,
        primary: NfAction(
          label: l10n.selectProvider,
          onPressed: onChoose,
          stopId: _selectStop,
        ),
        secondary: extensions,
      ),
      HomeNothingBody() => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.home,
        title: l10n.homeNothingTitle,
        body: l10n.homeNothingBody,
        primary: explore,
        secondary: choose,
      ),
      HomeNoPageBody() => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.home,
        title: l10n.homeNothingTitle,
        body: l10n.homeNoPageBody,
        primary: explore,
        secondary: extensions,
      ),
      HomeOffBody() => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.puzzle,
        title: l10n.extensionsOffThisLaunch,
      ),
      HomeUnavailableBody(:final name) => NfEmptyState(
        claimFocus: false,
        icon: NfIcons.puzzle,
        title: l10n.homeUnavailableTitle(name),
        body: l10n.homeUnavailableBody,
        primary: choose,
        secondary: extensions,
      ),
      HomeEmptyBody(:final name) => WifiSignInOr(
        claimFocus: false,
        retry: retry,
        also: downloads,
        child: NfEmptyState(
          claimFocus: false,
          icon: NfIcons.film,
          title: l10n.homeProviderEmpty(name),
          primary: choose,
        ),
      ),
      HomeFailedBody(reason: FailureReason.offline) => NfEmptyState(
        claimFocus: false,
        error: true,
        icon: NfIcons.wifiOff,
        title: l10n.youreOffline,
        primary: retry,
        secondary: downloads,
      ),
      HomeCheckBody(:final name, :final check) => _CheckState(
        provider: name,
        check: check,
        onVerify: () => unawaited(controller.verify(check.host)),
        onRetry: controller.retry,
      ),
      HomeFailedBody(:final name, :final reason) => WifiSignInOr(
        claimFocus: false,
        retry: retry,
        also: downloads,
        child: NfEmptyState(
          claimFocus: false,
          error: true,
          icon: NfIcons.alert,
          title: l10n.homeLoadFailedTitle(name),
          body: extensionFailureText(l10n, reason),
          primary: retry,
          secondary: choose,
        ),
      ),
      // Not drawn here: the skeleton, and the rows.
      HomeLoadingBody() || HomeRowsBody() => const SizedBox.shrink(),
    };
  }
}

/// A site's check in the way of Home (plan 3I, decision 23), the kit's empty
/// state with its buttons under it.
///
/// | The check | Says | Buttons |
/// |---|---|---|
/// | tried by itself | "Checking nimbus.example automatically…", the provider | none |
/// | its page opens | "Opening nimbus.example's check…", the provider | Verify, busy, and Retry |
/// | needs a person, or still does | "nimbus.example needs a quick check", the provider | Verify and Retry |
/// | keeps asking | the site, why | Verify and Retry |
/// | needs a newer browser that can be had | the site, why | Update and Retry |
/// | ended badly | the site, why | Retry |
///
/// The buttons stay as Verify is pressed, so a remote's focus stays on it while
/// the check's page comes. Nothing in it moves, and a screen reader hears its
/// two texts as one, again whenever they change.
class _CheckState extends StatelessWidget {
  const _CheckState({
    required this.provider,
    required this.check,
    required this.onVerify,
    required this.onRetry,
  });

  /// What the provider is called.
  final String provider;

  final HomeCheck check;

  final VoidCallback onVerify;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = check.state;
    final host = siteCheckHostOf(check.host);
    final (title, body) = switch (state) {
      HostCheckState.checking => (l10n.homeCheckRunning(host), provider),
      HostCheckState.opening => (l10n.checksOpening(host), provider),
      HostCheckState.needsPerson || HostCheckState.stillNotCleared => (
        l10n.checkLineNeedsYou(host),
        provider,
      ),
      _ => (
        host,
        siteCheckText(
          l10n,
          state,
          elsewhere: check.elsewhere,
          canUpdate: check.canUpdate,
        ),
      ),
    };
    final opening = state == HostCheckState.opening;
    final retry = NfButton(
      label: l10n.retry,
      onPressed: onRetry,
      style: opening || state.wantsPerson || check.canUpdate
          ? NfButtonStyle.tonal
          : NfButtonStyle.filled,
      size: NfButtonSize.l,
      labelLines: NfEmptyState.buttonLines,
      stopId: _retryStop,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfEmptyState(
          live: true,
          claimFocus: false,
          error: !state.pending,
          icon: state.pending ? NfIcons.shieldCheck : NfIcons.alert,
          title: title,
          body: body,
        ),
        if (state != HostCheckState.checking) ...[
          SizedBox(height: context.nf.sizes.emptyGapBody),
          if (opening || state.wantsPerson)
            NfEmptyState.actionsOf(context, [
              NfButton(
                label: l10n.clearanceVerify,
                onPressed: onVerify,
                style: NfButtonStyle.filled,
                size: NfButtonSize.l,
                labelLines: NfEmptyState.buttonLines,
                busy: opening,
                // Home draws no frame at rest.
                spins: false,
                stopId: _verifyStop,
              ),
              retry,
            ])
          else if (check.canUpdate)
            NfEmptyState.actionsOf(context, [
              NfButton(
                label: l10n.checkUpdateWebView,
                onPressed: () => unawaited(updateBrowser()),
                style: NfButtonStyle.filled,
                size: NfButtonSize.l,
                labelLines: NfEmptyState.buttonLines,
                stopId: _updateStop,
              ),
              retry,
            ])
          else
            retry,
        ],
      ],
    );
  }
}

/// First run's state: the empty state's disc, heading and explainer, then the
/// two steps, then its two buttons, as the kit's empty state lays its
/// buttons out (FB-EMPTY-STATE), the primary first.
class _FirstRun extends StatelessWidget {
  const _FirstRun({required this.onAddRepository, required this.onExtensions});

  final VoidCallback onAddRepository;

  final VoidCallback onExtensions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sizes = context.nf.sizes;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfEmptyState(
          icon: NfIcons.puzzle,
          title: l10n.homeFirstRunTitle,
          body: l10n.homeFirstRunBody,
        ),
        SizedBox(height: sizes.emptyGapBody),
        _Steps(
          steps: [l10n.homeStepAddRepository, l10n.homeStepInstallProvider],
        ),
        SizedBox(height: sizes.emptyGapBody),
        NfEmptyState.actionsOf(context, [
          NfButton(
            label: l10n.addRepository,
            onPressed: onAddRepository,
            style: NfButtonStyle.filled,
            size: NfButtonSize.l,
            labelLines: NfEmptyState.buttonLines,
            stopId: _addRepositoryStop,
          ),
          NfButton(
            label: l10n.goToExtensions,
            onPressed: onExtensions,
            size: NfButtonSize.l,
            labelLines: NfEmptyState.buttonLines,
            stopId: _extensionsStop,
          ),
        ]),
      ],
    );
  }
}

/// A static numbered list of [steps], from 1, at the empty state's width:
/// each a number in a disc of the empty state's surface, then its line. No
/// step is a stop, nor takes a tap.
class _Steps extends StatelessWidget {
  const _Steps({required this.steps});

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final type = tokens.typography;
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaledLineHeight(scaler, type.body);
    final disc = math.max(line, scaledLineHeight(scaler, type.label));
    final gap = tokens.spacing.s8;
    return ConstrainedBox(
      key: _stepsKey,
      constraints: BoxConstraints(maxWidth: NfEmptyState.textWidthOf(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, step) in steps.indexed) ...[
            if (index > 0) SizedBox(height: gap),
            MergeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface3,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: disc,
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: type.label.copyWith(
                            color: colors.text1,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: tokens.spacing.s12),
                  Flexible(
                    child: Text(
                      step,
                      style: type.body.copyWith(
                        color: colors.text1,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
