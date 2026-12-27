import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'browser.dart';
import 'events.dart';
import 'messages.g.dart';

const _viewType = 'dev.akash.challenge_browser/page';

/// Shows [browser]'s page in the widget tree, as it is: shown pages aren't reloaded, so a person
/// continues whatever the page was doing.
///
/// Keyboard and D-pad focus treat the page as one control: Tab, Shift+Tab and the arrow keys move
/// into it like any other, and back out of it when they reach its edge.
///
/// Android, iOS and macOS show the page as a platform view. Windows and Linux have none, so the
/// page's own window is placed over this widget's rectangle: draw nothing over it there. Under Wayland the
/// app's picture lies over that window, and this widget leaves a hole in it; what the app draws there would
/// show, but a click on it goes to the page.
class ChallengeBrowserView extends StatefulWidget {
  const ChallengeBrowserView({
    super.key,
    required this.browser,
    this.autofocus = false,
    this.dpadInTabOrder = false,
    this.gestureRecognizers = const <Factory<OneSequenceGestureRecognizer>>{},
    this.ground,
  });

  final ChallengeBrowser browser;

  /// Moves focus into the page once it shows: on a TV, the D-pad then starts inside the page.
  final bool autofocus;

  /// Android: the D-pad moves through the page's controls in their focus order, as Tab and
  /// Shift+Tab do, instead of to the nearest control in its direction. Movement by position skips
  /// controls inside a closed shadow root, such as Cloudflare's checkbox; it suits pages laid out as
  /// grids, and games that read the arrow keys themselves.
  final bool dpadInTabOrder;

  /// The gestures the page takes for itself, as a platform view's: none by default. Inside a scroll view, an
  /// [EagerGestureRecognizer] lets the page scroll itself.
  final Set<Factory<OneSequenceGestureRecognizer>> gestureRecognizers;

  /// What shows in place of the page until it has painted something, for three seconds at most: every engine
  /// shows white until then. The page is there all the while, at its size, and takes keys; a touch or click
  /// shows it, except on Windows, where the page gets it. Null shows it as it is.
  final Color? ground;

  @override
  State<ChallengeBrowserView> createState() => _ChallengeBrowserViewState();
}

class _ChallengeBrowserViewState extends State<ChallengeBrowserView> {
  static final PageHostApi _host = PageHostApi();

  late final FocusNode _desktopFocus = FocusNode(debugLabel: 'ChallengeBrowserView');

  /// Not a stop of its own: it hears focus arriving anywhere inside, platform view or not.
  late final FocusNode _around = FocusNode(canRequestFocus: false, skipTraversal: true);
  StreamSubscription<BrowserEvent>? _events;

  /// Which way focus was travelling: set from the last key, so a page entered with Shift+Tab or
  /// D-pad up starts at its last control.
  bool _forward = true;

  /// When the page last took focus by itself, from a touch or click: Flutter's focus follows it
  /// there, and mustn't move the page's own focus back to its first control.
  DateTime _pageFocusedAt = DateTime(0);

  /// The page has the keyboard. Flutter then gets only the keys the page passes on, or none.
  bool _inPage = false;

  /// Flutter's focus was on the page as another app came in front: a desktop parks that focus then, and
  /// gives it back after. The page goes on where it was, so that a password copied from elsewhere goes
  /// into the field the person left.
  bool _wasIn = false;

  /// The pages that have painted something.
  static final Expando<bool> _painted = Expando();

  static const _painting =
      '(performance.getEntriesByType("paint").length > 0 || '
      'document.readyState === "complete" && !!document.body && document.body.childNodes.length > 0)';

  static const _paintedScript = 'String($_painting)';

  /// The same for Apple's WebKit, which notes a paint before it is on the screen: up to half a second of white
  /// came between on a busy simulator. It begins the next frame only once the last one is on the screen, and the
  /// first of the two here may still be the one that paints. Its mark is in the isolated world, where the page
  /// can't see it.
  static const _onScreenScript =
      '(() => {'
      'if (!$_painting) return "false";'
      'if (window.__cbOnScreen === undefined) {'
      'window.__cbOnScreen = false;'
      'requestAnimationFrame(() => requestAnimationFrame(() => { window.__cbOnScreen = true; }));'
      '}'
      'return String(window.__cbOnScreen);'
      '})()';

  /// The page that [ChallengeBrowserView.ground] shows in place of.
  ChallengeBrowser? _covered;

  /// The next look at whether it has painted something, and the longest it is waited for.
  Timer? _look;
  Timer? _limit;

  static bool get _isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_noteDirection);
    _listen();
    _cover();
    if (widget.autofocus) WidgetsBinding.instance.addPostFrameCallback((_) => _autofocus(60));
  }

  @override
  void didUpdateWidget(ChallengeBrowserView old) {
    super.didUpdateWidget(old);
    if (old.browser != widget.browser) _listen();
    if (old.browser != widget.browser || old.ground != widget.ground) {
      _uncover();
      _cover();
    }
  }

  static bool get _hasOwnWindow => switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  /// Whether what is drawn in the page's place is seen: Windows has the page's window over it, whose own ground
  /// it is there. Linux leaves its window unseen until then.
  static bool get _coverIsSeen => defaultTargetPlatform != TargetPlatform.windows;

  /// Shows [ChallengeBrowserView.ground] until the page has painted something.
  void _cover() {
    final browser = widget.browser;
    final ground = widget.ground;
    if (ground == null || browser.isDisposed || _painted[browser] == true) return;
    _covered = browser;
    _limit = Timer(const Duration(seconds: 3), _showPage);
    if (_hasOwnWindow) _host.setGround(browser.id, ground.toARGB32()).ignore();
    _lookSoon(browser);
  }

  void _lookSoon(ChallengeBrowser browser) {
    Timer? look;
    look = _look = Timer(const Duration(milliseconds: 50), () async {
      final painted = await _hasPainted(browser);
      if (look != _look) return;
      painted ? _showPage() : _lookSoon(browser);
    });
  }

  /// Whether what [browser]'s page has painted can be seen. An engine that can't tell counts from the end of its loading;
  /// the empty page before the first is none. Asked where the page can't notice, if the engine has such a place.
  static Future<bool> _hasPainted(ChallengeBrowser browser) async {
    if (browser.isDisposed) return false;
    // A page that waits in a dialog of its own answers nothing.
    const wait = Duration(milliseconds: 500);
    final script = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => _onScreenScript,
      _ => _paintedScript,
    };
    try {
      final answer = (await ChallengeBrowser.capabilities()).isolatedWorlds
          ? await browser.evaluateIsolated(script, timeout: wait)
          : await browser.evaluate(script, timeout: wait);
      return answer.contains('true');
    } catch (_) {
      return false;
    }
  }

  /// The page as it is from now on, and whenever it is shown again.
  void _showPage() {
    if (_covered case final browser?) _painted[browser] = true;
    setState(_uncover);
  }

  /// [ChallengeBrowserView.ground] goes. A page of its own window has white again: many pages count on that.
  void _uncover() {
    _look?.cancel();
    _limit?.cancel();
    _look = _limit = null;
    final browser = _covered;
    _covered = null;
    if (_hasOwnWindow && browser != null && !browser.isDisposed) _host.setGround(browser.id, null).ignore();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_noteDirection);
    _events?.cancel();
    _uncover();
    _desktopFocus.dispose();
    _around.dispose();
    super.dispose();
  }

  /// Moves Flutter's focus onto the page, and with it the page's own: the same way Tab would, after
  /// any platform view has its focus node, which it makes once its native view exists. Tries for up
  /// to [frames] frames.
  void _autofocus(int frames) {
    if (!mounted || widget.browser.isDisposed) return;
    final node = _around.descendants.where((node) => node.canRequestFocus).firstOrNull;
    if (node != null) return node.requestFocus();
    if (frames > 0) WidgetsBinding.instance.addPostFrameCallback((_) => _autofocus(frames - 1));
  }

  void _listen() {
    _events?.cancel();
    _events = widget.browser.events.listen((event) {
      switch (event) {
        case FocusExit(:final direction):
          _inPage = false;
          _leave(direction);
        case PageFocused():
          _inPage = true;
          _follow();
        case PageBlurred():
          _inPage = false;
        default:
      }
    });
  }

  bool _noteDirection(KeyEvent event) {
    if (event is KeyDownEvent) {
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.tab) {
        _forward = !HardwareKeyboard.instance.isShiftPressed;
      } else if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowLeft) {
        _forward = false;
      } else if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowRight) {
        _forward = true;
      } else {
        return false;
      }
      // Whoever moves by keys comes in anew, at the page's edge.
      _wasIn = false;
    }
    return false;
  }

  void _onFocusChange(bool focused) {
    if (widget.browser.isDisposed) return;
    if (!focused) {
      final manager = FocusManager.instance;
      _wasIn = _isDesktop && manager.primaryFocus == manager.rootScope;
      // Flutter's focus moved elsewhere, by a click on another control or by the app: so do the keys. A page
      // that lost them by itself as the app went would still take them again as it comes back.
      if (_inPage || _wasIn) _host.blur(widget.browser.id);
      _inPage = false;
      return;
    }
    _inPage = true;
    if (_wasIn) {
      _wasIn = false;
      // Not before the next frame: Flutter's own view asks for the keyboard as its focus comes back.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _around.hasFocus && !widget.browser.isDisposed) _host.refocus(widget.browser.id);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    // A touch or click already put focus in the page, where the person wants it.
    if (DateTime.now().difference(_pageFocusedAt) < const Duration(milliseconds: 500)) return;
    _host.focus(widget.browser.id, _forward);
  }

  /// The page took focus from a click that Flutter didn't see: Flutter's focus moves onto the page,
  /// so Tab carries on from there.
  void _follow() {
    if (_around.hasFocus) return;
    _pageFocusedAt = DateTime.now();
    _around.descendants.where((node) => node.canRequestFocus).firstOrNull?.requestFocus();
  }

  /// Keys go to the page while it has the keyboard. Flutter sees them first on Android, and the keys a
  /// page passes on elsewhere; its Tab, arrow, Enter and Space shortcuts would otherwise act instead
  /// of the page's own controls. The page reports where focus leaves it ([FocusExit]). Escape stays
  /// with Flutter, to close what shows the page.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) =>
      !_inPage || event.logicalKey == LogicalKeyboardKey.escape
      ? KeyEventResult.ignored
      : KeyEventResult.skipRemainingHandlers;

  /// The page has no more controls in [direction]: Flutter's focus moves on from here.
  void _leave(FocusDirection direction) {
    final node = FocusManager.instance.primaryFocus;
    if (node == null || !mounted) return;
    switch (direction) {
      case FocusDirection.forward:
        node.nextFocus();
      case FocusDirection.backward:
        node.previousFocus();
      case FocusDirection.up:
        node.focusInDirection(TraversalDirection.up);
      case FocusDirection.down:
        node.focusInDirection(TraversalDirection.down);
      case FocusDirection.left:
        node.focusInDirection(TraversalDirection.left);
      case FocusDirection.right:
        node.focusInDirection(TraversalDirection.right);
    }
  }

  @override
  Widget build(BuildContext context) {
    final params = <String, Object?>{'pageId': widget.browser.id};
    final Widget page = switch (defaultTargetPlatform) {
      TargetPlatform.android => PlatformViewLink(
        viewType: _viewType,
        surfaceFactory: (context, controller) => AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: widget.gestureRecognizers,
          hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        ),
        // Hybrid composition: the page is a real view in the window, so the D-pad, accessibility
        // services and text input reach it as they would any Android view.
        onCreatePlatformView: (params) =>
            PlatformViewsService.initExpensiveAndroidView(
                id: params.id,
                viewType: _viewType,
                layoutDirection: Directionality.of(context),
                creationParams: {'pageId': widget.browser.id, 'dpadInTabOrder': widget.dpadInTabOrder},
                creationParamsCodec: const StandardMessageCodec(),
                onFocus: () => params.onFocusChanged(true),
              )
              ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
              ..create(),
      ),
      TargetPlatform.iOS => UiKitView(
        viewType: _viewType,
        gestureRecognizers: widget.gestureRecognizers,
        creationParams: params,
        creationParamsCodec: const StandardMessageCodec(),
      ),
      TargetPlatform.macOS => AppKitView(
        viewType: _viewType,
        gestureRecognizers: widget.gestureRecognizers,
        creationParams: params,
        creationParamsCodec: const StandardMessageCodec(),
      ),
      _ => Focus(
        focusNode: _desktopFocus,
        child: _PageFrame(browser: widget.browser),
      ),
    };
    return Focus(
      focusNode: _around,
      onFocusChange: _onFocusChange,
      onKeyEvent: _onKeyEvent,
      child: Listener(
        onPointerDown: (_) {
          _pageFocusedAt = DateTime.now();
          if (_covered == null) return;
          _showPage();
          // Linux gives such a click to Flutter's view, and the keys with it: they go back to the page.
          if (_hasOwnWindow && _around.hasFocus) _host.refocus(widget.browser.id);
        },
        child: widget.ground == null || !_coverIsSeen
            ? page
            : Stack(
                fit: StackFit.expand,
                children: [
                  page,
                  if (_covered != null) IgnorePointer(child: ColoredBox(color: widget.ground!)),
                ],
              ),
      ),
    );
  }
}

/// Whether Flutter's picture lies over the pages' windows, or null for what the process's environment says
/// ([isWaylandEnvironment]). A test that sets it puts it back.
@visibleForTesting
bool? debugPictureOnTop;

final bool _wayland = isWaylandEnvironment(Platform.environment);

/// On Linux under Wayland the engine puts Flutter's picture over everything GTK draws in the window (its
/// fl_view_renderer_subsurface.cc); under X11 it is drawn with the rest, below the pages.
bool get _pictureOnTop => defaultTargetPlatform == TargetPlatform.linux && (debugPictureOnTop ?? _wayland);

/// Whether GTK 3 picks Wayland in [environment]: `WAYLAND_DISPLAY` is set, and `GDK_BACKEND`, a list it tries
/// in order, doesn't put `x11` first.
@visibleForTesting
bool isWaylandEnvironment(Map<String, String> environment) =>
    (environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty &&
    (environment['GDK_BACKEND'] ?? '').split(',').first.trim() != 'x11';

/// Windows and Linux: places the page's own window over this widget's rectangle, and hides it when
/// the widget goes.
class _PageFrame extends LeafRenderObjectWidget {
  const _PageFrame({required this.browser});

  final ChallengeBrowser browser;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPageFrame(browser);

  @override
  void updateRenderObject(BuildContext context, _RenderPageFrame renderObject) => renderObject.browser = browser;
}

class _RenderPageFrame extends RenderBox {
  _RenderPageFrame(this._browser);

  static final PageHostApi _host = PageHostApi();

  ChallengeBrowser _browser;
  Rect? _sent;
  bool _scheduled = false;

  set browser(ChallengeBrowser value) {
    if (value == _browser) return;
    _hide();
    _browser = value;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = localToGlobal(Offset.zero) & size;
    // The page's window covers this rectangle, so nothing is painted here. Where Flutter's picture lies over that
    // window, it has a hole for it, once the page is there: on whole pixels, as the window is.
    if (_sent != null && !_browser.isDisposed && _pictureOnTop) {
      final hole = Rect.fromLTRB(
        rect.left.roundToDouble(),
        rect.top.roundToDouble(),
        rect.right.roundToDouble(),
        rect.bottom.roundToDouble(),
      );
      context.canvas.drawRect(hole.shift(offset - rect.topLeft), Paint()..blendMode = BlendMode.clear);
    }
    // Where it is in the view only settles during paint, so it is sent after the frame. Another frame follows until
    // it stays where it is: a dialog that still grows moves it without painting it again.
    if (rect == _sent || _scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!attached || _browser.isDisposed) return;
      final now = localToGlobal(Offset.zero) & size;
      if (now == _sent) return;
      _sent = now;
      _host.setFrame(_browser.id, PageFrame(left: now.left, top: now.top, width: now.width, height: now.height));
      markNeedsPaint();
    });
  }

  @override
  void detach() {
    _hide();
    super.detach();
  }

  void _hide() {
    if (_sent == null) return;
    _sent = null;
    if (!_browser.isDisposed) _host.setFrame(_browser.id, null);
  }
}
