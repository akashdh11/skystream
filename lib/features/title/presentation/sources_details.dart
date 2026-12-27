/// The sources panel's Details (plan 4A, §3): whom the links were asked from,
/// and what came of it.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        tvPx;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show LinkFinderState;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/application/sources_view.dart';
import 'package:skystream/features/title/application/sources_view_controller.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Copy.
const sourcesCopyStop = 'sources-details-copy';

/// The stop of [line]: the whole line on a TV, its Retry elsewhere.
String sourcesLineStop(SourcesFinder line) => 'sources-details.${line.id}';

/// Whom [request]'s panel asked, a line each with what they answered, the ids
/// they were asked by, and Copy.
///
/// A line whose add-on or scraper failed has a Retry. On a TV every line is a
/// stop, so that a remote can read them all, and OK on one that failed asks it
/// again: the line stays, and the focus with it. Elsewhere the Retry is a
/// button at the line's end.
///
/// It scrolls with the list it stands over, and is as high as its lines.
class SourcesDetailsPart extends ConsumerWidget {
  const SourcesDetailsPart({
    super.key,
    required this.request,
    required this.onRetry,
    required this.onCopy,
  });

  final SourcesRequest request;
  final ValueChanged<SourcesFinder> onRetry;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SourcesDetails(:finders, :ids) = ref.watch(
      sourcesViewControllerProvider(request).select((view) => view.details),
    );
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final colors = tokens.colors;
    final type = tokens.typography;
    final tv = tokens.device == DeviceClass.tv;
    // A TV's lines reach past their text where the focus fills them.
    final inset = tv ? _Line.reach : 0.0;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spacing.s12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface3,
          borderRadius: BorderRadius.circular(tokens.radii.card),
        ),
        child: Padding(
          padding: tv
              ? EdgeInsets.symmetric(
                  horizontal: tvPx(22) - inset,
                  vertical: tvPx(18),
                )
              : const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 12),
          child: FocusGroup(
            id: 'sources-details.lines',
            kind: FocusGroupKind.list,
            entry: FocusEntry.nearest,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          inOwnDirection(context, _heading(l10n, finders)),
                          style: type.label.copyWith(
                            color: colors.text1,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(width: tokens.spacing.s8),
                      NfButton(
                        label: l10n.sourcesCopy,
                        onPressed: onCopy,
                        style: tv ? NfButtonStyle.tonal : NfButtonStyle.text,
                        size: NfButtonSize.s,
                        stopId: sourcesCopyStop,
                        order: 0,
                      ),
                    ],
                  ),
                ),
                if (ids.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      inset,
                      tv ? tvPx(6) : 0,
                      inset,
                      tv ? tvPx(6) : 4,
                    ),
                    child: Text(
                      inOwnDirection(
                        context,
                        l10n.sourcesTriedIds(namesInARow(l10n, ids)),
                      ),
                      style: type.caption.copyWith(
                        color: colors.text2,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                for (final (index, line) in finders.indexed)
                  _Line(
                    key: ValueKey<String>(line.id),
                    line: line,
                    order: index + 1,
                    onRetry: line.canRetry ? () => onRetry(line) : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Whose lines these are, by the systems that are on, and how many were
  /// asked.
  static String _heading(AppLocalizations l10n, List<SourcesFinder> lines) {
    final count = lines.where((line) => line.wasAsked).length;
    bool only(ExtensionSystem system) =>
        lines.isNotEmpty && lines.every((line) => line.system == system);
    return only(ExtensionSystem.stremio)
        ? l10n.sourcesStatusAddons(count)
        : only(ExtensionSystem.nuvio)
        ? l10n.sourcesStatusScrapers(count)
        : l10n.sourcesStatusBoth(count);
  }
}

/// What came of asking one add-on or scraper.
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.line,
    required this.order,
    required this.onRetry,
  });

  final SourcesFinder line;
  final int order;

  /// Null for one with nothing to ask again.
  final VoidCallback? onRetry;

  /// How far a TV's fill reaches past the line's text at each side.
  static double get reach => tvPx(12);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    if (tokens.device != DeviceClass.tv) {
      final said = Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: _said(context),
      );
      final onRetry = this.onRetry;
      if (onRetry == null) return said;
      final retry = NfButton(
        label: l10n.retry,
        // Several lines can have one: a screen reader hears whose it is.
        semanticLabel: '${l10n.retry} · ${line.name}',
        onPressed: onRetry,
        style: NfButtonStyle.text,
        size: NfButtonSize.s,
        stopId: sourcesLineStop(line),
        order: order,
      );
      // Beside a button in large text, in Kannada above all, the reason would have
      // the width of a letter.
      return tokens.typography.isLarge(MediaQuery.textScalerOf(context))
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                said,
                Align(alignment: AlignmentDirectional.centerEnd, child: retry),
              ],
            )
          : Row(
              children: [
                Expanded(child: said),
                SizedBox(width: tokens.spacing.s8),
                retry,
              ],
            );
    }
    final radius = BorderRadius.circular(tokens.radii.card);
    return NfInteractive(
      kind: NfInteractionKind.row,
      stopId: sourcesLineStop(line),
      order: order,
      onTap: onRetry,
      shape: RoundedRectangleBorder(borderRadius: radius),
      builder: (context, state) {
        final content = state.tvFocus ? state.tvContent(tokens.colors) : null;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: state.tvFocus ? state.tvFill(tokens.colors) : null,
            borderRadius: radius,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: reach, vertical: tvPx(5)),
            child: Row(
              children: [
                Expanded(child: _said(context, content: content)),
                if (onRetry != null) ...[
                  SizedBox(width: tokens.spacing.s8),
                  Text(
                    l10n.retry,
                    style: tokens.typography.caption.copyWith(
                      color: content ?? tokens.colors.text1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Its name and what it answered, whole however long, after a glyph for the
  /// eye. [content] is the one colour of a line that the focus fills.
  Widget _said(BuildContext context, {Color? content}) {
    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final tv = tokens.device == DeviceClass.tv;
    final colors = tokens.colors;
    final style = tokens.typography.caption.copyWith(
      color: content ?? colors.text2,
      fontWeight: FontWeight.w400,
    );
    final (glyph, color) = switch (line.state) {
      LinkFinderState.waiting => (NfIcons.clock, colors.text3),
      LinkFinderState.failed => (NfIcons.alert, colors.dangerText),
      LinkFinderState.answered when line.linkCount > 0 => (
        NfIcons.check,
        colors.success,
      ),
      LinkFinderState.answered => (NfIcons.info, colors.text3),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // As high as a line, so that it stands beside the first one.
        SizedBox(
          height: scaledLineHeight(scaler, style),
          child: Icon(glyph, size: tv ? tvPx(22) : 16, color: content ?? color),
        ),
        SizedBox(width: tv ? tvPx(12) : 8),
        Expanded(
          child: Text(
            '${inOwnDirection(context, line.name)} · '
            '${inOwnDirection(context, line.text)}',
            style: style,
          ),
        ),
      ],
    );
  }
}
