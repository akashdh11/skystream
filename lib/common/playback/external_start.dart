/// Starting another maker's player by its call (`external_call.dart`), with one
/// file for each system's way.
library;

import 'dart:async' show unawaited;
import 'dart:io' show Process;

import 'package:open_file/open_file.dart' show OpenFile;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_outcome.dart';
import 'package:skystream/common/playback/external_start_android.dart';
import 'package:skystream/common/playback/external_start_command.dart';
import 'package:skystream/common/playback/external_start_ios.dart';
import 'package:skystream/common/playback/external_start_macos.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:url_launcher/url_launcher.dart'
    show LaunchMode, canLaunchUrl, launchUrl;

export 'package:skystream/common/playback/external_outcome.dart'
    show ExternalOutcome;

part 'external_start.g.dart';

/// The app's one [ExternalStarter].
///
/// A test overrides it: this one starts whatever player the machine has.
@Riverpod(keepAlive: true)
ExternalStarter externalStarter(Ref ref) => SystemExternalStarter(
  android: const AndroidPlayers(externalPlayerChannel),
  ios: IosPlayers(
    canOpen: canLaunchUrl,
    open: (address) => launchUrl(address, mode: LaunchMode.externalApplication),
    // Straight to the sheet: else iOS plays the file in a preview of its own,
    // and answers when that is closed.
    openIn: (path) => OpenFile.open(path, isIOSAppOpen: true),
  ),
  macApps: const MacPlayers(Process.run),
  commands: const CommandPlayers(Process.start),
);

/// Starts other makers' players.
abstract interface class ExternalStarter {
  /// Starts the player of [call], and says how that went. It never throws.
  ///
  /// The same call again, while the first still starts, starts nothing more and
  /// ends as the first does: a second press opens no second window.
  Future<ExternalOutcome> start(ExternalCall call);
}

/// The [ExternalStarter] that asks the system.
final class SystemExternalStarter implements ExternalStarter {
  SystemExternalStarter({
    required this.android,
    required this.ios,
    required this.macApps,
    required this.commands,
  });

  final AndroidPlayers android;
  final IosPlayers ios;
  final MacPlayers macApps;
  final CommandPlayers commands;

  /// What starts now.
  final Map<ExternalCall, Future<ExternalOutcome>> _starting = {};

  @override
  Future<ExternalOutcome> start(ExternalCall call) {
    if (_starting[call] case final first?) return first;
    final start = _starting[call] = _start(call);
    unawaited(
      start.whenComplete(() {
        _starting.remove(call);
      }),
    );
    return start;
  }

  Future<ExternalOutcome> _start(ExternalCall call) async {
    try {
      final outcome = await switch (call) {
        AndroidIntentCall() => android.view(call),
        IosAddressCall() => ios.openAddress(call),
        IosOpenInCall() => ios.openFile(call),
        MacOpenCall() => macApps.open(call),
        CommandCall() => commands.start(call),
      };
      final player = 'Other player: ${call.player}';
      switch (outcome) {
        case ExternalOutcome.started:
          talker.info('$player started');
        case ExternalOutcome.notInstalled:
          talker.info('$player is not installed');
        case ExternalOutcome.failed:
          talker.warning('$player failed');
      }
      return outcome;
    } on Object catch (error) {
      // Its kind alone: the text of a channel's error, a process's or a broken
      // address's holds what the player was given.
      talker.warning(
        'Other player: ${call.player} failed (${error.runtimeType})',
      );
      return ExternalOutcome.failed;
    }
  }
}
