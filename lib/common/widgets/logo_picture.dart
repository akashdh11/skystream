import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, NfArtwork, NfContext, artworkInkOf;

/// The logo of an extension or an add-on, the whole of it, in the square it is given,
/// whose corners are the parent's to round (`NfExtensionTile`, `NfPageHeader`).
///
/// It brings a ground of its own where it would be lost: black letters drawn on nothing
/// can't be told from a dark tile, nor white ones from the white fill of a TV's row in
/// focus. Which of the two it lies on is read from the icons' colour there. The ink is
/// read off the picture once it shows ([artworkInkOf]), and kept for the next row that
/// has the same one.
class LogoPicture extends StatefulWidget {
  /// The logo at [url].
  const LogoPicture(this.url, {super.key, required this.onFailed});

  /// The picture's address. It can hold a person's key: never log it.
  final String url;

  /// The picture couldn't be shown: the parent takes it back.
  final VoidCallback onFailed;

  /// How many logos' inks are kept: more than a list of add-ons has in sight.
  static const int _most = 400;

  /// The inks that were read, by address, the oldest first; null for a logo that is
  /// lost nowhere.
  static final Map<String, Brightness?> _inks = {};

  @override
  State<LogoPicture> createState() => _LogoPictureState();
}

class _LogoPictureState extends State<LogoPicture> {
  /// The address whose ink is being read.
  String? _reading;

  Future<void> _read() async {
    final url = widget.url;
    final inks = LogoPicture._inks;
    final size = context.size;
    if (_reading == url || inks.containsKey(url) || size == null) return;
    _reading = url;
    final ink = await artworkInkOf(
      context,
      url: url,
      kind: ArtworkKind.logo,
      size: size,
    );
    if (inks.length >= LogoPicture._most) inks.remove(inks.keys.first);
    inks[url] = ink;
    if (!mounted) return;
    _reading = null;
    if (ink != null) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.nf.colors;
    final icons = IconTheme.of(context).color;
    final onWhite = icons != null && icons.computeLuminance() < .5;
    return ColoredBox(
      color: switch (LogoPicture._inks[widget.url]) {
        Brightness.dark when !onWhite => colors.text1,
        Brightness.light when onWhite => colors.surface4,
        _ => const Color(0x00000000),
      },
      child: NfArtwork.expand(
        url: widget.url,
        kind: ArtworkKind.logo,
        fit: BoxFit.contain,
        onFailed: widget.onFailed,
        onShape: (_) => unawaited(_read()),
      ),
    );
  }
}
