import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, NfArtwork, NfContext, NfMotion;
import 'package:sky_core/sky_core.dart' show LaunchPicture;

import '../view_models/player_metrics.dart';
import '../view_models/small_window.dart';
import '../view_models/startup_places.dart';
import 'player_fade.dart';
import 'player_look.dart';

/// What the player shows while it has no picture of the film: the title's own,
/// under a shade for the words on it, or black where there is none.
///
/// It goes on from the page that the player came from. The [picture] lies where
/// that page has it, and grows to the whole window as the player's page fades in;
/// as the player is left it goes back the same way. It fades into the film's
/// first picture, so nothing black is ever between the two.
///
/// Where the sources come from below ([StartupPlaces.picture]) it lies above them
/// and ends in black there: over the whole of an upright phone one would see a
/// narrow strip of it.
class PlayerBackdrop extends StatefulWidget {
  const PlayerBackdrop({
    super.key,
    required this.device,
    required this.picture,
    required this.url,
    required this.shown,
    this.weak = false,
  });

  final DeviceClass device;

  /// The one on the page before, or null for none.
  final LaunchPicture? picture;

  /// The title's wide picture, for a player that comes from no [picture], or
  /// from one that couldn't be loaded.
  final String? url;

  /// Whether the film has no picture yet, or none any more, or not in this
  /// window.
  final bool shown;

  /// See `PlayerBars.weak`.
  final bool weak;

  @override
  State<PlayerBackdrop> createState() => _PlayerBackdropState();
}

class _PlayerBackdropState extends State<PlayerBackdrop> {
  /// The size of the window as the player came. In any other, as after a phone's
  /// turn, the place in the page before says nothing.
  Size? _cameIn;

  /// The addresses that no picture came from.
  final _gone = <String>{};

  /// The picture and its address: the same widget, which isn't built again, for as
  /// long as that is.
  (String, Widget)? _drawn;

  Widget _once(String url, Widget Function() draw) {
    if (_drawn case (final last, final art) when last == url) return art;
    final art = draw();
    _drawn = (url, art);
    return art;
  }

  bool _has(String? url) =>
      url != null && url.isNotEmpty && !_gone.contains(url);

  void _failed(String url) {
    if (mounted) setState(() => _gone.add(url));
  }

  @override
  Widget build(BuildContext context) {
    final moves = PlayerFade.on(context, widget.device, weak: widget.weak);
    return PlayerFade(
      shown: widget.shown,
      // It is there at once: what it covers is of no use any more.
      moves: moves && !widget.shown,
      child: PlayerLook(
        device: widget.device,
        child: Builder(builder: (context) => _ground(context, moves: moves)),
      ),
    );
  }

  Widget _ground(BuildContext context, {required bool moves}) {
    final window = MediaQuery.sizeOf(context);
    final metrics = PlayerMetrics(
      device: widget.device,
      window: window,
      safeArea: MediaQuery.viewPaddingOf(context),
      colors: context.nf.colors,
    );
    // A window too small for words has no list.
    final place = SmallWindow.holds(window)
        ? Offset.zero & window
        : StartupPlaces.of(
            metrics,
            rtl: Directionality.of(context) == TextDirection.rtl,
            listed: true,
          ).picture;
    final picture = _picture(
      place,
      moves && window == (_cameIn ??= window)
          ? ModalRoute.of(context)?.animation
          : null,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // Below it is the video's own surface, whatever that shows.
        ColoredBox(color: metrics.colors.base),
        if (picture != null) ...[
          picture,
          if (place.height < window.height)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [metrics.page, metrics.page, metrics.colors.base],
                  stops: [
                    for (final part in const [0, .6, 1])
                      part * place.height / window.height,
                  ],
                ),
              ),
            )
          else
            ColoredBox(color: metrics.page),
        ],
      ],
    );
  }

  /// The title's picture in [place], or on its way there with [comes].
  Widget? _picture(Rect place, Animation<double>? comes) {
    final before = widget.picture;
    if (before != null && _has(before.url)) {
      final there = Rect.fromLTWH(
        before.left,
        before.top,
        before.width,
        before.height,
      );
      final art = _once(
        before.url,
        () => NfArtwork.expand(
          url: before.url,
          headers: before.headers,
          kind: before.isPoster ? ArtworkKind.poster : ArtworkKind.backdrop,
          alignment: before.isPoster ? Alignment.topCenter : Alignment.center,
          // As that page has it, so that it is here already.
          decodeFor: there.size,
          onFailed: () => _failed(before.url),
        ),
      );
      if (comes == null) return _at(place, art);
      return Stack(
        children: [
          AnimatedBuilder(
            animation: comes,
            builder: (_, art) => Positioned.fromRect(
              rect: Rect.lerp(
                there,
                place,
                const NfMotion().standardCurve.transform(comes.value),
              )!,
              child: art!,
            ),
            child: art,
          ),
        ],
      );
    }
    final url = widget.url;
    if (url == null || !_has(url)) return null;
    return _at(
      place,
      _once(
        url,
        () => NfArtwork.expand(
          url: url,
          kind: ArtworkKind.backdrop,
          alignment: Alignment.topCenter,
          // Nobody sees the difference under the shade, and just now the memory
          // is needed for the film.
          decodeScale: 0.5,
          onFailed: () => _failed(url),
        ),
      ),
    );
  }

  static Widget _at(Rect place, Widget art) => Stack(
    children: [Positioned.fromRect(rect: place, child: art)],
  );
}
