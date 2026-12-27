import 'dart:async' show unawaited;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfToast, NfToastAction, NfToastKind, NfToasts;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, IdleContext, IdlePriority, IdleScheduler, IdleTask;
import 'package:sky_data/sky_data.dart' show PrefKeys;

import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider;
import 'package:skystream/app/shell/page_on_top.dart' show isRootPageOnTop;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart'
    show rootNavigatorKey;
import 'package:skystream/common/updates/app_update.dart'
    show appUpdateProvider;
import 'package:skystream/common/updates/update_dialog.dart';
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/common/updates/update_words.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

part 'update_prompt.g.dart';

/// The app's word about a newer version, over its own navigator.
@Riverpod(keepAlive: true)
UpdatePrompt updatePrompt(Ref ref) {
  final prompt = UpdatePrompt(
    container: ref.container,
    scheduler: ref.watch(appIdleSchedulerProvider),
    context: () => rootNavigatorKey.currentContext,
  );
  ref.onDispose(prompt.dispose);
  return prompt;
}

/// Tells of a newer version, once for each release and only when nobody is in
/// the middle of something (plan 6F, rulings R15 and R16).
///
/// - **At rest** is what the idle scheduler calls idle, two seconds without a
///   press in an app that is in front, without the player, and a page on top: no
///   dialog and no panel. Until it is, the word waits.
/// - **Not over the first-run page** (plan 7B, Task 1): in an install's very
///   first launch the word waits until a repository, an extension or an add-on
///   is stored. An app that came from version 2 is no such install, whatever
///   its import could bring. From the second launch on it doesn't: if a fault of this version
///   keeps somebody from adding a repository, they have to hear of the next one.
/// - **Once for each release:** what was declined, by Later or by Back, isn't
///   told again (`PrefKeys.declinedUpdateTag`). What failed, or was hidden on
///   its way, is told again at the next start, not in this one.
/// - **A file that came behind a closed dialog** is told by a toast, and so is
///   one that didn't. Both wait for the player to close, and the installer never
///   opens by itself then.
class UpdatePrompt {
  UpdatePrompt({
    required this._container,
    required this._scheduler,
    required this._context,
  });

  static const String _task = 'app.update-prompt';

  /// How long it waits before it looks again whether a dialog has gone.
  static const Duration _patience = Duration(seconds: 30);

  /// How long the stores have to say what is installed.
  static const Duration _storesLimit = Duration(seconds: 5);

  final ProviderContainer _container;
  final IdleScheduler _scheduler;

  /// The root navigator's, which lies under the app's toast host.
  final BuildContext? Function() _context;

  final List<ProviderSubscription<Object?>> _heard = [];

  /// The releases this run has told of.
  final Set<String> _told = {};

  /// Whether this run has asked GitHub for the notes of a version that an
  /// earlier one found.
  bool _hasAsked = false;

  /// Whether this is the install's very first launch, with nothing stored yet as
  /// last looked.
  bool _isBare = false;

  /// Begins to listen. Start-up calls it once, when the settings are there, and
  /// says whether version 2 has left anything on this device ([hasV2Data]).
  void start({required bool hasV2Data}) {
    if (_heard.isNotEmpty) return;
    final settings = _container.read(preferencesProvider);
    final isFirst = !settings.peek(PrefKeys.hasLaunched);
    if (isFirst) settings.set(PrefKeys.hasLaunched, true).ignore();
    _isBare = isFirst && !hasV2Data;
    _heard.add(_container.listen(appUpdateProvider, (_, _) => _look()));
    if (_container.read(appFetchesUpdatesProvider)) {
      _heard.add(
        _container.listen<UpdateFile>(updateDownloadProvider, _fileChanged),
      );
    }
    _look();
  }

  void dispose() {
    for (final subscription in _heard) {
      subscription.close();
    }
    _scheduler.cancel(_task);
  }

  UpdateDialog get _dialog => _container.read(updateDialogProvider);

  /// The release nobody has been told of yet, or null.
  String? get _news {
    if (_dialog.isOpen) return null;
    if (_container.read(appFetchesUpdatesProvider) &&
        _container.read(updateDownloadProvider) is UpdateFileComing) {
      return null;
    }
    final tag = _dialog.subject;
    final declined = _container
        .read(preferencesProvider)
        .peek(PrefKeys.declinedUpdateTag);
    return tag == null || tag == declined || _told.contains(tag) ? null : tag;
  }

  void _look({Duration? later}) {
    if (_news == null || !_dialog.isReady && _hasAsked) return;
    _scheduler.schedule(
      IdleTask(
        id: _task,
        priority: IdlePriority.low,
        notBefore: later == null ? null : clock.now().add(later),
        run: _tell,
      ),
    );
  }

  Future<void> _tell(IdleContext idle) async {
    if (_news == null) return;
    if (_isBare && !await _hasSomething()) return _look(later: _patience);
    _isBare = false;
    // Asked anew: the stores took a moment, in which somebody may have begun to
    // do something. The next rest comes.
    if (idle.shouldYield) return _look();
    final tag = _news;
    if (tag == null) return;
    if (!_dialog.isReady) {
      // Its answer changes the state, which looks again.
      _hasAsked = true;
      await _container.read(appUpdateProvider.notifier).check();
      return;
    }
    final context = _context();
    if (context == null || !context.mounted || !isRootPageOnTop(context)) {
      _look(later: _patience);
      return;
    }
    _told.add(tag);
    // Not awaited: it is open for as long as the person likes.
    unawaited(_dialog.show(context, unasked: true));
  }

  /// Whether a repository, an extension of any system or an add-on is stored. A
  /// store that can't be read, or doesn't answer, keeps nobody from hearing of a
  /// newer version.
  Future<bool> _hasSomething() async {
    try {
      return await _isAnythingStored().timeout(_storesLimit);
    } on Object catch (error) {
      talker.warning(
        'What is installed could not be read for the update prompt '
        '(${error.runtimeType})',
      );
      return true;
    }
  }

  Future<bool> _isAnythingStored() async {
    final repositories = _container.read(extensionRepositoryStoreProvider);
    final plugins = _container.read(extensionPluginStoreProvider);
    for (final system in ExtensionSystem.values) {
      if ((await repositories.list(system)).isNotEmpty) return true;
      if ((await plugins.installed(system)).isNotEmpty) return true;
    }
    return false;
  }

  void _fileChanged(UpdateFile? before, UpdateFile now) {
    if (before is! UpdateFileComing) return _look();
    final context = _context();
    if (_dialog.isOpen || context == null || !context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    switch (now) {
      case UpdateFileReady(:final tag):
        _told.add(tag);
        final ready = l10n.updateReady(versionText(tag));
        final toast = context.nf.device == DeviceClass.tv
            ? NfToast(
                l10n.updateReadyWay(l10n.settings, l10n.about),
                title: ready,
                kind: NfToastKind.success,
                duration: const Duration(seconds: 6),
                waits: true,
              )
            : NfToast(
                ready,
                kind: NfToastKind.success,
                action: NfToastAction(
                  label: l10n.install,
                  onPressed: () {
                    final context = _context();
                    if (context == null || !context.mounted) return;
                    unawaited(_dialog.show(context, installing: true));
                  },
                ),
                waits: true,
              );
        NfToasts.of(context).show(toast);
      case UpdateFileFailed(:final tag):
        _told.add(tag);
        NfToasts.of(context).show(
          NfToast(
            l10n.updateFileProblem(now),
            title: l10n.updateAvailableTag(tag),
            kind: NfToastKind.error,
            waits: true,
          ),
        );
      case UpdateFileComing() || NoUpdateFile():
        break;
    }
  }
}
