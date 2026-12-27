import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget;
import 'package:go_router/go_router.dart' show NoTransitionPage;
import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:sky_data/sky_data.dart' show ImportStep;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/migration_screen.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/bootstrap/still_view.dart';
import 'package:skystream/app/router/app_router.dart'
    show ColdLink, appRouterProvider, coldLinkProvider;
import 'package:skystream/app/storage/app_reset.dart'
    show ResetOutcome, appResetProvider;
import 'package:skystream/app/storage/factory_reset.dart'
    show factoryResetProvider;
import 'package:skystream/app/storage/factory_reset_dialog.dart'
    show askFactoryReset;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show whoIsWatchingPageProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Shows the app, or the screen that start-up calls for, and the one toast of a
/// safe start.
///
/// It stands just above the router, in the app's builder chain, and maps the
/// phase of [appStartupProvider] to what it builds:
///
/// | Phase | It builds |
/// |---|---|
/// | [StartupReady] | the [child], the router |
/// | [StartupAsksWho] | the page that asks (`whoIsWatchingPageProvider`), or nothing while that isn't known |
/// | [StartupMigrating] | [MigrationScreen], with the progress |
/// | [StartupMigrationStalled] | [MigrationScreen], stalled, with the buttons of [migrationChoicesOf] |
/// | [StartupMigrationFailed] | [MigrationScreen], failed, with those too |
/// | [StartupStorageNewerVersion] | [StartupFailureView] for a newer library, no Retry |
/// | [StartupStorageFailed] | [StartupFailureView], with Retry |
///
/// Both of the last two offer a Factory Reset, whose question opens above them in
/// a Navigator of their own.
///
/// The question has a Navigator of its own too, for what opens above it.
///
/// The buttons call the notifier's `retryMigration`, `skipMigration`,
/// `postponeMigration` and `retryStorage`. While a screen shows, the [child] is
/// not built: no router and no navigator stand behind it, and the app comes up
/// when the phase turns ready. A phase that is ready from the first frame, which
/// is every launch after the import, builds the child at once.
///
/// ## The safe-start notice
///
/// When the safe-start decision leaves extensions out (`skipExtensions`), the
/// first time the gate shows the child it shows one `NfToast` that says so, once
/// the frame that shows the child is done. It is not shown again for the life of
/// the gate: not on a rebuild, and not when the app comes back from a storage
/// failure. The toast host stands above the gate in the builder chain, so the
/// gate finds it.
///
/// After Reset Data the root is mounted again, gate and all, and the same moment
/// says what became of that (`AppReset.take`, plan 6F) in place of the notice,
/// which the launch has had.
///
/// ## A link during a start-up screen
///
/// While a screen shows, no router is mounted, and go_router's route
/// information provider, with no listener, observes nothing: a link the
/// platform pushed then would be lost. So while a screen shows, the gate
/// registers a `WidgetsBindingObserver` of its own, whose
/// `didPushRouteInformation` keeps the latest link, and takes it. The latest
/// wins. It is kept for the launch ([ColdLink.hold]): whoever says who they are
/// may get another root, whose gate replays it then. Start-up is told that a link
/// is held (`AppStartup.noteHeldLink`), so the end of the import leaves the
/// router where it is for it.
///
/// Once the phase is ready and the router is mounted again, after the frame
/// that mounts it, the gate stops observing and replays the held link once,
/// through the router's `routeInformationProvider.didPushRouteInformation`:
/// the path a platform push takes, so the app's own reading of links applies.
/// With the router mounted, the gate observes nothing, and go_router takes
/// every link itself. A screen that never reaches the shell, as the newer
/// library's, keeps the link to the end. This holds for every screen: the
/// migration screens, the newer library's and the storage failure's, whose
/// Retry brings the router back.
class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({super.key, required this.child});

  /// The app: what the router built.
  final Widget child;

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends ConsumerState<StartupGate> {
  /// Whether the notice has been looked into: from the first time the child is
  /// shown, and for good.
  bool _noticeHandled = false;

  /// What holds the links while a screen shows, or null while the router is
  /// mounted.
  _LinkHold? _hold;

  /// Whether a release is waiting for the end of the frame.
  bool _releasing = false;

  @override
  void dispose() {
    _hold?.stop();
    _hold = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phase = ref.watch(appStartupProvider);
    // No router stands behind a screen: links are held until one does.
    if (phase is! StartupReady) {
      _hold ??= _LinkHold((link) {
        ref.read(coldLinkProvider).hold(link);
        ref.read(appStartupProvider.notifier).noteHeldLink();
      })..start();
    }
    // The newer-version phase is a kind of the storage failure, so it comes
    // first: the other would match it.
    return switch (phase) {
      StartupReady() => _ready(),
      StartupAsksWho(:final asked) => _OwnNavigator(
        child: asked == null
            ? const StillView()
            : ref.watch(whoIsWatchingPageProvider)(asked.profiles, asked.last),
      ),
      StartupMigrating(:final progress) => MigrationScreen(progress: progress),
      StartupMigrationStalled(:final step) => _choice(phase, step: step),
      StartupMigrationFailed(:final error, :final step, :final noRoom) =>
        _choice(phase, error: error, step: step, noRoom: noRoom),
      StartupStorageNewerVersion(:final error) => _OwnNavigator(
        child: StartupFailureView(
          error: error,
          newerVersion: true,
          onFactoryReset: _askFactoryReset,
        ),
      ),
      StartupStorageFailed(:final error, :final noRoom) => _OwnNavigator(
        child: StartupFailureView(
          error: error,
          noRoom: noRoom,
          onRetry: _retryStorage,
          onFactoryReset: noRoom ? null : _askFactoryReset,
        ),
      ),
    };
  }

  /// The screen of an import that waits for the person, with the buttons that
  /// [migrationChoicesOf] gives [phase].
  Widget _choice(
    StartupPhase phase, {
    Object? error,
    ImportStep? step,
    bool noRoom = false,
  }) {
    final choices = migrationChoicesOf(phase);
    final rest = choices.contains(MigrationChoice.skipRest);
    return MigrationScreen(
      error: error,
      stalled: phase is StartupMigrationStalled,
      step: step,
      noRoom: noRoom,
      again: rest,
      onRetry: _retryMigration,
      onSkip: rest || choices.contains(MigrationChoice.skipPart)
          ? _skipMigration
          : null,
      onLater: choices.contains(MigrationChoice.notNow)
          ? _postponeMigration
          : null,
    );
  }

  Widget _ready() {
    if (!_noticeHandled) {
      _noticeHandled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showNotice());
    }
    if (!_releasing &&
        (_hold != null || ref.read(coldLinkProvider).holdsLink)) {
      _releasing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _release());
    }
    return widget.child;
  }

  /// After the frame that mounted the router: stops holding links, and hands
  /// the router the one held, if any, once. A screen that came back before the
  /// frame ended keeps holding.
  void _release() {
    _releasing = false;
    if (!mounted || ref.read(appStartupProvider) is! StartupReady) return;
    _hold?.stop();
    _hold = null;
    final link = ref.read(coldLinkProvider).takeHeld();
    if (link == null) return;
    unawaited(
      ref
          .read(appRouterProvider)
          .routeInformationProvider
          .didPushRouteInformation(link),
    );
  }

  /// Tells the person that this start left extensions out, when it did, and
  /// what became of a reset, when the app comes back from one. That one comes
  /// first: it is what they have just asked for.
  void _showNotice() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    // A line that says what happened, and one that says what to do: a toast has
    // room for two lines of text, and more than a glance is needed for both.
    const toRead = Duration(seconds: 8);
    final reset = switch (ref.read(appResetProvider).take()) {
      null => null,
      ResetOutcome.done => NfToast(
        l10n.settingsResetDone,
        kind: NfToastKind.success,
      ),
      ResetOutcome.refused => NfToast(
        l10n.settingsResetNeedsRoom,
        title: l10n.settingsResetRefused,
        kind: NfToastKind.error,
        duration: toRead,
      ),
      ResetOutcome.partly => NfToast(
        l10n.settingsResetAgain,
        title: l10n.settingsResetPartly,
        kind: NfToastKind.error,
        duration: toRead,
      ),
    };
    if (reset != null) {
      NfToasts.of(context).show(reset);
    } else if (ref.read(safeStartDecisionProvider).skipExtensions) {
      NfToasts.of(context)
          .show(NfToast(l10n.safeStartNotice, kind: NfToastKind.info));
    }
  }

  void _retryMigration() =>
      unawaited(ref.read(appStartupProvider.notifier).retryMigration());

  void _skipMigration() =>
      unawaited(ref.read(appStartupProvider.notifier).skipMigration());

  void _postponeMigration() =>
      ref.read(appStartupProvider.notifier).postponeMigration();

  void _retryStorage() =>
      unawaited(ref.read(appStartupProvider.notifier).retryStorage());

  void _askFactoryReset(BuildContext context) =>
      unawaited(askFactoryReset(context, ref.read(factoryResetProvider)));
}

/// Shows [child] in a Navigator, for the screens that ask something: no router is
/// mounted beside them, and an alert needs a Navigator to stand in.
///
/// Back closes the alert, which the router would do otherwise, and leaves the
/// app when there is none.
class _OwnNavigator extends StatefulWidget {
  const _OwnNavigator({required this.child});

  final Widget child;

  @override
  State<_OwnNavigator> createState() => _OwnNavigatorState();
}

class _OwnNavigatorState extends State<_OwnNavigator>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async =>
      await _navigator.currentState?.maybePop() ?? false;

  @override
  // The app's own hero controller belongs to the router's Navigator.
  Widget build(BuildContext context) => HeroControllerScope.none(
    child: Navigator(
      key: _navigator,
      pages: [NoTransitionPage<void>(child: widget.child)],
      onDidRemovePage: (_) {},
    ),
  );
}

/// Takes every link the platform pushes, from [start] to [stop], and gives it to
/// [_hold]: no other observer is asked.
final class _LinkHold with WidgetsBindingObserver {
  _LinkHold(this._hold);

  final void Function(RouteInformation link) _hold;

  void start() => WidgetsBinding.instance.addObserver(this);

  void stop() => WidgetsBinding.instance.removeObserver(this);

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    _hold(routeInformation);
    return SynchronousFuture<bool>(true);
  }
}
