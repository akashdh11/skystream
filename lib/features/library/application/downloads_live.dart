/// What makes Library's Downloads live (plan 5B, 5B-R17): that the downloads
/// are looked after while they show, how each stands from tick to tick, and
/// whether its title can be opened.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadState;
import 'package:skystream/common/downloads/title_watch.dart'
    show downloadStateOf;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/features/library/application/library_downloads.dart';

part 'downloads_live.g.dart';

/// Has what is to go on go on ([DownloadManager.attend]) for as long as somebody
/// watches it: once there is a list, and whenever the app comes back. Library's
/// Downloads watch it.
@riverpod
void downloadsAttended(Ref ref) {
  final foreground = ref.watch(appLifecycleControllerProvider).foreground;
  void attend() {
    if (foreground.value) unawaited(ref.read(downloadManagerProvider).attend());
  }

  foreground.addListener(attend);
  ref
    ..onDispose(() => foreground.removeListener(attend))
    ..listen(libraryDownloadsProvider.select((rows) => rows.hasValue), (
      _,
      isThere,
    ) {
      if (isThere) attend();
    }, fireImmediately: true);
}

/// How the download [taskId] stands now, with its numbers, as a title's page is
/// told it. Null when it is no longer listed, and once the person has removed
/// it.
@riverpod
DownloadState? downloadStanding(Ref ref, String taskId) {
  if (ref.watch(
    leavingDownloadsProvider.select((leaving) => leaving.contains(taskId)),
  )) {
    return null;
  }
  final row = ref.watch(
    downloadRowsByIdProvider.select((rows) => rows[taskId]),
  );
  if (row == null) return null;
  return downloadStateOf(row, ref.watch(downloadTickProvider(taskId)));
}

/// Whether the title of the download [taskId] can be opened, or may be: while an
/// extension still loads nobody knows, and the press asks again
/// (`lookUpTitle`).
@riverpod
bool downloadOpens(Ref ref, String taskId) {
  final saved = ref.watch(
    downloadRowsByIdProvider.select(
      (rows) => switch (rows[taskId]) {
        final row? => SavedTitle.ofDownload(row),
        null => null,
      },
    ),
  );
  if (saved == null) return false;
  final view = ref.watch(searchableProvidersProvider).value;
  return waitsForProviders(saved, view) ||
      savedTitleTarget(saved, view: view) != null;
}
