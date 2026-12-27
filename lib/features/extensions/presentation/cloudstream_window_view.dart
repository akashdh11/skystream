import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIconButton,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfMenuAction,
        NfSpinner,
        NfSpinnerSize,
        NfTextField,
        NfTokens,
        showNfMenu;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamUiKind,
        CloudStreamUiNode,
        CloudStreamUiSession,
        CloudStreamUiWindow;
import 'package:skystream/common/l10n/own_direction.dart'
    show linesInOwnDirection;
import 'package:skystream/features/extensions/presentation/cloudstream_page_view.dart';
import 'package:skystream/features/extensions/presentation/focus_in_sight.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// One window of a CloudStream plugin's screen, drawn with the kit (plan
/// 2F-10, D7; Ruling 2F-12): what each view means, never the plugin's own
/// look, with what the person does sent to the plugin through [session]. v2's
/// `UiNodeView` is the behaviour it keeps; the kit's parts are Ruling 2F-12's.
///
/// ## Each kind
///
/// - **Text** reads plain, or as a heading for a screen reader. Text that taps
///   is a row that sends `click`. A plain text just before a field, in a
///   column, is that field's label.
/// - **A checkbox, a switch or a radio** is an [NfInteractive] row: its words,
///   and its state at its end, On or Off (`on`, `off`), or a check for a radio
///   that is selected. A tap sends `check` with the state asked for: the other
///   one, or on for a radio, which only a tap on another unchecks. A row of
///   the plugin's words beside one toggle is one such row (NetNarva's).
/// - **A button** is an [NfButton]; a row of buttons alone sits at its end
///   edge, wrapping. **An icon button**, and a picture that taps, is an
///   [NfIconButton] named by its words, with the glyph they name; words that
///   name no glyph of the kit's are an [NfButton] that says them, as v2 did
///   (a TV shows no tooltip, so a glyph that means nothing would hide what it
///   does), and a nameless one is a "…" button. **Any that is one sign alone**
///   ("✕"), a text that taps too, is the kit's icon for it, named by the app.
/// - **A field** is an [NfTextField], single line even for `multiline` until
///   Phase 6. What the person types reaches the plugin once they pause
///   (`CloudStreamUiSession.type`), and the keyboard's action sends `submit`.
///   The plugin's echo of earlier typing never replaces what was typed since;
///   its own change (a Reset) does. A field keeps its state, and the focus,
///   when the plugin moves it in its window.
/// - **A dropdown** is a row that says what is chosen and opens the kit's
///   menu (`showNfMenu`); another option sends `select` with its index. The
///   menu goes with the dropdown.
/// - **A slider** is − and + [NfIconButton]s around its value, which move it
///   by Android's own step for a key, a twentieth of its range and at least 1
///   (`AbsSeekBar.setMax`), sending `slide`, and stop at nought and at its
///   max.
/// - **Progress** is an [NfSpinner] with its percentage, or the spinner alone,
///   which says it is loading, when it has no end in sight.
/// - **Lists, columns and rows** sit in focus groups, in the scroll view the
///   screen gives them; a row's weighted children share its width by weight.
/// - **A page** is the page its plugin shows there, a [CloudStreamPageView]
///   (plan 2F-11): it keeps its state, and on Android its lent WebView, as
///   the plugin moves it in its window. A window that asks for the whole
///   screen gives its pages its plugin's toasts; [fill] lays out a window
///   whose lone page fills it ([fills]).
/// - **Anything else** says `extensionSheetCantShow`, once in its window,
///   when it has words or taps, and a bare one draws nothing (Ruling 2F-70).
///
/// ## Focus
///
/// The window is a focus group, `cs.window.<id>`, entered where the focus left
/// it, so a window that a window on top hid gets the focus back where it was.
/// It is the first of the groups beside it (`order: 0`): the frame's button
/// comes after. Each control is the stop `cs.node.<node>`, and a slider's are
/// `cs.node.<node>.less` and `cs.node.<node>.more`. It keeps the focus while the
/// plugin puts others beside it or takes them away, and on a TV it stays in sight
/// ([FocusInSight]).
///
/// Every control has a name for a screen reader: its words, its state, or the
/// app's word for it. Nothing here logs: the windows' texts and what the
/// person types are theirs.
class CloudStreamWindowView extends StatelessWidget {
  /// Draws [window] of [session]'s screen.
  const CloudStreamWindowView({
    super.key,
    required this.window,
    required this.session,
    this.fill = false,
  });

  /// The window to draw.
  final CloudStreamUiWindow window;

  /// The screen it belongs to, which takes the person's actions.
  final CloudStreamUiSession session;

  /// Whether it fills the room it is given, which bounds it: the way down to
  /// its lone page takes all the room, everything else its own size, and the
  /// page takes the keyboard and the D-pad as it shows (v2's full-screen
  /// `_Fill`). For a window that [fills].
  final bool fill;

  /// Whether [window] holds a page alone, which fills it in the full screen
  /// (v2's rule): exactly one page.
  static bool fills(CloudStreamUiWindow window) => _pagesIn(window.root) == 1;

  static int _pagesIn(CloudStreamUiNode n) =>
      (n.kind == CloudStreamUiKind.page ? 1 : 0) +
      n.children.fold(0, (count, child) => count + _pagesIn(child));

  @override
  Widget build(BuildContext context) => _Window(
    cantShow: _firstCantShow(window.root),
    fullScreen: window.fullScreen,
    child: FocusGroup(
      id: 'cs.window.${window.id}',
      kind: FocusGroupKind.list,
      entry: FocusEntry.remembered,
      order: 0,
      child: fill
          ? _Fill(node: window.root, session: session)
          : FocusInSight(
              child: _Node(node: window.root, session: session),
            ),
    ),
  );
}

/// What the nodes of one window share: the one `other` that says the host
/// cannot draw it, [cantShow], the first that has words or taps (Ruling
/// 2F-70), and whether the window asks for the whole screen, [fullScreen].
class _Window extends InheritedWidget {
  const _Window({
    required this.cantShow,
    required this.fullScreen,
    required super.child,
  });

  final int? cantShow;
  final bool fullScreen;

  static int? cantShowOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Window>()?.cantShow;

  static bool fullScreenOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Window>()?.fullScreen ??
      false;

  @override
  bool updateShouldNotify(_Window old) =>
      old.cantShow != cantShow || old.fullScreen != fullScreen;
}

/// A window whose lone page fills it (v2's `_Fill`): the way down to the page
/// takes all the room, in columns and rows stretched across it, and every
/// other node its own size.
class _Fill extends StatelessWidget {
  const _Fill({required this.node, required this.session});

  final CloudStreamUiNode node;
  final CloudStreamUiSession session;

  @override
  Widget build(BuildContext context) {
    final n = node;
    if (n.kind == CloudStreamUiKind.page) {
      return CloudStreamPageView(
        key: _pageKey(session, n.id),
        session: session,
        node: n,
        fill: true,
        autofocus: true,
        fullScreen: _Window.fullScreenOf(context),
      );
    }
    if (CloudStreamWindowView._pagesIn(n) == 0) {
      return _Node(node: n, session: session);
    }
    final children = [
      for (final child in n.children)
        if (CloudStreamWindowView._pagesIn(child) > 0)
          Expanded(
            key: _placeOf(child),
            child: _Fill(node: child, session: session),
          )
        else
          _Node(key: _placeOf(child), node: child, session: session),
    ];
    return n.kind == CloudStreamUiKind.row
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
  }
}

/// The first `other` under [n], in reading order, that has words or taps,
/// among the nodes the window draws one by one: a toggle row, a tile and a
/// group of pictures are drawn whole, and nothing under them is. Null when
/// there is none.
int? _firstCantShow(CloudStreamUiNode n) {
  if (n.isContainer) {
    if (_toggleRow(n) != null || _tappableTile(n) != null || _onlyPictures(n)) {
      return null;
    }
    for (final child in n.children) {
      final id = _firstCantShow(child);
      if (id != null) return id;
    }
    return null;
  }
  final shows =
      n.kind == CloudStreamUiKind.other && (n.words != null || n.tappable);
  return shows ? n.id : null;
}

/// [nodes], the children of one container, each with its place in the focus
/// group round them: how many controls come before it, so that words that come
/// or go move none of them. Null for what holds no control.
List<(CloudStreamUiNode, int?)> _placed(List<CloudStreamUiNode> nodes) {
  var controls = 0;
  return [for (final n in nodes) (n, _hasControl(n) ? controls++ : null)];
}

/// Whether [n] is a control, or holds one.
bool _hasControl(CloudStreamUiNode n) =>
    n.tappable ||
    n.children.any(_hasControl) ||
    switch (n.kind) {
      CloudStreamUiKind.button ||
      CloudStreamUiKind.iconButton ||
      CloudStreamUiKind.checkbox ||
      CloudStreamUiKind.switchToggle ||
      CloudStreamUiKind.radio ||
      CloudStreamUiKind.field ||
      CloudStreamUiKind.dropdown ||
      CloudStreamUiKind.slider ||
      CloudStreamUiKind.page => true,
      CloudStreamUiKind.text ||
      CloudStreamUiKind.progress ||
      CloudStreamUiKind.image ||
      CloudStreamUiKind.other ||
      CloudStreamUiKind.column ||
      CloudStreamUiKind.row ||
      CloudStreamUiKind.list => false,
    };

/// The id of the focus stop of the control drawn for [node].
String _stopOf(int node) => 'cs.node.$node';

/// The key of [node] beside the others of its group: a control that comes in
/// ahead of it, or goes, leaves it its focus and what it holds.
Key _placeOf(CloudStreamUiNode node) => ValueKey('cs.place.${node.id}');

/// One node of a window, and what is under it.
class _Node extends StatelessWidget {
  const _Node({
    super.key,
    required this.node,
    required this.session,
    this.order,
    this.turnsPages = false,
  });

  final CloudStreamUiNode node;
  final CloudStreamUiSession session;

  /// Whether the row it stands in turns pages (see [_turnsPages]).
  final bool turnsPages;

  /// Its place in its container's focus group (see [_placed]): a control that
  /// comes in later takes its place for the arrows too, not the last. Null
  /// where no focus group is its container's.
  final int? order;

  @override
  Widget build(BuildContext context) {
    final n = node;
    if (_signOf(n, turnsPages: turnsPages) case final sign?) {
      return _icon(context, n, icon: sign, name: _nameOf(context, n, sign));
    }
    if (n.isContainer) return _container(context, n);
    return switch (n.kind) {
      CloudStreamUiKind.text => _text(context, n),
      CloudStreamUiKind.button => _button(
        context,
        n,
        words: n.words ?? _nameless,
      ),
      CloudStreamUiKind.iconButton => _iconButton(context, n),
      CloudStreamUiKind.checkbox ||
      CloudStreamUiKind.switchToggle ||
      CloudStreamUiKind.radio => _ToggleRow(
        toggle: n,
        title: n.words,
        session: session,
        order: order,
      ),
      CloudStreamUiKind.field => _Field(
        key: _fieldKey(session, n.id),
        node: n,
        session: session,
        order: order,
      ),
      CloudStreamUiKind.dropdown => _Dropdown(
        key: ValueKey('cs.dropdown.${n.id}'),
        node: n,
        session: session,
        order: order,
      ),
      CloudStreamUiKind.slider => _Slider(
        key: ValueKey('cs.slider.${n.id}'),
        node: n,
        session: session,
        order: order,
      ),
      CloudStreamUiKind.progress => _Progress(node: n),
      CloudStreamUiKind.image =>
        n.tappable ? _iconButton(context, n) : const SizedBox.shrink(),
      // A bare view draws nothing, as v2; one with words or a tap says the
      // host cannot draw it, once in its window (Ruling 2F-70).
      CloudStreamUiKind.other =>
        n.id == _Window.cantShowOf(context)
            ? const _CantShow()
            : const SizedBox.shrink(),
      CloudStreamUiKind.page => CloudStreamPageView(
        key: _pageKey(session, n.id),
        session: session,
        node: n,
        fullScreen: _Window.fullScreenOf(context),
        order: order,
      ),
      CloudStreamUiKind.column ||
      CloudStreamUiKind.row ||
      CloudStreamUiKind.list => const _CantShow(),
    };
  }

  /// What a button with no words says: an ellipsis, as v2's did.
  static const _nameless = '…';

  void _click(CloudStreamUiNode n) => unawaited(session.act(n.id, 'click'));

  Widget _container(BuildContext context, CloudStreamUiNode n) {
    if (_toggleRow(n) case final row?) {
      return _ToggleRow(
        toggle: row.toggle,
        title: row.title,
        subtitle: row.subtitle,
        session: session,
        order: order,
      );
    }
    if (_tappableTile(n) case final tile?) {
      return _Row(
        stopId: _stopOf(n.id),
        order: order,
        title: tile.title,
        subtitle: tile.subtitle,
        enabled: n.enabled,
        onTap: () => _click(n),
        trailing: (state, color) =>
            Icon(NfIcons.chevronForward, size: _glyph(context), color: color),
      );
    }
    if (_onlyPictures(n)) {
      return _iconButton(context, n, words: _pictureLabel(n));
    }
    if (n.kind == CloudStreamUiKind.row) return _row(context, n);
    return FocusGroup(
      id: 'cs.group.${n.id}',
      kind: FocusGroupKind.list,
      entry: FocusEntry.first,
      order: order,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _column(context, n.children),
      ),
    );
  }

  /// A row's children side by side: buttons alone wrap at the end edge, and
  /// weighted children share the width by weight.
  Widget _row(BuildContext context, CloudStreamUiNode n) {
    final spacing = context.nf.spacing;
    final turnsPages = _turnsPages(n);
    if (n.children.isNotEmpty &&
        n.children.every(
          (c) =>
              c.kind == CloudStreamUiKind.button ||
              c.kind == CloudStreamUiKind.iconButton,
        )) {
      return FocusGroup(
        id: 'cs.group.${n.id}',
        kind: FocusGroupKind.row,
        entry: FocusEntry.first,
        order: order,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Wrap(
            spacing: spacing.s8,
            runSpacing: spacing.s8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (child, place) in _placed(n.children))
                _Node(
                  key: _placeOf(child),
                  node: child,
                  session: session,
                  order: place,
                  turnsPages: turnsPages,
                ),
            ],
          ),
        ),
      );
    }
    if (n.children.every((c) => c.weight == null)) {
      return _line(
        context,
        n,
        weighted: false,
        beside: true,
        turnsPages: turnsPages,
      );
    }
    return LayoutBuilder(
      builder: (context, room) => _line(
        context,
        n,
        weighted: true,
        beside: _fitBeside(context, n, room.maxWidth, turnsPages),
        turnsPages: turnsPages,
      ),
    );
  }

  /// The children of a row, [beside] each other, or one below the other when
  /// they don't fit.
  ///
  /// As Android lays them out, near enough: beside [weighted] children, a
  /// button, an icon or a picture keeps its own size, and anything else gets a
  /// bounded share as if its weight were 1. Below them it stands at the end
  /// edge, as buttons alone do. Each keeps its place in the tree both ways, and
  /// the focus with it.
  Widget _line(
    BuildContext context,
    CloudStreamUiNode n, {
    required bool weighted,
    required bool beside,
    required bool turnsPages,
  }) => FocusGroup(
    id: 'cs.group.${n.id}',
    kind: beside ? FocusGroupKind.row : FocusGroupKind.list,
    entry: FocusEntry.first,
    order: order,
    child: Flex(
      direction: beside ? Axis.horizontal : Axis.vertical,
      mainAxisSize: beside ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: beside
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.stretch,
      spacing: beside ? 0 : context.nf.spacing.s8,
      children: [
        for (final (child, place) in _placed(n.children))
          if (weighted &&
              child.weight == null &&
              _sizesItself(child, turnsPages))
            Align(
              key: _placeOf(child),
              alignment: AlignmentDirectional.centerEnd,
              widthFactor: 1,
              heightFactor: 1,
              child: _Node(
                node: child,
                session: session,
                order: place,
                turnsPages: turnsPages,
              ),
            )
          else
            Flexible(
              key: _placeOf(child),
              flex: switch (child.weight) {
                _ when !beside => 0,
                final weight? => (weight * 100).round().clamp(1, 1000000),
                null => weighted ? 100 : 1,
              },
              fit: child.weight == null ? FlexFit.loose : FlexFit.tight,
              child: _Node(
                node: child,
                session: session,
                order: place,
                turnsPages: turnsPages,
              ),
            ),
      ],
    ),
  );

  /// Whether the children of [n], a row with weighted ones, have room beside
  /// each other in [width]: those that keep their size, and of the others the
  /// longest word they say, or half the row for one that is longer than that.
  static bool _fitBeside(
    BuildContext context,
    CloudStreamUiNode n,
    double width,
    bool turnsPages,
  ) {
    bool keepsItsSize(CloudStreamUiNode child) =>
        child.weight == null && _sizesItself(child, turnsPages);
    if (!n.children.any(keepsItsSize)) return true;
    var own = 0.0, words = 0.0;
    for (final child in n.children) {
      if (keepsItsSize(child)) {
        own += _ownWidth(context, child, turnsPages);
      } else {
        words += _longestWord(context, child);
      }
    }
    return own == 0 || own + math.min(words, width / 2) <= width;
  }

  /// How wide [n] is, one that [_sizesItself].
  static double _ownWidth(
    BuildContext context,
    CloudStreamUiNode n,
    bool turnsPages,
  ) {
    // A TV has no room for a finger round the disc.
    final sizes = context.nf.sizes;
    final icon = math.max(sizes.touchTarget, sizes.buttonM);
    if (_signOf(n, turnsPages: turnsPages) != null) return icon;
    final words = n.words;
    return switch (n.kind) {
      CloudStreamUiKind.button => NfButton.widthOf(
        context,
        words ?? _nameless,
        size: _sizeIn(context),
      ),
      CloudStreamUiKind.image when !n.tappable => 0,
      _ when words != null && _iconFor(words) == null => NfButton.widthOf(
        context,
        words,
        style: NfButtonStyle.text,
        size: _sizeIn(context),
      ),
      _ => icon,
    };
  }

  /// The size of a button with the plugin's words. They are as long as it likes:
  /// in large text they have a second line, which only an L has.
  static NfButtonSize _sizeIn(BuildContext context) =>
      context.nf.typography.isLarge(MediaQuery.textScalerOf(context))
      ? NfButtonSize.l
      : NfButtonSize.m;

  /// How wide the longest word is that [n] says, itself or in what is under it:
  /// in a text or a toggle, for every other control cuts or scrolls its own.
  static double _longestWord(BuildContext context, CloudStreamUiNode n) {
    var longest = 0.0;
    if (n.words case final words?
        when n.kind == CloudStreamUiKind.text || n.isToggle) {
      final type = context.nf.typography;
      final painter = TextPainter(
        text: TextSpan(
          text: words,
          style: DefaultTextStyle.of(context).style
              .merge(n.heading ? type.titleM : type.body)
              .merge(
                MediaQuery.boldTextOf(context)
                    ? const TextStyle(fontWeight: FontWeight.bold)
                    : null,
              ),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      longest = painter.minIntrinsicWidth;
      painter.dispose();
    }
    for (final child in n.children) {
      longest = math.max(longest, _longestWord(context, child));
    }
    return longest;
  }

  /// A column's children in order; a plain text just before a field is the
  /// field's label.
  List<Widget> _column(BuildContext context, List<CloudStreamUiNode> nodes) {
    final gap = SizedBox(height: context.nf.spacing.s4);
    final out = <Widget>[];
    final placed = _placed(nodes);
    for (var i = 0; i < placed.length; i++) {
      final (n, place) = placed[i];
      final (next, nextPlace) = i + 1 < placed.length
          ? placed[i + 1]
          : (null, null);
      if (out.isNotEmpty) out.add(gap);
      if (next != null &&
          next.kind == CloudStreamUiKind.field &&
          n.kind == CloudStreamUiKind.text &&
          !n.tappable &&
          !n.heading &&
          n.words != null) {
        out.add(
          _Field(
            key: _fieldKey(session, next.id),
            node: next,
            session: session,
            order: nextPlace,
            label: n.words,
          ),
        );
        i++;
        continue;
      }
      out.add(_Node(key: _placeOf(n), node: n, session: session, order: place));
    }
    return out;
  }

  Widget _text(BuildContext context, CloudStreamUiNode n) {
    final words = n.text?.trim() ?? '';
    if (words.isEmpty) return const SizedBox.shrink();
    if (n.tappable) {
      return _Row(
        stopId: _stopOf(n.id),
        order: order,
        title: words,
        enabled: n.enabled,
        onTap: () => _click(n),
      );
    }
    final tokens = context.nf;
    final text = Text(
      linesInOwnDirection(context, words),
      style: (n.heading ? tokens.typography.titleM : tokens.typography.body)
          .copyWith(color: tokens.colors.text1),
    );
    return n.heading
        ? Semantics(container: true, header: true, headingLevel: 2, child: text)
        : text;
  }

  Widget _button(
    BuildContext context,
    CloudStreamUiNode n, {
    required String words,
    NfButtonStyle style = NfButtonStyle.tonal,
  }) {
    final size = _sizeIn(context);
    return NfButton(
      label: words,
      style: style,
      size: size,
      labelLines: size == NfButtonSize.l ? 2 : 1,
      stopId: _stopOf(n.id),
      order: order,
      onPressed: n.enabled ? () => _click(n) : null,
    );
  }

  /// An icon button for [n], named by [words], its own unless given: the
  /// glyph they name, else a button that says them.
  Widget _iconButton(
    BuildContext context,
    CloudStreamUiNode n, {
    String? words,
  }) {
    final name = words ?? n.words;
    final icon = name == null ? NfIcons.more : _iconFor(name);
    if (icon == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        child: _button(context, n, words: name!, style: NfButtonStyle.text),
      );
    }
    return _icon(context, n, icon: icon, name: name ?? _nameless);
  }

  Widget _icon(
    BuildContext context,
    CloudStreamUiNode n, {
    required IconData icon,
    required String name,
  }) => Align(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: 1,
    child: NfIconButton(
      icon: icon,
      tooltip: name,
      stopId: _stopOf(n.id),
      order: order,
      onPressed: n.enabled ? () => _click(n) : null,
    ),
  );

  /// Kinds that are as wide as their content, needing no width from a row.
  static bool _sizesItself(CloudStreamUiNode n, bool turnsPages) =>
      _signOf(n, turnsPages: turnsPages) != null ||
      n.kind == CloudStreamUiKind.button ||
      n.kind == CloudStreamUiKind.iconButton ||
      n.kind == CloudStreamUiKind.image ||
      (n.isToggle && n.words == null);

  /// The size of a row's glyph.
  static double _glyph(BuildContext context) => context.nf.sizes.menuGlyph;
}

/// A toggle with one or two texts and nothing else (a checkbox and its
/// label): one row, titled by the toggle's own words, else by the first text.
/// Null otherwise.
({CloudStreamUiNode toggle, String title, String? subtitle})? _toggleRow(
  CloudStreamUiNode n,
) {
  if (n.kind != CloudStreamUiKind.row && n.kind != CloudStreamUiKind.column) {
    return null;
  }
  // A column of words alone counts as those words: a title and a line.
  final parts = [
    for (final c in n.children)
      if (c.kind == CloudStreamUiKind.column &&
          c.children.isNotEmpty &&
          c.children.every((t) => t.kind == CloudStreamUiKind.text))
        ...c.children
      else
        c,
  ];
  final toggles = [
    for (final c in parts)
      if (c.isToggle) c,
  ];
  final texts = [
    for (final c in parts)
      if (c.kind == CloudStreamUiKind.text && c.words != null) c,
  ];
  if (toggles.length != 1 ||
      texts.isEmpty ||
      texts.length > 2 ||
      toggles.length + texts.length != parts.length) {
    return null;
  }
  final toggle = toggles.single;
  final own = toggle.words;
  return (
    toggle: toggle,
    title: own ?? texts.first.words!,
    subtitle: own != null
        ? texts.first.words
        : (texts.length > 1 ? texts[1].words : null),
  );
}

/// A tappable group of texts and pictures (a card): its first text the title
/// and its second the line. Null when it holds a control, or no text.
({String title, String? subtitle})? _tappableTile(CloudStreamUiNode n) {
  if (!n.tappable ||
      (n.kind != CloudStreamUiKind.row && n.kind != CloudStreamUiKind.column)) {
    return null;
  }
  final texts = <String>[];
  bool readable(CloudStreamUiNode c) {
    if (c.isContainer) return c.children.every(readable);
    if (c.kind == CloudStreamUiKind.text) {
      if (c.words case final words?) texts.add(words);
      return true;
    }
    return c.kind == CloudStreamUiKind.image ||
        c.kind == CloudStreamUiKind.other;
  }

  if (!n.children.every(readable) || texts.isEmpty) return null;
  return (title: texts.first, subtitle: texts.length > 1 ? texts[1] : null);
}

/// The first label of the pictures in [n], a tappable group of pictures alone
/// (one extension's "Save and Reload"), or null when none has one.
String? _pictureLabel(CloudStreamUiNode n) {
  String? label;
  void find(CloudStreamUiNode c) {
    if (c.kind == CloudStreamUiKind.image) label ??= c.words;
    c.children.forEach(find);
  }

  find(n);
  return label;
}

/// Whether [n] is a tappable container that holds pictures alone: it is drawn
/// as an icon button.
bool _onlyPictures(CloudStreamUiNode n) {
  if (!n.tappable || !n.isContainer || n.children.isEmpty) return false;
  bool pictures(CloudStreamUiNode c) => c.isContainer
      ? c.children.every(pictures)
      : c.kind == CloudStreamUiKind.image;
  return n.children.every(pictures);
}

/// The kit's glyph that [words] name, by whole words ("Feedback" is not
/// "back"), or null.
IconData? _iconFor(String words) {
  final found = {
    for (final m in RegExp('[a-z]+').allMatches(words.toLowerCase())) m[0]!,
  };
  for (final (key, icon) in _icons) {
    if (found.contains(key) || found.contains('${key}s')) return icon;
  }
  return null;
}

/// The words a glyph of the kit's stands for, as v2's were, for the ones the
/// kit has: `NfIcons` names the rest none.
const _icons = [
  ('save', NfIcons.check),
  ('done', NfIcons.check),
  ('close', NfIcons.close),
  ('dismiss', NfIcons.close),
  ('refresh', NfIcons.refresh),
  ('reload', NfIcons.refresh),
  ('delete', NfIcons.trash),
  ('remove', NfIcons.trash),
  ('add', NfIcons.add),
  ('search', NfIcons.search),
  ('setting', NfIcons.settings),
  ('info', NfIcons.info),
  ('back', NfIcons.back),
  ('paste', NfIcons.paste),
];

/// The kit's glyph for [n], a control that says one sign alone, or null. In a
/// row that [turnsPages] a "‹" is the page before, not the way back.
IconData? _signOf(CloudStreamUiNode n, {bool turnsPages = false}) {
  final icon = _signs[_loneSign(n)];
  return turnsPages && icon == NfIcons.back ? null : icon;
}

/// The sign that [n] says alone, a control or a pressed frame round one text,
/// as [_bare] has it. Null when it says more.
String? _loneSign(CloudStreamUiNode n) {
  final words = switch (n.kind) {
    CloudStreamUiKind.button || CloudStreamUiKind.iconButton => n.words,
    CloudStreamUiKind.text ||
    CloudStreamUiKind.image => n.tappable ? n.words : null,
    CloudStreamUiKind.row || CloudStreamUiKind.column => switch (_tappableTile(
      n,
    )) {
      (:final title, subtitle: null) => title,
      _ => null,
    },
    _ => null,
  };
  if (words == null || words.length > _longestSign) return null;
  return _bare(words);
}

/// [sign] without the marks that ask for it in colour or for one without.
String _bare(String sign) =>
    sign.replaceAll('\u{FE0F}', '').replaceAll('\u{FE0E}', '');

/// Whether [row] has a button that goes on, by its sign: the one that goes the
/// other way beside it turns a page as well.
bool _turnsPages(CloudStreamUiNode row) =>
    row.children.any((n) => const {'›', '→', '➡', '»'}.contains(_loneSign(n)));

/// The signs for which the app has an icon and a word. A "+" has none: beside a
/// "−" it adds nothing, it makes a number larger.
const _signs = {
  '✕': NfIcons.close,
  '✖': NfIcons.close,
  '×': NfIcons.close,
  '‹': NfIcons.back,
  '←': NfIcons.back,
  '⬅': NfIcons.back,
  '↻': NfIcons.refresh,
  '⟳': NfIcons.refresh,
  '🔄': NfIcons.refresh,
  '🗑': NfIcons.trash,
  '🔍': NfIcons.search,
  '🔎': NfIcons.search,
  '⚙': NfIcons.settings,
  '⋯': NfIcons.more,
  '⋮': NfIcons.more,
};

/// A sign outside the first plane is two units, and its mark for colour a third.
const _longestSign = 3;

/// The name of [n], a sign: the extension's own description of it, or the
/// app's word for its [icon].
String _nameOf(BuildContext context, CloudStreamUiNode n, IconData icon) {
  final described = n.label?.trim() ?? '';
  if (described.isNotEmpty && _bare(described) != _loneSign(n)) {
    return described;
  }
  final strings = AppLocalizations.of(context)!;
  return switch (icon) {
    NfIcons.close => strings.close,
    NfIcons.back => MaterialLocalizations.of(context).backButtonTooltip,
    NfIcons.refresh => strings.homeRefresh,
    NfIcons.trash => strings.delete,
    NfIcons.search => strings.search,
    NfIcons.settings => strings.settings,
    _ => strings.moreOptions,
  };
}

/// Each field's key, for each screen: a field that the plugin moves in its
/// window (an error appearing beside it) keeps its focus and what is typed.
final _fieldKeys = Expando<Map<int, GlobalKey>>('cloudstream field keys');

GlobalKey _fieldKey(CloudStreamUiSession session, int node) =>
    (_fieldKeys[session] ??= {})[node] ??= GlobalKey(
      debugLabel: 'cloudstream field $node',
    );

/// Each page's key, for each screen: a page that the plugin moves in its
/// window keeps its state, and on Android its lent WebView (v2's `_pageKey`).
final _pageKeys = Expando<Map<int, GlobalKey>>('cloudstream page keys');

GlobalKey _pageKey(CloudStreamUiSession session, int node) =>
    (_pageKeys[session] ??= {})[node] ??= GlobalKey(
      debugLabel: 'cloudstream page $node',
    );

/// The colour content takes on a row of the kit in [state]: black on a TV's
/// white focus, dimmed when disabled, else [rest].
Color _contentOf(NfTokens tokens, NfInteractionState state, Color rest) {
  final colors = tokens.colors;
  if (state.disabled) {
    return colors.text1.withValues(alpha: tokens.states.disabledContent);
  }
  return state.tvFocus ? state.tvContent(colors) : rest;
}

/// A row of the kit (an [NfInteractive] of kind row): [title], [subtitle]
/// under it when there is one, and what [trailing] draws at its end, in the
/// colour it is given. Its texts name it for a screen reader, after
/// [semanticLabel] when there is one; [semantics] adds a toggle's state.
class _Row extends StatelessWidget {
  const _Row({
    required this.stopId,
    required this.title,
    required this.enabled,
    required this.onTap,
    this.order,
    this.subtitle,
    this.trailing,
    this.semanticLabel,
    this.semantics,
  });

  final String stopId;
  final int? order;
  final String? title;
  final String? subtitle;
  final bool enabled;
  final VoidCallback? onTap;
  final Widget Function(NfInteractionState state, Color color)? trailing;
  final String? semanticLabel;
  final Widget Function(Widget face)? semantics;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final radius = tokens.device == DeviceClass.tv
        ? tokens.radii.tvRowTile
        : tokens.radii.card;
    return NfInteractive(
      kind: NfInteractionKind.row,
      stopId: stopId,
      order: order,
      enabled: enabled,
      onTap: onTap,
      semanticLabel: semanticLabel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(radius)),
      ),
      builder: (context, state) {
        final face = _face(context, state, radius);
        return semantics?.call(face) ?? face;
      },
    );
  }

  Widget _face(BuildContext context, NfInteractionState state, double radius) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final text = _contentOf(tokens, state, colors.text1);
    final line = state.tvFocus && !state.disabled
        ? colors.onWhite2
        : _contentOf(tokens, state, colors.text2);
    final title = this.title;
    final subtitle = this.subtitle;
    final trailing = this.trailing;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: state.tvFocus ? state.tvFill(colors) : null,
        borderRadius: BorderRadius.all(Radius.circular(radius)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: subtitle == null
              ? tokens.sizes.listRow1
              : tokens.sizes.listRow2,
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.device == DeviceClass.phone
                ? spacing.s16
                : spacing.s12,
            vertical: spacing.s8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        linesInOwnDirection(context, title),
                        style: tokens.typography.body.copyWith(
                          fontWeight: tv ? FontWeight.w600 : FontWeight.w500,
                          color: text,
                        ),
                      ),
                    if (subtitle != null)
                      Text(
                        linesInOwnDirection(context, subtitle),
                        style: tokens.typography.caption.copyWith(color: line),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                SizedBox(width: spacing.s12),
                trailing(state, line),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A checkbox, a switch or a radio: a row titled [title], with [subtitle]
/// under it, that says the toggle's state at its end and sends `check`.
///
/// A screen reader hears the toggle's state from the row: a switch toggled, a
/// checkbox checked, a radio checked in its group. So the words at the end
/// are seen and not read, unless the row has no title: they are then its
/// name.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.toggle,
    required this.title,
    required this.session,
    this.order,
    this.subtitle,
  });

  final CloudStreamUiNode toggle;
  final String? title;
  final String? subtitle;
  final CloudStreamUiSession session;
  final int? order;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final checked = toggle.checked;
    final radio = toggle.kind == CloudStreamUiKind.radio;
    final named = title != null;
    return _Row(
      stopId: _stopOf(toggle.id),
      order: order,
      title: title,
      subtitle: subtitle,
      enabled: toggle.enabled,
      // A radio is checked by a tap, and unchecked only by another's.
      onTap: () =>
          unawaited(session.act(toggle.id, 'check', radio ? true : !checked)),
      trailing: (state, color) {
        final key = ValueKey('${_stopOf(toggle.id)}.state');
        if (radio) {
          if (!checked) return const SizedBox.shrink();
          final tokens = context.nf;
          return Icon(
            NfIcons.check,
            key: key,
            size: tokens.sizes.buttonIconL,
            color: state.tvFocus || state.disabled
                ? color
                : tokens.colors.accent,
          );
        }
        final words = Text(
          checked ? strings.on : strings.off,
          key: key,
          style: context.nf.typography.caption.copyWith(color: color),
        );
        return named ? ExcludeSemantics(child: words) : words;
      },
      semantics: (face) => switch (toggle.kind) {
        CloudStreamUiKind.switchToggle => Semantics(
          toggled: checked,
          child: face,
        ),
        CloudStreamUiKind.radio => Semantics(
          checked: checked,
          inMutuallyExclusiveGroup: true,
          child: face,
        ),
        _ => Semantics(checked: checked, child: face),
      },
    );
  }
}

/// A text field the plugin's field mirrors (see [CloudStreamWindowView]).
class _Field extends StatefulWidget {
  const _Field({
    super.key,
    required this.node,
    required this.session,
    this.order,
    this.label,
  });

  final CloudStreamUiNode node;
  final CloudStreamUiSession session;
  final int? order;

  /// The text before it in its column, else its own description.
  final String? label;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late final _controller = TextEditingController(text: widget.node.text ?? '');
  final _focus = FocusNode(debugLabel: 'cloudstream field');

  /// What the person typed lately: the plugin echoing one of them is not a
  /// change of its own.
  final _typed = <String>[];

  @override
  void didUpdateWidget(_Field old) {
    super.didUpdateWidget(old);
    final text = widget.node.text ?? '';
    if (text == _controller.text) return;
    final own = text != (old.node.text ?? '') && !_typed.contains(text);
    if (_focus.hasFocus && !own) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final label = widget.label ?? n.label;
    return NfTextField(
      controller: _controller,
      focusNode: _focus,
      stopId: _stopOf(n.id),
      order: widget.order,
      label: label,
      // A field the plugin names in no way still says what it is for, and a
      // screen reader hears it (the review's Minor 3).
      hint:
          n.hint ??
          (label == null
              ? AppLocalizations.of(context)!.extensionSheetFieldHint
              : null),
      enabled: n.enabled,
      obscure: n.input == 'password',
      keyboardType: switch (n.input) {
        'number' => TextInputType.number,
        'email' => TextInputType.emailAddress,
        'url' => TextInputType.url,
        _ => TextInputType.text,
      },
      onChanged: (text) {
        _typed.add(text);
        if (_typed.length > 20) _typed.removeAt(0);
        widget.session.type(n.id, text);
      },
      onSubmitted: (_) => unawaited(widget.session.act(n.id, 'submit')),
    );
  }
}

/// The route a dropdown's menu opened (the review's Minor 1): the route on top
/// of the root navigator just [after] the menu was asked for, unless that is
/// the one on top just [before] it or the dropdown's [own], which a menu that
/// opened no route would leave on top. Null then, so that a dropdown that goes
/// never removes a route but its menu's.
@visibleForTesting
Route<Object?>? cloudStreamMenuRoute({
  required Route<Object?>? before,
  required Route<Object?>? after,
  required Route<Object?>? own,
}) => after == null || identical(after, before) || identical(after, own)
    ? null
    : after;

/// A dropdown: a row that says what is chosen, and opens the kit's menu of
/// its options (see [CloudStreamWindowView]).
class _Dropdown extends StatefulWidget {
  const _Dropdown({
    super.key,
    required this.node,
    required this.session,
    this.order,
  });

  final CloudStreamUiNode node;
  final CloudStreamUiSession session;
  final int? order;

  @override
  State<_Dropdown> createState() => _DropdownState();
}

class _DropdownState extends State<_Dropdown> {
  /// The menu's route while it is open: it goes with the dropdown.
  Route<Object?>? _menu;

  @override
  void dispose() {
    final menu = _menu;
    // After the frame: the tree is being finalized now.
    if (menu != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (menu.isActive) menu.navigator?.removeRoute(menu);
      });
    }
    super.dispose();
  }

  Future<void> _open() async {
    final n = widget.node;
    final navigator = Navigator.of(context, rootNavigator: true);
    // The route on top, read without popping anything: `showNfMenu` gives no
    // route of its own.
    Route<Object?>? onTop() {
      Route<Object?>? top;
      navigator.popUntil((route) {
        top = route;
        return true;
      });
      return top;
    }

    final before = onTop();
    final picked = showNfMenu<int>(
      context,
      title: switch (n.words) {
        final words? => linesInOwnDirection(context, words),
        null => null,
      },
      actions: [
        for (final (i, option) in n.options.indexed)
          NfMenuAction(
            label: linesInOwnDirection(context, option),
            value: i,
            current: i == n.selected,
          ),
      ],
    );
    // The menu's route, kept to take it away with this: only a route the menu
    // opened (the review's Minor 1).
    _menu = cloudStreamMenuRoute(
      before: before,
      after: onTop(),
      own: ModalRoute.of(context),
    );
    final index = await picked;
    _menu = null;
    if (!mounted || index == null || index == widget.node.selected) return;
    unawaited(widget.session.act(widget.node.id, 'select', index));
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final selected = n.selected;
    final chosen =
        selected != null && selected >= 0 && selected < n.options.length
        ? n.options[selected]
        : null;
    final tokens = context.nf;
    return _Row(
      stopId: _stopOf(n.id),
      order: widget.order,
      // Nothing chosen says what the row opens, and names a dropdown that
      // has no words of its own (the review's Minor 3).
      title: chosen ?? AppLocalizations.of(context)!.options,
      semanticLabel: n.words,
      enabled: n.enabled && n.options.isNotEmpty,
      onTap: () => unawaited(_open()),
      trailing: (state, color) => Icon(
        NfIcons.chevronForward,
        size: tokens.sizes.menuGlyph,
        color: color,
      ),
    );
  }
}

/// A slider: − and + around its value (see [CloudStreamWindowView]).
class _Slider extends StatefulWidget {
  const _Slider({
    super.key,
    required this.node,
    required this.session,
    this.order,
  });

  final CloudStreamUiNode node;
  final CloudStreamUiSession session;
  final int? order;

  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  /// Where the person moved it, until the plugin next says where it is.
  int? _moved;

  @override
  void didUpdateWidget(_Slider old) {
    super.didUpdateWidget(old);
    // Each of the plugin's windows comes as new nodes: the value it gives is
    // where the slider is, even when the plugin kept it where it was.
    if (!identical(widget.node, old.node)) _moved = null;
  }

  /// The top of its range: nought at least, whatever the plugin sends (the
  /// review's Minor 6).
  int get _max => math.max(0, (widget.node.max ?? 100).round());

  int get _value => _moved ?? (widget.node.value ?? 0).round().clamp(0, _max);

  /// Android's step for a key: a twentieth of the range, at least 1.
  int get _step => math.max(1, (_max / 20).round());

  void _move(int by) {
    final next = (_value + by).clamp(0, _max);
    setState(() => _moved = next);
    unawaited(widget.session.act(widget.node.id, 'slide', next));
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final strings = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final usable = n.enabled && _max > 0;
    final value = _value;
    final row = FocusGroup(
      id: 'cs.group.${n.id}',
      kind: FocusGroupKind.row,
      entry: FocusEntry.first,
      order: widget.order,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NfIconButton(
            icon: Icons.remove,
            tooltip: strings.decrease,
            stopId: '${_stopOf(n.id)}.less',
            onPressed: usable && value > 0 ? () => _move(-_step) : null,
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: tokens.spacing.s48),
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text1,
              ),
            ),
          ),
          NfIconButton(
            icon: NfIcons.add,
            tooltip: strings.increase,
            stopId: '${_stopOf(n.id)}.more',
            onPressed: usable && value < _max ? () => _move(_step) : null,
          ),
        ],
      ),
    );
    final words = n.words;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: words == null
          ? row
          : Semantics(label: words, container: true, child: row),
    );
  }
}

/// Progress: a spinner with its percentage, or the spinner alone, which says
/// it is loading, when it has no end in sight.
class _Progress extends StatelessWidget {
  const _Progress({required this.node});

  final CloudStreamUiNode node;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final max = node.max ?? 0;
    final percent = max > 0
        ? ((node.value ?? 0) / max * 100).round().clamp(0, 100)
        : null;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacing.s8),
      child: Row(
        children: [
          NfSpinner(
            size: NfSpinnerSize.s,
            semanticLabel: percent == null
                ? AppLocalizations.of(context)!.loading
                : null,
          ),
          if (percent != null) ...[
            SizedBox(width: tokens.spacing.s12),
            Text(
              '$percent%',
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text1,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What the host cannot draw yet: says so.
class _CantShow extends StatelessWidget {
  const _CantShow();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacing.s8),
      child: Text(
        AppLocalizations.of(context)!.extensionSheetCantShow,
        style: tokens.typography.caption.copyWith(color: tokens.colors.text2),
      ),
    );
  }
}
