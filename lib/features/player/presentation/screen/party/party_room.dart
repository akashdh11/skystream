import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfContext;

import '../../../../../common/playback/film_party.dart' show FilmParty;
import '../../../../../common/playback/running_film.dart' show RunningFilm;
import '../../../application/player_ui_controller.dart';
import '../../player_keys.dart';
import '../player_look.dart';

/// The player's window with the people who watch together beside the film: that
/// has the rest of the window, and so has all that lies over it.
///
/// [child] stays the same as they come and go, and with it the film's surface.
/// Without a [party] there is nothing but [child].
class PartyRoom extends StatefulWidget {
  const PartyRoom({
    super.key,
    required this.party,
    required this.film,
    required this.ui,
    required this.device,
    required this.alone,
    this.isAway,
    required this.child,
  });

  final FilmParty? party;
  final RunningFilm film;
  final PlayerUiController ui;
  final DeviceClass device;

  /// Whether the picture has the window for itself, as in Android's small one.
  final bool alone;

  /// Whether the app's window is behind the film's own, which makes the same room
  /// for them and has a size of its own. Null where the film has none.
  final ValueListenable<bool>? isAway;
  final Widget child;

  /// What they take of the window, as much as the app's other panels at the side
  /// (`NfSizes.sideSheetWidth`), and the narrowest that leaves the film enough.
  static const double width = 400;
  static const double _least = 980;

  /// Whether a window of [width] has the room beside the film.
  static bool fits(DeviceClass device, double width) => switch (device) {
    DeviceClass.desktop || DeviceClass.tablet => width >= _least,
    DeviceClass.phone || DeviceClass.tv => false,
  };

  /// Whether the window has the room beside the film. Not for a build.
  static bool isWide(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Room>()?.isWide ?? false;

  /// How much of the window they take now.
  static double takenOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Room>()?.taken ?? 0;

  @override
  State<PartyRoom> createState() => _PartyRoomState();
}

class _PartyRoomState extends State<PartyRoom> {
  bool get _isWide =>
      !widget.alone &&
      PartyRoom.fits(widget.device, MediaQuery.sizeOf(context).width);

  /// A window that has become too narrow is no longer theirs, and Back means the
  /// film's again.
  void _leaveNarrow() {
    if (_isWide || widget.alone || _isAway) return;
    if (!widget.ui.partyBeside.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isWide && !_isAway) widget.ui.onPartyBeside(up: false);
    });
  }

  bool get _isAway => widget.isAway?.value ?? false;

  /// It is in front again, and may be narrow.
  void _onAway() {
    if (mounted) _leaveNarrow();
  }

  @override
  void initState() {
    super.initState();
    widget.isAway?.addListener(_onAway);
  }

  @override
  void dispose() {
    widget.isAway?.removeListener(_onAway);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _leaveNarrow();
  }

  @override
  void didUpdateWidget(PartyRoom old) {
    super.didUpdateWidget(old);
    if (old.isAway != widget.isAway) {
      old.isAway?.removeListener(_onAway);
      widget.isAway?.addListener(_onAway);
    }
    _leaveNarrow();
  }

  /// What the system's bars and a keyboard cover of the panel.
  static EdgeInsets _clear(BuildContext context) {
    final edges = MediaQuery.viewPaddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return edges.copyWith(bottom: math.max(edges.bottom, keyboard));
  }

  void _close() => widget.ui.onPartyBeside(up: false);

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _close();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final PartyRoom(:party, :film, :ui, :device, :child) = widget;
    if (party == null) return child;
    final isWide = _isWide;
    return ValueListenableBuilder(
      valueListenable: ui.partyBeside,
      builder: (context, asked, _) {
        final isUp = asked && isWide && party.isFor(film.now.value);
        final taken = isUp ? PartyRoom.width : 0.0;
        final media = MediaQuery.of(context);
        final isLtr = Directionality.of(context) == TextDirection.ltr;
        // Each has the edge of the window that it is at.
        MediaQueryData part(double width, {required bool atRight}) {
          EdgeInsets own(EdgeInsets edges) =>
              atRight ? edges.copyWith(left: 0) : edges.copyWith(right: 0);
          return media.copyWith(
            size: Size(width, media.size.height),
            padding: own(media.padding),
            viewPadding: own(media.viewPadding),
          );
        }

        return _Room(
          isWide: isWide,
          taken: taken,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                end: taken,
                child: MediaQuery(
                  data: isUp
                      ? part(media.size.width - taken, atRight: !isLtr)
                      : media,
                  // A press on the film gives it the keys back.
                  child: Listener(
                    onPointerDown: (_) {
                      if (ui.partyFocus.hasFocus) ui.partyFocus.unfocus();
                    },
                    child: child,
                  ),
                ),
              ),
              if (isUp)
                PositionedDirectional(
                  key: PlayerKeys.party,
                  top: 0,
                  bottom: 0,
                  end: 0,
                  width: taken,
                  child: MediaQuery(
                    data: part(taken, atRight: isLtr),
                    child: PlayerLook(
                      device: device,
                      child: FocusScope(
                        node: ui.partyFocus,
                        onKeyEvent: _onKey,
                        child: Builder(
                          builder: (context) => ColoredBox(
                            color: context.nf.colors.sheet,
                            child: Padding(
                              padding: _clear(context),
                              child: ClearOfEdges(
                                builder: (context) =>
                                    party.panel(context, film, close: _close),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// What [builder] makes stands clear of the window's edges and of a keyboard
/// already, and isn't told of them.
class ClearOfEdges extends StatelessWidget {
  const ClearOfEdges({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => MediaQuery.removeViewPadding(
    context: context,
    removeLeft: true,
    removeTop: true,
    removeRight: true,
    removeBottom: true,
    child: Builder(
      builder: (context) => MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: Builder(builder: builder),
      ),
    ),
  );
}

class _Room extends InheritedWidget {
  const _Room({
    required this.isWide,
    required this.taken,
    required super.child,
  });

  final bool isWide;
  final double taken;

  @override
  bool updateShouldNotify(_Room old) =>
      old.isWide != isWide || old.taken != taken;
}
