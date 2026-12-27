import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfStepperRow;
import 'package:skystream/common/settings/settings.dart' show SteppedRow;
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// A [SteppedRow] as a TV shows it: the kit's stepper, whose ← and → set the
/// value where it stands (plan 6B, Rulings 6B-R3 and R5).
///
/// A step counts from the value as it is shown at the press, so two presses in
/// one frame are two steps, and a held arrow never waits for a save. It asks
/// through its own `ref`, so a step builds this row and nothing round it.
class SettingsStepper extends ConsumerStatefulWidget {
  /// The stepper of [row], which hands the value of each step to [onSet].
  const SettingsStepper({
    super.key,
    required this.row,
    required this.onSet,
    required this.onOpen,
    this.open = false,
    this.inPanel = false,
    required this.stopId,
    required this.order,
  });

  /// What it says and sets.
  final SteppedRow row;

  /// Sets the value that a step leads to.
  final ValueChanged<Object?> onSet;

  /// What OK does.
  final VoidCallback onOpen;

  /// Whether the row's panel is open.
  final bool open;

  /// Whether it stands in the row's own panel, which has said already what the
  /// row says besides its title and its value.
  final bool inPanel;

  /// Its focus stop.
  final String stopId;

  /// Its place in the order of its group.
  final int order;

  @override
  ConsumerState<SettingsStepper> createState() => _SettingsStepperState();
}

class _SettingsStepperState extends ConsumerState<SettingsStepper> {
  /// Every text that the value can have. A held arrow has no time to make them
  /// again at each step.
  List<String> _texts = const [];

  void _readTexts() => _texts = widget.row.stepTexts(
    AppLocalizations.of(context)!,
    settingsScopeOf(context, ref.read),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _readTexts();
  }

  @override
  void didUpdateWidget(SettingsStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.row != oldWidget.row) _readTexts();
  }

  void _step(int direction, {required bool held}) {
    final to = widget.row
        .steps(
          AppLocalizations.of(context)!,
          settingsScopeOf(context, ref.read),
        )
        .towards(direction, held: held);
    if (to != null) widget.onSet(to.value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scope = settingsScopeOf(context, ref.watch);
    final row = widget.row;
    final steps = row.steps(l10n, scope);
    return NfStepperRow(
      title: row.title(l10n),
      line: widget.inPanel ? null : row.ownLine(l10n, scope),
      icon: widget.inPanel ? null : row.icon,
      value: steps.label,
      swatch: steps.swatch,
      expected: _texts,
      increased: steps.more?.label,
      decreased: steps.less?.label,
      atStart: steps.less == null,
      atEnd: steps.more == null,
      onStep: _step,
      onOpen: widget.onOpen,
      open: widget.open,
      stopId: widget.stopId,
      order: widget.order,
    );
  }
}
