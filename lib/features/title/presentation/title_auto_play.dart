import 'dart:async' show FutureOr, unawaited;

import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/title/application/title_page_key.dart';

/// Presses Play for the card that opened the page, as "Continue watching" does
/// (plan 4B, 4B-R7; HOME-04, TVN-13): once, as the page opens, by [onPlay], the
/// page's own press. So it waits for what Play plays, says "Opening…" meanwhile,
/// and ends with the load, as that does (`TitlePress`).
///
/// While it waits the person may take it back, since whoever has begun to look
/// around isn't pulled into the player:
/// - by a key, but one that presses a button of [stops], Play and a site check's
///   Verify, and the volume's. One that was down before the page came goes down no
///   more;
/// - by a touch, a click or a turn of the wheel, but on what is marked with
///   [KeepsAutoPlay];
/// - by leaving the app, or by anything that opens over the page, but a check of
///   a site its load has met: that belongs to it.
///
/// A second press on Play changes none of this.
class TitleAutoPlay extends ConsumerStatefulWidget {
  const TitleAutoPlay({
    super.key,
    required this.page,
    required this.stops,
    required this.onPlay,
    required this.child,
  });

  final TitlePageKey page;

  /// The stops whose press takes nothing back.
  final Set<String> stops;

  /// Presses it, at once or once it is known whether there is a Play. It asks
  /// then whether that is wanted still: the person may have taken it back.
  final FutureOr<void> Function(bool Function() isWanted) onPlay;
  final Widget child;

  @override
  ConsumerState<TitleAutoPlay> createState() => _TitleAutoPlayState();
}

/// Marks [child] as a button that a touch may press while the page waits to play
/// by itself ([TitleAutoPlay]).
class KeepsAutoPlay extends StatelessWidget {
  const KeepsAutoPlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: context
        .findAncestorStateOfType<_TitleAutoPlayState>()
        ?._keepFor,
    child: child,
  );
}

class _TitleAutoPlayState extends ConsumerState<TitleAutoPlay> {
  late final AppLifecycleListener _app;

  /// Whether the press that waits is the page's own.
  bool _isWaiting = false;

  /// Whether it has pressed Play. What the page has saved may have to be known
  /// before.
  bool _hasPressed = false;

  /// Whether nothing is open over the page.
  bool _isOnTop = true;

  /// The touch that began on a button which may be pressed. The button hears it
  /// before the page does.
  int? _kept;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onHide: _takeBack);
    HardwareKeyboard.instance.addHandler(_onKey);
    // Nothing may be changed while the page is built.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_play()));
  }

  Future<void> _play() async {
    if (!mounted) return;
    _isWaiting = true;
    await widget.onPlay(() => mounted && _isWaiting);
    _hasPressed = true;
    if (mounted && _isWaiting) _isWaiting = ref.read(widget.page.opensPlay);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _app.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isOnTop = ModalRoute.isCurrentOf(context) ?? true;
    if (_isOnTop || !_isWaiting) return;
    if (ref.read(widget.page.checks).rows.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _takeBack());
    }
  }

  void _takeBack() {
    if (!mounted || !_isWaiting) return;
    _isWaiting = false;
    ref.read(widget.page.press.notifier).drop();
  }

  bool _onKey(KeyEvent event) {
    if (!_isWaiting || !_isOnTop || event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    if (_volume.contains(key)) return false;
    if (_ok.contains(key)) {
      final focus = FocusManager.instance.primaryFocus;
      // The focus may still be on the page that this one came over.
      final isHere =
          focus?.context?.findAncestorStateOfType<_TitleAutoPlayState>() ==
          this;
      if (!isHere) return false;
      final stop = stopIdOf(focus);
      if (stop == null || widget.stops.contains(stop)) return false;
    }
    _takeBack();
    return false;
  }

  void _keepFor(PointerDownEvent event) => _kept = event.pointer;

  void _onDown(PointerDownEvent event) {
    if (event.pointer != _kept) _takeBack();
    _kept = null;
  }

  @override
  Widget build(BuildContext context) {
    // It has played, or has been dropped: a press after that is a person's.
    final isPressed = ref.watch(widget.page.opensPlay);
    if (_hasPressed && !isPressed) _isWaiting = false;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerSignal: (_) => _takeBack(),
      onPointerPanZoomStart: (_) => _takeBack(),
      child: widget.child,
    );
  }
}

const _ok = [
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.space,
  LogicalKeyboardKey.gameButtonA,
];

const _volume = [
  LogicalKeyboardKey.audioVolumeUp,
  LogicalKeyboardKey.audioVolumeDown,
  LogicalKeyboardKey.audioVolumeMute,
];
