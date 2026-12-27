import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:skystream/app/router/route_extra_codec.dart'
    show SettingsPushed;
import 'package:skystream/app/router/settings_location.dart'
    show settingsOverTitleLocationOf;
import 'package:skystream/app/router/settings_over_title.dart'
    show spellSettingsOverTitle;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/features/settings/settings.dart'
    show SettingsNote, SettingsOverPage, settingsScopeOf;

/// Shows a page of Settings over a title page: the one at [place], or the
/// nearest that this device has something for, or the list.
///
/// **From there** each place opens as a page more, so Back takes one step at a
/// time, down to the title. What a page shows beside itself is no page more: it
/// is where this one is then, also for a restore, and as the window grows or
/// shrinks the router's pages follow ([spellSettingsOverTitle]).
///
/// **Leaving.** Back takes the page away as any other. It also goes by itself, as
/// the page of a repository does that is removed. That can happen while a
/// question or another page lies over it, and the router's `pop` takes the page
/// on top: it waits until it is that, as `TitleRouteHost` does (Ruling
/// 2J-26 (1)).
class SettingsRouteHost extends ConsumerStatefulWidget {
  const SettingsRouteHost({super.key, required this.place, required this.note});

  /// Where the page is, or null for the list.
  final SettingsPlace? place;

  /// What was left for this page as it was opened (`SettingsPushed.note`).
  final SettingsNote note;

  @override
  ConsumerState<SettingsRouteHost> createState() => _SettingsRouteHostState();
}

class _SettingsRouteHostState extends ConsumerState<SettingsRouteHost> {
  /// What the page shows. It is asked once for each place: a page whose rows have
  /// all gone while it is open stays, as in the tab.
  late SettingsPlace? _place = _nearest();

  SettingsPlace? _nearest() => switch (widget.place) {
    final place? =>
      ref
          .read(settingsTreeProvider)
          .nearest(place, settingsScopeOf(context, ref.read)),
    null => null,
  };

  /// Whether the page is to go, and whether it has.
  bool _isLeaving = false;
  bool _hasLeft = false;

  @override
  void didUpdateWidget(SettingsRouteHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.place != oldWidget.place) _place = _nearest();
  }

  /// This page is at [place] from now on.
  void _show(SettingsPlace place) => unawaited(
    GoRouter.of(context).replace<void>(
      settingsOverTitleLocationOf(place),
      extra: SettingsPushed(widget.note),
    ),
  );

  void _open(SettingsPlace place) {
    // The search leaves the row that it found.
    final note = SettingsNote()..leave(place, row: widget.note.takeRow(place));
    // What is open here stands beside it once the window has room for both, and
    // is where it is here then.
    if (place.parent case final parent? when parent == _place) {
      note.continueFrom(widget.note, parent);
    }
    unawaited(
      GoRouter.of(context).push<void>(
        settingsOverTitleLocationOf(place),
        extra: SettingsPushed(note),
      ),
    );
  }

  void _leave() {
    if (!_isLeaving) setState(() => _isLeaving = true);
  }

  void _leaveAfterThisFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _hasLeft || !_isOnTop) return;
        _hasLeft = true;
        GoRouter.of(context).pop();
      });

  /// Has the router's pages follow the room there is for [place].
  void _spellAfterThisFrame(SettingsPlace place, {required bool isInTwo}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _isLeaving || !_isOnTop || _place != place) return;
        spellSettingsOverTitle(GoRouter.of(context), place, isInTwo: isInTwo);
      });

  /// Followed, so that the host is built again as its page comes on top.
  bool get _isOnTop => ModalRoute.isCurrentOf(context) ?? true;

  @override
  Widget build(BuildContext context) {
    if (_isLeaving && _isOnTop) _leaveAfterThisFrame();
    final tree = ref.watch(settingsTreeProvider);
    if (_place case final place? when tree.partAt(place) != null) {
      final isInTwo = SettingsOverPage.isInTwo(context, tree, place);
      if (_isOnTop) _spellAfterThisFrame(place, isInTwo: isInTwo);
    }
    return SettingsOverPage(
      tree: tree,
      place: _place,
      note: widget.note,
      onGo: _open,
      onShow: _show,
      onClose: _leave,
    );
  }
}
