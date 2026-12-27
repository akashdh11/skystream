import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show Color, SemanticsValidationResult;

import 'package:flutter/semantics.dart' show AccessibilityFocusBlockType;

import 'package:flutter/foundation.dart' show ValueChanged, VoidCallback;
import 'package:flutter/gestures.dart' show PointerEnterEvent, PointerExitEvent;
import 'package:material_ui/material_ui.dart'
    show
        Colors,
        InputBorder,
        InputDecoration,
        Material,
        MaterialType,
        TextField;
import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxBorder,
        BoxDecoration,
        EdgeInsets,
        EdgeInsetsDirectional,
        FontWeight,
        TextAlign,
        TextDirection,
        TextOverflow;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show
        KeyDownEvent,
        KeyEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        SmartDashesType,
        SmartQuotesType,
        TextEditingValue,
        TextInputAction,
        TextInputType,
        TextSelection;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        DirectionalFocusIntent,
        Directionality,
        EditableTextState,
        ExcludeSemantics,
        Expanded,
        Focus,
        FocusManager,
        FocusNode,
        GestureDetector,
        HitTestBehavior,
        Icon,
        IconData,
        Intent,
        KeyEventResult,
        MainAxisSize,
        MediaQuery,
        MouseRegion,
        OverflowBox,
        Padding,
        Row,
        ScrollController,
        Semantics,
        ShortcutActivator,
        Shortcuts,
        SingleActivator,
        SizedBox,
        State,
        StatefulWidget,
        Text,
        TextAlignVertical,
        TextEditingController,
        TextFieldTapRegion,
        TraversalDirection,
        ValueKey,
        View,
        Visibility,
        Widget;

import '../../focus/focus_engine.dart' show afterFrameFocus;
import '../../focus/focus_stop.dart' show FocusStop;
import '../../focus/reader_focus.dart' show readerFocusOf;
import '../../input/activation_keys.dart' show isActivationKey;
import '../../input/input_modality.dart' show InputModality;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../input/text_field_keys.dart'
    show deferToSoftKeyboard, leavesTextAt, remoteTextFieldKeys;
import '../../input/tv_field_prompt.dart' show TvFieldPrompt;
import '../../input/tv_text_entry.dart' show TvTextEntry;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../feedback/nf_spinner.dart' show NfSpinner, NfSpinnerSize;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart' show NfInteractionState;
import 'nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;

/// The key of the box that paints a field's fill and outline: the part that
/// the kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The room between the box's edges and what is in it, at the start and at the
/// end (KC-FIELDS): 14 dp on every device, a TV's 28 px included.
const double _padding = 14;

/// The same room in a search field, clear of the pill's round ends (KC-SEARCH):
/// 16 dp on every device, a TV's 32 px included.
const double _pillPadding = 16;

/// The gap between the parts in the box: the leading glyph, the text and each
/// trailing part (KC-FIELDS): 10 dp.
const double _gap = 10;

/// The gap between the label and the box, and between the box and the helper
/// or the error below it (KC-FIELDS): 6 dp.
const double _textGap = 6;

/// How far from an edge, an on-screen keyboard's too, what is typed stays, dp:
/// Flutter's own measure.
const double _clearOf = 20;

/// The most lines a helper or an error takes (KC-FIELDS): 4.
const int _messageLines = 4;

/// The outline of a field with focus, and of a field in error: 2 dp on every
/// device (Kit-Focus, `field.outline`).
const double _strongOutline = 2;

/// Whether text of [type] is taken literally, a web address, an email address
/// or a password shown as typed, so that the keyboard never corrects it or
/// offers words in its place (1C Ruling 71).
bool _literalKeyboard(TextInputType? type) =>
    type == TextInputType.url ||
    type == TextInputType.emailAddress ||
    type == TextInputType.visiblePassword;

/// The four arrows of a TV's read-only field: they move focus as they do
/// anywhere else. `EditableText` answers the default intent with an action that
/// ignores it in a text field, so the arrows say not to (1C Ruling 5).
const Map<ShortcutActivator, Intent> _tvArrows = {
  SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
    TraversalDirection.up,
    ignoreTextFields: false,
  ),
  SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
    TraversalDirection.down,
    ignoreTextFields: false,
  ),
  SingleActivator(LogicalKeyboardKey.arrowLeft): DirectionalFocusIntent(
    TraversalDirection.left,
    ignoreTextFields: false,
  ),
  SingleActivator(LogicalKeyboardKey.arrowRight): DirectionalFocusIntent(
    TraversalDirection.right,
    ignoreTextFields: false,
  ),
};

/// The text field of Nightfall (KC-FIELDS; IX-11, IX-25).
///
/// A box `NfSizes.field` high, 48 dp on a phone and a tablet, 44 on a desktop
/// and 36 on a TV, at the card radius, holding one line of body text. [label]
/// sits above the box, and [helper], or [error] in its place, below it, in the
/// label size, up to four lines. [hint] shows in the box while it is empty.
/// Larger text makes the box taller; nothing overflows at 200 %.
///
/// ## Look
///
/// The box is `#141414` with a hairline, white at 8 % and `NfSizes.hairline`
/// wide. Its outline is drawn inside the box, so a change of state never moves
/// anything:
/// - 2 dp `#F5F5F5` while the field has focus, however it got it: a field that
///   was tapped is being edited;
/// - 1 dp `#F5F5F5` while a pointer is over it;
/// - 2 dp `#FF8A8A` in [error], whatever else, with an alert glyph at the end;
/// - disabled ([enabled] false): the fill stays, the outline is white at 12 %
///   and the text 38 % (Kit-Focus; 1C Ruling 70).
///
/// No focus ring is drawn round a field: its outline is its focus (IX-25).
///
/// A [filled] field lies on grey and has no outline at rest, for a place that has
/// no lines.
///
/// On a TV a focused field turns white, from `NfInteractionState.tvFill` and
/// `tvContent`, with black text, `#3D3D3D` glyphs and a `#5C5C5C` hint, and
/// no ring and no scale (IX-11). An air mouse over it shows that look too. In
/// [error] the outline and the alert glyph inside the white box are `#B3261E`,
/// while the message, on the page below, stays `#FF8A8A` (1C Ruling 69).
///
/// A [search] field is a pill (KC-SEARCH), as search bars are on every platform,
/// and any other field keeps the card radius, so the two can be told apart. Its
/// glyph and its words stand 16 dp in, clear of the round ends, and its clear
/// disc lies as far from the end as from the edges, but for a desktop's 2 dp
/// more, where the disc's tap target is wider than the box is high. On a TV it
/// is `NfSizes.searchField` high, 44 dp. Everything else is the same.
///
/// [leading] is a 20 dp line glyph at the start. At the end, in order: the
/// alert glyph of an [error]; an extra-small spinner while [validating]; the
/// clear disc while there is text and a [clearLabel]; the eye of an [obscure]
/// field with a [revealLabel]; and [trailing], the caller's own control (a Paste
/// button).
///
/// The clear disc, named [clearLabel], empties the field and puts the person
/// into it, wherever focus was: under touch the keyboard comes up, as at a tap
/// on the text. A TV's read-only field asks no entry for it, and gets back only
/// the focus that was on the disc. It is an `NfIconButton` of the veil style:
/// `NfSizes.clearDisc` across and white at 8 %, with a 16 dp cross (KC-FIELDS),
/// and on a TV's focused white field black at 8 % with a black cross. It keeps
/// a 48 dp touch target off a TV, which overflows a desktop's 44 dp box rather
/// than grow it. With a [stopId] it is the stop `<stopId>.clear`, at the
/// field's [order]. It is there from the start, hidden and unable to take
/// focus while there is nothing to clear, so its place among the stops of an
/// ordered group is the same before and after text comes (1C Ruling 68).
///
/// The eye, named [revealLabel], shows an [obscure] text, and hides it again. It
/// is a veil too, a toggle whose name stays the same, and with a [stopId] it is
/// the stop `<stopId>.reveal`, after the field, so that a keyboard and a remote
/// reach it as a pointer does (WCAG 2.1.1). What was shown is hidden again once
/// focus has left the field and its eye. A TV's entry is told what the field
/// shows: a text that is shown is typed in the open there too.
///
/// Addresses and passwords reach the field as typed, and no keyboard learns
/// them: autocorrect, suggestions and the keyboard's own learning are off for an
/// [obscure] field, also while its eye shows it, and for a web address, email
/// address or visible-password [keyboardType] (1C Ruling 71). An [obscure] field
/// takes quotes and dashes as they are typed as well. The latter three
/// are laid out from left to right in every language, or the slash an address
/// ends with would stand before it; they keep to the field's start all the same.
///
/// A screen reader hears the field by its [label], or without one by its [hint],
/// with text in it too. It hears its [error], when there is one, as its hint,
/// with the field marked invalid (1C Ruling 72). The error below the box is a
/// live region, so it is said as it comes, and a screen reader's focus does not
/// stop on it: the field says it already, so a swipe hears it once (1C-11
/// review).
///
/// ## Focus and keys
///
/// The field is not an `NfInteractive`. The node of its `TextField`, [focusNode]
/// or its own, is its `FocusStop` when it has a [stopId].
///
/// Off a TV, and on a TV with [tvDirectEdit], the field is edited in place and
/// its keys go through `remoteTextFieldKeys` (1D-5): up and down leave it while
/// no on-screen keyboard covers it, left and right at the ends of its text, and
/// Select brings that keyboard back. After the text come the clear disc and the eye.
///
/// On a TV otherwise the field is read-only (1C Ruling 21), so a move onto it
/// never scrolls to its caret: the focus engine places it. The four arrows move
/// focus from it as from any control. Its text is asked for from an entry and
/// never typed in place. OK, an activation key going down (never a repeat, and
/// never with Ctrl, Alt or Meta), asks [tvTextEntry], or else `TvTextEntry.of`,
/// the entry of the `TvTextEntryScope` above and, where there is none, the
/// system keyboard's own panel (`SystemImeEntry`). An air mouse's click and a
/// screen reader's tap do the same, and settle the field's focus first, so that
/// the entry gives focus back to the field (1D Ruling 62). While an entry is
/// open, OK asks nothing more. The field itself stays read-only throughout, and
/// has focus back when the entry closes.
///
/// A read-only field has no caret, so while it is empty and has the focus it says
/// what it waits for, in the app's words ([TvFieldPrompt]), in the place and the
/// colour of its [hint]: that is an example and says nothing of OK. It is back as
/// the focus goes, and the entry gets it as ever. A [search] field with a [hint]
/// keeps it: with its glyph and its words it is known for what it is. A screen
/// reader hears none of this, since it has the field's name and says itself that a
/// press edits it.
///
/// The entry is told what kind of text the field holds, so that it treats it as
/// typing in place would: whether it is [obscure], its [keyboardType] and its
/// [textInputAction] (1D Rulings 60 and 61). The text the person confirms
/// replaces the field's and is reported to [onChanged]. The field then does what
/// Flutter does for a field typed in place when its keyboard's action comes
/// (1D Ruling 63): for next and previous focus moves on from the field, once
/// focus is back on it, and then [onSubmitted] gets the text, for every action,
/// none included. A field with no action has done. The same text confirmed
/// again is submitted again, and an entry that is left without confirming does
/// none of it.
///
/// It provides its own transparent `Material`, which a `TextField` needs: an
/// app's pages and the overlays give none.
///
/// Whether [stopId] is null stays the same for the field's life: a stop is a
/// widget around the field, so changing that builds the field anew.
class NfTextField extends StatefulWidget {
  /// A field that edits the text of [controller].
  const NfTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.helper,
    this.error,
    this.leading,
    this.search = false,
    this.filled = false,
    this.pillHeight,
    this.clearLabel,
    this.obscure = false,
    this.revealLabel,
    this.validating = false,
    this.trailing,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
    this.stopId,
    this.order,
    this.tvTextEntry,
    this.tvDirectEdit = false,
  }) : assert(pillHeight == null || pillHeight > 0, 'a field has some height');

  /// The text of the field, and where its selection is.
  final TextEditingController controller;

  /// What the field is for, above the box, or null for none. A TV's entry
  /// takes it as the title of its question.
  final String? label;

  /// What shows in the box while it is empty, or null for nothing. A TV's field
  /// with the focus shows the app's [TvFieldPrompt] in its place, but for a
  /// [search] field.
  final String? hint;

  /// A line of help below the box, or null for none. An [error] replaces it.
  final String? helper;

  /// What is wrong with the text, below the box, or null when nothing is. It
  /// turns the outline red and adds an alert glyph.
  final String? error;

  /// A line glyph at the start of the box, or null for none.
  final IconData? leading;

  /// Whether what is typed here is searched for: the box is a pill then, and
  /// higher on a TV. A field of a form keeps the card radius.
  final bool search;

  /// Whether the box is a grey one with no outline, for a panel over a film that has
  /// no lines: `surface4`, and `surface3` on a TV, with a lighter hint. Only focus
  /// and an [error] draw their outline, as on any other field.
  final bool filled;

  /// How high the pill is that a [search] field stands in the place of, or null for a
  /// field of the device's own height. It looks as that pill then (`NfPillSurface`),
  /// with the same faint line in every state but an error's: the caret says that it
  /// has focus.
  final double? pillHeight;

  /// The name of the clear disc, which shows while there is text, or null for
  /// no disc. It is a parameter because the kit holds no strings.
  final String? clearLabel;

  /// Whether the text is hidden, as a password is.
  final bool obscure;

  /// The name of the eye that shows an [obscure] text ("Show password"), or null
  /// for no eye. It stays the same while the text is shown.
  final String? revealLabel;

  /// Whether the text is being checked: an extra-small spinner shows at the
  /// end, in place of the clear disc.
  final bool validating;

  /// The caller's own control at the end of the box, or null for none.
  final Widget? trailing;

  /// The kind of on-screen keyboard to ask for.
  final TextInputType? keyboardType;

  /// The action the on-screen keyboard's action key offers, or null for done.
  ///
  /// With done a hardware keyboard's Enter leaves the focus in the field, as
  /// desktops do: what was typed may come back to be mended. An on-screen
  /// keyboard's key puts the keyboard away, and the focus with it.
  ///
  /// A
  /// TV's entry offers it too, and once the entry confirms the text the field
  /// acts on it as Flutter does for a field typed in place: next and previous
  /// move focus on, and then [onSubmitted] is called, whatever the action.
  final TextInputAction? textInputAction;

  /// Called with the text whenever the person changes it.
  final ValueChanged<String>? onChanged;

  /// Called with the text when the person submits it from the keyboard, whatever
  /// the action, or confirms it in a TV's entry. On a TV it is called after the
  /// frame the entry closed in, and after the move that next and previous make,
  /// whether or not focus came back to the field.
  final ValueChanged<String>? onSubmitted;

  /// The node of the field's `TextField`, or null for one of its own.
  final FocusNode? focusNode;

  /// Whether the field takes focus when it first builds.
  final bool autofocus;

  /// Whether the field can be used.
  final bool enabled;

  /// The id of the field's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its fields lazily:
  /// its index, so a field built again after the list scrolls back keeps its
  /// place among the stops (1C Ruling 152). The clear disc takes the same
  /// place, and comes after the field in it, because it registers after it.
  final int? order;

  /// How a TV asks for the text, or null for `TvTextEntry.of`: the entry of the
  /// `TvTextEntryScope` above, else the system keyboard's own.
  final TvTextEntry? tvTextEntry;

  /// Whether a TV edits the field in place, as off a TV, instead of asking an
  /// entry. The field of the system keyboard's entry (`SystemImeEntry`) is one.
  final bool tvDirectEdit;

  @override
  State<NfTextField> createState() => _NfTextFieldState();
}

class _NfTextFieldState extends State<NfTextField> {
  /// The field's node when the caller gives none. It is kept until dispose.
  FocusNode? _ownNode;

  /// How high the box is at the system's text size.
  double _heightIn(NfSizes sizes) =>
      widget.pillHeight ?? (widget.search ? sizes.searchField : sizes.field);

  FocusNode get _node =>
      widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'NfTextField'));

  /// The clear disc's node, so a press of it can tell whether it had focus.
  FocusNode? _clearNode;

  FocusNode get _clear =>
      _clearNode ??= FocusNode(debugLabel: 'NfTextField clear');

  /// The eye's node: focus on it hides nothing.
  FocusNode? _eyeNode;

  FocusNode get _eye => _eyeNode ??= FocusNode(debugLabel: 'NfTextField eye');

  /// Scrolls the text in its line. It keeps no place, as Flutter's own would: the
  /// field has no key in the `PageStorage`, so its place would be written over that
  /// of the page round it.
  final ScrollController _scroll = ScrollController(keepScrollOffset: false);

  /// Whether an obscure text is shown.
  bool _revealed = false;

  bool get _hidden => widget.obscure && !_revealed;

  /// Whether the field's node has focus.
  bool _focused = false;

  /// Whether a pointer is over the box.
  bool _hovered = false;

  /// Whether the field has text, which shows the clear disc.
  bool _hasText = false;

  /// Whether an entry was asked for the text and has not answered: a second
  /// OK, two in one frame say, asks nothing more.
  bool _asking = false;

  /// Whether the device was a TV when the field last built, for its keys.
  bool _television = false;

  /// Whether the field is a TV's, read-only: its text comes from an entry.
  bool get _tvReadOnly => _television && !widget.tvDirectEdit;

  @override
  void initState() {
    super.initState();
    _node.addListener(_handleFocus);
    _focused = _node.hasFocus;
    widget.controller.addListener(_handleText);
    _hasText = widget.controller.text.isNotEmpty;
  }

  @override
  void didUpdateWidget(NfTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.focusNode ?? _ownNode;
    if (!identical(before, _node)) {
      before?.removeListener(_handleFocus);
      _node.addListener(_handleFocus);
      _focused = _node.hasFocus;
    }
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_handleText);
      widget.controller.addListener(_handleText);
      _hasText = widget.controller.text.isNotEmpty;
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_handleLeft);
    _node.removeListener(_handleFocus);
    widget.controller.removeListener(_handleText);
    _ownNode?.dispose();
    _clearNode?.dispose();
    _eyeNode?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final focused = _node.hasFocus;
    if (focused == _focused) return;
    setState(() => _focused = focused);
  }

  /// Shows an obscure text, or hides it again.
  ///
  /// A pointer can press the eye while focus is on neither the field nor the
  /// eye, on another field say. Neither of them hears it then when focus moves
  /// on, so all of focus is listened to for as long as the text is shown.
  void _reveal() {
    setState(() => _revealed = !_revealed);
    if (_revealed) {
      FocusManager.instance.addListener(_handleLeft);
    } else {
      FocusManager.instance.removeListener(_handleLeft);
    }
  }

  /// Hides a text that was shown, once focus went to anything but the field and
  /// its eye.
  void _handleLeft() {
    if (_revealed && !_node.hasFocus && !_eye.hasFocus) _reveal();
  }

  void _handleText() {
    final hasText = widget.controller.text.isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  void _handleEnter(PointerEnterEvent event) {
    if (!_hovered) setState(() => _hovered = true);
  }

  void _handleExit(PointerExitEvent event) {
    if (_hovered) setState(() => _hovered = false);
  }

  /// What stands after the text and takes focus: the clear disc, else the eye.
  /// Null for neither.
  FocusNode? get _afterText {
    if (!widget.enabled) return null;
    if (widget.clearLabel != null && _hasText && !widget.validating) {
      return _clear;
    }
    return widget.obscure && widget.revealLabel != null ? _eye : null;
  }

  /// The side of the screen at which the text ends, and what follows it stands.
  TraversalDirection get _end => switch (Directionality.of(context)) {
    TextDirection.ltr => TraversalDirection.right,
    TextDirection.rtl => TraversalDirection.left,
  };

  /// Whether [event] is a press of the arrow that points at [_end], or away from it
  /// with [back].
  bool _pointsOn(KeyEvent event, {bool back = false}) =>
      event is! KeyUpEvent &&
      event.logicalKey ==
          ((_end == TraversalDirection.right) != back
              ? LogicalKeyboardKey.arrowRight
              : LogicalKeyboardKey.arrowLeft);

  /// The field's own keys, which reach this handler just above the
  /// `TextField`'s node.
  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (!_node.hasPrimaryFocus) return KeyEventResult.ignored;
    // The engine can't be asked for what stands after the text in a form, which is a
    // list: it goes up and down only. Where the text is typed in place, the arrow
    // walks that first.
    if (_afterText case final after?
        when _pointsOn(event) &&
            (_tvReadOnly ||
                !deferToSoftKeyboard(_node) &&
                    leavesTextAt(_node, event, _end))) {
      after.requestFocus();
      return KeyEventResult.handled;
    }
    if (!_tvReadOnly) return remoteTextFieldKeys(_node, event);
    // OK acts as it goes down, once: a repeat does nothing (1D Ruling 13), and
    // with Ctrl, Alt or Meta held the key is a shortcut. The arrows go on to
    // the shortcuts around the field.
    if (event is! KeyDownEvent ||
        !isActivationKey(event.logicalKey) ||
        shortcutModifierHeld()) {
      return KeyEventResult.ignored;
    }
    unawaited(_edit());
    return KeyEventResult.handled;
  }

  /// Asks the TV's entry for the text: the field's own, else the scope's, else
  /// the system keyboard's. The entry is told the kind of text the field holds:
  /// hidden or not, its keyboard and its action (1D Rulings 60 and 61). A
  /// confirmed text is then acted on as Flutter acts on it in place ([_act]).
  ///
  /// An entry that is already open answers first: an entry opens over the
  /// field, but the frame it opens in can still bring the field a second OK.
  Future<void> _edit() async {
    if (_asking) return;
    final entry = widget.tvTextEntry ?? TvTextEntry.of(context);
    _asking = true;
    final String? text;
    try {
      text = await entry.edit(
        context,
        initial: widget.controller.text,
        hint: widget.hint,
        title: widget.label,
        obscure: _hidden,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
      );
    } finally {
      _asking = false;
    }
    if (!mounted || text == null) return;
    final controller = widget.controller;
    if (text != controller.text) {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      widget.onChanged?.call(text);
    }
    _act(text);
  }

  /// Ends typing in a field whose action is done, when the text was entered in
  /// it: see [NfTextField.textInputAction].
  void _done() {
    widget.controller.clearComposing();
    if (View.of(context).viewInsets.bottom > 0) _node.unfocus();
  }

  /// Does what Flutter does for a field typed in place when its keyboard's
  /// action comes, now that an entry has confirmed [text] (1D Rulings 61 and
  /// 63): next and previous move focus on, and then every action, none included,
  /// calls [onSubmitted] with the text. A field with no action has done. The same
  /// text confirmed again is submitted again.
  ///
  /// It waits for the frame the entry closed in. An overlay gives focus back to
  /// the control that opened it once that frame is done, and focus moves on from
  /// the field only if it has focus again by then. [onSubmitted] follows the
  /// move, and the hand-back with it, as in place it follows the focus change of
  /// its action: a handler that puts focus elsewhere has the last word, and is
  /// not overruled by the hand-back. It is called whether or not focus came
  /// back, because the person confirmed the text. An entry that is no overlay
  /// may close in no frame at all, so one is asked for.
  void _act(String text) {
    final action = widget.textInputAction ?? TextInputAction.done;
    afterFrameFocus(() {
      if (!mounted) return;
      if (_node.hasPrimaryFocus) {
        if (action == TextInputAction.next) {
          _node.nextFocus();
        } else if (action == TextInputAction.previous) {
          _node.previousFocus();
        }
      }
      widget.onSubmitted?.call(text);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// A tap on a TV's read-only field, from an air mouse or a screen reader:
  /// the field takes focus and asks its entry, as OK does.
  ///
  /// Flutter applies a request for focus in a microtask, and the entry opens at
  /// once. An overlay records the node that has focus as it opens and gives
  /// focus back to that node, so the request is applied first: otherwise the
  /// control that had focus before the tap would get it back, and not the field
  /// (1D Ruling 62).
  void _tapReadOnly() {
    _node.requestFocus();
    FocusManager.instance.applyFocusChangesIfNeeded();
    unawaited(_edit());
  }

  /// A tap on the box beside the text: it does what a tap on the text does.
  void _tapBox() {
    if (_tvReadOnly) return _tapReadOnly();
    _typeHere();
  }

  /// Puts the person into a field that is typed in in place: focus, and a
  /// touch's keyboard, also where the field has focus and the keyboard was put
  /// away.
  void _typeHere() => _node.context
      ?.findAncestorStateOfType<EditableTextState>()
      ?.requestKeyboard();

  void _clearText() {
    final hadFocus = _clear.hasFocus;
    widget.controller.clear();
    widget.onChanged?.call('');
    if (!_tvReadOnly) {
      _typeHere();
    } else if (hadFocus) {
      // The disc goes with the text, so its focus goes to the field.
      _node.requestFocus();
    }
  }

  /// The box's fill and outline, and the colours of its text and caret, its
  /// hint, its glyphs and its alert glyph, in [state].
  ({
    Color fill,
    BoxBorder? border,
    Color text,
    Color hint,
    Color glyph,
    Color alert,
  })
  _look(NfColors c, NfStates s, double hairline, NfInteractionState state) {
    final error = widget.error != null;
    Border outline(Color color, double width) =>
        Border.all(color: color, width: width);
    final fill = !widget.filled
        ? c.surface2
        : state.television
        ? c.surface3
        : c.surface4;
    if (state.disabled) {
      // The fill stays; only the outline and the content dim (1C Ruling 70).
      final content = c.text1.withValues(alpha: s.disabledContent);
      return (
        fill: fill,
        border: widget.filled
            ? null
            : outline(c.text1.withValues(alpha: s.disabledContainer), hairline),
        text: content,
        hint: content,
        glyph: content,
        alert: content,
      );
    }
    if (state.tvFocus) {
      // In the white box an error takes the danger colour made for white (1C
      // Ruling 69).
      return (
        fill: state.tvFill(c),
        border: error ? outline(c.dangerOnWhite, _strongOutline) : null,
        text: state.tvContent(c),
        hint: c.onWhite3,
        glyph: c.onWhite2,
        alert: c.dangerOnWhite,
      );
    }
    final BoxBorder? border;
    if (error) {
      border = outline(c.dangerText, _strongOutline);
    } else if (widget.pillHeight != null) {
      border = outline(c.hairline, hairline);
    } else if (state.focused) {
      border = outline(c.text1, _strongOutline);
    } else if (widget.filled) {
      border = null;
    } else if (state.hovered) {
      border = outline(c.text1, 1);
    } else {
      border = outline(c.fieldOutline, hairline);
    }
    return (
      fill: fill,
      border: border,
      text: c.text1,
      hint: widget.filled ? c.text2 : c.text3,
      glyph: widget.filled ? c.text2 : c.text3,
      alert: c.dangerText,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final c = tokens.colors, sizes = tokens.sizes, type = tokens.typography;
    final modality = InputModality.of(context);
    _television = modality.television;
    final enabled = widget.enabled;
    final state = NfInteractionState(
      hovered: enabled && _hovered,
      focused: enabled && _focused,
      focusVisible: modality.focusVisible,
      disabled: !enabled,
      television: _television,
    );
    final look = _look(c, tokens.states, sizes.hairline, state);
    final readOnly = _tvReadOnly;
    final error = widget.error;
    final hasError = error != null;
    final body = type.body;
    // The text's line is centred in the box: the box is the field's height
    // at the system's text size, and grows with the line beyond it.
    final line = body.fontSize! * body.height!;
    final search = widget.search;
    final atLeast = _heightIn(sizes);
    final inset = math.max(0.0, (atLeast - line) / 2);
    final height =
        2 * inset + scaledLineHeight(MediaQuery.textScalerOf(context), body);
    final literal = widget.obscure || _literalKeyboard(widget.keyboardType);
    final message = error ?? widget.helper;
    final messageStyle = type.label;
    // Kept in sight with what is typed: the first line under the box, which
    // says what is wrong with it.
    final under = message == null
        ? 0.0
        : inset +
              _textGap +
              scaledLineHeight(MediaQuery.textScalerOf(context), messageStyle);
    final turned =
        _literalKeyboard(widget.keyboardType) &&
        Directionality.of(context) == TextDirection.rtl;
    // Where the page's text begins, which is the end of what is written from
    // left to right.
    final textAlign = turned ? TextAlign.end : TextAlign.start;
    final textDirection = turned ? TextDirection.ltr : null;
    final hintStyle = body.copyWith(color: look.hint);
    final isNamed = widget.label != null;
    final hint = widget.hint;
    final prompt =
        readOnly && state.focused && !_hasText && (!search || hint == null)
        ? TvFieldPrompt.maybeOf(context)
        : null;

    Widget field = TextField(
      controller: widget.controller,
      scrollController: _scroll,
      focusNode: _node,
      autofocus: widget.autofocus,
      enabled: enabled,
      readOnly: readOnly,
      obscureText: _hidden,
      autocorrect: !literal,
      enableSuggestions: !literal,
      enableIMEPersonalizedLearning: !literal,
      // While its eye shows it too: with a curly quote or a long dash it is another
      // password. The Mac's window knows by it which field can hide its text
      // (`SpokenFields` in macos/Runner/MainFlutterWindow.swift).
      smartQuotesType: widget.obscure ? SmartQuotesType.disabled : null,
      smartDashesType: widget.obscure ? SmartDashesType.disabled : null,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      onEditingComplete: switch (widget.textInputAction) {
        null || TextInputAction.done => _done,
        _ => null,
      },
      textDirection: textDirection,
      textAlign: textAlign,
      maxLines: 1,
      style: body.copyWith(color: look.text),
      cursorColor: look.text,
      textAlignVertical: TextAlignVertical.center,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      onTap: readOnly ? _tapReadOnly : null,
      scrollPadding: const EdgeInsets.all(_clearOf)
          .copyWith(bottom: math.max(_clearOf, under)),
      // The theme's input defaults reach every TextField, and the decorator
      // picks a state border before `border`: each is set here, or the field
      // would draw a second outline, a fill and an 8 % hover tint inside its
      // own box.
      decoration: InputDecoration(
        isCollapsed: true,
        contentPadding: EdgeInsetsDirectional.symmetric(vertical: inset),
        // A hint that is the field's name is said by the node below, for as long
        // as the field is there. Flutter's own goes with the first letter.
        hintText: isNamed && prompt == null ? hint : null,
        hint: switch ((prompt, hint)) {
          // A sentence of the page's, whatever is typed here. A reader hears the
          // example that it stands in for.
          (final prompt?, _) => Semantics(
            label: isNamed ? hint : null,
            child: ExcludeSemantics(
              child: Text(
                prompt,
                style: hintStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          (null, final hint?) when !isNamed => ExcludeSemantics(
            child: Text(
              hint,
              style: hintStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              textDirection: textDirection,
            ),
          ),
          _ => null,
        },
        hintStyle: hintStyle,
        hintMaxLines: 1,
        hintTextDirection: textDirection,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        filled: false,
        hoverColor: Colors.transparent,
      ),
    );
    // Just above the field's own node: its keys, and on a TV the arrows.
    field = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _handleKey,
      child: field,
    );
    field = Shortcuts(
      shortcuts: readOnly ? _tvArrows : const <ShortcutActivator, Intent>{},
      child: field,
    );
    // The field's node: named by the label or the hint, carrying the error, and
    // on a TV read-only field tapped by a screen reader as OK presses it. Always
    // there, so a label that comes or goes keeps the field's state (1C Ruling
    // 72).
    field = Semantics(
      label: widget.label ?? widget.hint,
      hint: error,
      validationResult: hasError
          ? SemanticsValidationResult.invalid
          : SemanticsValidationResult.none,
      onTap: readOnly && enabled ? _tapReadOnly : null,
      // Not where focus opens the keyboard: it would cover what the reader
      // came to hear.
      onDidGainAccessibilityFocus: enabled && !widget.tvDirectEdit
          ? readerFocusOf(context, _node)
          : null,
      child: field,
    );

    final glyph = sizes.fieldIcon;
    final clearLabel = widget.clearLabel;
    final showDisc =
        clearLabel != null && _hasText && enabled && !widget.validating;
    final revealLabel = widget.obscure ? widget.revealLabel : null;
    // Each part brings the gap before it, so a hidden one leaves none.
    Widget gapped(Widget part) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: _gap),
        part,
      ],
    );
    final trailing = <Widget>[
      if (hasError) gapped(Icon(NfIcons.alert, size: glyph, color: look.alert)),
      if (widget.validating)
        gapped(NfSpinner(size: NfSpinnerSize.xs, onWhite: state.tvFocus)),
      // There from the start, hidden and unable to take focus while there is
      // nothing to clear, so its stop never moves among ordered stops (1C
      // Ruling 68).
      if (clearLabel != null)
        Visibility(
          visible: showDisc,
          maintainState: true,
          child: gapped(
            _veilSlot(
              sizes,
              icon: NfIcons.close,
              label: clearLabel,
              onPressed: _clearText,
              node: _clear,
              before: _node,
              id: 'clear',
              onWhite: state.tvFocus,
            ),
          ),
        ),
      if (revealLabel != null)
        gapped(
          _veilSlot(
            sizes,
            icon: NfIcons.eye,
            selectedIcon: NfIcons.eyeOff,
            selected: _revealed,
            label: revealLabel,
            onPressed: enabled ? _reveal : null,
            node: _eye,
            before: showDisc ? _clear : _node,
            id: 'reveal',
            onWhite: state.tvFocus,
          ),
        ),
      if (widget.trailing case final Widget own) gapped(own),
    ];
    final padding = search ? _pillPadding : _padding;
    // The touch target of a veil is wider than its disc: the box's end comes in
    // by the difference, so the disc keeps the board's 14 dp, and in a pill the
    // room it has above and below.
    final discInset = search ? (height - sizes.clearDisc) / 2 : _padding;
    final end = (showDisc || revealLabel != null) && widget.trailing == null
        ? math.max(0.0, discInset - (_veilBox(sizes) - sizes.clearDisc) / 2)
        : padding;

    Widget box = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        border: look.border,
        borderRadius: BorderRadius.circular(
          search ? height / 2 : tokens.radii.card,
        ),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: padding, end: end),
        child: Row(
          children: [
            if (widget.leading case final IconData leading) ...[
              Icon(leading, size: glyph, color: look.glyph),
              const SizedBox(width: _gap),
            ],
            Expanded(child: field),
            ...trailing,
          ],
        ),
      ),
    );
    box = MouseRegion(
      onEnter: _handleEnter,
      onExit: _handleExit,
      // A tap anywhere in the box is a tap in the field, which keeps the
      // field's focus on a desktop. A screen reader taps the field itself.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: enabled ? _tapBox : null,
        child: TextFieldTapRegion(child: box),
      ),
    );

    Widget result = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.label case final String label) ...[
          // The field's own node carries the label, so it is said once.
          ExcludeSemantics(
            child: Text(
              label,
              style: messageStyle.copyWith(
                color: enabled ? c.text2 : look.text,
              ),
            ),
          ),
          const SizedBox(height: _textGap),
        ],
        box,
        if (message != null) ...[
          const SizedBox(height: _textGap),
          // An error is said as it comes, and the field says it as its hint: a
          // screen reader's focus does not stop on it, so a swipe hears it once.
          Semantics(
            liveRegion: hasError,
            accessibilityFocusBlockType: hasError
                ? AccessibilityFocusBlockType.blockSubtree
                : AccessibilityFocusBlockType.none,
            child: Text(
              message,
              maxLines: _messageLines,
              overflow: TextOverflow.ellipsis,
              // On the page, never in the box: an error stays danger text
              // whatever the box shows (1C Ruling 69).
              style: messageStyle.copyWith(
                fontWeight: FontWeight.w400,
                color: !enabled
                    ? look.text
                    : hasError
                    ? c.dangerText
                    : c.text2,
              ),
            ),
          ),
        ],
      ],
    );
    result = Material(type: MaterialType.transparency, child: result);
    final stopId = widget.stopId;
    if (stopId != null) {
      result = FocusStop(
        id: stopId,
        focusNode: _node,
        order: widget.order,
        child: result,
      );
    }
    return result;
  }

  /// The clear disc, or the eye, in a slot no taller than the field: its touch
  /// target, when taller than a desktop's 44 dp box, overflows the box rather
  /// than grow it.
  Widget _veilSlot(
    NfSizes sizes, {
    required IconData icon,
    IconData? selectedIcon,
    bool selected = false,
    required String label,
    required VoidCallback? onPressed,
    required FocusNode node,
    required FocusNode before,
    required String id,
    required bool onWhite,
  }) {
    final box = _veilBox(sizes);
    final stopId = widget.stopId;
    return SizedBox(
      width: box,
      height: math.min(box, _heightIn(sizes)),
      child: OverflowBox(
        minWidth: 0,
        maxWidth: box,
        minHeight: 0,
        maxHeight: box,
        // The icon button's veil (1C-11 review): named by [label], its
        // tooltip off a TV, and on a TV a control that turns white and grows
        // as it takes focus.
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: (_, event) => _leaveVeil(event, before),
          child: NfIconButton(
            icon: icon,
            selectedIcon: selectedIcon,
            selected: selected,
            tooltip: label,
            onPressed: onPressed,
            style: NfIconButtonStyle.veil,
            onWhite: onWhite,
            focusNode: node,
            stopId: stopId == null ? null : '$stopId.$id',
            // The field's place: a tie, which the button loses, since it
            // registers after the field.
            order: widget.order,
          ),
        ),
      ),
    );
  }

  /// The arrow back from a disc goes to what stands before it in the field, [before].
  /// The field is all round the disc, so by their places it lies on no side of it.
  KeyEventResult _leaveVeil(KeyEvent event, FocusNode before) {
    if (!_pointsOn(event, back: true)) return KeyEventResult.ignored;
    before.requestFocus();
    return KeyEventResult.handled;
  }

  /// The box a veil takes: its touch target off a TV, and the disc itself on a
  /// TV.
  static double _veilBox(NfSizes sizes) =>
      math.max(sizes.clearDisc, sizes.touchTarget);
}
