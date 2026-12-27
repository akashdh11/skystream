/// The CloudStream engine that can outlive its runtime: Android's and iOS's,
/// the process's one (Ruling 2F-95). Each engine's start asks it what a
/// runtime before this one left in it, and a runtime that closes on it lets
/// go of what it loaded there. Moved out of the runtime with no change of
/// behaviour (Ruling 2F-100). Not exported: the runtime calls it, and keeps
/// its own books.
library;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../model/duration_text.dart';

/// A plugin's file on an engine: its path, and the plugin whose label names
/// it in a log line.
typedef CloudStreamEngineFile = ({String path, ExtensionId id});

/// The reconcile at an engine's start and the leave at the runtime's close
/// (Ruling 2F-95), with what the runtime lends them: how long each waits,
/// its log lines, and how an error reads in one.
final class CloudStreamProcessEngine {
  const CloudStreamProcessEngine({
    required this.helloWait,
    required this.unloadWait,
    required this.info,
    required this.warn,
    required this.describe,
  });

  /// How long an engine's start waits for its `hello`.
  final Duration helloWait;

  /// How long the unloads of a start, or the closes and unloads of a leave,
  /// are waited for: the rest go on.
  final Duration unloadWait;

  final void Function(String line) info;
  final void Function(String line) warn;

  /// An error as a log line may quote it.
  final String Function(Object error) describe;

  /// Asks [client] its `hello`, [helloWait] at most: its heap limit, for an
  /// out-of-memory error that doesn't carry one, which [maxMemory] is told,
  /// and the plugins it has loaded. Above none, a runtime before this one
  /// left them in a process-wide engine (Android's, iOS's), and this one's
  /// books know none of them: every [registered] plugin is unloaded first
  /// through [unload], [unloadWait] at most, the rest going on, each failure
  /// logged by its label (Ruling 2F-95).
  Future<void> hello(
    Cs3Client client, {
    required void Function(int limitMb) maxMemory,
    required List<CloudStreamEngineFile> Function() registered,
    required Future<void> Function(CloudStreamEngineFile file) unload,
  }) async {
    final Object? answer;
    try {
      answer = await client
          .request('hello', const {})
          .result
          .timeout(helloWait);
    } on Object catch (error) {
      // One that stopped meanwhile: its exit says so.
      if (client.isRunning) {
        warn('the CloudStream engine did not say hello (${describe(error)})');
      }
      return;
    }
    if (answer case {'maxMemoryMb': final num limit}) {
      maxMemory(limit.toInt());
    }
    if (answer case {'plugins': final num kept} when kept > 0) {
      final plugins = registered();
      info(
        'the CloudStream engine kept ${_count(kept.toInt(), 'plugin')} '
        'from before; ${_count(plugins.length, 'registered plugin')} unloaded',
      );
      await Future.wait([for (final plugin in plugins) unload(plugin)]).timeout(
        unloadWait,
        onTimeout: () {
          warn(
            'the CloudStream engine has not answered every unload in '
            '${durationText(unloadWait)}, and those go on',
          );
          return const <void>[];
        },
      );
    }
  }

  /// Leaves an engine that outlives this runtime (Ruling 2F-95): [screens],
  /// the close of this runtime's screens on it, and then [files], what this
  /// runtime loaded on it, an old version's file included, each unloaded
  /// through [unload]. Sent now, and waited for [unloadWait] at most; a
  /// failure is logged by its label. Never fails.
  Future<void> leave({
    required Future<void> screens,
    required List<CloudStreamEngineFile> files,
    required Future<void> Function(CloudStreamEngineFile file) unload,
  }) async {
    info(
      'the CloudStream runtime closes, and its engine stays: '
      '${_count(files.length, 'plugin')} unloaded',
    );
    await Future.wait([screens, for (final file in files) unload(file)])
        .timeout(
          unloadWait,
          onTimeout: () {
            warn(
              'the CloudStream runtime closed before its engine answered every '
              'close and unload in ${durationText(unloadWait)}',
            );
            return const <void>[];
          },
        );
  }

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';
}
