import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart' show BuildContext, Color, Size;
import 'package:nightfall/nightfall.dart' show ArtworkKind, artworkTintOf;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'title_tints.g.dart';

/// Reads the colour of a picture that shows ([artworkTintOf]).
typedef TintReader = Future<Color?> Function(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  Map<String, String>? headers,
});

/// The colours of the titles' pictures, each worked out once and kept while the app
/// runs: a page that is opened again has its colour from its first frame.
class TitleTints {
  TitleTints(this._read);

  final TintReader _read;

  /// By the picture's address, the last one read at the end.
  final _known = <String, Color>{};
  static const int _most = 100;

  /// What is being read: a window that is dragged shows its picture anew at every
  /// step.
  final _underWay = <String, Future<Color?>>{};

  /// The colour of the picture at [url], or null when it isn't known yet.
  Color? of(String url) => _known[url];

  /// The colour of the picture at [url], which shows in a box of [size], or null
  /// when that can't be read.
  Future<Color?> read(
    BuildContext context, {
    required String url,
    required ArtworkKind kind,
    required Size size,
    Map<String, String>? headers,
  }) async =>
      _known[url] ??
      await (_underWay[url] ??= _readOnce(
        context,
        url: url,
        kind: kind,
        size: size,
        headers: headers,
      ));

  Future<Color?> _readOnce(
    BuildContext context, {
    required String url,
    required ArtworkKind kind,
    required Size size,
    Map<String, String>? headers,
  }) async {
    final Color? tint;
    try {
      tint = await _read(
        context,
        url: url,
        kind: kind,
        size: size,
        headers: headers,
      );
    } finally {
      unawaited(_underWay.remove(url));
    }
    if (tint == null) return null;
    if (_known.length == _most) _known.remove(_known.keys.first);
    return _known[url] = tint;
  }
}

@Riverpod(keepAlive: true)
TitleTints titleTints(Ref ref) => TitleTints(artworkTintOf);
