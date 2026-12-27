import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Material;
import 'package:nightfall/nightfall.dart' show DeviceClass, NfContext;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart';
import 'package:skystream/features/settings/presentation/settings_note.dart';
import 'package:skystream/features/settings/presentation/settings_page_header.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// A page of Settings as a page of its own, for a layout with one pane (plan
/// 6A, R1): the section's, or one opened from there.
///
/// It is the frame, and [SettingsPageView] is what is in it. Its header has the
/// page's title, on as many lines as it needs, and a Back.
///
/// - **The bars.** The header keeps clear of the system's bars. What is under
///   it runs down to the window's edge, and keeps clear of the bars at the
///   sides and at the bottom itself.
/// - **The focus.** Back is the stop `<group>.back`, outside the page's own
///   group.
/// - **A screen reader** says the page's title as it opens.
/// - **On a TV,** where a page stands alone only over another page of the app
///   (`SettingsOverPage`), it has no header: what is on it says its name.
///
/// The frame asks no row whether it is shown. A page whose rows have all gone
/// while it is open stays, with its title and its Back.
class SettingsPlacePage extends StatefulWidget {
  /// The page that [tree] has at [place].
  const SettingsPlacePage({
    super.key,
    required this.tree,
    required this.place,
    required this.onGo,
    this.note,
    this.isInTwo = false,
    this.beside,
    this.onClose,
  });

  /// All of Settings.
  final SettingsTree tree;

  /// Where the page is.
  final SettingsPlace place;

  /// Opens another place.
  final ValueChanged<SettingsPlace> onGo;

  /// What may ask for one of the page's rows, or null for nothing.
  final SettingsNote? note;

  /// Whether a page of its own stands in this one, beside what else is on it
  /// ([SettingsPageSpec.beside]).
  final bool isInTwo;

  /// The place of the one that is open there, or null while none is.
  final SettingsPlace? beside;

  /// Closes the page of its own that is open, here or beside. Null goes to the
  /// page it was opened from.
  final VoidCallback? onClose;

  @override
  State<SettingsPlacePage> createState() => _SettingsPlacePageState();
}

class _SettingsPlacePageState extends State<SettingsPlacePage> {
  /// What is on the page. It is the same widget until the page is another one:
  /// the router makes every page under the open one again as a page opens and as
  /// one closes, and none of that reaches what is on them.
  late Widget _page = _made();

  final SettingsBodyLink _link = SettingsBodyLink();

  Widget _made() => _Page(
    link: _link,
    tree: widget.tree,
    place: widget.place,
    onGo: (place) => widget.onGo(place),
    note: widget.note,
    isInTwo: widget.isInTwo,
    beside: widget.beside,
    onClose: widget.onClose == null ? null : () => widget.onClose?.call(),
  );

  @override
  void didUpdateWidget(SettingsPlacePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tree != oldWidget.tree ||
        widget.place != oldWidget.place ||
        widget.note != oldWidget.note ||
        widget.isInTwo != oldWidget.isInTwo ||
        widget.beside != oldWidget.beside) {
      _page = _made();
    }
  }

  @override
  Widget build(BuildContext context) => _page;
}

/// The page: its header, and what is on it.
class _Page extends ConsumerWidget {
  const _Page({
    required this.link,
    required this.tree,
    required this.place,
    required this.onGo,
    required this.note,
    required this.isInTwo,
    required this.beside,
    required this.onClose,
  });

  final SettingsBodyLink link;
  final SettingsTree tree;
  final SettingsPlace place;
  final ValueChanged<SettingsPlace> onGo;
  final SettingsNote? note;
  final bool isInTwo;
  final SettingsPlace? beside;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nf;
    final l10n = AppLocalizations.of(context)!;
    final scope = settingsScopeOf(context, ref.watch);
    final title = tree.nameOf(place, l10n, scope) ?? '';
    final part = tree.partAt(beside ?? place);
    final view = SettingsPageView(
      key: ValueKey<SettingsPlace>(place),
      tree: tree,
      place: place,
      onGo: onGo,
      note: note,
      isAlone: true,
    );
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      // The page fades in over the one it was opened from.
      child: Material(
        color: tokens.colors.base,
        child: SettingsBodyPlace(
          chosen: true,
          page: part,
          isBeside: isInTwo,
          partName: switch (beside) {
            final beside? => tree.nameOf(beside, l10n, scope),
            null => null,
          },
          partStorage: switch (beside) {
            final beside? => note?.scrollOf(beside),
            null => null,
          },
          link: link,
          choose: () {},
          open: (page) => openSettingsPage(place, page, onGo),
          close: part == null ? null : onClose ?? () => onGo(place.parent!),
          child: tokens.device == DeviceClass.tv
              ? view
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsPageHeader(
                      isBar: true,
                      title: title,
                      head: tree.find(place)?.head,
                      onBack: () => unawaited(Navigator.of(context).maybePop()),
                      backStopId: '${settingsGroupOf(place)}.back',
                    ),
                    Expanded(child: view),
                  ],
                ),
        ),
      ),
    );
  }
}
