import 'dart:async' show StreamSubscription, unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfDialogSurface, NfSpinner, NfSpinnerSize;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamUiSession, CloudStreamUiWindow;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamPagesProvider;
import 'package:skystream/features/extensions/application/cloudstream_full_screen_device.dart';
import 'package:skystream/features/extensions/application/cloudstream_screen_controller.dart';
import 'package:skystream/features/extensions/application/cloudstream_screen_state.dart';
import 'package:skystream/features/extensions/presentation/cloudstream_window_view.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart'
    show notTakenTextOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Why a [CloudStreamScreen]'s overlay went, as its route's result.
enum CloudStreamScreenExit {
  /// The plugin's screen has ended, whoever ended it.
  ended,

  /// The windows ask for the other overlay: the full screen, or the form
  /// overlay. The same session goes on in it.
  switching,
}

/// The content of the window that shows a CloudStream plugin's screen (plan
/// 2F-10, D7; Rulings 2F-12, 2F-66 and 2F-71): `showCloudStreamScreen`'s. The
/// frame round it is the kit's (`showNfWindow`): the plugin's name, the button
/// that always stands, and Back (plan 6D-R10).
///
/// ## Which overlay
///
/// The full screen on a TV, where any window may hold a page, and elsewhere
/// while any of the windows asks for it ([fillsScreen]); the form overlay
/// otherwise. Each leaves as soon as the windows ask for the other one, unless
/// the screen was asked to close: what is on its way out keeps its frame.
///
/// ## What it shows
///
/// - **The top window**, drawn by [CloudStreamWindowView], and that window alone
///   (Ruling 2F-68): the windows under it take neither taps nor the focus, and
///   show again as they come back on top.
/// - **Where a window asks for the whole screen**, the topmost that does is the
///   base, in a scroll view of its own, clear of the system's bars; a base that
///   holds a page alone fills the room with it instead, the page taking the
///   D-pad (plan 2F-11; v2's `_Fill`). The windows above it are dialogs over
///   it: each a barrier, then the kit's dialog surface, and only the top one
///   takes taps and the focus (v2's `ExtensionFullScreen`). The base is never
///   built again while a dialog comes or goes, so what is in it keeps its
///   state, a field's typing or its page. None of them reaches over the frame's
///   button.
/// - **Over either**, while the last action failed, the failure in words
///   (`notTakenTextOf`), said as it comes. Until the first window comes, a
///   spinner says it is loading; once the screen has ended, nothing does.
///
/// ## What the full screen asks of the device
///
/// While a window has the whole screen, it asks the device for what its base
/// wants (Ruling 2F-72; v2's `FullScreenDevice`): the bars hidden, the screen
/// kept on when the base asks, and on an iPhone the orientation it asks for. It
/// asks again when that changes, and on a return from the background, and
/// gives it all back as it goes. The device is the app's
/// (`cloudStreamFullScreenDevicesProvider`); a window that doesn't ask for the
/// whole screen asks nothing.
///
/// ## How it closes
///
/// The ways out are the frame's (`CloudStreamScreenController`). In the full
/// screen, a desktop page's own × is Back too (`CloudStreamPages.backs`; plan
/// 2F-11). It leaves once the screen has ended, with
/// [CloudStreamScreenExit.ended], or as soon as the windows ask for the other
/// overlay, with [CloudStreamScreenExit.switching]. It goes at once from under
/// anything over it, such as a dropdown's menu, which goes with its dropdown.
class CloudStreamScreen extends ConsumerStatefulWidget {
  /// The content that shows [session], filling the window when [fullScreen].
  const CloudStreamScreen({
    super.key,
    required this.session,
    this.fullScreen = false,
  });

  /// The screen it shows.
  final CloudStreamUiSession session;

  /// Whether it is the full screen's content, and not the form overlay's.
  final bool fullScreen;

  /// Whether [windows] have the whole screen of a [device]: any that a TV shows
  /// (plan 6D-R10), and elsewhere when one of them asks for it (Ruling 2F-71).
  static bool fillsScreen(
    List<CloudStreamUiWindow> windows,
    DeviceClass device,
  ) => device == DeviceClass.tv || windows.any((window) => window.fullScreen);

  @override
  ConsumerState<CloudStreamScreen> createState() => _CloudStreamScreenState();
}

class _CloudStreamScreenState extends ConsumerState<CloudStreamScreen>
    with WidgetsBindingObserver {
  /// Whether it is on its way out: it leaves once.
  var _leaving = false;

  /// The route it is the content of.
  ModalRoute<Object?>? _route;

  /// The full screen's device, once it has asked it anything: from then on
  /// it owes the device one `leave`.
  CloudStreamFullScreenDevice? _device;

  /// Whether the device has been given back: it is, once.
  var _released = false;

  /// What the device was last asked for: the base, whether it keeps the
  /// screen on, and the orientations. Null while nothing is asked.
  String? _asked;

  /// The device's calls, one after another, as v2's were: a leave asked while
  /// an enter is on its way comes after it, or the enter's later steps would
  /// undo it.
  Future<void> _deviceCalls = Future<void>.value();

  /// The full screen's page's own close buttons, a desktop's: Back for this
  /// screen.
  StreamSubscription<int>? _pageBacks;

  CloudStreamScreenControllerProvider get _provider =>
      cloudStreamScreenControllerProvider(widget.session);

  @override
  void initState() {
    super.initState();
    if (widget.fullScreen) {
      WidgetsBinding.instance.addObserver(this);
      _pageBacks = ref
          .read(cloudStreamPagesProvider)
          .backs
          .where((session) => session == widget.session.id)
          .listen((_) => unawaited(_route?.navigator?.maybePop()));
    }
    // The screen may have ended, or its windows asked for the other overlay,
    // before this was built: no change will come for that.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _changed(ref.read(_provider));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the background, the bars, the screen-on and the orientation
    // are asked for again (v2's): the system may have given them back. Only
    // while a window asks for the full screen (v2's): a screen whose windows
    // have gone is ending, and asks nothing.
    if (state != AppLifecycleState.resumed || _device == null || _leaving) {
      return;
    }
    final current = ref.read(_provider);
    if (_baseOf(current.windows) == null) return;
    _asked = null;
    _askDevice(current);
  }

  @override
  void dispose() {
    if (widget.fullScreen) WidgetsBinding.instance.removeObserver(this);
    unawaited(_pageBacks?.cancel());
    // Every way out gives the device back, whatever the windows say now.
    _releaseDevice();
    super.dispose();
  }

  /// What a change of the screen calls for: leaving, and the device.
  void _changed(CloudStreamScreenState state) {
    _follow(state);
    _askDevice(state);
  }

  /// Whether [windows] ask for the other overlay than this one.
  bool _wantOther(List<CloudStreamUiWindow> windows) =>
      windows.isNotEmpty &&
      CloudStreamScreen.fillsScreen(windows, context.nf.device) !=
          widget.fullScreen;

  /// Leaves when [state] says that the screen has ended, or that its windows ask
  /// for the other overlay. The device is given back as it starts to leave.
  void _follow(CloudStreamScreenState state) {
    if (_leaving) return;
    final CloudStreamScreenExit exit;
    if (state.ended) {
      exit = CloudStreamScreenExit.ended;
    } else if (!state.closing && _wantOther(state.windows)) {
      exit = CloudStreamScreenExit.switching;
    } else {
      return;
    }
    _leaving = true;
    _releaseDevice();
    // Not in the middle of a build or a notification.
    WidgetsBinding.instance.addPostFrameCallback((_) => _leave(exit));
  }

  /// Gives the device back, once, if it was ever asked anything: on every
  /// way out (Ruling 2F-72; the re-review's N3).
  void _releaseDevice() {
    final device = _device;
    if (_released || device == null) return;
    _released = true;
    _toDevice(device.leave);
  }

  void _leave(CloudStreamScreenExit exit) {
    final route = _route;
    final navigator = route?.navigator;
    if (route == null || navigator == null || !route.isActive) return;
    if (route.isCurrent) {
      navigator.pop(exit);
    } else {
      navigator.removeRoute(route, exit);
    }
  }

  /// Asks the device for what the full screen's base wants, when it is not
  /// what was asked last (see [CloudStreamScreen]).
  void _askDevice(CloudStreamScreenState state) {
    if (!widget.fullScreen || _leaving || state.ended || !mounted) return;
    final base = _baseOf(state.windows);
    if (base == null) return;
    // An iPhone turns for the window; an iPad, the desktops and Android, where
    // the plugin asks the system itself, are left as they are.
    final iPhone =
        defaultTargetPlatform == TargetPlatform.iOS &&
        MediaQuery.sizeOf(context).shortestSide < 600;
    final orientations = iPhone
        ? cloudStreamOrientationsFor(base.orientation)
        : null;
    final asked =
        '${base.id}/${base.keepScreenOn}/'
        '${orientations?.map((orientation) => orientation.name).join('+')}';
    if (asked == _asked) return;
    _asked = asked;
    final device = _device ??= ref.read(cloudStreamFullScreenDevicesProvider)();
    _toDevice(
      () => device.enter(
        keepScreenOn: base.keepScreenOn,
        orientations: orientations,
      ),
    );
  }

  void _toDevice(Future<void> Function() call) {
    _deviceCalls = _deviceCalls.then((_) => call()).catchError((Object _) {});
  }

  /// The topmost window that asks for the full screen, or null for none.
  static CloudStreamUiWindow? _baseOf(List<CloudStreamUiWindow> windows) {
    final index = windows.lastIndexWhere((window) => window.fullScreen);
    return index < 0 ? null : windows[index];
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(_provider, (_, next) => _changed(next));
    final state = ref.watch(_provider);
    final windows = state.windows;
    final Widget body;
    if (windows.isEmpty) {
      // A screen that has ended has no window left, and nothing loads.
      body = state.ended ? const SizedBox.shrink() : const _Loading();
    } else if (_wantOther(windows) && (_leaving || !state.closing)) {
      // Windows that ask for the other overlay are that overlay's to draw:
      // this one is going, and draws none of them, so that no field of
      // theirs is in two overlays at once. Once the screen was asked to close
      // there is no other overlay, and this one draws what there is.
      body = const SizedBox.shrink();
    } else if (!widget.fullScreen) {
      body = _windowView(windows.last);
    } else if (_baseOf(windows) == null) {
      body = _scrolling(windows.last);
    } else {
      body = _overBase(windows);
    }
    // A screen that has ended takes nothing more.
    return IgnorePointer(
      ignoring: state.ended,
      child: Column(
        mainAxisSize: widget.fullScreen ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.fault case final fault?)
            _NotTaken(
              notTakenTextOf(
                AppLocalizations.of(context)!,
                fault,
                system: ExtensionSystem.cloudstream,
                words: state.words,
              ),
              inGutters: widget.fullScreen,
            ),
          if (widget.fullScreen) Expanded(child: body) else body,
        ],
      ),
    );
  }

  /// [window], drawn at its own size, or, when it [fill]s, in all the room there
  /// is.
  Widget _windowView(CloudStreamUiWindow window, {bool fill = false}) =>
      CloudStreamWindowView(
        key: ValueKey('cs.window.${window.id}'),
        window: window,
        session: widget.session,
        fill: fill,
      );

  /// [window] in the full screen, in a scroll view of its own: inside the page's
  /// gutters, and clear of the bar at the bottom.
  Widget _scrolling(CloudStreamUiWindow window) {
    final spacing = context.nf.spacing;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        spacing.gutter,
        spacing.s4,
        spacing.gutter,
        MediaQuery.paddingOf(context).bottom + spacing.s16,
      ),
      child: _windowView(window),
    );
  }

  /// The full screen's windows: the base, the topmost that asks for the full
  /// screen, filling the room in a scroll view of its own, or, when it holds a
  /// page alone, with that page (`CloudStreamWindowView.fills`), and each
  /// window above it a dialog over it (v2's `ExtensionFullScreen`).
  ///
  /// The base keeps its place, its wrappers and its key whatever comes over
  /// it, so it is never built again for a dialog. While one is over it, it
  /// takes neither taps nor the focus, and only the top dialog takes them.
  /// The windows have a semantics node of their own: a dialog's barrier hides
  /// the windows under it from a screen reader, and never the bar above.
  Widget _overBase(List<CloudStreamUiWindow> windows) {
    final tokens = context.nf;
    final safe = MediaQuery.paddingOf(context);
    final index = windows.lastIndexWhere((window) => window.fullScreen);
    final base = windows[index];
    final above = windows.sublist(index + 1);
    final covered = above.isNotEmpty;
    final scrim = tokens.colors.base.withValues(
      alpha: switch (tokens.device) {
        DeviceClass.tv => tokens.states.scrimTvAlert,
        DeviceClass.phone => tokens.states.scrimPhone,
        DeviceClass.tablet || DeviceClass.desktop => tokens.states.scrimLarge,
      },
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: covered,
            child: IgnorePointer(
              ignoring: covered,
              child: CloudStreamWindowView.fills(base)
                  ? Padding(
                      padding: EdgeInsets.only(bottom: safe.bottom),
                      child: _windowView(base, fill: true),
                    )
                  : _scrolling(base),
            ),
          ),
          for (final (i, dialog) in above.indexed) ...[
            ModalBarrier(
              key: ValueKey('cs.barrier.${dialog.id}'),
              dismissible: false,
              color: scrim,
            ),
            _Dialog(
              key: ValueKey('cs.dialog.${dialog.id}'),
              window: dialog,
              session: widget.session,
              active: i == above.length - 1,
            ),
          ],
        ],
      ),
    );
  }
}

/// What the screen shows until its first window comes.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(context.nf.spacing.s32),
    child: Center(
      child: NfSpinner(
        size: NfSpinnerSize.m,
        semanticLabel: AppLocalizations.of(context)!.loading,
      ),
    ),
  );
}

/// What the plugin's code didn't take, over its window.
class _NotTaken extends StatelessWidget {
  const _NotTaken(this.text, {required this.inGutters});

  final String text;

  /// Whether it keeps clear of the sides itself, as in the full screen.
  final bool inGutters;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: inGutters ? tokens.spacing.gutter : 0,
      ).copyWith(bottom: tokens.spacing.s12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: tokens.typography.caption.copyWith(
            color: tokens.colors.dangerText,
          ),
        ),
      ),
    );
  }
}

/// A window over the full screen's base: the kit's dialog surface in the
/// middle, holding it. Only the [active] one, the top, takes taps and the
/// focus.
class _Dialog extends StatelessWidget {
  const _Dialog({
    super.key,
    required this.window,
    required this.session,
    required this.active,
  });

  final CloudStreamUiWindow window;
  final CloudStreamUiSession session;
  final bool active;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all(context.nf.spacing.s24),
      child: ExcludeFocus(
        excluding: !active,
        child: IgnorePointer(
          ignoring: !active,
          child: NfDialogSurface(
            child: CloudStreamWindowView(
              key: ValueKey('cs.window.${window.id}'),
              window: window,
              session: session,
            ),
          ),
        ),
      ),
    ),
  );
}
