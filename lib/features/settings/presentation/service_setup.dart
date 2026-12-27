import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/settings/settings.dart'
    show SettingLoss, SettingsReader;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/settings/presentation/service_form.dart';

/// Opens [form] and has [keep] store what it closes with. It says so when the
/// service takes it, and when it couldn't be stored, which means [loss] for it.
/// It completes with whether there was anything to store.
///
/// What is needed for that is taken at the press: the row, or the page, that
/// asked may be gone by the time the form closes. The log names [rowId] and
/// never an entry.
Future<bool> setUpService<T extends Object>(
  BuildContext context, {
  required String rowId,
  required ServiceForm<T> form,
  required Future<void> Function(SettingsReader read, T value) keep,
  required SettingLoss loss,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final toasts = NfToasts.of(context);
  final result = await showServiceForm(context, form: form);
  if (result == null) return false;
  var stored = true;
  try {
    await keep(container.read, result.value);
  } on Object catch (error) {
    talker.warning('Settings: $rowId is not saved (${error.runtimeType})');
    stored = false;
  }
  if (stored && !result.taken) return true;
  final l10n = textsIn(container.read(appLocaleProvider));
  toasts.show(
    stored
        ? NfToast(l10n.accountSetUp(form.service), kind: NfToastKind.success)
        : NfToast(switch (loss) {
            SettingLoss.untilClosed => l10n.settingsNotSaved,
            SettingLoss.undone => l10n.settingsNotSavedUndone,
          }, kind: NfToastKind.error),
  );
  return true;
}
