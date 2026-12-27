import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Material;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        FormFactor,
        NfContext,
        afterFrameFocus;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart'
    show settingsGroupOf, settingsListGroup;
import 'package:skystream/features/settings/presentation/settings_note.dart';
import 'package:skystream/features/settings/presentation/settings_panes.dart';
import 'package:skystream/features/settings/presentation/settings_place_page.dart';
import 'package:skystream/features/settings/presentation/settings_screen.dart';

/// Settings over another page of the app, a title's: one page of it, or the list
/// of the sections, alone in every window, with a Back of its own.
///
/// It is what one pane shows. A wide window has two panes elsewhere, and two
/// things that a page has beside the list there it has here too:
///
/// - **Its width.** It stands in the middle, no wider than beside the list
///   ([SettingsPanes.mostOf]).
/// - **Its two halves.** What an extension page opens stands beside its own list
///   where there is room for both ([isInTwo]). This page is at that place then
///   ([onShow]), so it is no step for Back, which closes the page. In a window
///   that has become too narrow for both it stands here alone, and has the list
///   as a page below it. A phone has no halves, and nor has a TV.
///
/// **One of the halves can come or go by itself** while a question or another
/// page lies over this one, as a repository does that is removed. That waits
/// until this page is on top, and what it means for the page is asked then: the
/// window can have another width by that time.
///
/// Whatever else opens is a page more over this one ([onGo]).
class SettingsOverPage extends StatefulWidget {
  /// The page that [tree] has at [place], or the list for null.
  const SettingsOverPage({
    super.key,
    required this.tree,
    required this.place,
    required this.onGo,
    required this.onShow,
    required this.onClose,
    required this.note,
  });

  /// All of Settings.
  final SettingsTree tree;

  /// Where the page is, or null for the list.
  final SettingsPlace? place;

  /// Opens another place, over this one.
  final ValueChanged<SettingsPlace> onGo;

  /// Has this page, which is on top, at another place: one of its two halves.
  final ValueChanged<SettingsPlace> onShow;

  /// Closes the page, which has nothing left to show.
  final VoidCallback onClose;

  /// What was left for the page, and where it is scrolled to.
  final SettingsNote note;

  /// Whether the page that [tree] has at [place], or one of its own at a place in
  /// it, stands beside what else is on it in this window.
  static bool isInTwo(
    BuildContext context,
    SettingsTree tree,
    SettingsPlace place,
  ) {
    final device = context.nf.device;
    return device != DeviceClass.phone &&
        SettingsPanes.isInTwo(tree, place, device, room: _roomIn(context));
  }

  /// The room for a page in the window, up to the gutters.
  static double _roomIn(BuildContext context) => math.max(
    0,
    FormFactor.of(context).windowSize.width -
        ShellInsets.sidesOf(context).horizontal -
        2 * context.nf.spacing.gutter,
  );

  @override
  State<SettingsOverPage> createState() => _SettingsOverPageState();
}

class _SettingsOverPageState extends State<SettingsOverPage> {
  /// Whether the page was the one on top when that was last asked.
  bool _isOnTop = false;

  /// What is to be done with the halves once the page is on top.
  VoidCallback? _next;

  bool get _isOnTopNow => ModalRoute.isCurrentOf(context) ?? true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasOnTop = _isOnTop;
    _isOnTop = _isOnTopNow;
    if (_isOnTop && !wasOnTop && context.nf.device == DeviceClass.tv) {
      afterFrameFocus(_start);
    }
  }

  /// A remote starts on the page's first row, or on the first that is left when
  /// the one it had gone in by is no longer there.
  void _start() {
    if (!mounted) return;
    final scope = FocusScope.of(context, createDependency: false);
    if (scope.focusedChild != null) return;
    FocusEngine.of(context).requestEntry(switch (widget.place) {
      final place? => settingsGroupOf(place),
      null => settingsListGroup,
    });
  }

  void _go(SettingsPlace place) {
    if (widget.tree.partAt(place) == null ||
        !SettingsOverPage.isInTwo(context, widget.tree, place)) {
      return widget.onGo(place);
    }
    if (!_isOnTopNow) return setState(() => _next = () => _go(place));
    _show(place);
    _enter(settingsGroupOf(place));
  }

  /// Closes what is open: the one beside the page, else the page.
  ///
  /// The one beside it goes a frame later at the soonest. The router's pages are
  /// as the window has room for by then, also where the question that this one
  /// is the answer to has only just closed.
  void _close() {
    final SettingsOverPage(:tree, :place) = widget;
    if (place == null || tree.partAt(place) == null) return widget.onClose();
    // What was opened since takes its place.
    if (_next == null) setState(() => _next = () => _closePart(place));
  }

  void _closePart(SettingsPlace place) {
    final SettingsOverPage(:tree, place: open) = widget;
    if (open != place) return;
    // It is a page of its own then, over the one that it was opened in.
    if (!SettingsOverPage.isInTwo(context, tree, place)) {
      return widget.onClose();
    }
    final page = place.parent!;
    final group = settingsGroupOf(page);
    FocusMemory.of(context).remember(
      FocusMemory.routeKeyOf(context),
      group,
      '$group.${tree.partAt(place)}.open',
    );
    _show(page);
    _enter(group);
  }

  void _doNextAfterThisFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_isOnTopNow) return;
        final next = _next;
        _next = null;
        next?.call();
      });

  /// What is closed starts at its top when it is opened again.
  void _show(SettingsPlace place) {
    widget.note.openAt(place, twoPanes: true);
    widget.onShow(place);
  }

  /// Puts the focus into [group], once it is there, while the focus shows.
  void _enter(String group) {
    if (FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      FocusEngine.of(context).requestEntry(group);
    }
  }

  @override
  Widget build(BuildContext context) {
    // After the host's own, which has the router's pages follow the window.
    if (_next != null && _isOnTop) _doNextAfterThisFrame();
    final SettingsOverPage(:tree, place: open, :note) = widget;
    final tokens = context.nf;
    final isInTwo =
        open != null && SettingsOverPage.isInTwo(context, tree, open);
    final beside = isInTwo && tree.partAt(open) != null ? open : null;
    final sides = ShellInsets.sidesOf(context);
    final spare = tokens.device == DeviceClass.phone
        ? 0.0
        : math.max(
            0.0,
            SettingsOverPage._roomIn(context) -
                SettingsPanes.mostOf(tree, open, tokens.device),
          );
    final before = (spare / 2).floorToDouble();
    return ShellInsets(
      insets: EdgeInsetsDirectional.only(
        start: sides.start + before,
        // The page scrolls over all of its side.
        end: sides.end + spare - before,
      ),
      child: switch (beside?.parent ?? open) {
        final place? => SettingsPlacePage(
          tree: tree,
          place: place,
          onGo: _go,
          note: note,
          isInTwo: isInTwo,
          beside: beside,
          onClose: _close,
        ),
        null => Material(
          color: tokens.colors.base,
          child: SettingsScreen(
            tree: tree,
            onGo: _go,
            note: note,
            // A remote has its own.
            onBack: tokens.device == DeviceClass.tv
                ? null
                : () => unawaited(Navigator.of(context).maybePop()),
          ),
        ),
      },
    );
  }
}
