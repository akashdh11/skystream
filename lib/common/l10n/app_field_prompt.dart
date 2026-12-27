import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show TvFieldPrompt;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Gives the text fields below it the words of the app's language for what a TV's
/// empty one waits for ([TvFieldPrompt]).
///
/// It reads the language itself, so another one builds this again and nothing round
/// it.
class AppFieldPrompt extends StatelessWidget {
  const AppFieldPrompt({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TvFieldPrompt(
    text: AppLocalizations.of(context)!.fieldPressOk,
    child: child,
  );
}
