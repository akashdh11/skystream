import 'dart:async' show Completer, Timer, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:sky_data/sky_data.dart' show HistoryStore;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/downloads/play_saved.dart';
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/playback/other_player.dart';
import 'package:skystream/common/playback/player_gate.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/library/application/library_downloads.dart';

part 'saved_play.g.dart';

/// Plays a finished download from Library (plan 5A, 5A-R13 and 5A-R14), in the
/// other maker's player where the person has chosen one (plan 5D, R16).
///
/// Library's Downloads watch it for as long as they show. When they go, a press
/// that still waits for the disk opens nothing.
///
/// Its state is the task id of the download whose file is still being looked
/// for a [moment] after the press, else null: a drive that wakes up can take
/// seconds.
@riverpod
class SavedPlay extends _$SavedPlay {
  /// How long a press may go without a sign.
  static const Duration moment = Duration(milliseconds: 300);

  late CallScope _page;

  @override
  String? build() {
    _page = CallScope();
    ref.onDispose(_page.cancel);
    return null;
  }

  /// Looks at the file of the download [taskId] and opens the player on it, the
  /// source called [sourceName].
  ///
  /// The answer is what the disk said when there is nothing to play: its file
  /// is gone or out of reach, which its row says from then on too. It is null
  /// when a player opens, ours or the other one, when the download was removed
  /// meanwhile, and at once while the player is up or opens ([PlayerGate]).
  ///
  /// Where the other player couldn't be started, ours plays, and [told] hears
  /// why once it has closed: under it nobody would see a word.
  Future<FileLook?> play(
    String taskId, {
    required String sourceName,
    required OtherPlayerTold told,
  }) {
    final answer = Completer<FileLook?>();
    void say(FileLook? look) {
      if (!answer.isCompleted) answer.complete(look);
    }

    final sign = Timer(moment, () {
      if (ref.mounted) state = taskId;
    });
    answer.future.whenComplete(() {
      sign.cancel();
      if (ref.mounted && state == taskId) state = null;
    }).ignore();

    void Function()? tell;
    // It ends when the player is closed, or never.
    unawaited(
      ref
          .read(playerGateProvider)
          .open(
            (by: 'Library', what: 'a download'),
            page: _page,
            prepare: (mayGoOn) => _launchOf(
              taskId,
              sourceName: sourceName,
              mayGoOn: mayGoOn,
              say: say,
              told: (note, player) => tell = () => told(note, player),
            ),
          )
          .then(
            (_) {
              say(null);
              tell?.call();
            },
            onError: (Object error, StackTrace stackTrace) {
              if (answer.isCompleted) {
                Error.throwWithStackTrace(error, stackTrace);
              }
              answer.completeError(error, stackTrace);
            },
          ),
    );
    return answer.future;
  }

  /// What plays the download [taskId], or null when there is nothing to play or
  /// the other player plays it. It has told [say] which before it answers.
  Future<PlayerLaunch?> _launchOf(
    String taskId, {
    required String sourceName,
    required bool Function() mayGoOn,
    required void Function(FileLook? look) say,
    required OtherPlayerTold told,
  }) async {
    // Read before the first wait: the page may go during it.
    final other = ref.read(otherPlayerProvider);
    final start = ref.read(otherPlayerStartProvider);
    final history = other != null && other.takesPlace
        ? ref.read(historyStoreProvider)
        : null;
    final copies = ref.read(savedCopiesProvider);
    final looks = ref.read(downloadLooksProvider.notifier);
    var found = await copies.download(taskId);
    if (found == null && mayGoOn() && _isFromBeforePhases(taskId)) {
      // It is finished once its file was looked for.
      await looks.look();
      found = await copies.download(taskId);
      if (found == null && mayGoOn()) {
        say(ref.read(downloadLooksProvider)[taskId]?.look);
      }
    }
    if (found == null) return null;
    looks.note(taskId, found.look);
    final copy = found.copy;
    if (copy == null) {
      say(found.look);
      return null;
    }
    final launch = launchOfSaved(found.record, copy, sourceName: sourceName);
    if (other != null && mayGoOn()) {
      final at = history == null ? null : await _placeOf(launch, history);
      if (!mayGoOn()) return null;
      if (await start(other, videoOfSaved(launch, at: at), told)) return null;
    }
    say(null);
    return launch;
  }

  /// Where [launch] goes on, or null for the start, which a history that can't
  /// be read gives too: the film plays all the same.
  Future<Duration?> _placeOf(PlayerLaunch launch, HistoryStore history) async {
    try {
      return await placeOfSaved(launch, history);
    } on Object catch (error) {
      talker.warning('Library: no place to go on (${error.runtimeType})');
      return null;
    }
  }

  /// Whether the download [taskId] is one from before schema 4, whose phase
  /// nobody knows yet.
  bool _isFromBeforePhases(String taskId) =>
      ref
          .read(libraryDownloadsProvider)
          .value
          ?.any((row) => row.taskId == taskId && row.phase == null) ??
      false;
}
