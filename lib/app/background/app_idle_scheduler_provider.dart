import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/background/idle_scheduler.dart';
import 'package:skystream/app/background/idle_signals.dart';
import 'package:skystream/app/router/player_on_top.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:skystream/common/sync/after_quiet.dart' show AfterQuiet;
import 'package:skystream/common/sync/sync.dart' show touchedAfterQuiet;

part 'app_idle_scheduler_provider.g.dart';

/// What the app asks about the connection's cost: connectivity_plus, through a
/// [ConnectivityCostProbe].
///
/// Building the probe touches no platform: it reads the connection when asked,
/// and watches it only while something listens. A test that runs start-up
/// overrides this provider with a fake. The real probe's EventChannel reports a
/// plugin that is missing to `FlutterError.reportError`, and a test fails on
/// that.
///
/// Start-up listens to its `changes` for the whole session, and hands its
/// `isMetered` to the features as `networkIsMeteredProvider`. Whatever else has
/// to know when the connection changes can listen to `changes` too: it is a
/// broadcast stream, so any number can.
@Riverpod(keepAlive: true)
NetworkCostProbe networkCostProbe(Ref ref) => ConnectivityCostProbe();

/// The app's idle scheduler, over the app's own signals: the lifecycle
/// controller's foreground and the player's [playerOnTopProvider] (the signal
/// the toast host stands down on).
///
/// Its input signals are attached as it is built: every pointer, key and scroll
/// activity the app sees is reported to it. The scroll part needs an
/// [IdleActivityScope] in the widget tree, which the app's builder chain puts
/// around the router. The sync hears from the same place of the first press in a
/// while ([AfterQuiet]).
///
/// The container disposes it: the signals are detached and the scheduler is
/// stopped. Start-up overrides `idleSchedulerProvider` with this scheduler, so
/// that features reach it without importing `lib/app`.
///
/// - **A binding.** It reads the lifecycle controller, which needs one, so a
///   test builds it in a `testWidgets` body.
/// - **What a test overrides.** [playerOnTopProvider]: the real one reads the
///   app's router, so a test that leaves it in builds the router and all that
///   the router reads.
/// - **A rebuilt signal replaces it, queue and all.** Both signals are watched.
///   When one is built again, a new scheduler is built over the new one, and
///   the old one is disposed with its queue: its pending tasks are dropped, and
///   its run reads cancelled. Nothing moves them across, so whoever scheduled
///   them has to schedule them again. Neither is rebuilt in the app today: both
///   are kept alive, the router that [playerOnTopProvider] watches watches
///   nothing, and nothing invalidates them.
@Riverpod(keepAlive: true)
AppIdleScheduler appIdleScheduler(Ref ref) {
  final scheduler = AppIdleScheduler(
    foreground: ref.watch(appLifecycleControllerProvider).foreground,
    playerOnTop: ref.watch(playerOnTopProvider),
  );
  final signals = FlutterIdleSignals(
    scheduler.reportActivity,
    onPress: AfterQuiet(() => touchedAfterQuiet(ref)).press,
  )..attach();
  ref.onDispose(() {
    signals.detach();
    scheduler.dispose();
  });
  return scheduler;
}
