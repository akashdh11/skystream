import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind;

/// A picture of a title or of something in it: its address, what it is, and
/// what its site wants to be asked with.
typedef TitlePicture = ({
  String url,
  ArtworkKind kind,
  Map<String, String>? headers,
});

/// [url], or null for a blank one.
String? givenAddress(String? url) =>
    url == null || url.trim().isEmpty ? null : url;

/// Whether [one] and [other] are the same picture, asked for in the same way.
bool isSamePicture(TitlePicture one, TitlePicture other) =>
    one.url == other.url && mapEquals(one.headers, other.headers);

/// The first of some pictures of one thing that hasn't failed, or null for
/// none. One that failed is asked for again only as the title loads again
/// ([isLoading]): what kept it away then may be over.
class FirstPicture extends StatefulWidget {
  const FirstPicture(
    this.pictures, {
    super.key,
    this.isLoading = false,
    required this.builder,
  });

  /// The pictures, in the order they are wanted.
  final List<TitlePicture> pictures;

  /// Whether the title is loading.
  final bool isLoading;

  /// Shows the picture it is given, and says when that has failed.
  final Widget Function(TitlePicture? picture, VoidCallback onFailed) builder;

  @override
  State<FirstPicture> createState() => _FirstPictureState();
}

class _FirstPictureState extends State<FirstPicture> {
  final _failed = <TitlePicture>[];

  @override
  void didUpdateWidget(FirstPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLoading && !oldWidget.isLoading) _failed.clear();
  }

  @override
  Widget build(BuildContext context) {
    final picture = widget.pictures
        .where((it) => !_failed.any((failed) => isSamePicture(failed, it)))
        .firstOrNull;
    return widget.builder(picture, () => setState(() => _failed.add(picture!)));
  }
}
