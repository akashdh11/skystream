import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart' show BuildContext, ValueChanged;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/settings/settings.dart'
    show SettingLoss, SettingValue, settingEditsProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// What was lost last, by where it was said: the row, the sentence, and when its
/// toast has gone.
final Expando<(String, SettingLoss, DateTime)> _said = Expando('settingSaver');

/// What sets [setting], and says so in a toast when that can't be kept (R11).
/// The log names the row, [rowId], and never the value.
///
/// A held key loses a value with each repeat on a disk that refuses. The toast
/// that stands says it of all of them.
///
/// It is taken at the press, with all it needs, because the row may be gone by
/// the time there is something to set, or by the time a save fails.
ValueChanged<Object?> settingSaver(
  BuildContext context,
  SettingValue<Object?> setting, {
  required String rowId,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final toasts = NfToasts.of(context);
  return (value) => container
      .read(settingEditsProvider.notifier)
      .set(
        setting,
        value,
        onLost: (loss, error) {
          talker.warning(
            'Settings: $rowId is not saved (${error.runtimeType})',
          );
          // In the language the app speaks now. It may be the one just picked,
          // and a store can refuse it before a frame has shown it.
          final l10n = textsIn(container.read(appLocaleProvider));
          final toast = NfToast(switch (loss) {
            SettingLoss.untilClosed => l10n.settingsNotSaved,
            SettingLoss.undone => l10n.settingsNotSavedUndone,
          }, kind: NfToastKind.error);
          final now = clock.now();
          if (_said[toasts] case (final row, final said, final until)
              when row == rowId && said == loss && now.isBefore(until)) {
            return;
          }
          _said[toasts] = (rowId, loss, now.add(toast.effectiveDuration));
          toasts.show(toast);
        },
      );
}
