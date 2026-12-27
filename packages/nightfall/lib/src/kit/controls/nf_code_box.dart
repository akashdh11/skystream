import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        BoxFit,
        EdgeInsets,
        FontFeature,
        FontWeight,
        Radius,
        RoundedRectangleBorder,
        TextDirection,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        BoxConstraints,
        BuildContext,
        ConstrainedBox,
        DecoratedBox,
        ExcludeSemantics,
        FittedBox,
        Flexible,
        FocusNode,
        Icon,
        ListenableBuilder,
        MainAxisAlignment,
        MainAxisSize,
        Padding,
        Row,
        Semantics,
        SizedBox,
        State,
        StatefulWidget,
        Text,
        ValueKey,
        Widget;

import '../../theme/nf_fonts.dart' show NfFonts;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../feedback/nf_spinner.dart' show NfSpinner;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;

/// The code that a person types on another device to sign in here (plan 6E §5):
/// large, in letters that are all as wide, exactly as the service sent it.
///
/// The letters go from left to right in every language, and stay on one line: a
/// code that is wider than the box, at a large text size, is drawn smaller, and
/// never cut or wrapped.
///
/// - **With [onCopy]** the whole box is a button that copies, with a glyph that
///   says so. It is the owner's to put the code on the clipboard and to say that
///   it is there.
/// - **Without it**, as on a TV, which has no use for a clipboard, it does
///   nothing. With a [stopId] it still takes the focus, so that a remote gets to
///   it and a screen reader reads it, and OK there can't close the dialog that a
///   phone is just approving.
/// - **[NfCodeBox.waiting]** is the box before the code is there, as large, with
///   a spinner in it. It has the focus already then and keeps it as the code
///   comes, so that an OK meant for what opened the dialog finds nothing to do.
///
/// ## A screen reader
///
/// It reads the code letter by letter, after [copyLabel] where it is a button.
/// Where it isn't, it is no button either.
class NfCodeBox extends StatefulWidget {
  /// A box with [code] in it.
  const NfCodeBox({
    super.key,
    required String this.code,
    this.onCopy,
    this.copyLabel,
    this.focusNode,
    this.autofocus = false,
    this.stopId,
    this.order,
  }) : assert(
         onCopy == null || copyLabel != null,
         'a button says what it does',
       ),
       waitingLabel = null;

  /// A box whose code is still to come, which a screen reader hears as
  /// [waitingLabel] ("Asking for a code…").
  const NfCodeBox.waiting({
    super.key,
    required String this.waitingLabel,
    this.focusNode,
    this.autofocus = false,
    this.stopId,
    this.order,
  }) : code = null,
       onCopy = null,
       copyLabel = null;

  /// The code, as the service sent it, or null while it is waited for.
  final String? code;

  /// What a screen reader hears while there is no code, or null with one.
  final String? waitingLabel;

  /// Copies the code. Null, on a TV, makes the box no button.
  final VoidCallback? onCopy;

  /// What a press does, for a screen reader ("Copy code"). It is a parameter
  /// because the kit holds no strings.
  final String? copyLabel;

  /// The focus node of the box. Null gives it one of its own.
  final FocusNode? focusNode;

  /// Whether the box takes focus when it first builds.
  final bool autofocus;

  /// The id of the box's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its rows lazily.
  final int? order;

  @override
  State<NfCodeBox> createState() => _NfCodeBoxState();
}

class _NfCodeBoxState extends State<NfCodeBox> {
  FocusNode? _own;

  FocusNode get _node =>
      widget.focusNode ?? (_own ??= FocusNode(debugLabel: 'NfCodeBox'));

  /// The code letter by letter: with a space between them every screen reader
  /// spells it. While there is none, what it waits for.
  String get _spelled =>
      widget.code?.split('').join(' ') ?? widget.waitingLabel!;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onCopy = widget.onCopy;
    if (onCopy == null && widget.stopId == null) {
      return Semantics(
        container: true,
        label: _spelled,
        child: ExcludeSemantics(
          child: _box(context, const NfInteractionState()),
        ),
      );
    }
    final box = NfInteractive(
      kind: NfInteractionKind.control,
      onTap: onCopy,
      semanticLabel: '${widget.copyLabel}: $_spelled',
      focusNode: _node,
      autofocus: widget.autofocus,
      stopId: widget.stopId,
      order: widget.order,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(context.nf.radii.card)),
      ),
      builder: (context, state) =>
          ExcludeSemantics(child: _box(context, state)),
    );
    // To a screen reader an NfInteractive is a button. Without [onCopy] this is
    // a text that has the focus. The same widgets stand round both, so that a
    // box whose code comes, and can be copied then, keeps the focus.
    final isText = onCopy == null;
    return ListenableBuilder(
      listenable: _node,
      builder: (context, box) => Semantics(
        container: isText,
        label: isText ? _spelled : null,
        focusable: isText ? true : null,
        focused: isText ? _node.hasPrimaryFocus : null,
        onFocus: isText ? _node.requestFocus : null,
        child: box,
      ),
      child: ExcludeSemantics(excluding: isText, child: box),
    );
  }

  Widget _box(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final sizes = tokens.sizes;
    final onWhite = state.tvFocus;
    final color = onWhite ? state.tvContent(colors) : colors.text1;
    final code = widget.code;
    return DecoratedBox(
      key: const ValueKey<String>('nf.surface'),
      decoration: BoxDecoration(
        color: onWhite ? state.tvFill(colors) : colors.surface4,
        borderRadius: BorderRadius.all(Radius.circular(tokens.radii.card)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sizes.codeBox),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: sizes.codePadding),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (code == null)
                NfSpinner(onWhite: onWhite)
              else
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      code,
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: NfFonts.monospace.first,
                        fontFamilyFallback: NfFonts.monospace.sublist(1),
                        fontSize: sizes.codeText,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        // A zero that isn't the letter O, where the face has one.
                        fontFeatures: const [FontFeature.slashedZero()],
                        color: color,
                      ),
                    ),
                  ),
                ),
              if (widget.onCopy != null) ...[
                SizedBox(width: sizes.codeGap),
                Icon(NfIcons.copy, size: sizes.codeIcon, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
