import 'package:flutter/widgets.dart';

/// The row that a page of Settings that draws itself is to stand on: whoever
/// opened it asked for that row (`SettingsNote`). A page of rows is brought to it
/// by Settings.
///
/// [row] is there for one frame, and null before and after it: a page that takes
/// it in `didChangeDependencies` goes there once.
class SettingsBodyRow extends InheritedWidget {
  const SettingsBodyRow({super.key, required this.row, required super.child});

  final String? row;

  /// The row that is asked for where [context] is, followed; null for none, and
  /// outside Settings.
  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsBodyRow>()?.row;

  @override
  bool updateShouldNotify(SettingsBodyRow oldWidget) => row != oldWidget.row;
}
