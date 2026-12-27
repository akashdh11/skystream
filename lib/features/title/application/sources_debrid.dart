import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridProgress, debridSettingsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show StremioOrigin, TmdbOrigin;
import 'package:skystream/common/sources/source_debrid.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;

part 'sources_debrid.g.dart';

/// A torrent on its way through debrid, to play or to be saved.
@immutable
final class DebridWait {
  const DebridWait(this.link, {this.progress, this.isToSave = false});

  /// The torrent.
  final SourceLink link;

  /// Where it is, or null until debrid's first word.
  final DebridProgress? progress;

  /// Whether its file is to be saved.
  final bool isToSave;
}

/// Whether a link to [request]'s title can be a torrent, so that debrid has a say
/// in its panel.
bool canHaveTorrents(SourcesRequest request) => switch (request.title.origin) {
  StremioOrigin() || TmdbOrigin() => true,
  _ => false,
};

/// Debrid, for one open sources panel (plan 4A, 4A-R8; plan 4E, 4E-R15): the
/// torrent that was picked there, or is to be saved, and waits for a direct link,
/// or null.
///
/// The panel stays open meanwhile and says each step, and the person can go back
/// to its list. What was asked ends with that ([cancel]), with another link
/// ([through], [toSave]) and with the panel: nothing of it plays or is saved, not
/// even later.
@riverpod
class SourcesDebrid extends _$SourcesDebrid {
  /// The ask that runs, the torrent it is for, and whether that is to be saved.
  CallScope? _asking;
  SourceLink? _link;
  bool _isToSave = false;

  @override
  DebridWait? build(SourcesRequest request) {
    ref.onDispose(() => _asking?.cancel());
    return null;
  }

  /// [pick] as it plays: a torrent with debrid's direct link, once debrid has it,
  /// and without one when it is off or has none. Anything else, and with debrid
  /// known to be off a torrent too, is given back at once.
  ///
  /// It takes the place of the pick that waits. Null for a pick that has lost
  /// its place, or was cancelled, and for the one that waits already.
  ///
  /// The state stays as it is once the link is there: the panel goes then.
  FutureOr<SourcesPick?> through(SourcesPick pick) {
    final link = pick.picked;
    if (_waits(link, toSave: false)) return null;
    cancel();
    if (!link.isTorrent) return pick;
    final isOn = ref.read(debridSettingsProvider).value?.isConfigured;
    return isOn == false ? pick : _ask(pick, isOn: isOn ?? false);
  }

  /// Asks debrid for [pick]'s torrent. Its settings are read first, unless it is
  /// known that debrid [isOn]: until then nothing is shown.
  Future<SourcesPick?> _ask(SourcesPick pick, {required bool isOn}) async {
    final link = _link = pick.picked;
    final scope = _asking = CallScope();
    if (!isOn) {
      final settings = await ref.read(debridSettingsProvider.future);
      if (scope.isCancelled) return null;
      if (!settings.isConfigured) {
        cancel();
        return pick;
      }
    }
    state = DebridWait(link);
    final direct = await debridLinkOf(
      ref.read,
      link,
      isEpisode: request.playedEpisode != null,
      scope: scope,
      languageName: ref.read(subtitleLanguageNameProvider),
      onStep: (progress) {
        if (!scope.isCancelled) state = DebridWait(link, progress: progress);
      },
    );
    return scope.isCancelled ? null : pick.through(direct);
  }

  /// The file of [link], a magnet, to be saved from debrid's link to it, or why it
  /// has none. With [wantsSeason] others of the season are saved after it.
  ///
  /// It takes the place of what waits, a play of the same torrent too. Null when
  /// it has lost its own place, or was cancelled, and for the one that waits to
  /// be saved already. The panel stays, so the state ends with the answer.
  Future<DebridToSave?> toSave(
    SourceLink link, {
    required bool wantsSeason,
  }) async {
    if (_waits(link, toSave: true)) return null;
    cancel();
    final torrent = link.toStreamResult(
      languageName: ref.read(subtitleLanguageNameProvider),
    );
    if (torrent == null) return (link: null, why: null);
    final scope = _asking = CallScope();
    _link = link;
    _isToSave = true;
    state = DebridWait(link, isToSave: true);
    final file = await debridFileOf(
      ref.read,
      torrent,
      fileName: link.stremio?.filename,
      isEpisode: request.playedEpisode != null,
      wantsSeason: wantsSeason,
      scope: scope,
      onStep: (progress) {
        if (scope.isCancelled) return;
        state = DebridWait(link, progress: progress, isToSave: true);
      },
    );
    if (scope.isCancelled) return null;
    cancel();
    return file;
  }

  /// Whether [link] is what waits, for the same.
  bool _waits(SourceLink link, {required bool toSave}) =>
      _isToSave == toSave && (_link?.isSameAs(link) ?? false);

  /// Ends what is asked. The torrent that waits plays nothing, and isn't saved.
  void cancel() {
    _asking?.cancel();
    _asking = null;
    _link = null;
    _isToSave = false;
    if (state != null) state = null;
  }
}
