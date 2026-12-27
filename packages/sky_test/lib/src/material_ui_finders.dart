import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show RawTooltip, Tooltip;

/// Finders for package:material_ui's widgets, where flutter_test's are bound to
/// the SDK's own package:flutter/material.dart (plan 2U).
extension MaterialUiFinders on CommonFinders {
  /// Finds the tooltips whose message is [message], as `find.byTooltip` does,
  /// on material_ui's `Tooltip`.
  ///
  /// `find.byTooltip` reads a tooltip's message from the semantics of its
  /// `RawTooltip`, or from the SDK's `Tooltip` when those carry none: when it is
  /// kept out of semantics, or has no message. material_ui's `Tooltip` is not
  /// the SDK's, so `byTooltip` finds it by its semantics alone, and never finds
  /// a Nightfall control, whose tooltip is kept out of semantics (1C Ruling 64):
  /// it finds nothing, and `findsNothing` passes whatever is on screen. This
  /// one reads material_ui's `Tooltip` where `byTooltip` reads the SDK's, and is
  /// otherwise the same. Flutter 3.50.0's `byTooltip` is as 3.47.9's.
  Finder byMaterialTooltip(Pattern message, {bool skipOffstage = true}) =>
      byWidgetPredicate(
        (widget) {
          if (widget is Tooltip) {
            final text = widget.message ?? widget.richMessage!.toPlainText();
            if ((widget.excludeFromSemantics ?? false) || text.isEmpty) {
              return message is RegExp
                  ? message.hasMatch(text)
                  : text == message;
            }
          }
          return widget is RawTooltip &&
              (message is RegExp
                  ? message.hasMatch(widget.semanticsTooltip ?? '')
                  : widget.semanticsTooltip == message);
        },
        description: 'tooltip "$message"',
        skipOffstage: skipOffstage,
      );
}
