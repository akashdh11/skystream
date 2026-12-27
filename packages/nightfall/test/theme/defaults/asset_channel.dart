import 'dart:convert' show utf8;
import 'dart:io' show File, Platform;

import 'package:flutter/services.dart' show ByteData;
import 'package:flutter/widgets.dart'
    show TextDirection, TextPainter, TextSpan, TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/theme/nf_fonts.dart' show NfFonts;

/// The prefix of an app's keys for the package's assets.
const String nightfallPrefix = 'packages/nightfall/';

/// A stand-in for the asset channel, for the font tests of this folder: it
/// notes every key it is asked for, in order, in [asked], and serves the
/// package's test bundle as Flutter's own does, a key with the package's
/// prefix included. A key of no asset there, `elsewhere/fonts/…` say, gets
/// none, as in a bundle without it.
///
/// Each test file runs in an isolate of its own, where `loadNfFonts` has not
/// run, so each sets one up with [install] and reads what its own load asked
/// for (1C Ruling 163).
final class AssetChannel {
  /// Every key asked of the bundle, in order.
  final List<String> asked = <String>[];

  /// Serves the bundle through this stand-in for the rest of the file's tests.
  void install() {
    final folder = Platform.environment['UNIT_TEST_ASSETS']!;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          final key = utf8.decode(message!.buffer.asUint8List());
          asked.add(key);
          final own = key.startsWith(nightfallPrefix)
              ? key.substring(nightfallPrefix.length)
              : key;
          final file = File('$folder/$own');
          if (!file.existsSync()) return null;
          return ByteData.sublistView(file.readAsBytesSync());
        });
  }
}

/// Whether Instrument Sans typesets: the advance of an "H" at 1000 px is 736
/// units of its Regular; Ahem, which stands in for a font that is not loaded,
/// would answer 1000.
double advanceOfH() {
  final painter = TextPainter(
    text: const TextSpan(
      text: 'H',
      style: TextStyle(fontFamily: NfFonts.qualifiedFamily, fontSize: 1000),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
