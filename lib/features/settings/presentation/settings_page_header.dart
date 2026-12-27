import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart' show NfPageHeader;
import 'package:skystream/common/settings/settings.dart';

/// The header of a page of Settings, in one pane and in two: its name on as many
/// lines as it needs, after the [parents] it was opened from, a Back, and what a
/// page that draws itself puts there ([head]). Of a page that is alone in its
/// window it is the bar at the top ([isBar]).
class SettingsPageHeader extends ConsumerWidget {
  const SettingsPageHeader({
    super.key,
    required this.title,
    this.parents = const [],
    this.head,
    this.onBack,
    required this.backStopId,
    this.isBar = false,
  });

  final String title;
  final List<String> parents;
  final SettingsPageHeadBuilder? head;

  /// Goes back, or null for a header without a Back.
  final VoidCallback? onBack;

  final String backStopId;

  /// Whether it stands where every page has its bar (`NfPageHeader.isBar`), over
  /// the window's whole width, clear of what the system has there.
  final bool isBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final head = this.head?.call(context, ref);
    final header = NfPageHeader(
      isBar: isBar,
      title: title,
      parents: parents,
      titleLines: null,
      titleEnd: head?.beside,
      subtitle: head?.line,
      end: head?.end ?? const [],
      onBack: onBack,
      backLabel: onBack == null
          ? null
          : MaterialLocalizations.of(context).backButtonTooltip,
      backStopId: backStopId,
    );
    if (!isBar) return header;
    // The view's padding, not the media's (1E Ruling 31).
    final safe = MediaQuery.viewPaddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(safe.left, safe.top, safe.right, 0),
      child: header,
    );
  }
}
