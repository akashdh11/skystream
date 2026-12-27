import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind, NfArtwork;
import 'package:sky_core/sky_core.dart' show LaunchPicture;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/presentation/first_picture.dart'
    show TitlePicture;

/// The title's picture on its [page], as large as the box it is given. A player
/// that opens from the page goes on with it (`TitleLaunch.opensFrom`), so what is
/// drawn here and what [LaunchPicture] says of it are one.
class TitleArt extends ConsumerStatefulWidget {
  const TitleArt(
    this.picture, {
    super.key,
    required this.page,
    required this.onFailed,
    required this.onShown,
  });

  final TitlePicture picture;
  final TitlePageKey page;

  /// Called when the picture couldn't be loaded.
  final VoidCallback onFailed;

  /// Called once the picture is drawn, in what size.
  final void Function(TitlePicture picture, Size size) onShown;

  @override
  ConsumerState<TitleArt> createState() => _TitleArtState();
}

class _TitleArtState extends ConsumerState<TitleArt> {
  @override
  void initState() {
    super.initState();
    ref.read(widget.page.launch.notifier).opensFrom(_seen);
  }

  bool get _isPoster => widget.picture.kind == ArtworkKind.poster;

  /// The picture where it lies in the window now, or will once a page that still
  /// slides in has come to rest: a play can begin before that. Null once hardly any
  /// of it is left there: with a quarter of it a page has scrolled on to something
  /// else.
  LaunchPicture? _seen() {
    final box = mounted ? context.findRenderObject() : null;
    if (box is! RenderBox || !box.hasSize) return null;
    // A page of the app is as large as its window.
    final page = ModalRoute.of(context)?.subtreeContext?.findRenderObject();
    final place = box.localToGlobal(Offset.zero, ancestor: page) & box.size;
    if (place.isEmpty || place.bottom < place.height / 4) return null;
    final (:url, kind: _, :headers) = widget.picture;
    return LaunchPicture(
      url: url,
      headers: headers,
      isPoster: _isPoster,
      left: place.left,
      top: place.top,
      width: place.width,
      height: place.height,
    );
  }

  @override
  Widget build(BuildContext context) {
    final (:url, :kind, :headers) = widget.picture;
    return NfArtwork.expand(
      url: url,
      kind: kind,
      headers: headers,
      alignment: _isPoster ? Alignment.topCenter : Alignment.center,
      onFailed: widget.onFailed,
      onShape: (_) => widget.onShown(widget.picture, context.size!),
    );
  }
}
