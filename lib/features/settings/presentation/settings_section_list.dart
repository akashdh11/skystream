import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfInteractionKind,
        NfInteractive,
        NfRowCaption,
        RevealInsets;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_list.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What stands over the sections of [group], which is its place in the tree, so
/// that a caption stays with its sections when a group before them has none to
/// show. Null for a group the app has no name for.
String? settingsGroupName(AppLocalizations l10n, int group) => switch (group) {
  0 => l10n.settingsGroupPreferences,
  1 => l10n.settingsGroupAccounts,
  2 => l10n.extensions,
  3 => l10n.settingsGroupApp,
  _ => null,
};

/// The sections as the list beside a page (plan 6A, §4 and §5): only their names,
/// under a caption for each group, or on a TV with more room between the groups
/// and no captions. The one whose page shows is tinted, and a screen reader calls
/// it selected. On a TV the one with the focus is white, the tinted one too.
///
/// It is the focus group [settingsListGroup], with the stops the list has in one
/// pane too, in a set of tabs: whatever brings the focus in from outside, a key
/// that comes from nowhere too, lands on the section whose page shows, and Tab
/// passes the list in one step (WAI-ARIA's tabs pattern). Its few sections are
/// all built, so the way back from a page finds each of them, scrolled away or
/// not. The list scrolls by itself, and shows the tinted section when a link or
/// another part of the app opens one that lies out of view. On a TV what lies at
/// the screen's edge counts as that: many of them cut it off.
///
/// Another page beside it builds the section it had tinted again and the one it
/// tints now, and nothing else of the list ([_Current]).
class SettingsSectionList extends StatefulWidget {
  /// The sections of [tree], with [current] tinted.
  const SettingsSectionList({
    super.key,
    required this.tree,
    required this.current,
    required this.top,
    required this.onPress,
  });

  /// All of Settings.
  final SettingsTree tree;

  /// The section whose page stands beside the list.
  final String? current;

  /// How far the first line starts from the top.
  final double top;

  /// Told the section that is pressed, by a tap, a click or a key.
  final ValueChanged<String> onPress;

  @override
  State<SettingsSectionList> createState() => _SettingsSectionListState();
}

class _SettingsSectionListState extends State<SettingsSectionList> {
  /// The list. It is the same widget until the sections or their place change.
  late Widget _sections = _made();

  Widget _made() => _Sections(
    tree: widget.tree,
    top: widget.top,
    onPress: (section) => widget.onPress(section),
  );

  @override
  void didUpdateWidget(SettingsSectionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tree != oldWidget.tree || widget.top != oldWidget.top) {
      _sections = _made();
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    return FocusGroup(
      id: 'settings-tabs',
      kind: FocusGroupKind.tabs,
      selectedStopId: current == null ? null : '$settingsListGroup.$current',
      // → goes on to the group round this one, which opens the page.
      leavesAtEnd: true,
      child: _Current(section: current, child: _sections),
    );
  }
}

/// Tells the sections under it which of them is tinted. Each follows only what
/// it is asked for by its own id: whether that is the one.
class _Current extends InheritedModel<String> {
  const _Current({required this.section, required super.child});

  final String? section;

  static bool isTinted(BuildContext context, String section) =>
      InheritedModel.inheritFrom<_Current>(context, aspect: section)!.section ==
      section;

  @override
  bool updateShouldNotify(_Current oldWidget) => section != oldWidget.section;

  @override
  bool updateShouldNotifyDependent(
    _Current oldWidget,
    Set<String> dependencies,
  ) =>
      dependencies.contains(section) ||
      dependencies.contains(oldWidget.section);
}

/// The sections, group by group.
class _Sections extends ConsumerWidget {
  const _Sections({
    required this.tree,
    required this.top,
    required this.onPress,
  });

  final SettingsTree tree;
  final double top;
  final ValueChanged<String> onPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final sizes = _SectionSizes.of(tokens.device);
    final isTv = tokens.device == DeviceClass.tv;
    final bottom = settingsCoveredBelow(context);
    final items = <Widget>[];
    var order = 0;
    for (final (:group, :sections) in tree.shownGroups(
      settingsScopeOf(context, ref.watch),
    )) {
      if (isTv) {
        if (items.isNotEmpty) {
          items.add(SizedBox(key: ValueKey<int>(group), height: sizes.apart));
        }
      } else if (settingsGroupName(l10n, group) case final name?) {
        items.add(
          Padding(
            key: ValueKey<int>(group),
            padding: EdgeInsetsDirectional.only(
              start: tokens.spacing.s12,
              top: items.isEmpty ? 0 : tokens.spacing.s16,
            ),
            child: NfRowCaption(name),
          ),
        );
      }
      for (final section in sections) {
        items.add(
          _Section(
            key: ValueKey<String>(section.id),
            section: section,
            title: section.title(l10n),
            order: order++,
            sizes: sizes,
            top: top,
            bottom: bottom,
            onPress: onPress,
          ),
        );
      }
    }
    final list = SingleChildScrollView(
      key: const PageStorageKey<String>('settings-sections'),
      restorationId: 'settings-sections',
      // The page beside it may hold on to the route's own controller, which
      // takes one list at a time.
      primary: false,
      padding: EdgeInsetsDirectional.fromSTEB(
        ShellInsets.sidesOf(context).start + tokens.spacing.gutter,
        top,
        0,
        isTv ? bottom : bottom + tokens.spacing.s24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: sizes.apart,
        children: items,
      ),
    );
    return FocusGroup(
      id: settingsListGroup,
      kind: FocusGroupKind.list,
      child: isTv ? RevealInsets(bottom: bottom, child: list) : list,
    );
  }
}

/// What a section measures in the list, in dp (plan 6A, §4).
@immutable
final class _SectionSizes {
  const _SectionSizes({
    required this.height,
    required this.apart,
    this.inset = 16,
  });

  factory _SectionSizes.of(DeviceClass device) => switch (device) {
    DeviceClass.phone ||
    DeviceClass.tablet => const _SectionSizes(height: 48, apart: 0),
    DeviceClass.desktop => const _SectionSizes(height: 44, apart: 4),
    DeviceClass.tv => const _SectionSizes(height: 30, apart: 4, inset: 14),
  };

  /// Its height, at least.
  final double height;

  /// The room between two of them. A TV has it twice more between two groups.
  final double apart;

  /// The room at the start and the end of its name.
  final double inset;
}

class _Section extends StatefulWidget {
  const _Section({
    super.key,
    required this.section,
    required this.title,
    required this.order,
    required this.sizes,
    required this.top,
    required this.bottom,
    required this.onPress,
  });

  final SettingsSection section;
  final String title;
  final int order;
  final _SectionSizes sizes;

  /// How much of the list's view is covered, or may be, at its ends.
  final double top;
  final double bottom;
  final ValueChanged<String> onPress;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  bool _tinted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tinted = _Current.isTinted(context, widget.section.id);
    if (tinted && !_tinted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    }
    _tinted = tinted;
  }

  /// Scrolls the list so that the section is in the middle, when a part of it is
  /// out of view, under the pill, or at the edge of a TV.
  void _show() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (box == null || viewport == null) return;
    final position = Scrollable.of(context).position;
    final atTop = viewport.getOffsetToReveal(box, 0).offset;
    final atBottom = viewport.getOffsetToReveal(box, 1).offset;
    if (position.pixels >= atBottom + widget.bottom &&
        position.pixels <= atTop - widget.top) {
      return;
    }
    position.jumpTo(
      ((atTop + atBottom) / 2).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final type = tokens.typography;
    final sizes = widget.sizes;
    final corners = BorderRadius.all(Radius.circular(sizes.height / 2));
    return NfInteractive(
      kind: NfInteractionKind.row,
      onTap: () => widget.onPress(widget.section.id),
      selected: _tinted,
      stopId: '$settingsListGroup.${widget.section.id}',
      order: widget.order,
      shape: RoundedRectangleBorder(borderRadius: corners),
      builder: (context, state) {
        // On a TV the focus goes before the tint.
        final (fill, content) = switch (state) {
          _ when state.tvFocus => (
            state.tvFill(colors),
            state.tvContent(colors),
          ),
          _ when state.selected => (colors.accentSoft, colors.accent),
          _ => (null, colors.text2),
        };
        return DecoratedBox(
          decoration: BoxDecoration(color: fill, borderRadius: corners),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: sizes.height),
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: sizes.inset,
                vertical: tokens.spacing.s4,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style:
                            (tokens.device == DeviceClass.tv
                                    ? type.body.copyWith(
                                        fontWeight: FontWeight.w600,
                                      )
                                    : type.label)
                                .copyWith(color: content),
                      ),
                    ),
                    if (widget.section.attention case final waiting?)
                      _Dot(
                        waiting: waiting,
                        color: state.tvFocus ? content : null,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The dot at the end of a section in which something waits for the person;
/// nothing while nothing does. A screen reader hears how much it is.
class _Dot extends ConsumerWidget {
  const _Dot({required this.waiting, required this.color});

  final int Function(SettingsScope scope) waiting;

  /// Null for the accent.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = waiting(settingsScopeOf(context, ref.watch));
    if (count == 0) return const SizedBox.shrink();
    final tokens = context.nf;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: tokens.spacing.s8),
      child: Semantics(
        label: AppLocalizations.of(context)!.extHubAttention(count),
        child: SizedBox.square(
          key: const ValueKey<String>('settings.attention'),
          dimension: tokens.sizes.badgeDot,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color ?? tokens.colors.accent,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
