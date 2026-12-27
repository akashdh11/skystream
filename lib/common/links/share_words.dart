import 'dart:ui' show Rect;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus;

part 'share_words.g.dart';

/// Hands words to the system's sheet, where a person picks who gets them. It fails
/// where there is none. A sheet that hangs on something, as an iPad's does, hangs on
/// `from`, in the window.
typedef ShareWords = Future<void> Function(String words, {required Rect? from});

/// The system's sheet. A test gives its own.
@Riverpod(keepAlive: true)
ShareWords shareWords(Ref ref) =>
    (words, {required from}) => SharePlus.instance.share(
      ShareParams(text: words, sharePositionOrigin: from),
    );
