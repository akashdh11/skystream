import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart'
    show ChangeNotifier, defaultTargetPlatform, kDebugMode;
import 'package:material_ui/material_ui.dart' show Theme, Tooltip;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfColors, NfMotion, NfToastClearance;
import 'package:skystream/app/shell/desktop_platform.dart';
import 'package:skystream/app/shell/shell_bar_backing.dart' show barBacking;
import 'package:skystream/common/desktop/full_screen_window.dart';
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:window_manager/window_manager.dart'
    show ResizeEdge, WindowListener, windowManager;

/// How tall the invisible band at the top of a window in full screen is: where a
/// pointer must rest to bring the strip.
const double _bandHeight = 8;

/// How long a pointer must rest in the band before the strip comes. A pointer
/// that passes through the band, to a top pill or a page's header below it, is
/// gone sooner (1E Ruling 56).
const Duration _restToOpen = Duration(milliseconds: 300);

/// How far the window's upper edge reaches into the strip on Windows, and how wide
/// a corner of it is.
const double _edgeHeight = 5;
const double _cornerWidth = 16;

/// How long the buttons that come take to fade in. Reduce Motion shows them at
/// once.
const Duration _fadeIn = Duration(milliseconds: 150);

/// How long after a window event the window is asked again how it stands: long
/// enough for the window manager to finish the change that the event reports
/// (v2 waited as long).
const Duration _settle = Duration(milliseconds: 150);

/// What the window manager says of the window: whether it is maximised, full
/// screen, or always on top.
///
/// An event that names a change is believed at once, so that the strip goes with
/// the window that fills the screen and not after it. The window is asked as well,
/// 150 ms later: the window manager reports a change before the window has
/// finished making it, and what it answers then holds. A request to [refresh]
/// starts that wait over, so a burst of events costs one read.
///
/// Full screen it hears of from [fullScreenWindow] too, because Windows doesn't
/// always say it.
class _WindowState extends ChangeNotifier with WindowListener {
  _WindowState() {
    windowManager.addListener(this);
    fullScreenWindow.addListener(_fullScreenChanged);
    refresh();
  }

  bool isMaximized = false;
  bool isFullScreen = false;
  bool isAlwaysOnTop = false;

  /// The look at the window that is waiting for its 150 ms, if there is one.
  Timer? _waiting;

  /// Whether [dispose] has run. A look that has already asked the window and
  /// waits for the answers cannot be called back: it ends later, finds this
  /// set, and tells nobody.
  bool _disposed = false;

  /// Reads the window again in a moment. A look that is waiting is replaced, so
  /// a burst of events costs one look, 150 ms after the last of them.
  void refresh() {
    _waiting?.cancel();
    _waiting = Timer(_settle, () => unawaited(_read()));
  }

  /// Asks the window how it stands, and tells the listeners when that changed.
  /// Nothing awaits it, so a window manager that fails (a platform without the
  /// call, a window that is closing) is said in a debug build, as
  /// [_askWindow] says it, and the values of the last look stand.
  Future<void> _read() async {
    final List<bool> answers;
    try {
      answers = await Future.wait([
        windowManager.isMaximized(),
        windowManager.isFullScreen(),
        windowManager.isAlwaysOnTop(),
      ]);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('DesktopTitleBar: the look at the window failed: $error');
      }
      return;
    }
    final [maximized, fullScreen, alwaysOnTop] = answers;
    if (_disposed) return;
    _stands(
      maximized: maximized,
      fullScreen: fullScreen,
      alwaysOnTop: alwaysOnTop,
    );
  }

  void _stands({bool? maximized, bool? fullScreen, bool? alwaysOnTop}) {
    final before = (isMaximized, isFullScreen, isAlwaysOnTop);
    isMaximized = maximized ?? isMaximized;
    isFullScreen = fullScreen ?? isFullScreen;
    isAlwaysOnTop = alwaysOnTop ?? isAlwaysOnTop;
    if (before != (isMaximized, isFullScreen, isAlwaysOnTop)) notifyListeners();
  }

  /// A change that the app asked for is through.
  void _fullScreenChanged() {
    unawaited(_read());
    refresh();
  }

  @override
  void onWindowMaximize() {
    _stands(maximized: true);
    refresh();
  }

  @override
  void onWindowUnmaximize() {
    _stands(maximized: false);
    refresh();
  }

  @override
  void onWindowEnterFullScreen() {
    _stands(fullScreen: true);
    refresh();
  }

  @override
  void onWindowLeaveFullScreen() {
    _stands(fullScreen: false);
    refresh();
  }

  @override
  void dispose() {
    // A look that is waiting is cancelled here; one that is in flight ends by
    // itself, and [_disposed] stops it there.
    _disposed = true;
    _waiting?.cancel();
    fullScreenWindow.removeListener(_fullScreenChanged);
    windowManager.removeListener(this);
    super.dispose();
  }
}

/// Hands down what the [DesktopTitleBar] knows: the window's state and the pin to
/// the strip in its layer, and what the strip keeps clear to a page that takes the
/// view's own media ([DesktopTitleBar.keptClear]).
class _WindowScope extends InheritedWidget {
  const _WindowScope({
    required this.window,
    required this.kept,
    required this.onToggleAlwaysOnTop,
    required super.child,
  });

  final _WindowState window;

  /// How much the strip keeps clear at the window's top now.
  final double kept;

  /// What the pin does, when the bar above was given it
  /// ([DesktopTitleBar.onToggleAlwaysOnTop]).
  final Future<void> Function()? onToggleAlwaysOnTop;

  /// The nearest one, without following it.
  static _WindowScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_WindowScope>()!;

  static double keptOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WindowScope>()?.kept ?? 0;

  @override
  bool updateShouldNotify(_WindowScope oldWidget) => kept != oldWidget.kept;
}

/// Asks the window manager for [call], which is [what] in words, and lives with
/// a refusal. Nobody awaits a request of the bar's: a window manager that fails
/// (a platform without the call, a window that is closing) would raise its error
/// out of a tap or a key press with no one to catch it. In a debug build the
/// refusal is said, and the request does nothing.
Future<void> _askWindow(String what, Future<void> Function() call) async {
  try {
    await call();
  } catch (error) {
    if (kDebugMode) debugPrint('DesktopTitleBar: $what did nothing: $error');
  }
}

/// Asks for the other of full screen and a window, by the way that everybody
/// takes who changes that.
Future<void> _toggleFullScreen() async =>
    fullScreenWindow.put(fullScreen: !await fullScreenWindow.stands());

MediaQueryData _keepClear(MediaQueryData media, double kept) => kept == 0
    ? media
    : media.copyWith(
        padding: media.padding.copyWith(top: media.padding.top + kept),
        viewPadding: media.viewPadding.copyWith(
          top: media.viewPadding.top + kept,
        ),
      );

/// The title bar of the app's window on Windows and Linux, over the app: a strip
/// at its top with the window's own buttons in the corner (Appendix A §3; the
/// owner, 29 December 2026). [WindowStrip] has its measures.
///
/// - **Windows and Linux** lay the strip over [child]. Minimise, maximise or
///   restore, and close always stand in it. A pin and full screen come at their
///   start while the mouse is in the strip. The rest of it moves the window, and a
///   double click there maximises it. It has no ground of its own: a page that
///   runs under it has a shade there, as under a phone's status bar.
/// - **macOS** keeps its own title bar, and every other platform has none: they
///   get [child] as it is.
/// - **F11** toggles full screen on all three desktops.
///
/// The film has a window of its own, whose buttons the player draws. What shows of
/// the player in the app's, the screen while a film loads, has the strip as every
/// page does.
///
/// ## What the app below keeps clear
///
/// The strip is to the app what a phone's status bar is: as much more at the top of
/// `MediaQuery.viewPadding` and `padding`, for pages and overlays alike. A page
/// that takes the view's own media adds it with [keptClear]. A toast at the top,
/// whose host lies above this widget, keeps it clear too (`NfToastClearance`).
///
/// This file reads the media through `MediaQuery.of`, which is banned
/// everywhere else: the media is rebuilt whole, with two values changed.
///
/// ## Full screen
///
/// Nothing shows at rest, and nothing is kept clear. A mouse that rests for 300 ms
/// at the very top brings the strip over the page, which stays where it is, with
/// the button that leaves full screen beside the three: without it only F11 would.
/// It goes with the mouse. It has a shade of its own there, for it lies on
/// whatever the page shows.
///
/// ## What never changes
///
/// The widgets round [child] are the same whether the window is in full screen or
/// not: numbers change, never the shape of the tree. A wrapper that came and went
/// would remount [child], which is the whole app: its navigator, its pages and its
/// focus.
///
/// ## The layer
///
/// The strip lies in a layer of its own that is an `Overlay`, the size of the
/// window. The buttons have tooltips, which need an Overlay, and this widget sits
/// above the navigator and the Overlay that it makes; the layer gives them one
/// that reaches the whole window, so a tooltip has room below the strip. It takes
/// no pointer where the strip is not.
///
/// The strip is a pointer's. Its buttons take no focus, so the stops above the
/// navigator stay the toast host's alone.
///
/// ## The edge
///
/// A window that doesn't fill the screen has a fine line round it, so that it
/// doesn't run into a dark one behind it. Windows 11 draws that itself; on Windows
/// 10 and Linux it is drawn here ([drawsWindowEdge]).
///
/// On Windows the strip also has what resizes the window at its top, over the
/// buttons too, as in the system's own title bars: the window package takes the
/// system's whole border away there, and leaves it on the other sides.
///
/// ## The pin
///
/// The pin flips Stay on Top. With [onToggleAlwaysOnTop] it calls that, and
/// the app's chain gives it `AlwaysOnTop.toggle`, which sets the window and
/// saves the choice: start-up puts the window back to what is saved, so a pin
/// that only set the window would be undone, or redone, at the next launch.
/// Without it, as on the start-up failure screen, where no preferences opened,
/// the pin sets the window alone. Either way the strip then looks at the window
/// again, to show the result, and so it does when [isAlwaysOnTop] says that
/// somebody else has flipped it: Settings has a row for it. The strip knows
/// nothing of Riverpod.
class DesktopTitleBar extends StatefulWidget {
  const DesktopTitleBar({
    super.key,
    required this.child,
    this.onToggleAlwaysOnTop,
    this.isAlwaysOnTop = false,
  });

  /// The key of the strip: the box that is as high as it, or 8 dp in full screen
  /// while the strip is away.
  static const Key stripKey = ValueKey<String>('window-strip');

  /// The key of [button] in it.
  static Key keyOf(WindowButton button) =>
      ValueKey<String>('window-strip.${button.name}');

  /// The app: the navigator and what is around it.
  final Widget child;

  /// What the pin does in place of setting the window itself: flips Stay on
  /// Top, and saves it. Null sets the window alone.
  final Future<void> Function()? onToggleAlwaysOnTop;

  /// What is saved of Stay on Top. The pin shows the window, not this: a change
  /// only has the strip look at the window again.
  final bool isAlwaysOnTop;

  /// [child], a page whose media is the view's own (`MediaQuery.fromView`), with
  /// what the strip keeps clear in it. Where there is no strip it is [child], and
  /// reads nothing.
  static Widget keptClear({required Widget child}) => WindowStrip.here == null
      ? child
      : Builder(
          builder: (context) => MediaQuery(
            data: _keepClear(
              MediaQuery.of(context),
              _WindowScope.keptOf(context),
            ),
            child: child,
          ),
        );

  @override
  State<DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<DesktopTitleBar> {
  /// What the window is doing, on the two desktops that have a strip; null
  /// elsewhere.
  _WindowState? _window;

  /// Whether the F11 handler is registered. Kept apart from the platform
  /// because [dispose] must undo what [initState] did, whatever the platform
  /// says by then.
  bool _watchesF11 = false;

  @override
  void initState() {
    super.initState();
    if (isDesktopPlatform(defaultTargetPlatform)) {
      FocusManager.instance.addEarlyKeyEventHandler(_handleKey);
      _watchesF11 = true;
    }
    if (WindowStrip.here != null) {
      _window = _WindowState()..addListener(_changed);
    }
  }

  @override
  void didUpdateWidget(DesktopTitleBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isAlwaysOnTop != oldWidget.isAlwaysOnTop) _window?.refresh();
  }

  @override
  void dispose() {
    if (_watchesF11) {
      FocusManager.instance.removeEarlyKeyEventHandler(_handleKey);
    }
    _window?.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// F11 toggles full screen, before any focus has seen the key: a text field,
  /// a dialog or the player takes nothing of it.
  KeyEventResult _handleKey(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f11) {
      // A window manager that fails does not escape from the key press.
      unawaited(_askWindow('F11', _toggleFullScreen));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The strip, at the top of its layer. It is a constant so that the layer's one
  /// entry builds the same widget each time and is not updated.
  static const Widget _strip = Align(
    alignment: Alignment.topCenter,
    child: _Strip(),
  );

  @override
  Widget build(BuildContext context) {
    final window = _window;
    if (window == null) return widget.child;
    final kept = window.isFullScreen ? 0.0 : WindowStrip.here!.height;
    return _WindowScope(
      window: window,
      kept: kept,
      onToggleAlwaysOnTop: widget.onToggleAlwaysOnTop,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: _keepClear(MediaQuery.of(context), kept),
              child: NfToastClearance(top: kept, child: widget.child),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _Edge(
                  isDrawn:
                      drawsWindowEdge(defaultTargetPlatform) &&
                      !window.isMaximized &&
                      !window.isFullScreen,
                ),
              ),
            ),
          ),
          Positioned.fill(child: Overlay.wrap(child: _strip)),
        ],
      ),
    );
  }
}

/// The fine line round the window.
class _Edge extends CustomPainter {
  const _Edge({required this.isDrawn});

  final bool isDrawn;

  @override
  void paint(Canvas canvas, Size size) {
    if (!isDrawn) return;
    canvas.drawRect(
      (Offset.zero & size).deflate(WindowStrip.edgeWidth / 2),
      Paint()
        ..color = WindowStrip.edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = WindowStrip.edgeWidth,
    );
  }

  @override
  bool shouldRepaint(_Edge old) => old.isDrawn != isDrawn;
}

/// The strip itself: the window's buttons, and what moves the window beside them.
class _Strip extends StatefulWidget {
  const _Strip();

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> with SingleTickerProviderStateMixin {
  late final _WindowState _window = _WindowScope.of(context).window;

  /// The buttons that come with the mouse, and in full screen all of the strip.
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: _fadeIn,
  );

  /// Whether the mouse has brought what comes with it.
  bool _isOpen = false;

  /// The rest that brings the strip in full screen.
  Timer? _resting;

  @override
  void initState() {
    super.initState();
    _wasFullScreen = _window.isFullScreen;
    _window.addListener(_changed);
  }

  @override
  void dispose() {
    _resting?.cancel();
    _window.removeListener(_changed);
    _fade.dispose();
    super.dispose();
  }

  late bool _wasFullScreen;

  void _changed() => setState(() {
    // The mouse that pressed the button is still there as the window changes its
    // size, and what it brought is not to stay in its way.
    if (_wasFullScreen != _window.isFullScreen) _close();
    _wasFullScreen = _window.isFullScreen;
  });

  /// The mouse came into the strip, or moved in it. In full screen that starts the
  /// rest again.
  void _move(PointerEvent event) {
    // A second mouse coming over it changes nothing, nor does the fade start again.
    if (_isOpen) return;
    if (!_window.isFullScreen) return _open();
    _resting?.cancel();
    _resting = Timer(_restToOpen, _open);
  }

  void _open() {
    _resting?.cancel();
    _resting = null;
    setState(() => _isOpen = true);
    if (NfMotion.reduced(context)) {
      _fade.value = 1;
    } else {
      unawaited(_fade.forward(from: 0));
    }
  }

  void _close() {
    _resting?.cancel();
    _resting = null;
    _isOpen = false;
    _fade.value = 0;
  }

  /// Flips Stay on Top: through [DesktopTitleBar.onToggleAlwaysOnTop], which saves
  /// it too, and else by setting the window.
  Future<void> _togglePin() async {
    final toggle = _WindowScope.of(context).onToggleAlwaysOnTop;
    if (toggle != null) {
      await toggle();
    } else {
      await windowManager.setAlwaysOnTop(!_window.isAlwaysOnTop);
    }
    _window.refresh();
  }

  /// Maximises the window or restores it, by how it stands now and not by how the
  /// strip last read it. From full screen the way back is out of that.
  Future<void> _toggleMaximized() async {
    if (_window.isFullScreen) {
      return fullScreenWindow.put(fullScreen: false);
    }
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
    _window.refresh();
  }

  void _press(WindowButton button) => unawaited(
    _askWindow(button.name, switch (button) {
      WindowButton.pin => _togglePin,
      WindowButton.fullScreen => _toggleFullScreen,
      WindowButton.minimize => windowManager.minimize,
      WindowButton.maximize => _toggleMaximized,
      WindowButton.close => windowManager.close,
    }),
  );

  Set<WindowButton> get _shown => {
    if (_isOpen) ...{
      // Not where the desktop can't keep a window on top: Linux in a Wayland
      // session (W3's D4).
      if (!_window.isFullScreen &&
          !_window.isMaximized &&
          staysOnTopWorks(defaultTargetPlatform))
        WindowButton.pin,
      WindowButton.fullScreen,
    },
    ...WindowButton.always,
  };

  @override
  Widget build(BuildContext context) {
    final strip = WindowStrip.here!;
    final isAway = _window.isFullScreen && !_isOpen;
    return MouseRegion(
      onEnter: _move,
      onHover: _move,
      onExit: (_) => setState(_close),
      child: SizedBox(
        key: DesktopTitleBar.stripKey,
        width: double.infinity,
        height: isAway ? _bandHeight : strip.height,
        child: isAway ? null : _strip(context, strip),
      ),
    );
  }

  Widget _strip(BuildContext context, WindowStrip strip) {
    final isFullScreen = _window.isFullScreen;
    final moves = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: isFullScreen
          ? null
          : (_) =>
                unawaited(_askWindow('dragging', windowManager.startDragging)),
      onDoubleTap: () => _press(WindowButton.maximize),
    );
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: isFullScreen
                  ? FadeTransition(
                      opacity: _fade,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: barBacking(
                            Theme.of(context).extension<NfColors>()?.base ??
                                const Color(0xFF000000),
                          ),
                        ),
                        child: moves,
                      ),
                    )
                  : moves,
            ),
            for (final MapEntry(key: button, value: place)
                in strip
                    .placesIn(
                      box.maxWidth,
                      mirrored: Directionality.of(context) == TextDirection.rtl,
                      shown: _shown,
                    )
                    .entries)
              Positioned.fromRect(
                key: DesktopTitleBar.keyOf(button),
                rect: place.target,
                child: _button(
                  context,
                  strip,
                  button,
                  place,
                  comes: isFullScreen || !WindowButton.always.contains(button),
                ),
              ),
            if (defaultTargetPlatform == TargetPlatform.windows &&
                !_window.isMaximized &&
                !isFullScreen) ...const [
              Positioned(
                left: _cornerWidth,
                right: _cornerWidth,
                child: _UpperEdge(ResizeEdge.top, SystemMouseCursors.resizeUp),
              ),
              Positioned(
                left: 0,
                width: _cornerWidth,
                child: _UpperEdge(
                  ResizeEdge.topLeft,
                  SystemMouseCursors.resizeUpLeft,
                ),
              ),
              Positioned(
                right: 0,
                width: _cornerWidth,
                child: _UpperEdge(
                  ResizeEdge.topRight,
                  SystemMouseCursors.resizeUpRight,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _button(
    BuildContext context,
    WindowStrip strip,
    WindowButton button,
    WindowButtonPlace place, {
    required bool comes,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final isRestore = _window.isMaximized || _window.isFullScreen;
    final (label, isOn) = switch (button) {
      WindowButton.pin => (l10n.windowStayOnTop, _window.isAlwaysOnTop),
      WindowButton.fullScreen => (l10n.fullscreen, _window.isFullScreen),
      WindowButton.minimize => (l10n.windowMinimize, false),
      WindowButton.maximize => (
        isRestore ? l10n.windowRestore : l10n.windowMaximize,
        isRestore,
      ),
      WindowButton.close => (l10n.close, false),
    };
    final drawn = _WindowButton(
      strip: strip,
      button: button,
      face: place.face.shift(-place.target.topLeft),
      label: label,
      isOn: isOn,
      onPressed: () => _press(button),
    );
    return comes
        ? FadeTransition(
            opacity: _fade,
            alwaysIncludeSemantics: true,
            child: drawn,
          )
        : drawn;
  }
}

/// A part of the window's upper edge, which resizes the window. As the system has
/// it, a double click between the corners makes the window as high as the screen.
class _UpperEdge extends StatelessWidget {
  const _UpperEdge(this.edge, this.cursor);

  final ResizeEdge edge;
  final MouseCursor cursor;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: cursor,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onPanStart: (_) => unawaited(
        _askWindow('resizing', () => windowManager.startResizing(edge)),
      ),
      onDoubleTap: edge == ResizeEdge.top
          ? () => unawaited(
              _askWindow(
                'the full height',
                () => windowManager.maximize(vertically: true),
              ),
            )
          : null,
      child: const SizedBox(height: _edgeHeight),
    ),
  );
}

/// One of the window's buttons. It takes no focus: whoever has no pointer moves
/// the window by the system's own keys.
class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.strip,
    required this.button,
    required this.face,
    required this.label,
    required this.isOn,
    required this.onPressed,
  });

  final WindowStrip strip;
  final WindowButton button;

  /// Where it is drawn in its own box, which is what is pressed.
  final Rect face;
  final String label;
  final bool isOn;
  final VoidCallback onPressed;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  void _hover(bool isHovered) => setState(() => _isHovered = isHovered);

  void _down(bool isPressed) => setState(() => _isPressed = isPressed);

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: widget.label,
    // The other three do something once, and "maximise" changes its name.
    toggled: switch (widget.button) {
      WindowButton.pin || WindowButton.fullScreen => widget.isOn,
      _ => null,
    },
    child: Tooltip(
      message: widget.label,
      excludeFromSemantics: true,
      child: MouseRegion(
        onEnter: (_) => _hover(true),
        onExit: (_) => _hover(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _down(true),
          onTapUp: (_) => _down(false),
          onTapCancel: () => _down(false),
          onTap: widget.onPressed,
          child: CustomPaint(painter: _ButtonPainter(this)),
        ),
      ),
    ),
  );
}

class _ButtonPainter extends CustomPainter {
  _ButtonPainter(_WindowButtonState state)
    : _button = state.widget,
      _isHovered = state._isHovered,
      _isPressed = state._isPressed;

  final _WindowButton _button;
  final bool _isHovered;
  final bool _isPressed;

  @override
  void paint(Canvas canvas, Size size) => _button.strip.paint(
    canvas,
    _button.button,
    _button.face,
    isOn: _button.isOn,
    isHovered: _isHovered,
    isPressed: _isPressed,
  );

  @override
  bool shouldRepaint(_ButtonPainter old) =>
      old._button.strip != _button.strip ||
      old._button.button != _button.button ||
      old._button.face != _button.face ||
      old._button.isOn != _button.isOn ||
      old._isHovered != _isHovered ||
      old._isPressed != _isPressed;
}
