/// v2's `AddonSubtitleService` (plan 2I, Task 2I-5; Rulings 2I-3, 2I-8 and
/// 2I-22 (1)): the Stremio add-ons a subtitle search asks, and each one's
/// subtitles, through the Stremio runtime.
library;

import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, StremioRuntime;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import 'addon_manifest.dart';
import 'addon_stream_source.dart';

part 'addon_subtitle_service.g.dart';

/// Subtitles from the add-ons that serve them, for the player's subtitle
/// search, with OpenSubtitles' keyless add-on beside the ones installed, so
/// subtitles are there out of the box (Ruling 2I-8), unless the person
/// switched it off or removed it (6G-R7).
class AddonSubtitleService {
  /// A service that takes the runtime from [_runtime] at each ask.
  AddonSubtitleService(this._runtime);

  final StremioRuntime Function() _runtime;

  /// The add-ons a subtitle search asks, in [installed]'s order: the active
  /// ones that serve subtitles, then OpenSubtitles v3 unless it is one of
  /// them or may not help (`StremioRuntime.subtitleSourcesOf`). All it reads
  /// of the runtime is who may help (`StremioRuntime.help`), and it never
  /// throws: over a runtime that can't be read both help, so the search keeps
  /// its other sources.
  List<ManagedAddon> sources(List<ManagedAddon> installed) {
    try {
      return StremioRuntime.subtitleSourcesOf(installed, help: _runtime().help);
    } on Object {
      return StremioRuntime.subtitleSourcesOf(installed);
    }
  }

  /// [addon]'s subtitles for [id] (`tt0133093`, or `tt0903747:2:5` for an
  /// episode), as the runtime asks for them: by each type the add-on takes
  /// [type] by, in turn, until one answers some.
  ///
  /// It asks under a scope that [cancelToken]'s cancel cancels, and a token
  /// cancelled already asks nothing. Any failure, a cancel included, gives
  /// none, as v2's did: a closed runtime, as safe start's is, refuses at
  /// once.
  Future<List<AddonSubtitleTrack>> ask(
    ManagedAddon addon, {
    required String type,
    required String id,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) return const [];
    final scope = CallScope();
    unawaited(cancelToken?.whenCancel.then((_) => scope.cancel()));
    try {
      return await _runtime().subtitles(addon, type, id, scope: scope);
    } on Object {
      return const [];
    }
  }
}

/// The app's [AddonSubtitleService], over [stremioRuntimeProvider] read at
/// each ask, never watched.
@Riverpod(keepAlive: true)
AddonSubtitleService addonSubtitleService(Ref ref) =>
    AddonSubtitleService(() => ref.read(stremioRuntimeProvider));
