import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show InputModality, NfContext, NfMotion;
import 'package:skystream/features/title/application/title_tints.dart';
import 'package:skystream/features/title/presentation/first_picture.dart'
    show TitlePicture;

/// The soft colour that a title's page has under its picture, worked out from that
/// picture once it shows (the owner, 27 December 2026).
///
/// It is the page's own black until then, for a picture without a colour, and
/// without a [picture]. Another picture's comes in place of the last one's. It
/// comes softly, but on a TV and with less motion at once: each step of it draws the
/// whole page's ground again.
class TitleTint extends ConsumerStatefulWidget {
  const TitleTint({super.key, required this.picture, required this.builder});

  final TitlePicture? picture;

  /// Builds the page with its colour, which changes without a build. `onShown` is
  /// told once a picture of the page is drawn, in what size: [picture], or one that
  /// may yet take its place.
  final Widget Function(
    ValueListenable<Color> color,
    void Function(TitlePicture picture, Size size) onShown,
  )
  builder;

  @override
  ConsumerState<TitleTint> createState() => _TitleTintState();
}

class _TitleTintState extends ConsumerState<TitleTint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _change = AnimationController(vsync: this)
    ..addListener(_step);
  late final ValueNotifier<Color> _color = ValueNotifier(
    _knownOf(widget.picture) ?? _base,
  );
  late ColorTween _between = ColorTween(begin: _color.value, end: _color.value);

  /// The size in which each picture showed, by its address: another may be wanted
  /// only once it shows already.
  final _shown = <String, Size>{};

  Color get _base => context.nf.colors.base;

  Color? _knownOf(TitlePicture? picture) =>
      picture == null ? null : ref.read(titleTintsProvider).of(picture.url);

  @override
  void didUpdateWidget(TitleTint oldWidget) {
    super.didUpdateWidget(oldWidget);
    final picture = widget.picture;
    if (picture == oldWidget.picture) return;
    if (picture == null) {
      _go(_base);
    } else if (_knownOf(picture) case final known?) {
      _go(known);
    } else if (_shown[picture.url] case final size?) {
      _read(picture, size);
    }
  }

  @override
  void dispose() {
    _change.dispose();
    _color.dispose();
    super.dispose();
  }

  void _onShown(TitlePicture picture, Size size) {
    _shown[picture.url] = size;
    if (widget.picture?.url == picture.url) _read(picture, size);
  }

  void _read(TitlePicture picture, Size size) => unawaited(() async {
    final tint = await ref
        .read(titleTintsProvider)
        .read(
          context,
          url: picture.url,
          kind: picture.kind,
          size: size,
          headers: picture.headers,
        );
    if (mounted && widget.picture?.url == picture.url) _go(tint ?? _base);
  }());

  void _go(Color to) {
    if (to == _between.end) return;
    if (NfMotion.reduced(context) || InputModality.televisionOf(context)) {
      _change.stop();
      _between = ColorTween(begin: to, end: to);
      _color.value = to;
      return;
    }
    _between = ColorTween(begin: _color.value, end: to);
    _change.duration = context.nf.motion.pageFade;
    unawaited(_change.forward(from: 0));
  }

  void _step() => _color.value = _between.transform(
    context.nf.motion.standardCurve.transform(_change.value),
  )!;

  @override
  Widget build(BuildContext context) => widget.builder(_color, _onShown);
}
