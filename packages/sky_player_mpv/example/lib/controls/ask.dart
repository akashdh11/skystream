import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';

/// A button for a call that is always the same.
class Ask<T> extends StatelessWidget implements Control {
  const Ask(
    this.session,
    this.what,
    this.ask, {
    super.key,
    this.label,
    this.can = true,
    this.isOn = false,
    this.answer,
  });

  final PlayerSession session;

  /// The call as the log names it.
  final String what;
  final Future<T> Function(PlayerEngine engine) ask;

  /// What stands on it, if not [what].
  final String? label;

  /// Whether the engine can do it.
  final bool can;

  /// Whether what it asks for is so already.
  final bool isOn;

  /// Puts what comes back into words.
  final String Function(T answer)? answer;

  @override
  String get method => what.split('(').first;

  @override
  Widget build(BuildContext context) => Press(
    method,
    label: label ?? what,
    isOn: isOn,
    onPressed: session.can(can)
        ? () => session.call<T>(what, ask, answer: answer)
        : null,
  );
}
