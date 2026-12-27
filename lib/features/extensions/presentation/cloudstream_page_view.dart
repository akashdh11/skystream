import 'dart:async' show StreamSubscription, scheduleMicrotask, unawaited;
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusStop, NfContext, NfSpinner, NfSpinnerSize;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamPageBrowser,
        CloudStreamPages,
        CloudStreamUiNode,
        CloudStreamUiSession;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamPagesProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The page a CloudStream plugin's window shows where its node is (plan 2F-11;
/// Rulings 2F-13, 2F-74 and 2F-75; v2's `ExtensionPageView`): usually a
/// sign-in page a person waits on.
///
/// ## Where the page comes from
///
/// - **On Android** it is the plugin's own WebView, which the engine lends to
///   the platform view `cs3_engine/page`, made with the screen's session, the
///   node and `keepFocus`, and puts back in its window when this goes. It is
///   drawn by hybrid composition, as v2 drew it: the page is a real view in
///   the window, so the D-pad, accessibility services and text input reach it
///   as they would any Android view.
/// - **On the desktops and iOS** it is the page the app opened for the node
///   in its own browser engine ([CloudStreamPages], the app's
///   `cloudStreamPagesProvider`), drawn with [ChallengeBrowserView]. Until
///   the page has opened a spinner says it is loading; a page that couldn't
///   open, or whose renderer went, says it can't be shown.
///
/// ## How it shows
///
/// - **Only while its window is the top one**: on Windows and Linux a page is
///   a window of its own, drawn over anything on top of it. The page itself is
///   kept meanwhile, and shows again as it was.
/// - **On Windows and Linux**, only while it lies wholly in the scroll area
///   it is in, which doesn't clip a window of its own; and every page steps
///   aside while SkyStream shows a page's dialog
///   (`showCloudStreamPageDialog`), which it would cover.
/// - **Its height** is half the screen's, between 300 and 440, and no more
///   than its scroll area leaves its window's own words and buttons
///   ([heightFor]); [fill] gives it all the room it is given instead, the
///   full-screen window's lone page. Its drags are its own: it scrolls itself.
/// - **In a window that asks for the whole screen** ([fullScreen]), the page
///   gets its plugin's toasts, and on a desktop its own ×, which is Back for
///   the screen (`CloudStreamPages.fullScreen`), though it opened before its
///   window asked.
///
/// ## Focus
///
/// The page is one control among its window's: the focus stop
/// `cs.node.<node>`, which the arrows and Tab reach as any other, and which
/// hands the focus to the page inside. On Android that tells the plugin's
/// WebView to take the keyboard and the D-pad
/// (`CloudStreamUiSession.focusPage`), entering at its first control when an
/// arrow or Tab brought the focus forward, at its last when one brought it
/// back, and where the page had it when no key did, as when a window over the
/// page closes. It gives them back when the app moves the focus away
/// (`blurPage`). The page says where the focus leaves it (`pageFocusExit`), and
/// the focus moves on that way. [autofocus] gives the page the focus as it
/// shows, and on Android keeps the D-pad and the keyboard in it (`keepFocus`):
/// Back is the way out of a full-screen page.
///
/// Nothing here logs: a page's address and what is in it are the plugin's and
/// the person's own.
class CloudStreamPageView extends ConsumerWidget {
  /// The page at [node] of [session]'s screen.
  const CloudStreamPageView({
    super.key,
    required this.session,
    required this.node,
    this.fill = false,
    this.autofocus = false,
    this.order,
    this.fullScreen = false,
    this.android,
    this.nativeWindow,
  });

  /// The screen it is in.
  final CloudStreamUiSession session;

  /// Its node.
  final CloudStreamUiNode node;

  /// Whether it takes all the room it is given, with no padding: the lone
  /// page of a full-screen window.
  final bool fill;

  /// Whether it takes the keyboard and the D-pad as it shows, and on Android
  /// keeps them: the lone page of a full-screen window.
  final bool autofocus;

  /// Its stop's place in the focus group around it, or null for none.
  final int? order;

  /// Whether its window asks for the whole screen.
  final bool fullScreen;

  /// Whether the engine is Android's, which lends the plugin's own WebView:
  /// [Platform.isAndroid] unless a test says.
  final bool? android;

  /// Whether the page is a window of its own over the app (Windows, Linux),
  /// which no scroll view clips: read off [defaultTargetPlatform], not the
  /// host, unless a test says, so a test sees the same page on every machine.
  final bool? nativeWindow;

  /// The page's height: half the screen's, between 300 and 440 logical
  /// pixels, and within [room] (the most the scroll area it is in may be
  /// tall) leaving room for its window's own words and buttons. When the room
  /// is short, never more than half of it: the rest scrolls the window by
  /// touch, which a page's own drags don't.
  static double heightFor(Size screen, {double? room}) {
    final height = (screen.height * 0.5).clamp(300.0, 440.0);
    if (room == null || !room.isFinite) return height;
    return math.min(height, math.max(room - _reserve, room / 2));
  }

  /// A page window's own words and buttons, about: a heading, a line, a row
  /// of buttons, and the paddings.
  static const _reserve = 180.0;

  /// The page scrolls itself: in a scroll view its drags are its own.
  static final _ownGestures = <Factory<OneSequenceGestureRecognizer>>{
    const Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Widget page;
    if (android ?? Platform.isAndroid) {
      page = _LentPage(
        session: session,
        node: node.id,
        onTop: _onTop,
        autofocus: autofocus,
        order: order,
      );
    } else {
      page = _JvmPage(
        pages: ref.watch(cloudStreamPagesProvider),
        session: session,
        node: node.id,
        onTop: _onTop,
        fullScreen: fullScreen,
        autofocus: autofocus,
        order: order,
        nativeWindow:
            nativeWindow ??
            (defaultTargetPlatform == TargetPlatform.windows ||
                defaultTargetPlatform == TargetPlatform.linux),
      );
    }
    return fill ? page : _PageBox(child: page);
  }

  /// Whether its window is the top one.
  bool get _onTop {
    final windows = session.windows;
    return windows.isNotEmpty && _holds(windows.last.root, node.id);
  }

  static bool _holds(CloudStreamUiNode root, int id) =>
      root.id == id || root.children.any((child) => _holds(child, id));
}

/// The room a page is given in a scroll area: [CloudStreamPageView.heightFor]
/// of the screen and of the most the scroll area may be tall, and 8 above and
/// below. It measures that room after the frame that follows each build, and
/// each change of the window's metrics: the soft keyboard coming or going
/// changes the room a sheet holds, and rebuilds nothing here, since the sheet
/// hands down what it holds as it was (v2's sheet gave the room as it changed).
class _PageBox extends StatefulWidget {
  const _PageBox({required this.child});

  final Widget child;

  @override
  State<_PageBox> createState() => _PageBoxState();
}

class _PageBoxState extends State<_PageBox> with WidgetsBindingObserver {
  /// The most the scroll area it is in may be tall, when it is in one.
  double? _room;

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

  /// The window's size or insets changed (the keyboard's among them): the
  /// room is measured again once the frame that lays them out is drawn.
  @override
  void didChangeMetrics() => _measureAfterFrame();

  void _measureAfterFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  /// The most the scroll area may be tall, which a change of the screen, of
  /// the keyboard or of what holds the page changes without telling it. Its
  /// bound, not its height: a sheet as tall as what it holds would otherwise
  /// shrink the page a little more each frame.
  void _measure() {
    if (!mounted) return;
    final area = Scrollable.maybeOf(
      context,
      axis: Axis.vertical,
    )?.context.findRenderObject();
    final room = area is RenderBox && area.hasSize
        ? area.constraints.maxHeight
        : null;
    if (room != _room) setState(() => _room = room);
  }

  @override
  Widget build(BuildContext context) {
    _measureAfterFrame();
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.nf.spacing.s8),
      child: SizedBox(
        height: CloudStreamPageView.heightFor(
          MediaQuery.sizeOf(context),
          room: _room,
        ),
        child: widget.child,
      ),
    );
  }
}

/// A page's place among its window's focus stops, `cs.node.<node>` (see
/// [CloudStreamPageView]): the arrows and Tab reach the page as one control,
/// and the stop hands the focus to the page inside, once there is one.
///
/// A Tab back out of the page lands on the stop, which comes before the page
/// in Tab order: the focus goes on past it, the way the page said it left.
mixin _PageStop<T extends StatefulWidget> on State<T> {
  /// The stop's node: it takes the focus for the page, and only while there is
  /// a page to give it to.
  late final FocusNode stop = FocusNode(debugLabel: 'cloudstream page')
    ..addListener(_stopChanged);

  /// Which way the focus is leaving the page, as the page said, until it has
  /// left.
  String? _exiting;

  bool _focusable = false;

  /// The page's node.
  int get pageNode;

  /// Whether the page takes the focus as it shows.
  bool get pageAutofocus;

  /// The stop's place in the focus group around it, or null for none.
  int? get pageOrder;

  /// The focus is leaving the page towards [direction], as the page said:
  /// heard until the next frame is drawn. The move the exit asks for lands in
  /// a microtask before that, so an exit that moved nothing is not taken for
  /// a later landing on the stop.
  void leaving(String direction) {
    _exiting = direction;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_exiting == direction) _exiting = null;
    });
  }

  void _stopChanged() {
    if (stop.hasPrimaryFocus) {
      final exiting = _exiting;
      _exiting = null;
      switch (exiting) {
        case 'backward':
          stop.previousFocus();
        case 'forward':
          stop.nextFocus();
        default:
          arrived();
          _enter(_enterFrames);
      }
    } else if (!stop.hasFocus) {
      // The focus has gone: so has the exit.
      _exiting = null;
    }
  }

  /// The focus has come to the stop, for the page.
  void arrived() {}

  /// How many frames the stop waits for its page's own focus node: a
  /// platform view makes one once its native view exists.
  static const _enterFrames = 60;

  /// Hands the focus to the page: its first node that takes focus, once there
  /// is one, for up to [frames] frames while the stop keeps the focus.
  void _enter(int frames) {
    if (!mounted || !stop.hasPrimaryFocus) return;
    for (final node in stop.descendants) {
      if (node.canRequestFocus) {
        node.requestFocus();
        return;
      }
    }
    if (frames > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _enter(frames - 1));
    }
  }

  /// The stop around [child], taking the focus only when [focusable]: when it
  /// turns so, a page that takes the focus as it shows takes it.
  Widget buildStop({required bool focusable, required Widget child}) {
    if (focusable && !_focusable && pageAutofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && stop.canRequestFocus) stop.requestFocus();
      });
    }
    _focusable = focusable;
    return FocusStop(
      id: 'cs.node.$pageNode',
      focusNode: stop,
      order: pageOrder,
      child: Focus(focusNode: stop, canRequestFocus: focusable, child: child),
    );
  }

  void disposeStop() {
    stop
      ..removeListener(_stopChanged)
      ..dispose();
  }
}

/// Android: the plugin's own WebView, lent to this platform view by the
/// cs3_engine plugin, which puts it back in its window when this goes (v2's
/// `_LentPage`).
class _LentPage extends StatefulWidget {
  const _LentPage({
    required this.session,
    required this.node,
    required this.onTop,
    required this.autofocus,
    required this.order,
  });

  final CloudStreamUiSession session;
  final int node;

  /// Whether its window is the top one: only then is the WebView lent.
  final bool onTop;

  /// The full-screen view's page: it takes the D-pad and the keyboard as it
  /// shows, and keeps them.
  final bool autofocus;

  final int? order;

  @override
  State<_LentPage> createState() => _LentPageState();
}

class _LentPageState extends State<_LentPage> with _PageStop<_LentPage> {
  static const _viewType = 'cs3_engine/page';

  /// Not a stop of its own: it hears focus arriving anywhere inside.
  final _around = FocusNode(canRequestFocus: false, skipTraversal: true);
  StreamSubscription<({int node, String direction})>? _exits;

  /// Whether the arrow or Tab that was just pressed goes forward, until the
  /// next frame is drawn: the focus it moves has arrived by then. Null with
  /// none.
  bool? _going;

  /// Whether the focus came to the stop forward; null when no key brought it.
  bool? _came;

  /// The page has the keyboard: Flutter's shortcuts leave its keys alone.
  bool _inPage = false;

  /// The page said that the focus leaves it, and it is moving: the page needs
  /// no word of it.
  bool _exitingPage = false;

  @override
  int get pageNode => widget.node;

  @override
  bool get pageAutofocus => widget.autofocus;

  @override
  int? get pageOrder => widget.order;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_noteDirection);
    _listen();
  }

  @override
  void didUpdateWidget(_LentPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session) || old.node != widget.node) {
      _listen();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_noteDirection);
    unawaited(_exits?.cancel());
    _around.dispose();
    disposeStop();
    super.dispose();
  }

  /// Hears where the focus leaves the page: it moves on that way.
  void _listen() {
    unawaited(_exits?.cancel());
    _exits = widget.session.pageExits
        .where((exit) => exit.node == widget.node)
        .listen((exit) {
          _exitingPage = true;
          leaving(exit.direction);
          _leave(exit.direction);
          // The focus has moved by then, if anything lies that way. Else the
          // page keeps it, and its keys.
          scheduleMicrotask(() => _exitingPage = false);
        });
  }

  bool _noteDirection(KeyEvent event) {
    // A key that is held moves the focus with each repeat.
    if (event is KeyUpEvent) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      _going = !HardwareKeyboard.instance.isShiftPressed;
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowLeft) {
      _going = false;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowRight) {
      _going = true;
    } else {
      _going = null;
    }
    if (_going != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _going = null);
    }
    return false;
  }

  @override
  void arrived() => _came = _going;

  void _onFocusChange(bool focused) {
    if (!focused) {
      if (_inPage && !_exitingPage) widget.session.blurPage(widget.node);
      _inPage = false;
      return;
    }
    _inPage = true;
    widget.session.focusPage(widget.node, forward: _came ?? _going);
    _came = null;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) =>
      !_inPage || event.logicalKey == LogicalKeyboardKey.escape
      ? KeyEventResult.ignored
      : KeyEventResult.skipRemainingHandlers;

  /// The focus moves on from the page towards [direction].
  void _leave(String direction) {
    final node = FocusManager.instance.primaryFocus;
    if (node == null || !mounted) return;
    switch (direction) {
      case 'backward':
        node.previousFocus();
      case 'up':
        node.focusInDirection(TraversalDirection.up);
      case 'down':
        node.focusInDirection(TraversalDirection.down);
      case 'left':
        node.focusInDirection(TraversalDirection.left);
      case 'right':
        node.focusInDirection(TraversalDirection.right);
      default:
        node.nextFocus();
    }
  }

  @override
  Widget build(BuildContext context) => buildStop(
    focusable: widget.onTop,
    child: widget.onTop
        ? Focus(
            focusNode: _around,
            onFocusChange: _onFocusChange,
            onKeyEvent: _onKeyEvent,
            child: PlatformViewLink(
              viewType: _viewType,
              surfaceFactory: (context, controller) => AndroidViewSurface(
                controller: controller as AndroidViewController,
                gestureRecognizers: CloudStreamPageView._ownGestures,
                hitTestBehavior: PlatformViewHitTestBehavior.opaque,
              ),
              // Hybrid composition: the page is a real view in the window, so
              // the D-pad, accessibility services and text input reach it as
              // they would any Android view.
              onCreatePlatformView: (params) =>
                  PlatformViewsService.initExpensiveAndroidView(
                      id: params.id,
                      viewType: _viewType,
                      layoutDirection: Directionality.of(context),
                      // The full-screen view's page keeps the D-pad and the
                      // keyboard: Back is its way out.
                      creationParams: {
                        'session': widget.session.id,
                        'node': widget.node,
                        'keepFocus': widget.autofocus,
                        'ground': context.nf.colors.base.toARGB32(),
                      },
                      creationParamsCodec: const StandardMessageCodec(),
                      onFocus: () => params.onFocusChanged(true),
                    )
                    ..addOnPlatformViewCreatedListener(
                      params.onPlatformViewCreated,
                    )
                    ..create(),
            ),
          )
        : const SizedBox.expand(),
  );
}

/// The desktops and iOS: the page the app opened for the node, from
/// [CloudStreamPages], as its pages change.
class _JvmPage extends StatefulWidget {
  const _JvmPage({
    required this.pages,
    required this.session,
    required this.node,
    required this.onTop,
    required this.fullScreen,
    required this.autofocus,
    required this.order,
    required this.nativeWindow,
  });

  final CloudStreamPages pages;
  final CloudStreamUiSession session;
  final int node;
  final bool onTop;
  final bool fullScreen;
  final bool autofocus;
  final int? order;
  final bool nativeWindow;

  @override
  State<_JvmPage> createState() => _JvmPageState();
}

class _JvmPageState extends State<_JvmPage> with _PageStop<_JvmPage> {
  /// The browser whose focus exits are heard, and the hearing.
  CloudStreamPageBrowser? _heard;
  StreamSubscription<BrowserEvent>? _events;

  @override
  int get pageNode => widget.node;

  @override
  bool get pageAutofocus => widget.autofocus;

  @override
  int? get pageOrder => widget.order;

  @override
  void initState() {
    super.initState();
    widget.pages.addListener(_pagesChanged);
    _hear();
  }

  @override
  void didUpdateWidget(_JvmPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.pages, widget.pages)) {
      old.pages.removeListener(_pagesChanged);
      widget.pages.addListener(_pagesChanged);
    }
    _hear();
  }

  @override
  void dispose() {
    widget.pages.removeListener(_pagesChanged);
    unawaited(_events?.cancel());
    disposeStop();
    super.dispose();
  }

  void _pagesChanged() {
    if (!mounted) return;
    _hear();
    setState(() {});
  }

  /// Hears where the focus leaves the page now at the node, through its
  /// browser's events: [ChallengeBrowserView] moves it on.
  void _hear() {
    final browser = widget.pages.at(widget.session.id, widget.node)?.browser;
    if (identical(browser, _heard)) return;
    unawaited(_events?.cancel());
    _heard = browser;
    _events = browser?.events.listen((event) {
      if (event is FocusExit) leaving(event.direction.name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    final tokens = context.nf;
    final session = widget.session.id;
    final node = widget.node;
    if (!widget.onTop) {
      return buildStop(focusable: false, child: const SizedBox.expand());
    }
    if (pages.failedAt(session, node)) {
      return buildStop(
        focusable: false,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(tokens.spacing.s16),
            child: Text(
              AppLocalizations.of(context)!.extensionSheetCantShow,
              textAlign: TextAlign.center,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
        ),
      );
    }
    final page = pages.at(session, node);
    if (page == null) {
      return buildStop(
        focusable: false,
        child: Center(
          child: NfSpinner(
            size: NfSpinnerSize.m,
            semanticLabel: AppLocalizations.of(context)!.loading,
          ),
        ),
      );
    }
    if (widget.fullScreen && !page.fullScreen) {
      // Opened before its window asked for the whole screen: it gets what a
      // full-screen window's page has now. Asked once: the page says so.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(pages.fullScreen(session, node));
      });
    }
    final key = ValueKey('cs.page.${page.rid}');
    final browser = page.browser.challenge;
    final Widget shown = browser == null
        ? KeyedSubtree(
            key: key,
            child: ColoredBox(color: tokens.colors.text1),
          )
        : ChallengeBrowserView(
            key: key,
            browser: browser,
            gestureRecognizers: CloudStreamPageView._ownGestures,
            ground: tokens.colors.base,
          );
    if (!widget.nativeWindow) return buildStop(focusable: true, child: shown);
    // SkyStream's dialog for a page shows in Flutter's view, which a page that
    // is a window of its own would cover: every page steps aside while one
    // shows.
    if (pages.showsDialog) {
      return buildStop(focusable: false, child: _aside(tokens.colors.surface2));
    }
    return buildStop(focusable: true, child: _WhollyInView(child: shown));
  }

  static Widget _aside(Color color) =>
      ColoredBox(color: color, child: const SizedBox.expand());
}

/// Shows [child] (a page that is a window of its own) only while it's wholly
/// inside the scroll area it's in, and a placeholder otherwise: a native
/// window isn't clipped, and would cover the window's header or hang past its
/// edge (v2's `_WhollyInView`).
class _WhollyInView extends StatefulWidget {
  const _WhollyInView({required this.child});

  final Widget child;

  @override
  State<_WhollyInView> createState() => _WhollyInViewState();
}

class _WhollyInViewState extends State<_WhollyInView> {
  ScrollPosition? _position;
  bool _inView = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_check);
      _position = position?..addListener(_check);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  /// After each layout and scroll: whether this box lies wholly within its
  /// scroll area's (or, with none, the view's).
  void _check() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final area =
        Scrollable.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final bounds = area != null && area.hasSize
        ? area.localToGlobal(Offset.zero) & area.size
        : Offset.zero & MediaQuery.sizeOf(context);
    final inView =
        bounds.inflate(0.5).contains(rect.topLeft) &&
        bounds.inflate(0.5).contains(rect.bottomRight);
    if (inView != _inView) setState(() => _inView = inView);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    return _inView
        ? widget.child
        : ColoredBox(
            color: context.nf.colors.surface2,
            child: const SizedBox.expand(),
          );
  }
}
