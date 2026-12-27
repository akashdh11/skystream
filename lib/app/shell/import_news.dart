import 'dart:async' show unawaited;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show IdleContext, IdlePriority, IdleScheduler, IdleTask;
import 'package:sky_data/sky_data.dart'
    show ImportMissing, ImportStep, PrefKeys, Preferences, Profile, V2Importer;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider;
import 'package:skystream/app/shell/import_news_alert.dart';
import 'package:skystream/app/shell/page_on_top.dart' show isRootPageOnTop;
import 'package:skystream/common/data/data_providers.dart'
    show openProfileIdProvider, preferencesProvider, v2ImporterProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart'
    show rootNavigatorKey;
import 'package:skystream/common/riverpod/never_retry.dart' show neverRetry;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionsProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'import_news.g.dart';

/// The app's word about what version 2 left behind, over its own navigator.
@Riverpod(keepAlive: true)
ImportNews importNews(Ref ref) {
  final news = ImportNews(
    settings: ref.watch(preferencesProvider),
    importer: () => ref.read(v2ImporterProvider),
    isFirstProfile: () => ref.read(openProfileIdProvider) == Profile.firstId,
    isSignedIn: () => ref.read(trackerSessionsProvider).isAnybodySignedIn(),
    scheduler: ref.watch(appIdleSchedulerProvider),
    context: () => rootNavigatorKey.currentContext,
  );
  ref
    ..listen(openProfileIdProvider, (_, _) => news.start())
    ..onDispose(news.dispose);
  return news;
}

/// The parts of version 2's data that a try can still bring, for the row in
/// Settings (plan 7A, part B). None while the import isn't over, and none for
/// another profile than the first, whose that data is.
@Riverpod(retry: neverRetry)
Future<Set<ImportStep>> importPartsLeft(Ref ref) async {
  if (ref.watch(openProfileIdProvider) != Profile.firstId) return const {};
  final importer = ref.watch(v2ImporterProvider);
  return importer.peekDone() ? (await importer.missing()).steps : const {};
}

/// Asks whether to try [importPartsLeft] again, and does.
Future<void> askImportAgain(BuildContext context, WidgetRef ref) async {
  final parts = ref.read(importPartsLeftProvider).value ?? const {};
  if (parts.isEmpty) return;
  final importer = ref.read(v2ImporterProvider);
  await showImportNews(
    context,
    ImportNewsLines.ofParts(parts),
    isAskedFor: true,
    tryAgain: importer.tryAgain,
  );
  // A part can be settled without anything to bring, and the app goes on then.
  if (context.mounted) ref.invalidate(importPartsLeftProvider);
}

/// Tells once, in an alert, what the import from version 2 couldn't bring over,
/// and what the person can do about it (plan 7A, R7 to R9).
///
/// - **At rest,** as the update prompt is: what the idle scheduler calls idle,
///   with a page on top ([isRootPageOnTop]). It goes before that prompt, which
///   finds the alert on top and waits.
/// - **Once:** [PrefKeys.v2ImportTold] is set when the alert has closed. An app
///   that ends while it stands there says it again.
/// - **A start with nothing to tell** reads one setting. Only while that is unset
///   is the import asked, and one that missed nothing sets it too.
/// - **While the import isn't done,** or was put off, there is nothing to tell
///   yet.
/// - **Only in the first profile,** whose that data is. It looks again when another
///   one opens.
/// - **To sign in again** is told only to somebody who isn't signed in. While the
///   device's store won't say, the alert leaves that out, and one that would say
///   nothing else waits for the next start.
class ImportNews {
  /// News of what [importer] says is missing, over [context], the root
  /// navigator's, or null while there is none.
  ImportNews({
    required this._settings,
    required this._importer,
    required this._isFirstProfile,
    required this._isSignedIn,
    required this._scheduler,
    required this._context,
  });

  static const String _task = 'app.import-news';

  /// How long it waits before it looks again whether a dialog has gone.
  static const Duration _patience = Duration(seconds: 30);

  final Preferences _settings;
  final V2Importer Function() _importer;

  /// Whether the first profile is open.
  final bool Function() _isFirstProfile;

  /// Whether somebody is signed in at a tracker, or null when nobody can say.
  /// It is asked only where sign-ins are among what is missing.
  final Future<bool?> Function() _isSignedIn;
  final IdleScheduler _scheduler;
  final BuildContext? Function() _context;

  bool _disposed = false;

  /// Has it told at the next rest, if there is anything to tell. Start-up calls
  /// it once, when the stores are open.
  void start() => _look();

  void dispose() {
    _disposed = true;
    _scheduler.cancel(_task);
  }

  void _look({Duration? later}) {
    if (_disposed || _settings.peek(PrefKeys.v2ImportTold)) return;
    _scheduler.schedule(
      IdleTask(
        id: _task,
        priority: IdlePriority.normal,
        notBefore: later == null ? null : clock.now().add(later),
        run: _tell,
      ),
    );
  }

  Future<void> _tell(IdleContext idle) async {
    final importer = _importer();
    if (!importer.peekDone() || !_isFirstProfile()) return;
    final ImportMissing missing;
    try {
      missing = await importer.missing();
    } on Object catch (error) {
      // The next start asks again.
      talker.warning(
        'What version 2 left behind could not be read (${error.runtimeType})',
      );
      return;
    }
    if (_disposed) return;
    final signedIn = ImportNewsLines.asksForSignIns(missing)
        ? await _isSignedIn()
        : false;
    if (_disposed) return;
    final lines = ImportNewsLines.of(missing, isSignedIn: signedIn ?? true);
    if (lines == null) {
      if (signedIn == null) return;
      return _settings.set(PrefKeys.v2ImportTold, true);
    }
    final context = _context();
    // The answers took a moment, in which a film may have begun: the player is
    // a page too.
    if (idle.shouldYield ||
        context == null ||
        !context.mounted ||
        !_isFirstProfile() ||
        !isRootPageOnTop(context)) {
      _look(later: _patience);
      return;
    }
    // Not awaited: it is open for as long as the person likes.
    unawaited(_show(context, lines));
  }

  Future<void> _show(BuildContext context, ImportNewsLines lines) =>
      showImportNews(
        context,
        lines,
        tryAgain: () => _importer().tryAgain(),
        onRead: () => _settings.set(PrefKeys.v2ImportTold, true),
      );
}
