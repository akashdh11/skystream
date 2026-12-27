import 'package:flutter/services.dart' show MethodChannel;
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_outcome.dart';

/// The Android runner's channel for other players. Its method `start` takes an
/// [AndroidIntentCall]'s fields by their names, and answers whether Android
/// found the player (`PlayerIntent.kt`).
const externalPlayerChannel = MethodChannel(
  'dev.akash.skystream/external_player',
);

/// Starts Android's players, through the runner: no plugin sends an intent with
/// these extras.
final class AndroidPlayers {
  const AndroidPlayers(this._channel);

  final MethodChannel _channel;

  Future<ExternalOutcome> view(AndroidIntentCall call) async {
    final found = await _channel
        .invokeMethod<bool>('start', {
          'package': call.package,
          'address': call.address,
          'extras': call.extras,
        })
        .timeout(externalAnswerLimit);
    return switch (found) {
      true => ExternalOutcome.started,
      false => ExternalOutcome.notInstalled,
      null => ExternalOutcome.failed,
    };
  }
}
