import 'package:nightfall/nightfall.dart' show NfLetterGridLabels;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The labels of the letter grid's five action keys, in the person's language
/// (plan 3T, Rulings 3T-4 and 3T-15): what a screen reader calls each key, and
/// the words that Space and Search draw, since the kit takes no app string.
///
/// - Space, Backspace and Keyboard have keys of their own:
///   `letterGridSpace`, `letterGridBackspace` and `letterGridKeyboard`;
/// - Clear is the field's ×, which empties it too: `searchClearQuery`;
/// - Search is the app's own word for a search: `search`.
///
/// It is the app's one place that builds them, for Search's page on a TV.
NfLetterGridLabels letterGridLabels(AppLocalizations l10n) =>
    NfLetterGridLabels(
      space: l10n.letterGridSpace,
      backspace: l10n.letterGridBackspace,
      clear: l10n.searchClearQuery,
      keyboard: l10n.letterGridKeyboard,
      submit: l10n.search,
    );
