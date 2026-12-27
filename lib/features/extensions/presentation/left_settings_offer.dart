import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/features/extensions/application/left_settings.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Offers to delete what the extensions left behind that went with a repository
/// (plan 6C, 6C-14): asks with their number, does it, and says how it ended.
///
/// It works after the page has gone: the question lies over whatever the person
/// is at by then.
final class LeftSettingsOffer {
  LeftSettingsOffer(
    this._left, {
    required ExtensionSystem system,
    required this._toasts,
    required this._over,
  }) : _texts = HubTexts(AppLocalizations.of(_over)!, system: system);

  final LeftSettings _left;
  HubTexts _texts;
  final NfToasts _toasts;

  /// The app's own navigator, which stays.
  final BuildContext _over;

  AppLocalizations get _l10n => _texts.l10n;

  /// Says that something was left, under [title] if there is one, with the way
  /// to delete it. A TV draws no action: there the repository's row has it.
  void show({String? title}) => _toasts.show(
    NfToast(
      _l10n.extLeftBehind(_left.row.of.length),
      title: title,
      action: NfToastAction(
        label: _texts.forgetLeft(_left.row.of.length),
        onPressed: () => unawaited(ask()),
      ),
    ),
  );

  /// Asks, by who still has something here and isn't installed again, and
  /// deletes that. The question starts on Cancel.
  Future<void> ask() async {
    if (_left.isAsked) return;
    _left.isAsked = true;
    try {
      final which = await _left.look();
      if (which.isEmpty) return _toasts.show(NfToast(_l10n.extLeftNone));
      if (!_over.mounted) return;
      // The toast may have stood while the app's language changed.
      _texts = HubTexts(AppLocalizations.of(_over)!, system: _texts.system);
      final agrees = await confirmNf(
        _over,
        title: _l10n.extLeftTitle(which.length),
        body: _l10n.extLeftBody,
        confirmLabel: _l10n.delete,
        danger: true,
      );
      if (!agrees) return;
      _say(await _left.delete(which));
    } finally {
      _left.isAsked = false;
    }
  }

  void _say(LeftEnd end) => _toasts.show(switch (end) {
    (:final failed, :final fault?, deleted: _) => NfToast(
      _texts.reason(fault),
      title: _l10n.extLeftFailed(failed),
      kind: NfToastKind.error,
    ),
    (deleted: 0, failed: _, fault: _) => NfToast(_l10n.extLeftNone),
    (:final deleted, failed: _, fault: _) => NfToast(
      _l10n.extLeftForgotten(deleted),
      kind: NfToastKind.success,
    ),
  });
}
