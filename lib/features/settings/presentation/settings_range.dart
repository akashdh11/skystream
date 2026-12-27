import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        InputModality,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfForm,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfRow,
        NfSlider,
        NfTokens,
        OverlayIntent,
        showNfAdaptive;
import 'package:skystream/common/settings/settings.dart' show RangeRow;
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/features/settings/presentation/settings_stepper.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The direction a value is read in by itself, whatever the page's is: a number
/// has its sign in front in a right-to-left page too.
TextDirection _directionOf(String value) =>
    Bidi.detectRtlDirectionality(value) ? TextDirection.rtl : TextDirection.ltr;

/// Opens the form of [row] and is over when it has closed (plan 6B, Rulings
/// 6B-R3 to R5): a sheet with a slider on a phone, a dialog on a tablet and a
/// desktop, and a panel with a stepper on a TV.
///
/// Each step goes to [onSet] at once. There is nothing to confirm, and "Reset to
/// Default" sets the default and closes, as picking an option does.
///
/// The focus is back on the row at [context] when the form has gone.
Future<void> showSettingsRange(
  BuildContext context, {
  required RangeRow row,
  required ValueChanged<int> onSet,
}) => showNfAdaptive<void>(
  context,
  intent: OverlayIntent.form,
  title: row.title(AppLocalizations.of(context)!),
  builder: (context) => context.nf.device == DeviceClass.tv
      ? _RangePanel(row: row, onSet: onSet)
      : _RangeForm(row: row, onSet: onSet),
);

/// What the setting does and what it looks like, over its value: the head of
/// the form and of the panel, or nothing.
List<Widget> _headOf(BuildContext context, RangeRow row) {
  final tokens = context.nf;
  final help = row.help?.call(AppLocalizations.of(context)!);
  final tv = tokens.device == DeviceClass.tv;
  return [
    if (help != null) ...[
      Text(
        help,
        style: (tv ? tokens.typography.caption : tokens.typography.body)
            .copyWith(color: tokens.colors.text2, fontWeight: FontWeight.w400),
      ),
      SizedBox(height: tokens.spacing.s16),
    ],
    if (row.preview case final preview?) ...[
      Builder(builder: preview),
      SizedBox(height: tokens.spacing.s16),
    ],
  ];
}

/// The form on everything but a TV: the value, large, over a slider between −
/// and +, which are there for whoever can't drag (WCAG 2.2, 2.5.7).
class _RangeForm extends ConsumerStatefulWidget {
  const _RangeForm({required this.row, required this.onSet});

  final RangeRow row;
  final ValueChanged<int> onSet;

  @override
  ConsumerState<_RangeForm> createState() => _RangeFormState();
}

class _RangeFormState extends ConsumerState<_RangeForm> {
  /// Whether − or + set the value last. A screen reader is told it then: the
  /// slider says its own value, and a button only that it was pressed.
  bool _pressed = false;

  void _step(int direction) {
    final to = widget.row
        .steps(
          AppLocalizations.of(context)!,
          settingsScopeOf(context, ref.read),
        )
        .towards(direction, held: false);
    if (to == null) return;
    setState(() => _pressed = true);
    widget.onSet(to.value! as int);
  }

  void _slide(int value) {
    if (_pressed) setState(() => _pressed = false);
    widget.onSet(value);
  }

  void _reset() {
    widget.onSet(widget.row.value.initial);
    NfForm.close(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final NfTokens(:spacing, :typography, :colors) = context.nf;
    final row = widget.row;
    final value = ref.watch(row.value.shown);
    final steps = row.steps(l10n, settingsScopeOf(context, ref.watch));
    final ends = typography.caption.copyWith(color: colors.text2);
    Widget end(int value, AlignmentDirectional alignment) {
      final text = row.describe(l10n, value);
      return Align(
        alignment: alignment,
        child: Text(text, textDirection: _directionOf(text), style: ends),
      );
    }

    Widget button(String part, IconData icon, String name, int direction) =>
        NfIconButton(
          icon: icon,
          tooltip: name,
          style: NfIconButtonStyle.tonal,
          stopId: 'range.$part',
          onPressed: steps.towards(direction, held: false) == null
              ? null
              : () => _step(direction),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._headOf(context, row),
        Semantics(
          liveRegion: _pressed,
          child: Text(
            steps.label,
            key: const ValueKey('range.shown'),
            textAlign: TextAlign.center,
            textDirection: _directionOf(steps.label),
            style: typography.display.copyWith(
              color: colors.text1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        SizedBox(height: spacing.s8),
        Row(
          children: [
            button('less', NfIcons.dash, l10n.decrease, -1),
            SizedBox(width: spacing.s8),
            Expanded(
              child: NfSlider(
                value: value,
                min: row.min,
                max: row.max,
                step: row.step,
                label: row.title(l10n),
                describe: (value) => row.describe(l10n, value),
                onChanged: _slide,
                // Where a keyboard starts: its arrows set the value there.
                autofocus: InputModality.of(context).focusVisible,
                stopId: 'range.slider',
              ),
            ),
            SizedBox(width: spacing.s8),
            button('more', NfIcons.add, l10n.increase, 1),
          ],
        ),
        SizedBox(height: spacing.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: end(row.min, AlignmentDirectional.topStart)),
            SizedBox(width: spacing.s8),
            Expanded(child: end(row.max, AlignmentDirectional.topEnd)),
          ],
        ),
        SizedBox(height: spacing.s24),
        OverflowBar(
          alignment: MainAxisAlignment.end,
          overflowAlignment: OverflowBarAlignment.end,
          spacing: spacing.s8,
          overflowSpacing: spacing.s8,
          children: [
            NfButton(
              label: l10n.resetToDefault,
              style: NfButtonStyle.text,
              stopId: 'range.reset',
              // Dimmed and not gone, so that the form keeps its height.
              onPressed: value == row.value.initial ? null : _reset,
            ),
            NfButton(
              label: l10n.close,
              stopId: 'range.close',
              onPressed: () => NfForm.close(context),
            ),
          ],
        ),
      ],
    );
  }
}

/// The panel on a TV: the stepper, where OK closes, and "Reset to Default" for
/// as long as something else is in force.
class _RangePanel extends ConsumerWidget {
  const _RangePanel({required this.row, required this.onSet});

  final RangeRow row;
  final ValueChanged<int> onSet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final initial = row.value.initial;
    // Not the value: a step builds the stepper, and nothing round it.
    final resets = ref.watch(row.value.shown.select((at) => at != initial));
    void close() => NfForm.close(context);
    return FocusGroup(
      id: 'range',
      kind: FocusGroupKind.list,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._headOf(context, row),
          SettingsStepper(
            row: row,
            onSet: (value) => onSet(value! as int),
            onOpen: close,
            inPanel: true,
            stopId: 'range.value',
            order: 0,
          ),
          if (resets) ...[
            SizedBox(height: context.nf.sizes.rowsApart),
            NfRow(
              title: l10n.resetToDefault,
              line: row.describe(l10n, initial),
              icon: NfIcons.reset,
              onTap: () {
                onSet(initial);
                close();
              },
              stopId: 'range.reset',
              order: 1,
            ),
          ],
        ],
      ),
    );
  }
}
