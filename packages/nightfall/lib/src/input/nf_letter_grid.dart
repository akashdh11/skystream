import 'dart:ui' show Color, TextDirection;

import 'package:flutter/foundation.dart'
    show ValueChanged, ValueKey, VoidCallback;
import 'package:flutter/painting.dart'
    show BorderRadius, BoxDecoration, EdgeInsets, RoundedRectangleBorder;
import 'package:flutter/services.dart' show TextEditingValue, TextSelection;
// The grapheme clusters, `characters`, come through the widgets library.
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        Directionality,
        ExcludeSemantics,
        Flexible,
        Icon,
        IconData,
        MainAxisSize,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        StringCharacters,
        Text,
        TextEditingController,
        TextOverflow,
        TraversalDirection,
        Widget;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../focus/focus_group.dart' show FocusEntry, FocusGroup, FocusGroupKind;
import '../kit/icons/nf_icons.dart' show NfIcons;
import '../kit/interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;

/// The key of the box that paints a key's fill: the part that the kit's test
/// probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The letter grid's labels: the kit takes no app string.
///
/// Each is what a screen reader says for one of the action keys. Space and
/// Search draw theirs as well, and the other three a glyph alone. A letter or
/// a digit is heard as itself, so it needs none.
final class NfLetterGridLabels {
  /// The labels of the five action keys.
  const NfLetterGridLabels({
    required this.space,
    required this.backspace,
    required this.clear,
    required this.keyboard,
    required this.submit,
  });

  /// Space's label, the word on the key that types a space.
  final String space;

  /// Backspace's label, which takes the last character away.
  final String backspace;

  /// Clear's label, which empties the text.
  final String clear;

  /// The Keyboard key's label, which asks for the system keyboard.
  final String keyboard;

  /// The Search key's label, the word on the key that submits the text.
  final String submit;
}

/// The in-page letter grid of a TV (D10, R3-61; plan 3T, Ruling 3T-3): keys a
/// remote types with, key by key, into [controller].
///
/// ## The layout
///
/// Six rows of six keys, [letterRows]: a to f, g to l, m to r, s to x, y to 4
/// and 5 to 0, in lower case, the digits in a keyboard's order. Under them the
/// action row: Space over three columns, then Backspace, Clear and Keyboard.
/// Under that Search, alone and as wide as the grid: the key that starts the
/// search is the one to find from across a room (plan 3I, STV1 and STV2).
///
/// A key is `NfSizes.letterKey` high, 36 dp on a TV and 40 elsewhere, and all
/// but Space and Search are as wide. They sit `NfSpacing.tvControlGap` apart on
/// a TV, 12 dp, and `NfSpacing.s8` elsewhere. So on a TV the grid is 276 dp
/// wide, U3's keyboard column, and 372 dp high; elsewhere 280 by 376. It keeps
/// that size from its first build, whatever it is given to type.
///
/// The grid lays its keys out left to right in either text direction, under a
/// `Directionality` of its own: it holds Latin script, and a page that reads
/// right to left keeps a to f in their order (R3-61). The keys' glyphs are
/// drawn under it too, so Backspace's glyph, which mirrors right to left,
/// points left in either direction. The words on Space and Search are the
/// page's, and are laid out in the page's direction, Search's glyph before its
/// word.
///
/// ## Focus
///
/// The keys are one `FocusGroup` of [id], a [FocusGroupKind.panel] entered on
/// its first key, a. A press moves by the keys' geometry, through the focus
/// engine's own band and beam rules: Down from 5, 6 or 7 lands on Space, Up
/// from Space on 6, the key over its middle, and Right from Space on Backspace.
/// Down from any key of the action row lands on Search, and Up from Search on
/// Backspace, the key nearest its middle. A panel's edges are the screen's
/// sides, so at every edge of the grid the press goes to the edge rule:
/// [onEdge] is asked with the press's side of the screen, and when it answers
/// false the groups around are asked in turn. A press never leaves the grid by
/// itself.
///
/// Each key is an [NfInteractive] of kind [NfInteractionKind.control], whose
/// stop is `<id>.<key>`: `<id>.a` to `<id>.z` and `<id>.0` to `<id>.9` for the
/// letters and digits, and `<id>.space`, `<id>.backspace`, `<id>.clear`,
/// `<id>.keyboard` and `<id>.submit` for the action keys.
///
/// ## The look
///
/// At rest a key is a TV control's tonal look, `surface4` under text-1, as
/// the kit's tonal controls rest (AA:43), on every device: a rounded square
/// with a card's corners. With focus on a TV it turns white with black
/// content and grows ×1.1, with no ring (AA:102), at once under Reduce
/// Motion; OK held settles it, as every control of the kit (IX-09). Search
/// rests as the others do, since white means focus on a TV; it is found by its
/// width and its word. It grows 13.8 dp past the grid at each side of a TV:
/// what lies beside the grid keeps that clear. Off a TV focus is the kit's ring
/// and layer.
///
/// A letter or a digit is set in the ramp's `titleM`, 15 dp on a TV. Backspace,
/// Clear and Keyboard draw their glyphs, [NfIcons.backspace], [NfIcons.close],
/// the field's ×, and [NfIcons.keyboard], at a field's glyph size. Space says
/// its label, and Search its label after [NfIcons.search], on one line of the
/// ramp's `buttonM`, cut with an ellipsis where the key has no room for all of
/// it. A key with no focus draws nothing new, so the grid asks for no frame at
/// rest.
///
/// A letter or a digit is heard as itself, and an action key by its label in
/// [labels].
///
/// ## The keys' acts
///
/// OK acts once, as it goes down, as it does on every control of the kit (1D
/// Ruling 13):
/// - a letter, a digit or Space appends it to [controller]'s text, wherever
///   the caret was;
/// - Backspace takes the last extended grapheme cluster away, as Unicode
///   defines it (`characters`): a Hindi conjunct goes whole, a Kannada
///   conjunct one cluster per virama (ಕನ್ನಡ, then ಕನ್ನ, ಕನ್ and ಕ);
/// - Clear empties the text.
///
/// Each write puts the caret at the end of the new text, and then tells
/// [onChanged] the text. A key that changes nothing, Backspace or Clear on an
/// empty text, writes and tells nothing.
///
/// Search calls [onSubmit] with the text as it stands: the grid never trims
/// it, and never writes it. Keyboard calls [onKeyboard], the system keyboard
/// for the scripts beyond the grid's; with none, the key is dimmed, disabled
/// and no stop, so the D-pad passes over it.
///
/// The grid holds no state and never listens to [controller]: a key rebuilds
/// its own look alone, and what shows the text rebuilds as it changes.
class NfLetterGrid extends StatelessWidget {
  /// A grid that types into [controller], its keys the stops of the group
  /// [id], named for a screen reader by [labels].
  const NfLetterGrid({
    super.key,
    required this.id,
    required this.controller,
    required this.labels,
    required this.onSubmit,
    this.onChanged,
    this.onKeyboard,
    this.onEdge,
  });

  /// The six rows of keys above the action row, left to right: the letters,
  /// then the digits from 1 to 9 and 0 after them.
  static const List<String> letterRows = [
    'abcdef',
    'ghijkl',
    'mnopqr',
    'stuvwx',
    'yz1234',
    '567890',
  ];

  /// The id of the grid's focus group. Each key's stop is `<id>.<key>`: the
  /// letter or digit itself, or `space`, `backspace`, `clear`, `keyboard` or
  /// `submit`.
  final String id;

  /// The text the keys write.
  final TextEditingController controller;

  /// What a screen reader calls the action keys.
  final NfLetterGridLabels labels;

  /// Called by the Search key with [controller]'s text as it stands, untrimmed.
  final ValueChanged<String> onSubmit;

  /// Called with the new text after each write, once the caret is at its end.
  final ValueChanged<String>? onChanged;

  /// Called by the Keyboard key. Null disables the key: it is dimmed and no
  /// stop.
  final VoidCallback? onKeyboard;

  /// Called when a press reaches an edge of the grid, with the press's side
  /// of the screen. It answers true when it moved focus; when it answers
  /// false, the groups around the grid are asked (`FocusGroup.onEdge`).
  final bool Function(TraversalDirection direction)? onEdge;

  /// Appends [character] to the text.
  void _append(String character) => _write(controller.text + character);

  /// Takes the last grapheme cluster away from the text.
  void _backspace() =>
      _write(controller.text.characters.skipLast(1).toString());

  /// Empties the text.
  void _clear() => _write('');

  /// Submits the text as it stands.
  void _submit() => onSubmit(controller.text);

  /// Writes [text] with the caret at its end, then tells [onChanged]; a text
  /// that is the one there already is no change, and nothing is written or
  /// told.
  void _write(String text) {
    if (text == controller.text) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    onChanged?.call(text);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final side = tokens.sizes.letterKey;
    // A size, so the device's: a TV's gap clears the ×1.1 of a focused key
    // (IX-13).
    final gap = tokens.device == DeviceClass.tv
        ? tokens.spacing.tvControlGap
        : tokens.spacing.s8;
    // The width of a key over [columns] columns.
    double over(int columns) => side * columns + gap * (columns - 1);
    // The words on Space and Search are the page's, not the grid's.
    final page = Directionality.of(context);
    Widget row(List<Widget> keys) =>
        Row(mainAxisSize: MainAxisSize.min, spacing: gap, children: keys);
    return FocusGroup(
      id: id,
      kind: FocusGroupKind.panel,
      entry: FocusEntry.first,
      onEdge: onEdge,
      // Left to right in either direction: the keys' order and the glyphs
      // (Ruling 3T-3).
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: gap,
          children: [
            for (final letters in letterRows)
              row([
                for (final letter in letters.split(''))
                  _Key(
                    stopId: '$id.$letter',
                    label: letter,
                    width: side,
                    letter: true,
                    onTap: () => _append(letter),
                  ),
              ]),
            row([
              _Key(
                stopId: '$id.space',
                label: labels.space,
                width: over(3),
                word: page,
                onTap: () => _append(' '),
              ),
              _Key(
                stopId: '$id.backspace',
                label: labels.backspace,
                width: side,
                glyph: NfIcons.backspace,
                onTap: _backspace,
              ),
              _Key(
                stopId: '$id.clear',
                label: labels.clear,
                width: side,
                glyph: NfIcons.close,
                onTap: _clear,
              ),
              _Key(
                stopId: '$id.keyboard',
                label: labels.keyboard,
                width: side,
                glyph: NfIcons.keyboard,
                onTap: onKeyboard,
              ),
            ]),
            _Key(
              stopId: '$id.submit',
              label: labels.submit,
              width: over(letterRows.first.length),
              glyph: NfIcons.search,
              word: page,
              onTap: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// One key of the grid: a letter or a digit, or an action key's glyph, its
/// word, or both, on a rounded box [width] wide and a key high, whose stop is
/// [stopId] and whose name is [label].
class _Key extends StatelessWidget {
  const _Key({
    required this.stopId,
    required this.label,
    required this.width,
    required this.onTap,
    this.letter = false,
    this.glyph,
    this.word,
  }) : assert(
         letter ? glyph == null && word == null : glyph != null || word != null,
         'a key draws a letter alone, or a glyph, a word or both',
       );

  final String stopId;

  /// What a screen reader says: the letter or digit itself, or the action
  /// key's label. What the key draws, [label] among it, is for the eye alone.
  final String label;

  final double width;

  /// The key's act. Null disables the key: dimmed, and no stop.
  final VoidCallback? onTap;

  /// Whether the key draws [label] as a letter or a digit.
  final bool letter;

  /// The glyph the key draws, before its word where it has both, or null for
  /// none.
  final IconData? glyph;

  /// Whether the key draws [label] as a word, and in which direction, the
  /// page's: null for a key that draws none.
  final TextDirection? word;

  @override
  Widget build(BuildContext context) => NfInteractive(
    kind: NfInteractionKind.control,
    stopId: stopId,
    semanticLabel: label,
    onTap: onTap,
    enabled: onTap != null,
    // The ring off a TV follows the key's corners.
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(context.nf.radii.card),
    ),
    builder: _face,
  );

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final c = tokens.colors;
    final s = tokens.states;
    final Color fill;
    final Color content;
    if (state.disabled) {
      fill = c.text1.withValues(alpha: s.disabledContainer);
      content = c.text1.withValues(alpha: s.disabledContent);
    } else if (state.tvFocus) {
      fill = state.tvFill(c);
      content = state.tvContent(c);
    } else {
      // A TV control's tonal look, `surface4` under text-1, as the kit's
      // tonal controls rest (AA:43; Rulings 3T-3 and 3T-33).
      fill = c.surface4;
      content = c.text1;
    }
    return SizedBox(
      width: width,
      height: tokens.sizes.letterKey,
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(tokens.radii.card),
        ),
        child: Center(
          // The key is named by its label, so what it draws says nothing
          // more.
          child: ExcludeSemantics(child: _drawn(tokens, content)),
        ),
      ),
    );
  }

  /// What the key draws, in [content].
  Widget _drawn(NfTokens tokens, Color content) {
    final type = tokens.typography;
    if (letter) {
      return Text(label, style: type.titleM.copyWith(color: content));
    }
    final icon = glyph == null
        ? null
        : Icon(glyph, size: tokens.sizes.fieldIcon, color: content);
    final word = this.word;
    if (word == null) return icon!;
    return Directionality(
      textDirection: word,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spacing.s8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.spacing.s8,
          children: [
            ?icon,
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: type.buttonM.copyWith(color: content),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
