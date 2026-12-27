import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Rect, Size;

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueChanged,
        VoidCallback,
        defaultTargetPlatform,
        immutable,
        internal,
        visibleForTesting;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontWeight,
        RoundedRectangleBorder,
        TextOverflow,
        TextPainter,
        TextSpan,
        TextStyle;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show
        BoxConstraints,
        BuildContext,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        DecoratedBox,
        Directionality,
        ExcludeSemantics,
        Expanded,
        Focus,
        FocusManager,
        Icon,
        IconData,
        KeyEventResult,
        LayoutBuilder,
        MainAxisSize,
        MediaQuery,
        ModalRoute,
        Navigator,
        Padding,
        Radius,
        Row,
        SingleActivator,
        SizedBox,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../adaptive/adaptive_types.dart'
    show DeviceClass, OverlayIntent, OverlayKind;
import '../adaptive/form_factor.dart' show FormFactor;
import '../focus/focus_engine.dart' show FocusEngine, FocusEngineController;
import '../focus/focus_memory.dart' show FocusMemory;
import '../focus/focus_stop.dart' show FocusStop;
import '../input/activation_keys.dart' show isActivationKey;
import '../input/input_modality.dart' show InputModalityScope;
import '../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../kit/controls/nf_face.dart' show NfFace;
import '../kit/controls/nf_swatch.dart' show NfSwatch;
import '../kit/controls/nf_switch.dart' show NfSwitch;
import '../kit/icons/nf_icons.dart' show NfIcons;
import '../kit/interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../kit/text/nf_label_width.dart' show nfTextHeightOf;
import '../kit/text/nf_fit_line.dart' show NfFitLine;
import '../kit/text/nf_letters_feet.dart' show NfLettersFeet;
import '../kit/text/nf_own_way.dart' show NfOwnWay;
import '../tokens/nf_face_look.dart' show NfFaceLook;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../tokens/nf_type.dart' show lineStrut;
import '../tokens/nf_units.dart' show tvPx;
import 'nf_overlay_route.dart' show NfOverlayRoute;
import 'nf_presenters.dart' show showNfPopover;

/// The key of the box that paints a menu row: the part that the kit's test
/// probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How far apart two rows of a menu lie off a TV: 2 dp. A TV's are 6 apart (the
/// board's 12 px).
const double _rowGap = 2;

/// How much larger than a glyph the picture of a profile is.
const double _faceMore = 8;

/// What the id of the stop of a row starts with: `menu.<index>`.
const String _stopPrefix = 'menu.';

/// A letter or a digit, one character of it: what a menu jumps to.
final RegExp _typed = RegExp(r'^[\p{L}\p{N}]$', unicode: true);

/// Whether [key] already does something in a menu (Ruling 3C-53): an
/// activation key ([isActivationKey]) picks the row that has focus, Escape
/// closes the menu, the arrows move focus and Tab moves it in order.
bool _menuKey(LogicalKeyboardKey key) =>
    isActivationKey(key) ||
    switch (key) {
      LogicalKeyboardKey.escape ||
      LogicalKeyboardKey.arrowUp ||
      LogicalKeyboardKey.arrowDown ||
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.tab => true,
      _ => false,
    };

/// Whether [shortcut] may pick an action of a menu: none, or one whose trigger
/// does nothing in a menu already ([_menuKey]), whatever is held with it. One
/// that does stops a debug build here, which says why; it is asked inside an
/// assert alone.
bool _unreserved(SingleActivator? shortcut) {
  final free = shortcut == null || !_menuKey(shortcut.trigger);
  assert(
    free,
    'A menu shortcut is never a key the menu already uses: Enter, Space, '
    'Select and the A button pick the row that has focus, Escape closes the '
    'menu, and the arrows and Tab move focus. An action that one of them '
    'picks shows it as a hint alone (Rulings 3C-23 and 3C-53).',
  );
  return free;
}

/// Whether [shortcut] takes [event].
///
/// The key that Apple's keyboards name "delete" reports itself as Backspace, and
/// most of them have no other. So there a shortcut on Delete takes both, with the
/// same modifiers.
bool _takes(SingleActivator shortcut, KeyEvent event) {
  final keyboard = HardwareKeyboard.instance;
  if (shortcut.accepts(event, keyboard)) return true;
  final isApples = switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.iOS => true,
    _ => false,
  };
  return isApples &&
      shortcut.trigger == LogicalKeyboardKey.delete &&
      SingleActivator(
        LogicalKeyboardKey.backspace,
        control: shortcut.control,
        shift: shortcut.shift,
        alt: shortcut.alt,
        meta: shortcut.meta,
      ).accepts(event, keyboard);
}

/// Whether no two enabled actions of [actions] share a shortcut: the same key
/// with the same modifiers, which one press would pick both of, whatever
/// their repeats say. A pair that does stops a debug build here, which says
/// why; it is asked inside an assert alone (Ruling 3C-53).
bool _distinct<T>(List<NfMenuAction<T>> actions) {
  final shortcuts = [
    for (final action in actions)
      if (action.shortcut case final shortcut? when action.enabled) shortcut,
  ];
  for (var i = 0; i < shortcuts.length; i++) {
    for (var j = i + 1; j < shortcuts.length; j++) {
      final (a, b) = (shortcuts[i], shortcuts[j]);
      assert(
        a.trigger != b.trigger ||
            a.control != b.control ||
            a.shift != b.shift ||
            a.alt != b.alt ||
            a.meta != b.meta,
        'Two enabled actions of a menu share a shortcut, '
        '${a.debugDescribeKeys()}: give each its own (Ruling 3C-53).',
      );
    }
  }
  return true;
}

/// What KC-MENUS draws for a row of a menu, for the device and the surface the
/// row is in (1C Ruling 128: the boards outrank the prototype).
///
/// - **inset**: how far a row's glyph is in from its edge, and its check from
///   the other: 16 on a phone, 12 elsewhere. A TV panel's rows bleed into the
///   surface's padding by it, so their glyphs line up with the title; a phone
///   sheet's bleed 8, so they start 12 dp from the sheet's edge as the board
///   draws them (1C Ruling 136).
/// - **glyph**: the glyph at the start, `NfSizes.menuGlyph`: 24 on a phone (the
///   sheet's rows of 56 "with 24 glyphs"), 20 on a tablet and a desktop and
///   15 dp on a TV.
/// - **face**: the picture of a profile where the glyph would be, 8 larger than
///   that (batch 1, drawing h1).
/// - **check**: the check of the current row, 20 on every device but a TV, and
///   15 dp there: `NfSizes.buttonIconL`, as KC-MENUS draws it (1C Ruling 136).
/// - **track**: the switch of a row that is on or off.
/// - **gap**: the gap between the glyph and the label, and between the label and
///   the check: 12 in a popover, 16 in a sheet and 10 dp on a TV (the board's
///   20 px).
/// - **rowGap**: the gap between two rows: 2, and 6 dp on a TV (the board's
///   12 px).
/// - **corner**: a popover's rows are concentric with its corner, `NfRadii`'s
///   `popoverRow`; a sheet's and a panel's are the row highlight's, `card`.
/// - **label**: the device's body style at 500, and at 600 on a TV and in the
///   current row.
/// - **hint**: the caption style, at the row's end in a popover, [gap] after
///   the label or the check (Ruling 3C-23), and cut short with an ellipsis
///   past the room the label's longest word leaves (Ruling 3C-53).
/// - **caption**: the caption style, the second line of a row that has one,
///   under its label (plan 3E, Ruling 3E-10).
@immutable
class _RowLook {
  const _RowLook._({
    required this.inset,
    required this.glyph,
    required this.swatch,
    required this.check,
    required this.track,
    required this.gap,
    required this.rowGap,
    required this.corner,
    required this.tv,
  });

  factory _RowLook.of(NfTokens tokens, {required bool popover}) {
    final device = tokens.device;
    final phone = device == DeviceClass.phone;
    final tv = device == DeviceClass.tv;
    final spacing = tokens.spacing;
    return _RowLook._(
      inset: phone ? spacing.s16 : spacing.s12,
      glyph: tokens.sizes.menuGlyph,
      swatch: tokens.sizes.swatch,
      check: tokens.sizes.buttonIconL,
      track: tokens.sizes.switchTrack,
      gap: tv
          ? tvPx(20)
          : popover
          ? spacing.s12
          : spacing.s16,
      rowGap: tv ? tvPx(12) : _rowGap,
      corner: popover ? tokens.radii.popoverRow : tokens.radii.card,
      tv: tv,
    );
  }

  final double inset;

  final double glyph;

  final double swatch;

  double get face => glyph + _faceMore;

  final double check;

  final Size track;

  final double gap;

  final double rowGap;

  final double corner;

  final bool tv;

  /// The style of a row's label, without its colour.
  TextStyle label(NfTokens tokens, {required bool current}) => tokens
      .typography
      .body
      .copyWith(fontWeight: tv || current ? FontWeight.w600 : FontWeight.w500);

  /// The style of a row's hint, without its colour.
  TextStyle hint(NfTokens tokens) => tokens.typography.caption;

  /// The style of a row's caption, without its colour.
  TextStyle caption(NfTokens tokens) => tokens.typography.caption;
}

/// One thing a menu offers (KC-MENUS): a row that says [label] and, when it is
/// picked, completes the menu's future with [value].
///
/// A menu in which one action is [current] is a choice, and shows which: the
/// current row is tinted, its label is bolder and a check follows it. A menu in
/// which none is [current] is a list of things to do.
@immutable
class NfMenuAction<T> {
  /// An action that says [label] and gives [value].
  const NfMenuAction({
    required this.label,
    required this.value,
    this.icon,
    this.face,
    this.sign,
    this.semanticLabel,
    this.danger = false,
    this.enabled = true,
    this.current = false,
    this.hint,
    this.shortcut,
  }) : caption = null,
       isOn = null,
       onToggled = null,
       assert(icon == null || face == null, 'one of them leads the label'),
       assert(sign == null || semanticLabel != null, 'a sign is said, too');

  /// Something that [isOn] or off, with a switch at its row's end. A press flips it
  /// there and tells [onToggled], and the menu stays open: it completes with nothing
  /// for it, and [value] only tells it from the others.
  const NfMenuAction.toggle({
    required this.label,
    required this.value,
    required bool this.isOn,
    required ValueChanged<bool> this.onToggled,
    this.caption,
    this.icon,
    this.enabled = true,
  }) : face = null,
       sign = null,
       semanticLabel = null,
       danger = false,
       current = false,
       hint = null,
       shortcut = null;

  /// What the row says. It is a parameter because the kit holds no strings.
  final String label;

  /// What the menu's future completes with when this action is picked.
  final T value;

  /// A second line under the label of a [NfMenuAction.toggle], or null for none.
  final String? caption;

  /// Whether a [NfMenuAction.toggle] is on as the menu opens, and who hears of a
  /// press on it. Null for every other action.
  final bool? isOn;
  final ValueChanged<bool>? onToggled;

  /// A line icon ahead of the label, or null for none.
  final IconData? icon;

  /// The picture of the profile that [label] names, or null for none.
  final NfFaceLook? face;

  /// A glyph at the row's end that says something of [label], as a lock does of
  /// a profile, or null for none. A screen reader hears it by [semanticLabel].
  final IconData? sign;

  /// What a screen reader hears in place of [label], or null for that.
  final String? semanticLabel;

  /// Whether the action is destructive: its label and its glyph turn
  /// `#FF8A8A` (`#B3261E` on the white of a focused TV row).
  final bool danger;

  /// Whether the action can be picked. A disabled row is dimmed, takes no tap
  /// and no focus, and the D-pad and a typed letter skip it.
  final bool enabled;

  /// Whether this is the action that holds now, in a menu that is a choice.
  final bool current;

  /// The key hint at the end of the row, "Del" for the action that Delete
  /// picks, or null for none. A popover draws it, the form of the devices with
  /// a pointer and a keyboard; a sheet and a TV panel draw none. It is a
  /// parameter because the kit holds no strings.
  final String? hint;

  /// The key that picks this action while the menu is open, or null for none.
  ///
  /// It picks as its key goes down and never on a repeat, whatever the
  /// activator's `includeRepeats` says, and only with the modifiers it names
  /// ([SingleActivator.accepts]). A disabled action's picks nothing. On a Mac
  /// and an iPad one on Delete is picked by Backspace too, which is the key that
  /// Apple's keyboards name "delete".
  ///
  /// It is never a key the menu already uses: Enter, Space, Select and the A
  /// button pick the row that has focus, so an action that Enter is to pick
  /// shows "Enter" as a [hint] alone; Escape closes the menu; and the arrows
  /// and Tab move focus. No two enabled actions share one. Either is a
  /// mistake, caught in debug builds (Rulings 3C-23 and 3C-53).
  final SingleActivator? shortcut;
}

/// Opens a menu of [actions] (KC-MENUS; IX-17, IX-20) and completes with the
/// value of the one that is picked, or with null when the menu is dismissed:
/// by Esc, by Back, or by a tap outside it.
///
/// It is the surface that suits the device (`FormFactor.overlayFor` of
/// `OverlayIntent.menu`): a popover on a tablet and a desktop, a sheet on a
/// phone and in a window under 600 dp wide, and a panel on a TV. A popover is
/// 248 dp wide, and `NfSizes.menuWidthWide`, 300, when a label would not fit at
/// 248: each is measured as its row sets it, at the row's style and the current
/// text scale, beside its glyph, its check and its hint. Past 300 a label
/// wraps, and no label is cut.
///
/// ## The title and the subtitle
///
/// [title] names a sheet and a panel, and they draw it, with [subtitle] right
/// under it in the body style and text-2. A popover given a [subtitle] draws
/// the title and the subtitle as a header above its rows, at the rows' inset;
/// given a title alone it draws nothing, as the app's menus have it (1C Ruling
/// 125). Either way the title names a popover for a screen reader, which says
/// it once: the header's title is drawn and not read (1C Ruling 158; Ruling
/// 3C-23).
///
/// ## Where a popover opens
///
/// As `showNfPopover` places it (1C Ruling 150), in the window's coordinates:
/// at [at], where a pointer asked for it, its start corner there; else under
/// [anchor], the box of a button that opens it, a More button say; else under
/// the control that has focus, for a key or a screen reader, as a card's Menu
/// key or OK held asks, when that control is on the page [context] is on; else
/// under the box [context] is drawn in. So a card's menu opens under the card
/// whichever context its `onOptions` hands over, the screen's or a lazy list's.
/// It flips and is kept on screen. A sheet and a panel have no anchor and
/// ignore both.
///
/// ## Focus and keys
///
/// The first enabled row has focus when the menu opens, whether a pointer, a
/// touch or a key asked for it. After a pointer press focus is hidden, so no
/// ring shows until a key steers; the arrows move among the rows all the same.
/// The arrows and the D-pad move, Enter and OK pick the focused row, and Esc and
/// Back close the menu and give focus back to what opened it.
///
/// Typing a letter moves to the next enabled row after the focused one whose
/// label starts with it, going round at the end, as the WAI-ARIA menu pattern
/// and native menus do, so every row is reachable: with two rows that start with
/// R, R goes from one to the other. A letter that moves focus shows it too
/// (`InputModalityScope.revealFocus`), because letters are not steering keys
/// and a jump out of sight after a right click would have Enter pick a row whose
/// ring had never shown (1C Rulings 126 and 127).
///
/// An action's `shortcut` picks it from wherever focus is in the menu, in every
/// form of it, as its key goes down and never on a repeat, so a key that was
/// held as the menu opened picks nothing. It comes before a typed letter. Its
/// `hint` shows at the end of its row in a popover alone, the form of the
/// devices that have a keyboard (LIB-24; Ruling 3C-23). A shortcut on a key
/// the menu already uses (an activation key, Escape, an arrow or Tab), and two
/// enabled actions on one shortcut, are mistakes, caught in debug builds. A
/// pick closes the menu once: a second in the same frame closes nothing below
/// it (Ruling 3C-53).
///
/// ## What to put where
///
/// Put a destructive action last, as KC-MENUS draws it. Enter straight after a
/// right click picks the focused first row, as the menu-button pattern on the
/// web does (the person has asked for the row that has focus, though no ring
/// has shown), so the first row should be a harmless one (1C Ruling 131).
///
/// The rows are the stops `menu.<index>` of the overlay's focus group. A menu is
/// never a `MenuAnchor`: those bind the A button to an activation that repeats
/// (1D Ruling 13).
Future<T?> showNfMenu<T>(
  BuildContext context, {
  required List<NfMenuAction<T>> actions,
  String? title,
  String? subtitle,
  Offset? at,
  Rect? anchor,
}) {
  assert(actions.isNotEmpty, 'A menu needs an action to offer.');
  assert(actions.every((action) => _unreserved(action.shortcut)));
  assert(_distinct(actions));
  final kind = FormFactor.of(context).overlayFor(OverlayIntent.menu);
  final tokens = context.nf;
  Widget list(BuildContext _) => NfMenuList<T>(actions: actions);
  // A sheet and a panel draw the title and the subtitle themselves, and the
  // rows bleed into the padding, so their glyphs line up with the title.
  Future<T?> open(OverlayKind surface) => NfOverlayRoute.open<T>(
    context,
    NfOverlayRoute<T>(
      kind: surface,
      builder: list,
      title: title,
      subtitle: subtitle,
      bleed: NfMenuList.bleedOf(tokens),
    ),
  );
  return switch (kind) {
    // The popover draws neither: with a subtitle the rows have a header.
    OverlayKind.popover => showNfPopover<T>(
      context,
      at: at,
      anchor: anchor,
      title: title,
      width: _fitsPopover(context, tokens, actions)
          ? tokens.sizes.menuWidth
          : tokens.sizes.menuWidthWide,
      builder: (_) => NfMenuList<T>(
        actions: actions,
        popover: true,
        title: title,
        subtitle: subtitle,
      ),
    ),
    OverlayKind.tvPanel720 => open(OverlayKind.tvPanel720),
    // `overlayFor(menu)` is a popover, a panel or a sheet, never one of the
    // others.
    OverlayKind.bottomSheet ||
    OverlayKind.dialog560 ||
    OverlayKind.sideSheet400 ||
    OverlayKind.fullScreen => open(OverlayKind.bottomSheet),
  };
}

/// Whether every label of [actions] fits a popover of the menu's own width,
/// 248: set as its row sets it, in the row's style at the current text scale of
/// [context], with the room the popover leaves it (its 6 dp of padding on each
/// side and the row's inset), less what a glyph, a check, or a hint and the gap
/// before it, takes beside it (Ruling 3C-23).
bool _fitsPopover<T>(
  BuildContext context,
  NfTokens tokens,
  List<NfMenuAction<T>> actions,
) {
  final look = _RowLook.of(tokens, popover: true);
  // NfPopoverSurface's own padding, concentric with the rows' corners.
  final padding = tokens.radii.popover - tokens.radii.popoverRow;
  final room = tokens.sizes.menuWidth - 2 * padding - 2 * look.inset;
  final scaler = MediaQuery.textScalerOf(context);
  double widthOf(String text, TextStyle style, {bool isName = false}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: NfOwnWay.directionOf(context, text, isName: isName),
      textScaler: scaler,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  for (final action in actions) {
    final hint = action.hint;
    final needs =
        widthOf(
          action.label,
          look.label(tokens, current: action.current),
          isName: true,
        ) +
        (action.icon == null ? 0 : look.glyph + look.gap) +
        (action.face == null ? 0 : look.face + look.gap) +
        (action.sign == null ? 0 : look.gap + look.check) +
        (action.current ? look.gap + look.check : 0) +
        (action.isOn == null ? 0 : look.gap + tokens.sizes.switchTrack.width) +
        (hint == null ? 0 : look.gap + widthOf(hint, look.hint(tokens)));
    if (needs > room) return false;
  }
  return true;
}

/// One row of a menu (KC-MENUS): [icon] in text-2, the [label] in the body style
/// at 500, 600 on a TV, and a check after it when the row is the current one.
///
/// An [NfInteractive] of kind row, so it shows focus by its inset ring off a TV
/// and by a white fill, with black content, on a TV, where it never scales. The
/// row is as high as `NfSizes.menuRow` says, or as high as its lines need: a
/// label wraps and is never cut. A row with a [caption] is the two-line row of
/// a list instead, as a picker's are (plan 3E, Ruling 3E-10): its label and
/// its caption under it keep to one line each, so it is `NfSizes.listRow2`
/// high, or as high as the two lines need at a large text scale. A row given
/// [oneLine] keeps its label to one line too, with no caption or with one,
/// so it is as high as one line needs: the row of a list whose rows sit in
/// slots of one extent, which a wrapped label would overflow at a large text
/// scale (plan 3E, Ruling 3E-39). A row whose caption may take more lines than
/// one ([captionLines]) wraps its label as well, as an option of the kit's
/// picker does, and is as high as they need (plan 6A, Ruling 6A-R7);
/// [heightIn] says how high that is. It fills the width it is given. Its glyph
/// is `NfSizes.menuGlyph`, 24 on a phone, 20 on a tablet and a desktop and
/// 15 dp on a TV, and sits 16 dp in from the edge on a phone and 12 elsewhere,
/// with 12 dp between it and the label in a [popover], 16 in a sheet and 10 on
/// a TV (1C Ruling 128). Its check is 20, and 15 dp on a TV (1C Ruling 136).
///
/// - **Current**: [selected] true tints the row with the accent at 8 %, sets the
///   label at 600 and ends the row with a check in the accent.
/// - **Danger**: the label and the glyph are `#FF8A8A`, and `#B3261E` on the
///   white of a focused TV row. The state layer is red.
/// - **Disabled** ([onPressed] null): the content is white at 38 %, and the
///   D-pad skips the row, unless it is [focusableWhenOff]. On the white of a
///   focused TV row such a row's label is on-white 3, and its caption, which
///   says why, on-white 2.
/// - **Hint**: [hint] ends the row, after the label and the check, in the
///   caption style and text-3, the row's gap after them: the key that picks
///   it. It takes the row's state as the rest of its content does: text-2 on
///   the current row's tint and under the hover, focus and press layers,
///   where text-3 falls short of 4.5:1 (1C Ruling 29; Ruling 3C-67), white at
///   38 % when disabled, and on-white 3 on the white of a focused TV row, as
///   Appendix A sets hints on that white (Ruling 3C-23). It is one
///   line, and never takes the room of the label's longest word: past that it
///   is cut short with an ellipsis, so the label keeps its room first and the
///   row never overflows (Ruling 3C-53).
/// - **Switch**: a row that [isOn] or off ends with the kit's switch, black and
///   white on the white of a focused TV row.
/// - **Chevron**: [chevron] ends the row, after all else it holds, in the
///   glyph's colour and the check's size: the row opens a page. It points the
///   other way right to left, and is for the eye alone.
/// - **Caption**: [caption] lies right under the label, from where the label
///   starts, in the caption style and text-2: on-white 2 on the white of a
///   focused TV row, and white at 38 % when disabled. The two lines sit in
///   the middle of the row together. Each is cut with an ellipsis past one
///   line, or past what [captionLines] gives it, and is heard whole. In large
///   text one line is drawn smaller before it is cut.
/// - **One line**: [oneLine] cuts a label with no caption with an ellipsis
///   past one line, as a caption's label is cut and as a rail's title is
///   (Ruling 3E-10), and it is heard whole all the same.
///
/// A screen reader hears a button named by the label, or a switch where [isOn] is
/// given, and not the hint;
/// a row with a caption is named by its label and then its caption, "label,
/// caption", once (plan 3E, Ruling 3E-10). [selected] says whether it is the
/// current one: true or false in a menu that is a choice, and null in a menu
/// of actions, whose rows cannot be selected, so none reads "not selected" (1C
/// Rulings 59 and 106).
class NfMenuRow extends StatelessWidget {
  /// A row that says [label] and calls [onPressed] when it is picked.
  const NfMenuRow({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.swatch,
    this.face,
    this.sign,
    this.semanticLabel,
    this.caption,
    this.captionLines = 1,
    this.labelLines,
    this.oneLine = false,
    this.hint,
    this.isOn,
    this.chevron = false,
    this.danger = false,
    this.selected,
    this.popover = false,
    this.autofocus = false,
    this.focusableWhenOff = false,
    this.stopId,
    this.order,
  }) : assert(captionLines == null || captionLines > 0),
       assert(labelLines == null || labelLines > 0),
       assert(labelLines == null || !oneLine, 'a label has one line or more'),
       assert(
         (icon == null ? 0 : 1) +
                 (swatch == null ? 0 : 1) +
                 (face == null ? 0 : 1) <=
             1,
         'one of them leads the label',
       ),
       assert(
         semanticLabel == null || caption == null,
         'a row with a caption is heard as its label and that',
       );

  /// What the row says. It is a parameter because the kit holds no strings.
  final String label;

  /// A second line under the label, or null for none: what tells two rows
  /// that say the same apart, as a provider's plugin does in a picker (R3-21).
  /// It makes the row a list's two-line row, its label and caption one line
  /// each unless [captionLines] says otherwise. It is a parameter because the
  /// kit holds no strings.
  final String? caption;

  /// The most lines the [caption] takes, cut with an ellipsis past them, or
  /// null for as many as it needs. One, the default, keeps the label to one
  /// line too. With any other the label wraps and is never cut, unless the row
  /// is [oneLine] (plan 6A, Ruling 6A-R7).
  final int? captionLines;

  /// The most lines the label takes, cut with an ellipsis past them and heard
  /// whole, or null for what [oneLine] and [captionLines] say: for a list whose
  /// labels end in what they are told apart by, as a file's name does, over a
  /// caption that may change and so keeps to its one line.
  final int? labelLines;

  /// Whether the label keeps to one line, cut with an ellipsis past it and
  /// heard whole, as a rail's title is (plan 3E, Rulings 3E-10 and 3E-39):
  /// for a list whose rows sit in slots of one extent, as the provider
  /// picker's do, where a long label that wrapped at a large text scale would
  /// be clipped by its slot. False, the default, wraps a label with no
  /// caption, which is then never cut. A row whose [caption] keeps to one line
  /// keeps its label to one either way.
  final bool oneLine;

  /// Called when the row is tapped, clicked or activated by a key. Null
  /// disables the row.
  final VoidCallback? onPressed;

  /// A line icon ahead of the label, or null for none.
  final IconData? icon;

  /// A colour ahead of the label, as a disc where the [icon] would be, or null
  /// for none. A screen reader hears nothing of it: the label names the colour.
  final Color? swatch;

  /// The picture of a profile where the [icon] would be, or null for none. A
  /// screen reader hears nothing of it: the label names the profile.
  final NfFaceLook? face;

  /// A glyph after the label, or null for none ([NfMenuAction.sign]).
  final IconData? sign;

  /// What a screen reader hears in place of [label], or null for that.
  final String? semanticLabel;

  /// A key hint at the end of the row, in the caption style and text-3, or
  /// null for none. `showNfMenu` gives one in a popover alone. A screen reader
  /// does not read it: the row is named by its [label]. A hinted row measures
  /// the hint's room with a `LayoutBuilder`, which answers no intrinsic size,
  /// so it cannot sit under a parent that asks for one, such as an
  /// `IntrinsicWidth` (Ruling 3C-67).
  final String? hint;

  /// Whether what the row says is on, for a row that ends with a switch, or null for
  /// one without.
  final bool? isOn;

  /// Whether the row ends with a chevron, as one that opens a page does (plan
  /// 3I, Task 3I-4). A screen reader does not hear it.
  final bool chevron;

  /// Whether the row is destructive.
  final bool danger;

  /// Whether this is the current row of a menu that is a choice: true for it,
  /// false for the others. Null for a row of a menu of actions.
  final bool? selected;

  /// Whether the row is in a popover, whose rows are concentric with its corner
  /// (`NfRadii.popoverRow`, 10, and not the row highlight's `card`) and keep
  /// their glyph closer to their label.
  final bool popover;

  /// Whether the row takes focus when it first builds.
  final bool autofocus;

  /// Whether a disabled row takes the focus all the same, as in a list longer
  /// than the screen whose last rows are off: without it a remote can't bring
  /// them into view, and nobody reads there why they are.
  final bool focusableWhenOff;

  /// The id of the row's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its rows lazily:
  /// its index, so a row built again after the list scrolls back keeps its
  /// place among the stops (1C Ruling 152).
  final int? order;

  /// How high a row is laid out in [context], at its text scale, with a
  /// caption or without, its label on one line ([oneLine], or a label that
  /// fits on one): its label's line, and its caption's under it, with the
  /// row's 8 dp above and below them, or `NfSizes.listRow2` with a caption
  /// and `NfSizes.menuRow` without, whichever is more (plan 3E, Ruling
  /// 3E-40).
  ///
  /// It sets the lines as the row sets them, in the row's styles at the text
  /// scale [context] gives, so a list whose rows sit in slots of one extent,
  /// as the provider picker's do, takes its extent from it before a row is
  /// laid out (rule 5). A glyph, the current row's check, a hint and a chevron
  /// never make a row higher: each is shorter than the row's least height less
  /// its padding, on every device.
  static double heightOf(BuildContext context, {bool caption = false}) {
    final tokens = context.nf;
    final look = _RowLook.of(tokens, popover: false);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    // One line in [style], as the row's text sets it: a line is as high as
    // its style makes it, whatever it says.
    double line(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Hg', style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final lines =
        line(look.label(tokens, current: false)) +
        (caption ? line(look.caption(tokens)) : 0.0);
    return math.max(
      caption ? tokens.sizes.listRow2 : tokens.sizes.menuRow,
      2 * tokens.spacing.s8 + lines,
    );
  }

  /// How high this row is laid out in [context] when it is [width] wide: its
  /// label and its caption on the lines each takes in that width, with the
  /// row's 8 dp above and below them, or the least height of a row with a
  /// caption or without, whichever is more (plan 6A, Ruling 6A-R7).
  ///
  /// It is for a list whose rows wrap, as the kit's picker does, and so differ
  /// in height: it gives each its slot, and knows where every row lies, before
  /// it has built one. Text is set for it as the row sets it, in the same
  /// styles, on the same lines and in the same room, so [context] is one that
  /// holds the row, or has the same theme and media. It lays out each text once,
  /// so a list keeps what it gives. It is not for a row with a [hint], whose
  /// label shares its room with it.
  double heightIn(BuildContext context, double width) {
    assert(hint == null, 'A row with a hint is not measured.');
    final tokens = context.nf;
    final look = _RowLook.of(tokens, popover: popover);
    final current = selected == true;
    final room = math.max(
      0.0,
      width - 2 * look.inset - _besideText(look, current: current),
    );
    double linesOf(
      String text,
      TextStyle style,
      int? maxLines, {
      bool isName = false,
    }) => nfTextHeightOf(
      context,
      text,
      style,
      width: room,
      maxLines: maxLines,
      isName: isName,
    );
    final caption = this.caption;
    final lines =
        linesOf(
          label,
          look.label(tokens, current: current),
          _labelLines,
          isName: true,
        ) +
        (caption == null
            ? 0.0
            : linesOf(caption, look.caption(tokens), captionLines));
    return math.max(_leastHeight(tokens), 2 * tokens.spacing.s8 + lines);
  }

  /// The most lines the label takes, or null for as many as it needs:
  /// [labelLines] where that is given, one in a [oneLine] row, and in the two-line row of a list, whose caption keeps to
  /// one too.
  int? get _labelLines =>
      labelLines ??
      (oneLine || (caption != null && captionLines == 1) ? 1 : null);

  /// How high the row is at the least: the two-line row of a list with a
  /// caption, a menu row without.
  double _leastHeight(NfTokens tokens) =>
      caption == null ? tokens.sizes.menuRow : tokens.sizes.listRow2;

  /// How much of the row's width the glyph and the check take from its text,
  /// with the gap each keeps to it.
  double _besideText(_RowLook look, {required bool current}) =>
      (icon == null ? 0.0 : look.glyph + look.gap) +
      (swatch == null ? 0.0 : look.swatch + look.gap) +
      (face == null ? 0.0 : look.face + look.gap) +
      (sign == null ? 0.0 : look.gap + look.check) +
      (current ? look.gap + look.check : 0.0) +
      (isOn == null ? 0.0 : look.gap + look.track.width) +
      (chevron ? look.gap + look.check : 0.0);

  /// The room at each side of a row in [context], between its edge and what
  /// it holds, where its glyph starts, or its label in a row with none: 16 dp
  /// on a phone and 12 elsewhere, in a popover as in a list.
  ///
  /// A list that lays something other than a row in a row's slot, as a
  /// skeleton's bar or a line of text, sets it in by this, so that it starts
  /// where the rows' labels start (plan 3F, Ruling 3F-67).
  static double insetOf(BuildContext context) =>
      _RowLook.of(context.nf, popover: false).inset;

  @override
  Widget build(BuildContext context) {
    final look = _RowLook.of(context.nf, popover: popover);
    final caption = this.caption;
    return NfInteractive(
      kind: NfInteractionKind.row,
      onTap: onPressed,
      enabled: onPressed != null || focusableWhenOff,
      off: onPressed == null && focusableWhenOff,
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      selected: selected,
      toggled: isOn,
      danger: danger,
      // A row with a caption is heard as its label and then its caption,
      // once: the lines it draws are for the eye, and are cut where the
      // name is not.
      semanticLabel: caption == null ? semanticLabel : '$label, $caption',
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(look.corner)),
      ),
      builder: (context, state) {
        final drawn = _drawn(context, state, look);
        return caption == null && semanticLabel == null
            ? drawn
            : ExcludeSemantics(child: drawn);
      },
    );
  }

  Widget _drawn(BuildContext context, NfInteractionState state, _RowLook look) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final current = selected == true;
    // The fill, and the colours of the label, of the glyph, of the check, of
    // the hint and of the caption.
    Color? fill = current ? colors.accentTint : null;
    final Color text, glyph, check, keys, under;
    final off = onPressed == null;
    if (off && !state.tvFocus) {
      text = glyph = check = keys = under = colors.text1.withValues(
        alpha: tokens.states.disabledContent,
      );
    } else if (state.tvFocus) {
      // White means focus on a TV, and everything on it is black, a
      // destructive row's #B3261E; a hint on the white is on-white 3, and a
      // caption on-white 2, as a field's secondary text is on it.
      fill = state.tvFill(colors);
      text = glyph = check = off
          ? colors.onWhite3
          : state.tvContent(colors, danger: danger);
      keys = colors.onWhite3;
      under = colors.onWhite2;
    } else {
      text = danger ? colors.dangerText : colors.text1;
      glyph = danger ? colors.dangerText : colors.text2;
      check = colors.accent;
      // On the current row's tint text-3 falls under 4.5:1, as it does under a
      // state layer, and text-2 holds it (1C Ruling 29; Rulings 3C-53 and
      // 3C-67).
      keys = current ? colors.text2 : state.quietInk(colors);
      // Text-2 holds 4.5:1 there and at rest alike.
      under = colors.text2;
    }
    final TextStyle style = look
        .label(tokens, current: current)
        .copyWith(color: text);
    final icon = this.icon;
    final swatch = this.swatch;
    final face = this.face;
    final sign = this.sign;
    final hint = this.hint;
    final caption = this.caption;
    // A row with no caption wraps its label, which is never cut, unless it
    // is one line (Ruling 3E-39). One with a caption is a list's two-line
    // row: the label and the caption under it, from where it starts, keep to
    // one line each, cut with an ellipsis, so the row keeps its height
    // (Ruling 3E-10), unless the caption may take more: then both take the
    // lines they need, and [heightIn] says how high that makes the row (Ruling
    // 6A-R7). A label cut so is still heard whole: a paragraph is named by all
    // its text, however much of it is drawn.
    final said = _lines(context, label, style, _labelLines, isName: true);
    final Widget lines = caption == null
        ? said
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              said,
              _lines(
                context,
                caption,
                look.caption(tokens).copyWith(color: under),
                captionLines,
              ),
            ],
          );
    // The row's content, with the hint, when there is one, no wider than
    // [hintRoom], and none when there is no room for it at all.
    Widget content(double hintRoom) => Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: look.glyph, color: glyph),
          SizedBox(width: look.gap),
        ],
        if (swatch != null) ...[
          NfSwatch(swatch, onWhite: state.tvFocus, enabled: !state.disabled),
          SizedBox(width: look.gap),
        ],
        if (face != null) ...[
          NfFace(face, size: look.face),
          SizedBox(width: look.gap),
        ],
        Expanded(child: lines),
        if (sign != null) ...[
          SizedBox(width: look.gap),
          Icon(sign, size: look.check, color: glyph),
        ],
        if (current) ...[
          SizedBox(width: look.gap),
          Icon(NfIcons.check, size: look.check, color: check),
        ],
        if (isOn case final isOn?) ...[
          SizedBox(width: look.gap),
          NfSwitch(isOn, onWhite: state.tvFocus, enabled: !off),
        ],
        // The row is named by its label alone: the hint is for the eye.
        if (hint != null && hintRoom > 0) ...[
          SizedBox(width: look.gap),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: hintRoom),
            child: ExcludeSemantics(
              child: Text(
                hint,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: look.hint(tokens).copyWith(color: keys),
              ),
            ),
          ),
        ],
        // It mirrors itself right to left.
        if (chevron) ...[
          SizedBox(width: look.gap),
          Icon(NfIcons.chevronForward, size: look.check, color: glyph),
        ],
      ],
    );
    return DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.all(Radius.circular(look.corner)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: _leastHeight(tokens)),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: look.inset,
            vertical: spacing.s8,
          ),
          // A row with no hint is as it was; one with a hint measures the room
          // its label leaves it.
          child: hint == null
              ? content(0)
              : LayoutBuilder(
                  builder: (context, box) => content(
                    _hintRoom(
                      context,
                      box.maxWidth,
                      style,
                      look,
                      current: current,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// [text] in [style], cut with an ellipsis past [maxLines], or on as many
  /// lines as it needs when that is null. In large text one line is drawn smaller
  /// before it is cut, a name smaller than the caption under it too: a word that
  /// is gone is worse. A name that goes the other way than the page is cut at its
  /// own end ([NfOwnWay]), the label, which [isName], without marks too.
  static Widget _lines(
    BuildContext context,
    String text,
    TextStyle style,
    int? maxLines, {
    bool isName = false,
  }) {
    final way = isName
        ? NfOwnWay.ofName(context, text)
        : NfOwnWay.of(context, text);
    final said = Text(
      text,
      maxLines: maxLines,
      softWrap: maxLines == 1 ? false : null,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textDirection: way.textDirection,
      textAlign: way.textAlign,
      style: style,
      // A row's height is counted by the kit's own letters.
      strutStyle: maxLines == 1 ? lineStrut(style) : null,
    );
    return maxLines == 1
        ? NfFitLine.label(context, style, said)
        : NfLettersFeet(child: said);
  }

  /// The most room a hint may take in a row [width] wide: what the glyph, the
  /// check, the chevron, the gaps and the longest word of the label, set in
  /// [style], leave over, so that the label, which wraps and is never cut,
  /// keeps its room first and the row never overflows (Ruling 3C-53). Unbounded
  /// in a row of no bounded width.
  double _hintRoom(
    BuildContext context,
    double width,
    TextStyle style,
    _RowLook look, {
    required bool current,
  }) {
    if (!width.isFinite) return double.infinity;
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: NfOwnWay.directionOf(context, label, isName: true),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final word = painter.minIntrinsicWidth;
    painter.dispose();
    final beside = _besideText(look, current: current) + look.gap;
    return math.max(0.0, width - beside - word);
  }
}

/// The rows of a menu as [showNfMenu] puts them in its surface: a column of
/// [NfMenuRow]s, one for each of [actions], with focus on the first enabled one
/// and a typed letter that moves to the next enabled row after the focused one
/// whose label starts with it, going round at the end.
///
/// A row pops the route it is in with its action's value. In a menu with a
/// current action every row says whether it is selected; in a menu without
/// one none does. Rows are stops `menu.<index>`, a disabled one included, which
/// the D-pad skips because it cannot take focus.
///
/// In a [popover] each row shows its action's hint, and a [subtitle] heads the
/// rows with the [title] over it, padded as a row is. A sheet and a panel draw
/// the title and the subtitle themselves, and their rows show no hint (Ruling
/// 3C-23).
///
/// A letter acts as its key goes down, never on a repeat, and not with Ctrl, Alt
/// or Meta held, which make it a shortcut. It moves focus through the focus
/// engine, as a stop is focused from outside, and shows focus, because the
/// person is using the keyboard (`InputModalityScope.revealFocus`). It needs a
/// `FocusEngine` above it, as every overlay does.
///
/// An enabled action's shortcut picks it as a row does, whichever row has
/// focus. The letters' own key handler matches it, before a letter, as its key
/// goes down and never on a repeat, whatever the shortcut says of repeats, and
/// by the shortcut's own [SingleActivator.accepts], so every modifier it names
/// counts. That handler adds no node to the semantics tree, as a key listener
/// of the kit's never does (Ruling 3C-53, in place of the brief's
/// `CallbackShortcuts`). A shortcut on a key the menu already uses is a
/// mistake, caught in debug builds.
///
/// Internal to the overlays: the barrel does not export it. It is public so the
/// golden specimen can draw what `showNfMenu` holds without opening a route, and
/// so that the kit's picker, whose rows are a menu's, takes from it what the
/// two share: [bleedOf], [gapOf] and [typedMatch] (plan 6A, Ruling 6A-R6).
@internal
class NfMenuList<T> extends StatelessWidget {
  /// The rows for [actions]; [popover] is whether they sit in a popover, whose
  /// rows are rounder than a sheet's.
  const NfMenuList({
    super.key,
    required this.actions,
    this.popover = false,
    this.title,
    this.subtitle,
  });

  /// What the menu offers, top to bottom.
  final List<NfMenuAction<T>> actions;

  /// Whether the menu is in a popover.
  final bool popover;

  /// What the menu is called, or null for none: in a popover with a
  /// [subtitle], the first line of the header above the rows.
  final String? title;

  /// A line under the [title], or null for none: in a popover, the header
  /// above the rows, which there is only with a subtitle.
  final String? subtitle;

  /// How far the rows of a menu in a sheet or a TV panel bleed into the
  /// surface's padding at each side: on a TV their own inset, so that a row's
  /// glyph lines up with the panel's title (1C Ruling 128), and on a phone 8,
  /// so that a sheet's rows start 12 dp from its edge, as KC-MENUS draws them
  /// (1C Ruling 136).
  static EdgeInsetsDirectional bleedOf(NfTokens tokens) =>
      EdgeInsetsDirectional.symmetric(
        horizontal: tokens.device == DeviceClass.phone
            ? tokens.spacing.s8
            : _RowLook.of(tokens, popover: false).inset,
      );

  /// How far apart two rows lie, in a popover as in the other surfaces: 2 dp,
  /// and 6 on a TV.
  static double gapOf(NfTokens tokens) =>
      _RowLook.of(tokens, popover: false).rowGap;

  /// The index of the row of [actions] that [event] moves focus to from the row
  /// [from], -1 for none: the next enabled one whose label starts with the
  /// letter or the digit it types, going round at the end. Null when it types
  /// neither, or no label starts so.
  ///
  /// A key going down alone: never a repeat, and not with Ctrl, Alt or Meta
  /// held, which make it a shortcut.
  static int? typedMatch(
    KeyEvent event,
    List<NfMenuAction<Object?>> actions,
    int from,
  ) {
    if (event is! KeyDownEvent || shortcutModifierHeld()) return null;
    final letter = _letterOf(event);
    return letter == null ? null : nextMenuMatch(actions, letter, from);
  }

  @override
  Widget build(BuildContext context) {
    // A list drawn without showNfMenu, as a specimen is, is checked too.
    assert(actions.every((action) => _unreserved(action.shortcut)));
    final tokens = context.nf;
    final look = _RowLook.of(tokens, popover: popover);
    final choice = actions.any((action) => action.current);
    final first = actions.indexWhere((action) => action.enabled);
    final engine = FocusEngine.of(context);
    final route = FocusMemory.routeKeyOf(context);
    final subtitle = this.subtitle;
    return Focus(
      // It only hears the keys of the row that has focus below it, and adds
      // nothing to the semantics tree.
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (node, event) => _shortcut(context, event)
          ? KeyEventResult.handled
          : _jump(context, event, engine, route),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (popover && subtitle != null)
            _MenuHeader(title: title, subtitle: subtitle, look: look),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) SizedBox(height: look.rowGap),
            _row(context, i, choice: choice, first: first),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    int index, {
    required bool choice,
    required int first,
  }) {
    final action = actions[index];
    if (action.isOn != null) {
      return _MenuToggle(
        action: action,
        popover: popover,
        autofocus: index == first,
        index: index,
      );
    }
    return NfMenuRow(
      label: action.label,
      icon: action.icon,
      face: action.face,
      sign: action.sign,
      semanticLabel: action.semanticLabel,
      // The key hints are for a keyboard: a popover's alone.
      hint: popover ? action.hint : null,
      danger: action.danger,
      // A choice says which row is the current one; a list of actions says
      // nothing of the kind (1C Rulings 59 and 106).
      selected: choice ? action.current : null,
      popover: popover,
      autofocus: index == first,
      stopId: '$_stopPrefix$index',
      order: index,
      onPressed: action.enabled ? () => _pick(context, action) : null,
    );
  }

  /// Closes the route the menu is in with [action]'s value: what a row and a
  /// shortcut do when they pick it.
  ///
  /// Only while that route is the current one. A pick pops it at once, and
  /// Flutter's pop then takes the route below, so a second pick in the same
  /// frame, from a second action on the same shortcut, would close the page
  /// under the menu (Ruling 3C-53).
  void _pick(BuildContext context, NfMenuAction<T> action) {
    if (ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).pop<T>(action.value);
  }

  /// Picks each enabled action whose shortcut takes [event], and says whether
  /// one did (Ruling 3C-53).
  ///
  /// A key going down alone: never a repeat, whatever a shortcut says of
  /// repeats, so a key that was held as the menu opened picks nothing. Each
  /// shortcut judges the key and the modifiers held with it itself
  /// ([_takes]). Every action that takes the key picks, as
  /// every binding of a `CallbackShortcuts` that takes a key fires: the first
  /// closes the menu, and [_pick] keeps the others from closing anything else.
  /// Two enabled actions on one shortcut are a mistake that `showNfMenu`
  /// asserts against.
  bool _shortcut(BuildContext context, KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    var picked = false;
    for (final action in actions) {
      final shortcut = action.shortcut;
      if (shortcut == null || !action.enabled) continue;
      if (!_takes(shortcut, event)) continue;
      _pick(context, action);
      picked = true;
    }
    return picked;
  }

  /// Moves focus to the next enabled row after the focused one whose label
  /// starts with the letter [event] types ([typedMatch]), and shows it, and
  /// says it used the key; any other key is not this menu's.
  KeyEventResult _jump(
    BuildContext context,
    KeyEvent event,
    FocusEngineController engine,
    Object route,
  ) {
    final next = typedMatch(event, actions, _focusedRow());
    if (next == null) return KeyEventResult.ignored;
    engine.focusStop(route, '$_stopPrefix$next');
    // Letters are not steering keys: the person is using the keyboard all the
    // same, and what Enter picks next must show.
    InputModalityScope.revealFocus(context);
    return KeyEventResult.handled;
  }
}

/// The row of a [NfMenuAction.toggle], which a press flips.
class _MenuToggle extends StatefulWidget {
  const _MenuToggle({
    required this.action,
    required this.popover,
    required this.autofocus,
    required this.index,
  });

  final NfMenuAction<Object?> action;
  final bool popover;
  final bool autofocus;
  final int index;

  @override
  State<_MenuToggle> createState() => _MenuToggleState();
}

class _MenuToggleState extends State<_MenuToggle> {
  late bool _isOn = widget.action.isOn!;

  void _flip() {
    setState(() => _isOn = !_isOn);
    widget.action.onToggled!(_isOn);
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    return NfMenuRow(
      label: action.label,
      caption: action.caption,
      captionLines: null,
      icon: action.icon,
      isOn: _isOn,
      popover: widget.popover,
      autofocus: widget.autofocus,
      stopId: '$_stopPrefix${widget.index}',
      order: widget.index,
      onPressed: action.enabled ? _flip : null,
    );
  }
}

/// The header of a menu in a popover (R3-38): the [title] in the medium title
/// style and the [subtitle] right under it in the body style and text-2, as a
/// menu's sheet heads it (R3-37). It is padded as a row is, by the rows' inset
/// at the sides and 8 dp above and below, so it starts where the rows' glyphs
/// do, and it keeps to the start.
///
/// The title is drawn and not read: the popover is named by it already, and a
/// screen reader says it once (1C Rulings 125 and 158).
class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.title,
    required this.subtitle,
    required this.look,
  });

  final String? title;

  final String subtitle;

  final _RowLook look;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final typography = tokens.typography;
    final title = this.title;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: look.inset,
        vertical: tokens.spacing.s8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            ExcludeSemantics(
              child: Text(
                title,
                style: typography.titleM.copyWith(color: colors.text1),
              ),
            ),
          Text(subtitle, style: typography.body.copyWith(color: colors.text2)),
        ],
      ),
    );
  }
}

/// The index of the next enabled action after [from] whose label starts with
/// [letter], in lower case, going round the end of the list, or null when none
/// does. [from] is the index of the action that has focus, or -1 for none, which
/// starts at the top. When the only match is [from], it is [from] (1C Ruling
/// 127).
@visibleForTesting
int? nextMenuMatch(
  List<NfMenuAction<Object?>> actions,
  String letter,
  int from,
) {
  final count = actions.length;
  for (var step = 1; step <= count; step++) {
    final index = (from + step) % count;
    final action = actions[index];
    if (action.enabled && action.label.toLowerCase().startsWith(letter)) {
      return index;
    }
  }
  return null;
}

/// The index of the row that has focus, read from the id of its stop, or -1
/// when focus is not on a row of a menu.
int _focusedRow() {
  final id = FocusStop.idOf(FocusManager.instance.primaryFocus);
  if (id == null || !id.startsWith(_stopPrefix)) return -1;
  return int.tryParse(id.substring(_stopPrefix.length)) ?? -1;
}

/// The letter or digit [event] types, in lower case, or null when it types
/// none: the arrows, Enter, Space, Esc and the rest have a long label or a
/// character that is not one.
String? _letterOf(KeyEvent event) {
  // A key event that carries no character is still the key its label names:
  // the A key, a digit.
  final label = event.logicalKey.keyLabel;
  final typed = event.character;
  final text = typed != null && typed.isNotEmpty
      ? typed
      : (label.length == 1 ? label : null);
  if (text == null || !_typed.hasMatch(text)) return null;
  return text.toLowerCase();
}
