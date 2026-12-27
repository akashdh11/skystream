import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfPageHeaderPart;

/// What a page of Settings that draws itself puts into its header, beside its
/// name: Settings draws the header, in one pane and in two, and the page only
/// says what is in it (the owner's word of 26 December 2026, point 5).
@immutable
final class SettingsPageHead {
  const SettingsPageHead({this.line, this.beside, this.end = const []});

  /// The line under the name: how the page stands now. Null for none.
  final String? line;

  /// What stands right after the name, on its line, such as the switch of a
  /// system. It says to a screen reader what it is about. Null for nothing.
  final Widget? beside;

  /// The buttons at the header's end, by the rules of `NfPageHeader.end`: one
  /// that comes and goes has a key, and on a phone they are icon buttons.
  final List<NfPageHeaderPart> end;
}

/// Makes a page's [SettingsPageHead].
///
/// It is asked in the header, under `SettingsBodyPlace`, and what it watches
/// through [ref] builds the header alone. What a button does to the page itself
/// goes through `SettingsBodyPlace.link`, at the press.
typedef SettingsPageHeadBuilder = SettingsPageHead Function(
  BuildContext context,
  WidgetRef ref,
);
