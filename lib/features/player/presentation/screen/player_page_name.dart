import 'package:flutter/widgets.dart';

import '../../../../l10n/generated/app_localizations.dart';

/// The heading that names the player's page for a screen reader: "Player, Glass
/// Harbor". The title's page below is called "Glass Harbor", and Android says the
/// name of a page only where it isn't the last one's: with the same name nobody
/// would hear that the player has closed.
class PlayerPageName extends StatelessWidget {
  /// [child] shows [name], and is read as the heading.
  const PlayerPageName(this.name, {super.key, required this.child})
    : _shown = true;

  /// [child] has no room for [name]. The heading comes first and stands for the
  /// room that [child] takes, and what [child] says is read after it.
  const PlayerPageName.unseen(this.name, {super.key, required this.child})
    : _shown = false;

  /// What plays.
  final String name;
  final Widget child;
  final bool _shown;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    namesRoute: true,
    headingLevel: 1,
    label: '${AppLocalizations.of(context)!.player}, $name',
    excludeSemantics: _shown,
    explicitChildNodes: !_shown,
    child: child,
  );
}
