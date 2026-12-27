import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show confirmNf;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show isNoRoom;
import 'package:skystream/app/bootstrap/bare_app.dart' show BareApp;
import 'package:skystream/app/bootstrap/migration_screen.dart'
    show StartupFailureView;
import 'package:skystream/app/storage/factory_reset.dart' show FactoryReset;
import 'package:skystream/app/storage/factory_reset_dialog.dart'
    show askFactoryReset;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the app shows in place of itself when start-up cannot open what the
/// first frame needs, the support folder or the preferences:
/// [StartupFailureView], with Retry, in a [BareApp].
///
/// The language is the device's, since there are no preferences to say
/// otherwise. Retry has `autofocus`, so a TV remote reaches it with no
/// `FocusEngine` above.
///
/// Settings that are broken, and stay broken, would keep the app shut for good,
/// so it has two ways out, each with a question of its own (plan 6F, R13). A
/// device that is full gets neither: there nothing is broken.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({
    super.key,
    required this.error,
    required this.onRetry,
    required this.facts,
    this.resetSettings,
    this.factoryReset,
  });

  /// Why start-up could not go on.
  final Object error;

  /// Tries again: the start, or the preferences.
  final VoidCallback onRetry;

  /// What start-up knows of the device.
  final DeviceFacts facts;

  /// Deletes the settings and tries again, or null when they aren't what failed.
  final Future<void> Function()? resetSettings;

  /// Deletes everything, or null when there is no folder to delete it from.
  final FactoryReset? factoryReset;

  @override
  Widget build(BuildContext context) {
    final noRoom = isNoRoom(error);
    return BareApp(
      facts: facts,
      page: StartupFailureView(
        error: error,
        noRoom: noRoom,
        onRetry: onRetry,
        onResetSettings: switch (resetSettings) {
          final reset? when !noRoom => (context) => unawaited(
            _askSettings(context, reset),
          ),
          _ => null,
        },
        onFactoryReset: switch (factoryReset) {
          final reset? when !noRoom => (context) => unawaited(
            askFactoryReset(context, reset),
          ),
          _ => null,
        },
      ),
    );
  }

  static Future<void> _askSettings(
    BuildContext context,
    Future<void> Function() reset,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final yes = await confirmNf(
      context,
      title: l10n.settingsResetOnly,
      body: l10n.settingsResetOnlyLine,
      confirmLabel: l10n.settingsResetConfirm,
      cancelLabel: l10n.cancel,
      danger: true,
    );
    if (yes) await reset();
  }
}
