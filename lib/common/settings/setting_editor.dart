import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/settings/setting_value.dart';

part 'setting_editor.g.dart';

/// What the app goes on with after a value could not be kept.
enum SettingLoss {
  /// The new value, until the app closes: the preferences hold what was picked
  /// although the disk refused it.
  untilClosed,

  /// The value before it, or whatever else the setting says now. A value that
  /// was in force already and could not be saved again counts as this too.
  undone,
}

/// Hears that a value could not be kept: what the app goes on with, and what
/// went wrong.
typedef SettingLost = void Function(SettingLoss loss, Object error);

/// A value on its way to its setting.
@immutable
final class SettingEdit {
  const SettingEdit._(this.value);

  /// What the setting shows while it is on its way.
  final Object? value;
}

/// The values that somebody is setting now, by their settings (plan 6B, Ruling
/// 6B-R3). None at rest.
///
/// A value that is [set] shows at once, wherever `SettingValue.shown` is read:
/// in the row, in its form, in a preview and in a condition, all of them in one
/// frame. It is on its way to the store from then on:
///
/// - **Saves never queue up.** One save of a setting runs, the newest value
///   waits for it, and those between are dropped. A save that runs is never cut
///   off.
/// - **Saves that write one name take turns**, in the order in which their
///   values were set. So an opacity that still waits can't undo the "Off" that
///   was picked after it. Others run side by side.
/// - **The last one lets go.** Once the setting's last save is done and the
///   setting says so too, or once it has failed, the setting shows what it is
///   again. From then on a change from elsewhere shows.
///
/// It outlives the page: what still waits is saved when the page has closed. It
/// doesn't outlive a restart of the app.
@Riverpod(keepAlive: true)
class SettingEdits extends _$SettingEdits {
  /// The saves that run or wait, in the order of their turns.
  final List<_Save> _line = [];

  @override
  Map<SettingValue<Object?>, SettingEdit> build() => const {};

  /// Shows [value] as [setting]'s at once, and saves it as soon as its turn
  /// comes. [onLost] hears it when the value could not be kept, unless a newer
  /// one was set meanwhile.
  ///
  /// A value that is in force already is saved too: after a write that the disk
  /// refused, the app goes on with the new value and the store has the old one,
  /// so to set it again has to try again.
  void set(
    SettingValue<Object?> setting,
    Object? value, {
    required SettingLost onLost,
  }) {
    final edit = SettingEdit._(value);
    _line
      ..removeWhere((save) => !save.runs && save.setting == setting)
      ..add(_Save(setting, edit, onLost));
    state = {...state, setting: edit};
    _next();
  }

  /// Starts every save that nothing before it in the line keeps waiting.
  void _next() {
    // The settings and the names that are taken by the saves before.
    final taken = <Object>{};
    for (final save in [..._line]) {
      final writes = {save.setting, ...save.setting.names};
      if (!save.runs && !writes.any(taken.contains)) {
        save.runs = true;
        unawaited(_run(save));
      }
      taken.addAll(writes);
    }
  }

  Future<void> _run(_Save save) async {
    final _Save(:setting, :edit, :onLost) = save;
    // What is there already is no news, so a failure says nothing about it.
    final had = _holds(save);
    Object? error;
    try {
      await setting.save(ref.read, edit.value);
    } on Object catch (thrown) {
      error = thrown;
    }
    // A restart has made everything anew.
    if (!ref.mounted) return;
    // A setting that is told by a stream hears of it a moment later.
    for (var turn = 0; turn < 5 && !_holds(save); turn++) {
      await null;
      if (!ref.mounted) return;
    }
    _line.remove(save);
    if (identical(state[setting], edit)) {
      final loss = !had && _holds(save)
          ? SettingLoss.untilClosed
          : SettingLoss.undone;
      state = {...state}..remove(setting);
      if (error != null) onLost(loss, error);
    }
    _next();
  }

  /// Whether the setting says now what [save] was to make it.
  bool _holds(_Save save) => ref.read(save.setting.current) == save.edit.value;
}

/// One value to save.
class _Save {
  _Save(this.setting, this.edit, this.onLost);

  final SettingValue<Object?> setting;
  final SettingEdit edit;
  final SettingLost onLost;

  /// Whether its turn has come.
  bool runs = false;
}

/// What [setting] shows: the value being set, else the one it has.
@riverpod
T settingShown<T>(Ref ref, SettingValue<T> setting) {
  // Followed all the time, so that it is there once the edit lets go.
  final has = ref.watch(setting.current);
  final edit = ref.watch(
    settingEditsProvider.select((edits) => edits[setting]),
  );
  return edit == null ? has : edit.value as T;
}
