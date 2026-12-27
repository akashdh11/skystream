import 'dart:async' show Timer, unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FocusEngine, NfContext, NfRow, NfRowEnd, NfRowPlace;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/setting_saver.dart'
    show settingSaver;
import 'package:skystream/features/settings/presentation/settings_choice.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart'
    show settingsStopOf;
import 'package:skystream/features/settings/presentation/settings_range.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/features/settings/presentation/settings_stepper.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// A row of a page: the kit's [NfRow], which says what [row] says and does what
/// [row] does (contract 1).
///
/// It asks through its own `ref`, so a change of what it shows builds this row
/// again and nothing round it (plan 6A, R8).
///
/// - **A switch** flips at a press, or does its own thing as an action does.
/// - **A choice** opens its picker, and is tinted while that is open. What is
///   picked goes to the choices that were shown, so a list that has changed
///   meanwhile can't turn it into another option.
/// - **A range** opens its form, a slider with its buttons.
/// - **A stepper** is a TV's form of a range, and of a choice that asks for it
///   (`SteppedRow`): ← and → set the value where it stands, and OK opens the
///   row's panel, which ends with "Reset to Default".
/// - **A page** is opened by [onOpen].
/// - **An action** does its own thing. While it is at it, another press does
///   nothing.
/// - **A fact** can't be pressed, and is no stop.
///
/// A value shows at once, everywhere in Settings, and is saved behind that
/// (`SettingEdits`). One that can't be kept says so in a toast, once, however
/// many presses led to it (R11), and says what the app goes on with.
class SettingsRowView extends ConsumerStatefulWidget {
  /// The view of [row], the stop `<group>.<the last part of its id>`.
  const SettingsRowView({
    super.key,
    required this.row,
    required this.group,
    required this.place,
    required this.order,
    required this.onOpen,
  });

  /// What it says and does.
  final SettingsRow row;

  /// The focus group of its page.
  final String group;

  /// Where it lies in its group's card.
  final NfRowPlace place;

  /// Its place in the page's order.
  final int order;

  /// Opens the page of a [PageRow].
  final void Function(SettingsPageSpec page) onOpen;

  @override
  ConsumerState<SettingsRowView> createState() => _SettingsRowViewState();
}

class _SettingsRowViewState extends ConsumerState<SettingsRowView> {
  /// Whether the row's picker is open.
  bool _open = false;

  /// Whether the row's action is still at it.
  bool _acting = false;

  /// Whether that takes long enough to show it, on a page that is on show.
  bool _slow = false;

  /// Waits for what counts as long, while the action is at it.
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A page over this one that is swiped away leaves the focus with nobody.
    // Only this page's own route tells of it, once [_look] has asked for it.
    if (_acting && !_wait!.isActive) _lookAfterFrame();
  }

  @override
  void dispose() {
    _rest();
    super.dispose();
  }

  /// Opens what [show] shows, once, with the row tinted for as long.
  Future<T?> _opened<T>(Future<T?> Function() show) async {
    setState(() => _open = true);
    try {
      return await show();
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  Future<void> _choose(ChoiceRow<Object?> row, {bool resets = false}) async {
    if (_open) return;
    final save = _saver(row.value);
    final l10n = AppLocalizations.of(context)!;
    final choices = row.choices(l10n, settingsScopeOf(context, ref.read));
    final picked = await _opened(
      () => showSettingsChoices(
        context,
        title: row.title(l10n),
        choices: choices,
        note: row.note?.call(l10n),
        resets: resets,
        // A form of an option's own opens over the page, not over the picker.
        waitUntilGone:
            row.changesWholeApp ||
            choices.options.any((option) => option.ask != null),
      ),
    );
    if (picked == null) return;
    final ask = picked.ask;
    if (ask == null) return save(picked.value);
    if (!mounted) return;
    final answer = await _opened(() => ask(context, ref));
    if (answer != null) save(answer);
  }

  Future<void> _range(RangeRow row) async {
    if (_open) return;
    final save = _saver(row.value);
    await _opened(() => showSettingsRange(context, row: row, onSet: save));
  }

  Future<void> _act(Future<void> Function() work) async {
    if (_acting) return;
    _acting = true;
    // One that is done at once has no spinner to flash. And under a dialog of its
    // own nothing turns: that says how it goes. It lies in the app's own
    // navigator, where this page's route doesn't hear of it. But it takes the
    // focus as it opens, and gives it back.
    _wait = Timer(const Duration(milliseconds: 400), () {
      _look();
      FocusManager.instance.addListener(_lookAfterFrame);
    });
    try {
      await work();
    } finally {
      _acting = false;
      _rest();
      if (_slow && mounted) setState(() => _slow = false);
    }
  }

  void _look() {
    if (!mounted || !_acting) return;
    final slow = FocusEngine.of(context).isShown(ModalRoute.of(context));
    if (slow != _slow) setState(() => _slow = slow);
  }

  /// A route around this one says only in its next frame that it is covered.
  void _lookAfterFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());

  void _rest() {
    _wait?.cancel();
    FocusManager.instance.removeListener(_lookAfterFrame);
  }

  ValueChanged<Object?> _saver(SettingValue<Object?> setting) =>
      settingSaver(context, setting, rowId: widget.row.id);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final row = widget.row;
    final stop = settingsStopOf(widget.group, row.id);
    if (row is SteppedRow &&
        context.nf.device == DeviceClass.tv &&
        !(row is ChoiceRow<Object?> && row.onTv == OnTv.panel)) {
      return SettingsStepper(
        row: row,
        onSet: (value) => _saver(row.setting)(value),
        onOpen: () => unawaited(switch (row) {
          ChoiceRow() => _choose(row, resets: true),
          RangeRow() => _range(row),
        }),
        open: _open,
        stopId: stop,
        order: widget.order,
      );
    }
    final title = row.title(l10n);
    final line = row.line(l10n, settingsScopeOf(context, ref.watch));
    return switch (row) {
      SwitchRow(:final value, :final onChanged) => NfRow.toggle(
        title: title,
        line: line,
        lineIsState: line == l10n.enabled || line == l10n.disabled,
        icon: row.icon,
        value: ref.watch(value.shown),
        onChanged: (isOn) => onChanged == null
            ? _saver(value)(isOn)
            : unawaited(_act(() => onChanged(context, ref, isOn))),
        place: widget.place,
        stopId: stop,
        order: widget.order,
      ),
      ChoiceRow() => NfRow(
        title: title,
        line: line,
        icon: row.icon,
        swatch: row.swatchOf(settingsScopeOf(context, ref.watch)),
        onTap: () => unawaited(_choose(row)),
        end: NfRowEnd.chevron,
        open: _open,
        place: widget.place,
        stopId: stop,
        order: widget.order,
      ),
      RangeRow() => NfRow(
        title: title,
        line: line,
        icon: row.icon,
        onTap: () => unawaited(_range(row)),
        end: NfRowEnd.chevron,
        open: _open,
        place: widget.place,
        stopId: stop,
        order: widget.order,
      ),
      PageRow(:final page) => NfRow(
        title: title,
        line: line,
        icon: row.icon,
        onTap: () => widget.onOpen(page),
        end: NfRowEnd.chevron,
        place: widget.place,
        stopId: stop,
        order: widget.order,
      ),
      ActionRow(:final tone, :final external, :final opens) => NfRow(
        title: title,
        line: line,
        icon: row.icon,
        onTap: () => unawaited(_act(() => row.onPressed(context, ref))),
        end: _slow
            ? NfRowEnd.busy
            : external
            ? NfRowEnd.external
            : opens
            ? NfRowEnd.chevron
            : NfRowEnd.none,
        place: widget.place,
        danger: tone == SettingsTone.danger,
        stopId: stop,
        order: widget.order,
      ),
      FactRow(:final valueAtEnd) => NfRow.fact(
        title: title,
        value: line!,
        icon: row.icon,
        place: widget.place,
        valueAtEnd: valueAtEnd,
      ),
    };
  }
}
