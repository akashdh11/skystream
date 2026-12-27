import 'dart:async' show unawaited;
import 'dart:ui' show Display;

import 'package:material_ui/material_ui.dart'
    show AnimationStyle, MaterialApp, Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FormFactor,
        FormFactorScope,
        InputModalityScope,
        NfArtworkScope,
        NfScrollBehavior,
        NfTextScaling,
        NfTheme,
        NfToastHost,
        nfAppShortcuts;
import 'package:sky_core/sky_core.dart' show AppChannel, DeviceFacts;
import 'package:skystream/app/app_providers.dart';
import 'package:skystream/app/background/app_idle_scheduler_provider.dart';
import 'package:skystream/app/background/idle_signals.dart'
    show IdleActivityScope;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/startup_gate.dart';
import 'package:skystream/app/desktop/full_screen_mode.dart'
    show fullScreenModeFollowerProvider;
import 'package:skystream/app/desktop/graphics_loss.dart'
    show graphicsLossProvider;
import 'package:skystream/app/diagnostics/qoe_log_follower.dart'
    show qoeLogFollowerProvider;
import 'package:skystream/app/discord/discord_follower.dart'
    show discordFollowerProvider;
import 'package:skystream/app/desktop/player_window_guard.dart'
    show playerWindowGuardProvider;
import 'package:skystream/app/desktop/window_state.dart'
    show alwaysOnTopProvider;
import 'package:skystream/app/keyboard_inset_guard.dart';
import 'package:skystream/app/remote/remote_follower.dart'
    show remoteFollowerProvider;
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/player_on_top.dart';
import 'package:skystream/app/shell/back_shortcuts.dart';
import 'package:skystream/app/shell/desktop_title_bar.dart';
import 'package:skystream/app/shell/page_top.dart' show StatusBarPageTop;
import 'package:skystream/common/artwork/artwork_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/l10n/app_field_prompt.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The class of device the app's theme is built for: a TV when [facts] say so,
/// else a desktop when they say that, else a phone when the shortest side of
/// [display] is under 600 dp, else a tablet.
///
/// It is Nightfall's own rule, `FormFactor.resolve`, given the screen in dp
/// where the form factor is given the window: the screen's class and the
/// window's class cannot drift apart (backlog g28(5)).
///
/// The display is the screen, in physical pixels, and not the window: reading it
/// subscribes to nothing, so the window being resized never builds the app's
/// `MaterialApp` again. What follows the window is the form factor, and
/// [AppBuilderChain] themes the tree below it by that.
DeviceClass deviceClassFor(DeviceFacts facts, Display display) =>
    FormFactor.resolve(
      isTv: facts.isTv,
      isDesktopOs: facts.isDesktopOs,
      windowSize: display.size / display.devicePixelRatio,
      hasPointer: false,
    ).device;

/// The app: `MaterialApp.router` over the app's router, in Nightfall's theme and
/// the user's language, with the chain of scopes [AppBuilderChain] puts around
/// the router's pages.
///
/// - **The theme** is built once, for the device's class (`NfTheme.build`
///   answers with one object for each class), and never animates:
///   `themeAnimationStyle` is `AnimationStyle.noAnimation`. Nothing here
///   watches the theme mode or the window.
/// - **What it watches** is little, so it builds rarely: the device's facts and
///   the router, which start-up overrides, and the language, which changes when
///   the user picks one. A rebuild builds `MaterialApp` again, and the shortcuts
///   are the same map (below), so none of the app's activators is indexed
///   again.
/// - **The shortcuts** are `nfAppShortcuts()`, built once in [initState]: the
///   framework's own, with each activation key going down alone and never again
///   on its repeats. A held OK must never activate what its options menu
///   focuses. `SingleActivator` has no `==`, so a map built in `build` would be
///   a new one each time, and the framework would index it again.
/// - **Start-up** is started in [initState], not awaited: the work that follows
///   the first frame (`AppStartup.start`, 1G-13). The phase it moves is what
///   [StartupGate], the last link of the chain, shows: the router while the
///   phase is ready (`StartupReady`: the import is done, and the database may
///   still be opening behind it), and else the screen that the phase calls for:
///   the migration screen while the import runs or waits for a choice, and the
///   failure screen when the database cannot be opened.
/// - **Full screen mode** is followed from [initState] on, for as long as the app
///   runs (`fullScreenModeFollowerProvider`): a listener, so no change of it
///   builds anything here. The developer option "QoE log" is followed the same
///   way (`qoeLogFollowerProvider`).
/// - **The player's window**, where the film has one of its own, and this app's
///   are kept as one by a guard (`playerWindowGuardProvider`), listened to in
///   the same way.
/// - **A graphics device that Windows takes away** is heard of the same way
///   (`graphicsLossProvider`): the app starts itself again.
/// - **A tap on iOS's status bar** is heard round the whole chain
///   ([StatusBarPageTop]), so whatever page is on show goes to its top.
/// - **The macOS menu bar** is not in here. The root of the app mounts
///   `MacMenuBar` above this widget (1G-14), because `PlatformMenuItem` has no
///   `==`: each time the bar rebuilds, the whole menu is sent to the platform.
///   It watches the language and Stay on Top itself, so a change of either
///   rebuilds the bar and nothing else, and no rebuild of this widget sends it.
class SkyStreamApp extends ConsumerStatefulWidget {
  const SkyStreamApp({super.key});

  @override
  ConsumerState<SkyStreamApp> createState() => _SkyStreamAppState();
}

class _SkyStreamAppState extends ConsumerState<SkyStreamApp> {
  late final Map<ShortcutActivator, Intent> _shortcuts;

  @override
  void initState() {
    super.initState();
    _shortcuts = nfAppShortcuts();
    ref
      ..listenManual(fullScreenModeFollowerProvider, (_, _) {})
      ..listenManual(qoeLogFollowerProvider, (_, _) {})
      ..listenManual(remoteFollowerProvider, (_, _) {})
      ..listenManual(discordFollowerProvider, (_, _) {})
      ..listenManual(playerWindowGuardProvider, (_, _) {})
      ..listenManual(graphicsLossProvider, (_, _) {});
    // The work that follows the first frame, which never waits for it. The
    // phase it moves is what the gate shows (link 11 of the chain).
    unawaited(ref.read(appStartupProvider.notifier).start());
  }

  @override
  Widget build(BuildContext context) {
    final facts = ref.watch(deviceFactsProvider);
    return MaterialApp.router(
      title: AppChannel.current.displayName,
      debugShowCheckedModeBanner: false,
      shortcuts: _shortcuts,
      restorationScopeId: 'app',
      scrollBehavior: const NfScrollBehavior(),
      theme: NfTheme.build(
        device: deviceClassFor(facts, View.of(context).display),
      ),
      themeAnimationStyle: AnimationStyle.noAnimation,
      routerConfig: ref.watch(appRouterProvider),
      locale: ref.watch(appLocaleProvider),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => StatusBarPageTop(
        child: KeyboardInsetGuard(
          child: AppBuilderChain(facts: facts, child: child!),
        ),
      ),
    );
  }
}

/// The scopes the app puts around its router, outermost first (the contract's
/// builder chain, 1E's request 4), where [child] is what the router builds:
///
/// 1. [FormFactorScope] works out the form factor of the window from the device
///    ([facts]) and the size of the window.
/// 2. **The theme of the window's class** (`Theme`): the form factor's device is
///    the window's, so a phone-sized window on a tablet gets the phone's
///    tokens, where the `MaterialApp`'s own theme is the screen's. The same
///    object comes back for as long as the class holds.
/// 3. [NfTextScaling] follows the user's font size within Nightfall's limits: a
///    TV ignores it, and elsewhere it keeps from 50 % to 200 %.
/// 4. [InputModalityScope] knows whether the device is a TV, so a TV shows focus
///    from the first frame, and how long a touch is held before it is a long
///    press, as the system has it set (`systemLongPressTimeoutProvider`).
/// 5. [FocusEngine] moves focus between the focus stops of any route.
/// 6. [NfToastHost] shows the toasts above the navigator, and holds them back
///    while the player is on top.
/// 7. [NfArtworkScope] gives artwork the app's resolver and cache manager, and
///    [AppFieldPrompt] a TV's empty text fields the words for what they wait for.
/// 8. [BackShortcuts] makes Esc, Alt+← and the mouse's back button go back.
/// 9. [DesktopTitleBar] draws the band over every route on Windows and Linux,
///    and takes F11 on all three desktops. On other platforms it returns its
///    child as it is. Its pin goes through `AlwaysOnTop.toggle`, which sets the
///    window and saves the choice.
/// 10. [IdleActivityScope] tells the app's idle scheduler of every scroll, which
///     the scheduler's pointer and key signals do not see. The scheduler is
///     read, not watched: it is one object for the life of the app, and the
///     chain has nothing to rebuild for.
/// 11. [StartupGate] builds [child] while the phase is `StartupReady`: the
///     import is done, and the database may still be opening behind it. In its
///     place it shows the migration screen while the import runs or waits for a
///     choice, and the start-up failure screen when the database cannot be
///     opened. It also shows the one toast of a safe start. A launch whose
///     import is done builds [child] at once.
///
/// Items 2, 3, 10 and 11 are what the app adds to the chain 1E asked for.
class AppBuilderChain extends ConsumerWidget {
  const AppBuilderChain({super.key, required this.facts, required this.child});

  /// What the app knows of the device: whether it is a TV, and whether it is a
  /// desktop OS.
  final DeviceFacts facts;

  /// What the router built: the navigator.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FormFactorScope(
      isTv: facts.isTv,
      isDesktopOs: facts.isDesktopOs,
      child: _FormFactorTheme(
        child: NfTextScaling(
          child: InputModalityScope(
            television: facts.isTv,
            longPressTimeout: ref.watch(systemLongPressTimeoutProvider),
            child: FocusEngine(
              child: NfToastHost(
                suppressed: ref.watch(playerOnTopProvider),
                child: NfArtworkScope(
                  resolver: ref.watch(artworkUrlResolverProvider),
                  cacheManager: ref.watch(skyImageCacheManagerProvider),
                  child: AppFieldPrompt(
                    child: BackShortcuts(
                      child: DesktopTitleBar(
                        // Sets the window and saves the choice, which start-up
                        // restores.
                        onToggleAlwaysOnTop: () =>
                            ref.read(alwaysOnTopProvider.notifier).toggle(),
                        isAlwaysOnTop:
                            facts.isDesktopOs && ref.watch(alwaysOnTopProvider),
                        child: IdleActivityScope(
                          onActivity: ref
                              .read(appIdleSchedulerProvider)
                              .reportActivity,
                          child: StartupGate(child: child),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The theme of the form factor's device class, for everything below it.
///
/// `NfTheme.build` answers with one object for each class and platform, so while
/// the class holds, the `Theme` is given the same data and nothing that reads
/// the theme is told of a change. Only a window that changes class does that.
class _FormFactorTheme extends StatelessWidget {
  const _FormFactorTheme({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: NfTheme.build(device: FormFactor.of(context).device),
    child: child,
  );
}
