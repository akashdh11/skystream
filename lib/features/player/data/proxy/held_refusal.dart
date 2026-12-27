/// Keeping a refusal for the player while its server is asked in another way
/// (plan NP-05).
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';

import 'upstream.dart' show UpstreamAnswer;

/// How much of a refusal is kept for the player, and how long that may take.
const int _longestHeld = 64 << 10;
const Duration _heldWithin = Duration(seconds: 1);

/// [refusal] with its body read, so that its connection is free. [hangUp] ends
/// that then, where the server may count it. A body that is too long, or takes
/// too long, breaks off there: nobody plays it, and its status is what counts.
Future<UpstreamAnswer> holdRefusal(
  UpstreamAnswer refusal, {
  Future<void> Function(UpstreamAnswer answer)? hangUp,
}) async {
  final (:response, :body, :finalUri) = refusal;
  final kept = BytesBuilder(copy: false);
  final since = clock.stopwatch()..start();
  var isWhole = true;
  try {
    await for (final bytes in body.timeout(_heldWithin)) {
      kept.add(bytes);
      if (kept.length <= _longestHeld && since.elapsed < _heldWithin) continue;
      isWhole = false;
      break;
    }
  } on Exception {
    isWhole = false;
  }
  if (isWhole) await hangUp?.call(refusal);
  return (
    response: response,
    body: _bodyOf(kept.takeBytes(), isWhole: isWhole),
    finalUri: finalUri,
  );
}

Stream<List<int>> _bodyOf(Uint8List kept, {required bool isWhole}) async* {
  if (kept.isNotEmpty) yield kept;
  if (!isWhole) throw const HttpException('The rest was not read');
}
