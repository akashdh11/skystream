import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppChannel;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/background/background_updates_provider.dart'
    show backgroundUpdatesWantedProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_check.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/startup/background_updates.dart'
    show backgroundUpdatesWanted, kNoBackgroundUpdates;
import 'package:version/version.dart';

part 'app_update.g.dart';

/// Whether this build looks for newer versions of itself at all (plan 6F,
/// ruling R14).
///
/// A preview doesn't: the release it would find installs beside it, not over
/// it. Nor does a build whose packager brings the updates
/// (`SKYSTREAM_NO_BACKGROUND_UPDATES`). Neither has the row in About.
@Riverpod(keepAlive: true)
bool appUpdatesOffered(Ref ref) =>
    channelHasUpdates(AppChannel.current) &&
    backgroundUpdatesWanted(noBackgroundUpdates: kNoBackgroundUpdates) &&
    ref.watch(backgroundUpdatesWantedProvider);

/// Whether what GitHub publishes installs over a copy of [channel].
@visibleForTesting
bool channelHasUpdates(AppChannel channel) => channel == AppChannel.production;

/// What is known of a newer version of the app.
@immutable
final class UpdateState {
  const UpdateState({
    this.checking = false,
    this.checkedAt,
    this.newer,
    this.release,
    this.problem,
  });

  /// Whether GitHub is being asked now.
  final bool checking;

  /// When it last answered, also in an earlier run of the app.
  final DateTime? checkedAt;

  /// The tag of the newer version there is, also when an earlier run found it.
  final String? newer;

  /// That version's release, once this run has asked. After a start only [newer]
  /// is known: a check brings the rest.
  final AppRelease? release;

  /// Why the last check of this run came to nothing, or null when it didn't.
  /// What an earlier one found still stands beside it.
  final UpdateProblem? problem;

  @override
  bool operator ==(Object other) =>
      other is UpdateState &&
      other.checking == checking &&
      other.checkedAt == checkedAt &&
      other.newer == newer &&
      identical(other.release, release) &&
      other.problem == problem;

  @override
  int get hashCode => Object.hash(checking, checkedAt, newer, release, problem);
}

/// Whether there is a newer version of the app: asked once a day by start-up
/// ([checkIfDue]) and whenever a person asks ([check]).
@Riverpod(keepAlive: true)
class AppUpdate extends _$AppUpdate {
  Future<UpdateAnswer>? _asking;

  /// The last moment a [DateTime] can hold.
  static const int _latestTime = 8640000000000000;

  @override
  UpdateState build() {
    _asking = null;
    final prefs = ref.watch(preferencesProvider);
    final at = prefs.peek(PrefKeys.updateCheckedAt);
    // Never asked, or a number that is no time.
    if (at <= 0 || at > _latestTime) return const UpdateState();
    final found = prefs.peek(PrefKeys.updateFoundTag);
    if (found != null) unawaited(_forgetIfInstalled(found));
    return UpdateState(
      checkedAt: DateTime.fromMillisecondsSinceEpoch(at),
      newer: found,
    );
  }

  /// An update that has been installed since is no news any more.
  Future<void> _forgetIfInstalled(String tag) async {
    final version = versionOfTag(tag);
    final own = await ownVersion(ref);
    if (!ref.mounted || own == null || state.newer != tag) return;
    if (version != null && version > own) return;
    state = UpdateState(checking: state.checking, checkedAt: state.checkedAt);
    await _keep(null);
  }

  /// Asks GitHub. A second call while one is out gets its answer.
  Future<UpdateAnswer> check() => _asking ??= _check().whenComplete(() {
    _asking = null;
  });

  /// Asks if the last answer is a day old ([nextUpdateCheck]), or if there never
  /// was one. A clock that was set back since counts as a day.
  Future<void> checkIfDue() async {
    final last = state.checkedAt;
    final now = clock.now();
    if (last != null &&
        !now.isBefore(last) &&
        now.isBefore(nextUpdateCheck(last))) {
      return;
    }
    await check();
  }

  Future<UpdateAnswer> _check() async {
    final before = state;
    state = UpdateState(
      checking: true,
      checkedAt: before.checkedAt,
      newer: before.newer,
      release: before.release,
    );
    final dio = ref.read(skyDioProvider);
    final own = await ownVersion(ref);
    // Without its own version the app can't compare.
    final answer = own == null
        ? const NoUpdateAnswer(UpdateProblem.unreadable)
        : await UpdateCheck(dio: dio, own: own).ask();
    if (!ref.mounted) return answer;
    switch (answer) {
      case NoUpdateAnswer(:final problem):
        talker.info('Update check: ${problem.name}');
        // As it is now, not as it was before the question: that the update has
        // been installed can come out meanwhile.
        state = UpdateState(
          checkedAt: state.checkedAt,
          newer: state.newer,
          release: state.release,
          problem: problem,
        );
      case UpToDate():
        state = UpdateState(checkedAt: clock.now());
        await _keep(null);
      case NewerRelease(:final release):
        talker.info('Update check: ${release.tag} is newer');
        state = UpdateState(
          checkedAt: clock.now(),
          newer: release.tag,
          release: release,
        );
        await _keep(release.tag);
    }
    return answer;
  }

  /// What the next start has to know. A disk that refuses it costs one more
  /// question.
  Future<void> _keep(String? tag) async {
    final prefs = ref.read(preferencesProvider);
    final at = state.checkedAt?.millisecondsSinceEpoch ?? 0;
    try {
      await prefs.set(PrefKeys.updateFoundTag, tag);
      await prefs.set(PrefKeys.updateCheckedAt, at);
    } on Object catch (error) {
      talker.warning('Update check: not kept (${error.runtimeType})');
    }
  }
}

/// The version of the app that runs, or null when nothing says it.
Future<Version?> ownVersion(Ref ref) async {
  try {
    final shown = await ref.read(keptAppVersionProvider.future);
    return versionOfTag(shown.split(' ').first);
  } on Object {
    return null;
  }
}
