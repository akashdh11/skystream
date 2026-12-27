import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FormFactor, NfToast, NfToastController, NfToastRelay, NfToasts;
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show Override, ProviderListenable;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;

import '../../../../common/device/device_facts_provider.dart';
import '../../../../common/net/wifi_sign_in.dart' show wifiSignInProvider;
import '../../../../common/playback/film_party.dart' show filmPartyProvider;
import '../../../../common/playback/running_film.dart'
    show RunningFilms, runningFilmProvider;
import '../../../../common/settings/setting_value.dart' show storedPrefProvider;
import '../../../../core/logger/app_logger.dart' show talker;
import '../../../../core/providers/device_info_provider.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart'
    show PlayerSettings, playerSettingsProvider;
import '../../application/chrome_visibility_controller.dart';
import '../../application/last_volume_provider.dart';
import '../../application/panel_data.dart' show PanelData;
import '../../application/playback_notifier.dart';
import '../../application/player_capabilities.dart';
import '../../application/player_controller.dart';
import '../../application/player_notice.dart';
import '../../application/player_providers.dart';
import '../../application/player_session.dart';
import '../../application/player_small_window.dart';
import '../../application/player_system.dart';
import '../../application/player_ui_controller.dart';
import '../../application/player_view_state.dart';
import '../../data/classic_player_system.dart';
import '../../data/player_platform_service.dart';
import '../../data/source_reader.dart';
import '../../domain/subtitle_style.dart' show LinesRoom;
import '../film_controls.dart' show FilmControls;
import '../leave_player.dart';
import '../osd/osd_player_view.dart';
import '../player_debug_flags.dart';
import '../player_form_factor_scope.dart';
import '../player_keys.dart';
import '../resting_unseen.dart';
import '../session_film.dart';
import '../view_models/player_labels.dart';
import '../view_models/player_messages.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_places.dart';
import '../view_models/player_panel_metrics.dart' show PanelMetrics;
import '../view_models/small_window.dart';
import 'app_in_pip.dart';
import 'kept_insets.dart';
import 'opening_lock.dart';
import 'party/party_room.dart';
import 'player_backdrop.dart';
import 'player_feedback.dart' show PlayerWaitSign;
import 'player_over_film.dart';
import 'player_startup.dart';
import 'player_subtitles.dart';
import 'player_toasts.dart';

// What it draws reads the session from the scope that its own build puts up,
// which the rule does not see through a method.
// ignore: riverpod_lint/provider_dependencies
/// The player, on whichever engine it is given.
///
/// It draws the [PlayerViewState] of its [PlayerSession], and hands it what the
/// viewer does. Beside the session it has a [PlayerUiController], for Back, the
/// lock and the bars. What lies over a film that plays is [PlayerOverFilm]'s.
/// Its own is what it hears of the device: the window, the app's coming and
/// going, and what kind it is.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({
    required this.item,
    required this.videoUrl,
    this.episode,
    this.preloadedStreams,
    this.isPicked = false,
    this.isSavedCopy = false,
    this.moreEpisodes = false,
    this.picture,
    this.logo,
    this.start,
    super.key,
  });

  final MultimediaItem item;

  /// The plugin's resolution token, not a URL. See [resolvePlayback].
  final String videoUrl;

  final Episode? episode;

  /// Sources already aggregated by a source sheet. When present, no plugin
  /// call is made.
  final List<StreamResult>? preloadedStreams;

  /// Whether the viewer has picked the first of them.
  final bool isPicked;

  /// Whether they are a copy that the app has saved itself
  /// ([PlayerLaunch.isSavedCopy]).
  final bool isSavedCopy;

  /// Whether the series goes on after the last of [item]'s episodes.
  final bool moreEpisodes;

  /// The title's picture where the page has it that the player comes from. It
  /// stays until the film has one ([PlayerBackdrop]).
  final LaunchPicture? picture;

  /// The title's logo as that page has shown it. It names what opens until the film
  /// is there.
  final LaunchLogo? logo;

  /// Where the film begins. Null for where the viewer had left it.
  final LaunchStart? start;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

/// The opaque panel that covers the video until its first frame. Public because
/// the invariant it stands for — that the viewer is never shown a black
/// rectangle with a seek bar over it — is worth a test.
const Key openingOverlayKey = PlayerKeys.startupView;

/// What a screen test may ask the player for directly, so it needs neither a
/// widget's type nor a key press to get at it.
@visibleForTesting
abstract interface class PlayerScreenTestHooks {
  /// Whether the bars are up, and the call that brings them up.
  ChromeVisibilityController get debugChrome;

  /// What the side panel is given, whether or not it is open.
  ValueListenable<PanelData> get debugPanelData;

  /// What the controls over the film show and do, or null while there are none.
  FilmControls? get debugFilm;

  /// What the player says in passing at this moment, in the window that is in
  /// front. In mpv's it is no widget.
  NfToast? get debugToast;

  /// How many times the screen has built. Counted in debug builds only.
  int get debugBuildCount;

  /// What the screen plays through, with the engine behind it.
  PlaybackNotifier get debugPlayback;

  /// What runs the player behind the screen.
  PlayerSession get debugSession;

  /// The startup view's row pick, for tests that need one with no panel open.
  void debugPickSource(int index);

  /// What the bars' Next does, or null while they have none.
  VoidCallback? get debugNext;
}

/// Hands a toast on.
final class _Toasts implements NfToasts {
  const _Toasts(this._show);

  final void Function(NfToast toast, {NfToast? instead}) _show;

  @override
  void show(NfToast toast, {NfToast? instead}) =>
      _show(toast, instead: instead);
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with WidgetsBindingObserver, WindowListener
    implements PlayerScreenTestHooks, PlayerSessionHost {
  /// What plays. The screen owns it, and its lifetime is exactly this State's.
  late final PlayerSession _session;
  PlaybackNotifier get _playback => _session.playback;
  PlayerSystem get _system => _session.system;

  /// What the viewer does to it.
  late final PlayerController _controller = PlayerController(_session);

  /// Back, the lock and the bars.
  late final PlayerUiController _ui;

  /// The film for those outside who follow and steer it, and where they find it.
  late final SessionFilm _running = SessionFilm(
    session: _session,
    controller: _controller,
    l10n: () => _l10n!,
    leave: () {
      if (!mounted) return;
      closePlayer(context, _controller, leave: _running.controls?.window.leave);
    },
  );
  late final RunningFilms _runningFilms;
  AppLocalizations? _l10n;

  /// This player, for everything drawn under it and for the routes it opens.
  late final List<Override> _scope = [
    playerSessionProvider.overrideWithValue(_session),
    playerUiControllerProvider.overrideWithValue(_ui),
  ];

  /// The engine's picture. One widget for the screen's whole life, so that a
  /// build of the screen never builds it again.
  late final Widget _surface = Builder(builder: _session.engine.buildSurface);

  bool _disposed = false;

  /// Whether the window has spoken for itself yet.
  ///
  /// The seed read issued during [initState] can complete after an event, so
  /// anything the window says outranks it. Not only our own toggle moves it: the
  /// app-wide F11 handler, the macOS green button and the Window menu do too.
  bool _windowSpoke = false;

  ProviderContainer? _container;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
    _l10n = AppLocalizations.of(context);
    // Before the first open, which comes after this.
    _describe();
    if (!_deviceTold) {
      _tellDevice();
    } else {
      // Its window can have another size. After the frame: the view state never
      // changes while something is being built from it.
      WidgetsBinding.instance.addPostFrameCallback((_) => _tellDevice());
    }
    // Told again whenever the route comes back on top: a quiet end waits for
    // it (see [leaveQuietly]).
    if (_leaveOnTop) leaveQuietly();
  }

  /// Tells the session whether something else stands over the player's page: a
  /// site's check, an extension's dialog or its own screen. What the player
  /// itself opens there is no reason to stop the film. With the controls in the
  /// film's own window it opens nothing over the page.
  void _onCovered({required bool covered}) {
    if (_disposed) return;
    final drawnByEngine = _session.viewState.value.engine.controlsDrawnByEngine;
    _session.onCovered(
      covered: covered && (drawnByEngine || !_ui.chrome.hasOpened),
    );
  }

  /// Tells the session what the system's media controls show, in the viewer's
  /// language.
  void _describe() {
    if (!mounted || _disposed) return;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    _session.describe(playerMediaMetadata(l10n, _session.viewState.value));
  }

  /// What the page is built from: the session's state, but for the figures of a
  /// torrent once there is a picture. Only its card shows them then, which
  /// follows them itself, and a page that is built draws a frame over the film.
  late final _shown = ValueNotifier(_session.viewState.value);

  void _onView() {
    final view = _session.viewState.value;
    _ui.onPipBeside(on: view.pipBeside);
    if (view.appInPip && !_ui.kept.inSmallWindow) _closeOverFilm();
    // The controls are gone in the small window, so they can't do it.
    _ui.kept.inSmallWindow = view.appInPip;
    _smallWindow.value = view.appInPip;
    if (!view.pictureUp || !_shown.value.sameButFigures(view)) {
      _shown.value = view;
    }
  }

  /// Closes the panel or the dial that the viewer left open as the film went
  /// into its small window, where there is room for the picture alone.
  void _closeOverFilm() {
    if (!mounted || !_ui.chrome.hasOpened) return;
    final page = ModalRoute.of(context);
    if (page == null || !page.isActive || page.isCurrent) return;
    Navigator.of(context).popUntil((route) => route == page);
  }

  void _onControls(FilmControls? controls) => _running.controls = controls;

  /// For who asks outside of the player whether the app is to be seen.
  late final ValueNotifier<bool> _smallWindow;

  bool _deviceTold = false;

  /// Tells the session what kind of device this is and what it offers: before
  /// the first build, again when the device's profile is there, which can be
  /// later than the player, and when a handset's window turns into a tablet's.
  void _tellDevice() {
    if (!mounted || _disposed) return;
    _deviceTold = true;
    final profile = ref.read(deviceProfileProvider).asData?.value;
    final isTv = profile?.isTv ?? false;
    final isDesktop = profile?.isDesktopOS ?? false;
    // The kit's own rule, asked here rather than read from its scope: nothing
    // promises the player's route one. It tells a phone from a tablet by the
    // window, not by the device, and the player treats the two alike. Nothing
    // else hangs on the window's size, so it is read there only: a desktop's
    // would build the whole screen at each step of a window's drag.
    final kit = FormFactor.resolve(
      isTv: isTv,
      isDesktopOs: isDesktop,
      windowSize: profile == null || isTv || isDesktop
          ? Size.zero
          : MediaQuery.sizeOf(context),
      hasPointer: isDesktop,
    );
    _session.onDevice(
      PlayerCapabilities.resolve(
        platform: defaultTargetPlatform,
        form: playerFormFactorFrom(
          kit,
          profileKnown: profile != null,
          fullScreenMode: fullScreenModeActive.value,
        ),
        obeysOrientationRequests: profile?.obeysOrientationRequests ?? false,
        hasSmallWindow: profile?.hasSmallWindow ?? true,
      ),
    );
  }

  /// Set once the Play ended quietly with a screen over the player: an
  /// extension's own full-screen screen (a game).
  var _leaveOnTop = false;

  /// The next frame takes the page away. A headset's Stop comes as often as it
  /// is pressed, and a second pop would take the page below too.
  var _leaving = false;

  /// Back to the title once the player is on top, with nothing said: the Play
  /// ended quietly because an extension's own full-screen screen (a game) took
  /// it (Phase 7c's §4). A screen still over the player stays until it goes:
  /// removing the player's page would take it too (Review Focus 1).
  @override
  void leaveQuietly() {
    _leaveOnTop = true;
    // A dependency: didChangeDependencies runs again once the route is current.
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive || !route.isCurrent) return;
    _leaveOnTop = false;
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _leaving = false;
        if (!mounted || _disposed || !route.isActive) return;
        if (!route.isCurrent) {
          // Something opened over the player meanwhile, or Back was faster.
          _leaveOnTop = true;
          return;
        }
        final navigator = Navigator.of(context);
        if (!navigator.canPop()) return;
        _session.handBack();
        navigator.pop();
      })
      // Behind a paused picture with no bars nothing else asks for a frame.
      ..ensureVisualUpdate();
  }

  @override
  void initState() {
    super.initState();
    _smallWindow = ref.read(playerSmallWindowProvider);
    // First: its log starts with the screen, and the device suite reads it.
    _session = PlayerSession(
      args: PlayerSessionArgs(
        item: widget.item,
        videoUrl: widget.videoUrl,
        episode: widget.episode,
        preloadedStreams: widget.preloadedStreams,
        isPicked: widget.isPicked,
        isSavedCopy: widget.isSavedCopy,
        moreEpisodes: widget.moreEpisodes,
        start: widget.start,
      ),
      read: _read,
      host: this,
      system: ref.read(playerSystemFactoryProvider)(),
    );
    _ui = PlayerUiController(
      isPlaying: () => _playback.value.isPlaying,
      isWaiting: () => _playback.value.isWaiting,
    );
    _ui.chrome.onViewer = _session.viewerIsThere;
    // A film can begin muted, as the one before it was left.
    if (ref.read(lastVolumeProvider).heard case final volume?) {
      _ui.kept.beforeMute = (volume * 100).round();
    }
    // Before the engine's own: its view, which makes that one, comes later.
    WidgetsBinding.instance.addObserver(this);
    // The window is the source of truth for full screen. Subscribed before
    // the seed read is issued so nothing that happens during its await is
    // missed - see [_windowSpoke] for which of the two wins.
    _system
      ..addWindowListener(this)
      ..fullscreenAhead.addListener(_onWindowGoes);
    unawaited(_seedFullscreen());
    // Keeps the connections of the player's own reads for as long as it is open.
    ref.listenManual(sourceReaderProvider, (_, _) {});
    ref.listenManual<AsyncValue<PlayerSettings>>(playerSettingsProvider, (
      _,
      next,
    ) {
      final settings = next.asData?.value;
      if (settings != null && !_disposed) _session.onPlayerSettings(settings);
    });
    ref.listenManual(
      storedPrefProvider(PrefKeys.playerStyledSubtitlesMine),
      (_, _) => _session.onStyledSubtitles(),
    );
    ref.listenManual(
      wifiSignInProvider,
      (_, wanted) => _session.onSignInWanted(wanted: wanted),
    );
    ref.listenManual<AsyncValue<DeviceProfile>>(
      deviceProfileProvider,
      (_, _) => _tellDevice(),
    );
    _session.start();
    // Not before: until now there is no language to describe anything in.
    _session.viewState
      ..addListener(_describe)
      ..addListener(_onView);
    _runningFilms = ref.read(runningFilmProvider)..came(_running);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _session.onAppLifecycle(state);

  /// A computer's app ends with the film open: by the button of either window, or
  /// by the system's menu. The place is stored and the engine gone before the
  /// process is. An engine that hangs doesn't keep it.
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    _overOsd.currentState?.end();
    try {
      await _session.endWithApp().timeout(_exitWaits);
    } on Object catch (error) {
      talker.warning(
        'Player: the app ends all the same (${error.runtimeType})',
      );
    }
    return AppExitResponse.exit;
  }

  static const _exitWaits = Duration(seconds: 2);

  // What the session asks of the screen.

  /// What passes by itself over the film ([PlayerToasts]).
  final _toasts = NfToastController();

  /// The same, for whatever finds its toasts by its place in the tree.
  late final NfToasts _overFilmToasts = _Toasts(_say);

  @override
  void showToast(PlayerNotice notice) {
    if (_disposed) return;
    final words = describePlayerNotice(AppLocalizations.of(context)!, notice);
    // A key that is pressed again brings the same word again.
    if (_toasts.says(words)) return;
    _say(
      NfToast(
        words,
        // These say what to do or what changed, which takes a second look.
        duration: switch (notice) {
          TooHeavyNotice() ||
          LighterQualityNotice() ||
          SlowQualityNotice() ||
          SlowSourceChangedNotice() ||
          SlowSourceNotice() ||
          MinuteMissingNotice() => const Duration(seconds: 6),
          _ => null,
        },
      ),
    );
  }

  /// In the window that is in front: the film's own, where it has one. A new one
  /// takes the last one's place there, whatever [instead] says.
  void _say(NfToast toast, {NfToast? instead}) {
    if (_disposed || (_overOsd.currentState?.toast(toast) ?? false)) return;
    _toasts.show(toast, instead: instead);
  }

  @override
  void showControls() => _ui.chrome.poke();

  @override
  void clearLock() => _ui.clearLock();

  T _read<T>(ProviderListenable<T> provider) {
    final container = _container;
    if (container != null) {
      return container.read(provider);
    }
    return ref.read(provider);
  }

  @override
  ChromeVisibilityController get debugChrome => _ui.chrome;

  @override
  ValueListenable<PanelData> get debugPanelData => _session.panelData;

  @override
  int debugBuildCount = 0;

  @override
  PlaybackNotifier get debugPlayback => _playback;

  @override
  FilmControls? get debugFilm =>
      _overFilm.currentState?.film ?? _overOsd.currentState?.film;

  @override
  NfToast? get debugToast =>
      _overOsd.currentState?.debugToast ?? _toasts.current;

  @override
  PlayerSession get debugSession => _session;

  @override
  void debugPickSource(int index) => _session.pickSource(index, onTrial: false);

  @override
  VoidCallback? get debugNext => _session.hasNext ? _session.next : null;

  /// Picks up a window that was already full screen before the player opened.
  Future<void> _seedFullscreen() async {
    final full = await _system.isFullscreen();
    if (_windowSpoke) return;
    _setFullscreen(full);
  }

  @override
  void onWindowEnterFullScreen() => _onWindowSpeaks(full: true);

  @override
  void onWindowLeaveFullScreen() => _onWindowSpeaks(full: false);

  /// While the window is still taken elsewhere, what it says is already over.
  void _onWindowSpeaks({required bool full}) {
    _windowSpoke = true;
    _setFullscreen(_system.fullscreenAhead.value ?? full);
  }

  /// macOS takes the window into full screen or out of it. The page counts it as
  /// there from the start: a press of Escape in that second means the full
  /// screen, not the film. In the end the window is asked: it may have refused.
  void _onWindowGoes() {
    final ahead = _system.fullscreenAhead.value;
    _windowSpoke = ahead != null;
    if (ahead != null) return _setFullscreen(ahead);
    unawaited(_seedFullscreen());
  }

  void _setFullscreen(bool value) {
    if (!mounted || _disposed) return;
    _session.onFullscreen(full: value);
  }

  final _overFilm = GlobalKey<PlayerOverFilmState>();
  final _overOsd = GlobalKey<OsdPlayerViewState>();

  /// Back, however it arrives. Over a film the controls know what it closes.
  void _handleBack() {
    final over = _overFilm.currentState;
    if (over != null) return over.back();
    if (_overOsd.currentState case final osd?) return osd.back();
    final view = _session.viewState.value;
    if (_ui.back(fromChrome: false, view: view) == PlayerBackStep.leave) {
      leavePlayer(context, _controller);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _system
      ..removeWindowListener(this)
      ..fullscreenAhead.removeListener(_onWindowGoes);
    _disposed = true;
    _runningFilms.went(_running);
    _running.close();
    _session
      ..viewState.removeListener(_describe)
      ..viewState.removeListener(_onView)
      ..dispose();
    _shown.dispose();
    _ui.dispose();
    _toasts.dispose();
    _smallWindow.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: _scope,
    child: KeptInsets(
      child: _PageWatch(
        onCovered: _onCovered,
        child: ValueListenableBuilder<PlayerViewState>(
          valueListenable: _shown,
          builder: (context, view, _) => PlayerFormFactorScope(
            form: view.capabilities.form,
            child: AppInPip(
              canBe: view.capabilities.pip,
              now: view.appInPip,
              builder: (context, {required alone}) =>
                  _page(context, view, alone: alone),
            ),
          ),
        ),
      ),
    ),
  );

  /// The whole player, under its own scopes. [context] is one under them.
  /// [alone]: the app is the small window, which has the picture alone.
  Widget _page(
    BuildContext context,
    PlayerViewState view, {
    required bool alone,
  }) {
    assert(() {
      debugBuildCount++;
      return true;
    }());
    final playing = view.stage == PlayerStage.playing;
    // Whether there is a picture with room around it for anything else.
    final pictured = playing && !alone && view.pictureUp;
    final starting = !playing || (!alone && !view.pictureUp);
    return PopScope(
      // One guarded path for Back: dismiss what the screen has open, and only
      // then leave playback. canPop is false because a pop cannot be taken
      // back once it has started, and on a remote Back is the only way out of
      // a panel.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        key: PlayerKeys.screen,
        // A tap on the iPhone's status bar takes a page to its top, and this is
        // no page: the card at a film's end would move under it.
        primary: false,
        backgroundColor: playerScaffoldColor,
        // The film stays in its place under a keyboard. What is written stands in
        // a panel, which makes room for it.
        resizeToAvoidBottomInset: false,
        // One Stack in every stage. The video is its first child whenever
        // there is one: a separate PiP branch would change the widget in this
        // slot, detaching and killing the native player, so the episode
        // restarts every time the window shrinks. Hiding the chrome inside the
        // same Stack keeps the element and the engine.
        body: PartyRoom(
          party: ref.read(filmPartyProvider),
          film: _running,
          ui: _ui,
          device: view.capabilities.form.device,
          alone: alone,
          isAway: _session.isAppAway,
          child: Builder(
            builder: (context) => _window(
              context,
              view,
              alone: alone,
              playing: playing,
              pictured: pictured,
              starting: starting,
            ),
          ),
        ),
      ),
    );
  }

  /// What the player's window shows, beside those who watch together if they are
  /// there. [pictured]: whether there is a picture with room for anything else.
  Widget _window(
    BuildContext context,
    PlayerViewState view, {
    required bool alone,
    required bool playing,
    required bool pictured,
    required bool starting,
  }) => Stack(
    fit: StackFit.expand,
    children: [
      // In the tree from the screen's first frame, so the engine's
      // surface is there while the route animates and the links resolve.
      // Offstage, which keeps the element and drops only the paint, until
      // the media is handed over, and under the diagnostic switch.
      ValueListenableBuilder(
        valueListenable: _ui.panelUp,
        builder: (context, up, video) => Padding(
          padding: up && _panel(context, view).fromBelow
              ? _panelRoom(context, view)
              : EdgeInsets.zero,
          child: video,
        ),
        child: Offstage(
          key: PlayerKeys.video,
          offstage: PlayerDiagnostics.suppressVideoSurface || !playing,
          child: _surface,
        ),
      ),
      // Subtitle files, drawn over the picture rather than into it, so
      // the fit never reaches them - and in PiP as well. Lifted over the
      // controls while those are up. In a window of its own the film has
      // them by itself ([OsdPlayerView]).
      if (playing && !view.engine.controlsDrawnByEngine)
        _sideCarSubtitles(view, alone: alone),
      _backdrop(view, shown: starting),
      // Everything before a picture: getting links, checking them,
      // opening one - the playing stage begins with an empty surface -
      // and the dead end when none of them played. Keyed, so the view
      // is one element across all of it: the player is inserted
      // beneath it as opening begins, and unkeyed it would be rebuilt
      // there with its list back at the top.
      if (starting)
        RestingUnseen(
          key: const Key('startup-rest'),
          isAway: _session.isAppAway,
          child: OpeningLock(
            ui: _ui,
            device: view.capabilities.form.device,
            inPip: view.appInPip,
            child: PlayerStartup(
              view: view,
              controller: _controller,
              onBack: _handleBack,
              locked: _ui.locked,
              logo: widget.logo,
            ),
          ),
        ),
      // The one thing that is said there while a film plays, or is about
      // to.
      if (alone && playing)
        PlayerWaitSign(
          device: view.capabilities.form.device,
          playback: _playback,
          pictured: view.pictureUp,
          offline: view.offline,
          notice: view.notice,
        ),
      // At PiP size the frame is about a sixth of the screen: bars,
      // scrims and gesture layers are an unreadable smear over most of
      // it, and there is nothing there to tap them with anyway.
      //
      // In a window of its own the film has them by itself, and the
      // line that says what is tried between two videos.
      if (view.engine.controlsDrawnByEngine || pictured)
        // What is shared with the app's other screens, as a setting's row
        // in the panel, says here what it has to say.
        NfToastRelay(
          toasts: _overFilmToasts,
          child: view.engine.controlsDrawnByEngine
              ? OsdPlayerView(
                  key: _overOsd,
                  controller: _controller,
                  ui: _ui,
                  onControls: _onControls,
                )
              : PlayerOverFilm(
                  key: _overFilm,
                  view: view,
                  controller: _controller,
                  ui: _ui,
                  onControls: _onControls,
                  running: _running,
                ),
        ),
      // Over every stage, but for a picture of the size of a card.
      if (!alone)
        PlayerToasts(
          key: const Key('player-toasts'),
          device: view.capabilities.form.device,
          toasts: _toasts,
          starting: starting,
          mode: _hasControls(view, alone: alone)
              ? _ui.shown
              : const AlwaysStoppedAnimation(ChromeMode.hidden),
          unlockUp: _ui.unlockUp,
          panelUp: _ui.panelUp,
          cornerAt: _ui.cornerAt,
        ),
    ],
  );

  /// Whether there are bars over this picture, when they are up.
  bool _hasControls(PlayerViewState view, {required bool alone}) =>
      !alone && view.pictureUp && view.ended == null;

  /// Under all that is said before the film's first picture, and gone after it.
  Widget _backdrop(PlayerViewState view, {required bool shown}) => Consumer(
    key: const Key('player-backdrop'),
    builder: (context, ref, _) => PlayerBackdrop(
      device: view.capabilities.form.device,
      picture: widget.picture,
      url: view.item.backdropImageUrl,
      // Under a film with a window of its own it stays: it is what is seen as
      // that window comes and goes.
      shown: shown || view.engine.controlsDrawnByEngine,
      weak: ref.watch(deviceFactsProvider.select((facts) => facts.isWeak)),
    ),
  );

  Widget _sideCarSubtitles(PlayerViewState view, {required bool alone}) {
    final hasControls = _hasControls(view, alone: alone);
    return Consumer(
      builder: (context, ref, _) {
        final settings =
            ref.watch(playerSettingsProvider).asData?.value ??
            const PlayerSettings();
        final weak = ref.watch(
          deviceFactsProvider.select((facts) => facts.isWeak),
        );
        return ListenableBuilder(
          listenable: Listenable.merge([
            _ui.shown,
            _ui.unlockUp,
            _ui.panelUp,
            _ui.cardAt,
          ]),
          builder: (context, _) {
            final (:bottom, :between, :covered) = hasControls
                ? _linesClear(context, view, settings)
                : (bottom: 0.0, between: null, covered: EdgeInsets.zero);
            final titled = hasControls && _ui.shown.value != ChromeMode.hidden;
            return PlayerSubtitles(
              device: view.capabilities.form.device,
              playback: _playback,
              files: _session.tracks.sideCars,
              settings: settings,
              weak: weak,
              topInset: titled ? _titleHeight(context, view) : 0,
              bottomInset: bottom,
              between: between,
              covered: covered,
            );
          },
        );
      },
    );
  }

  /// How much larger than its own size the player is drawn.
  static double _scale(BuildContext context, PlayerViewState view) =>
      tvLookScale(
        MediaQuery.sizeOf(context),
        device: view.capabilities.form.device,
        platform: defaultTargetPlatform,
      );

  /// Where the options panel stands. The keyboard doesn't count: the film
  /// wouldn't stay in its place.
  static PanelMetrics _panel(BuildContext context, PlayerViewState view) {
    final scale = _scale(context, view);
    return PanelMetrics(
      device: view.capabilities.form.device,
      // All of it, also what the film leaves to others beside it.
      window:
          (MediaQuery.sizeOf(context) + Offset(PartyRoom.takenOf(context), 0)) /
          scale,
      safeArea: MediaQuery.viewPaddingOf(context) / scale,
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
  }

  /// What the options panel covers. On a phone held upright, where it comes from
  /// below, the film stands above it: in the middle it would be hidden.
  static EdgeInsets _panelRoom(BuildContext context, PlayerViewState view) {
    final panel = _panel(context, view);
    final size = panel.size * _scale(context, view);
    if (panel.fromBelow) return EdgeInsets.only(bottom: size.height);
    final width = math.max(0.0, size.width - PartyRoom.takenOf(context));
    return panel.rtl
        ? EdgeInsets.only(left: width)
        : EdgeInsets.only(right: width);
  }

  /// The bars in this window, as large as they are before they are drawn larger.
  static PlayerMetrics _metrics(BuildContext context, PlayerViewState view) {
    final scale = _scale(context, view);
    return PlayerMetrics(
      device: view.capabilities.form.device,
      window: MediaQuery.sizeOf(context) / scale,
      safeArea: MediaQuery.viewPaddingOf(context) / scale,
      textScaler: MediaQuery.textScalerOf(context),
    );
  }

  /// How much of the upper edge the title takes, drawn larger or not.
  double _titleHeight(BuildContext context, PlayerViewState view) =>
      SmallWindow.holds(MediaQuery.sizeOf(context))
      ? 0
      : _metrics(context, view).titleBand.bottom * _scale(context, view);

  /// What the discs leave the lines of the film while they are up. They go with
  /// the title, and the seek bar alone comes without them.
  LinesRoom? _linesRoom(BuildContext context, PlayerViewState view) =>
      _ui.shown.value != ChromeMode.full ||
          SmallWindow.holds(MediaQuery.sizeOf(context))
      ? null
      : _metrics(context, view).linesRoom;

  /// What the lines of the film keep clear of: the bars at the lower edge, the
  /// discs, and what the options panel covers, or the card of the next episode.
  ({double bottom, LinesRoom? between, EdgeInsets covered}) _linesClear(
    BuildContext context,
    PlayerViewState view,
    PlayerSettings settings,
  ) {
    final bars = _lowerEdge(context, view);
    final between = _linesRoom(context, view);
    if (_ui.panelUp.value) {
      return (
        bottom: bars,
        between: between,
        covered: _panelRoom(context, view),
      );
    }
    final card = _ui.cardAt.value;
    if (card == null) {
      return (bottom: bars, between: between, covered: EdgeInsets.zero);
    }
    final scale = _scale(context, view);
    final metrics = _metrics(context, view);
    final clear = metrics.linesBeside(
      card,
      lines: metrics.roomOf((
        settings: settings,
        byEngine:
            _session.tracks.sideCars.active == null &&
            _playback.capabilities.rendersTextSubtitles,
      ))!,
      bars: bars / scale,
      discsUp: _ui.shown.value == ChromeMode.full,
    );
    return (
      bottom: clear.bars * scale,
      between: clear.between,
      covered: EdgeInsets.only(
        left: clear.left * scale,
        right: clear.right * scale,
      ),
    );
  }

  /// How much of the lower edge the bars take, or the chip that unlocks.
  double _lowerEdge(BuildContext context, PlayerViewState view) {
    final device = view.capabilities.form.device;
    final window = MediaQuery.sizeOf(context);
    if (SmallWindow.holds(window)) return 0;
    final safeArea = MediaQuery.viewPaddingOf(context);
    if (_ui.unlockUp.value) {
      return PlayerMetrics(
        device: device,
        window: window,
        safeArea: safeArea,
      ).unlockRoom;
    }
    if (_ui.shown.value == ChromeMode.hidden) return 0;
    return playerBarsHeight(
      window,
      device: device,
      platform: defaultTargetPlatform,
      safeArea: safeArea,
      textScaler: MediaQuery.textScalerOf(context),
    );
  }
}

/// Tells whether another page lies over the one it is on. A widget of its own:
/// [child] doesn't build again for it, and the screen would.
class _PageWatch extends StatefulWidget {
  const _PageWatch({required this.onCovered, required this.child});

  final void Function({required bool covered}) onCovered;
  final Widget child;

  @override
  State<_PageWatch> createState() => _PageWatchState();
}

class _PageWatchState extends State<_PageWatch> {
  ModalRoute<Object?>? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page = ModalRoute.of(context);
    // The view state never changes while something is being built from it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _tell());
  }

  void _tell() {
    final page = _page;
    if (!mounted || page == null) return;
    widget.onCovered(covered: page.isActive && !page.isCurrent);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
