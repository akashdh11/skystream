/// What downloads on this system (plan 5B, R1). Nothing else picks an executor.
library;

import 'dart:io' show Platform;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show DownloadExecutor, LeftOrder;
import 'package:skystream/common/downloads/android_downloads.dart';
import 'package:skystream/common/downloads/ios_downloads.dart';
import 'package:skystream/common/downloads/own_engine.dart';

part 'download_executor.g.dart';

/// Makes the system's [DownloadExecutor], and says what has to be known before
/// there is one.
abstract interface class ExecutorMaker {
  /// Whether an executor has kept anything on this device. It hasn't when the
  /// rows came with a backup from another one: that brings neither parts nor
  /// recipes. Ask it before anything else here, which can make the folder.
  Future<bool> hasFolder();

  /// The name of this installation, which the folder of its parts has
  /// (`EngineFolder.installation`).
  Future<String> installation();

  /// Deletes the parts that none of the downloads [ids] has. Call it when no
  /// download can begin meanwhile.
  Future<void> sweep(Set<String> ids);

  /// Deletes the hidden folder of the parts wherever films go, when nothing is
  /// in it: people look into that place, and an uninstall leaves it. Call it once
  /// there are no downloads any more.
  Future<void> tidy();

  /// Whether the executor is also needed for a download that is paused, as on
  /// iOS, where the system can go on with one by itself.
  bool get isForPaused;

  /// A new one, not yet attached.
  DownloadExecutor make();
}

/// An [ExecutorMaker] where v2's downloader goes on with what it has, as on iOS:
/// there a row can still be v2's while its download runs.
abstract interface class RunsV2 {
  /// Stops the download [id] of v2's, and ends when its row is ours and paused.
  Future<void> pauseV2(String id);
}

/// An [ExecutorMaker] whose engine goes on without the app, as on Android: it
/// comes and goes, and starts by itself. So the app leaves word for one that
/// comes later. None of it ever throws.
abstract interface class RunsAlone {
  /// Leaves [order] for [id], for the engine that starts next ([LeftOrder]). Null
  /// takes back what was left. Call it before the order itself, which may find no
  /// engine.
  Future<void> leaveOrder(String id, LeftOrder? order);

  /// Leaves word that so many downloads are to go on and have no link yet
  /// ([withoutLink]): only the app can find one.
  Future<void> leaveCount(int withoutLink);

  /// Tells of each engine that is there to be had, whoever has started it.
  Stream<void> get ready;

  /// Whether one is there, as far as anybody can say without asking it.
  bool get isThere;

  /// Has [pauseAll] called when somebody has pressed "Pause" in the notification
  /// and no engine was there to hear it. No engine starts by itself after that.
  /// When [pauseAll] fails, the next one hears of the pause. What this gives ends
  /// it.
  void Function() onPauseAll(Future<void> Function() pauseAll);
}

/// Whether Android's downloads run in an engine without a screen (plan 5C, R1).
const bool runsWithoutScreen = true;

/// The system's [ExecutorMaker]. Null, as a test can have it, means that nothing
/// can be downloaded.
@Riverpod(keepAlive: true)
ExecutorMaker? downloadExecutor(Ref ref) => Platform.isIOS
    ? ref.watch(iosDownloadsProvider)
    : Platform.isAndroid && runsWithoutScreen
    ? ref.watch(androidDownloadsProvider)
    : ref.watch(ownEngineProvider);
