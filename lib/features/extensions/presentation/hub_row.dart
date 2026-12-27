import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/logo_picture.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';
import 'package:skystream/features/extensions/presentation/hub_place.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stops of a row, from its start to its end, and what each adds to the row's
/// id (`NfExtensionRow.stopId`).
enum HubPart {
  row(''),

  /// Its button.
  control('.control'),

  /// The switch after it, of an extension that is installed.
  toggle('.toggle');

  const HubPart(this.id);

  final String id;
}

/// What a hub's row has room for, whatever it says: what its height follows
/// from (`NfExtensionRow.extentOf`), so that the list knows where each of a
/// thousand rows lies before it builds one.
@immutable
final class HubShape {
  const HubShape({
    this.tile = true,
    this.badges = 0,
    this.lineLines = 1,
    this.noteLines = 0,
    this.control = false,
    this.toggle = false,
    this.switchAfter = false,
  });

  /// [row]'s, which had the shape [before].
  ///
  /// An extension's row always has its three lines, and its third is empty
  /// where there is nothing to say: the lists fill rows that stand already, and
  /// "Installing…" comes under the finger that pressed Install. What a person
  /// has to read whole has two lines for its third, and a row keeps them while
  /// it works, so its spinner stands where the button was.
  factory HubShape.of(HubRow row, {HubShape? before}) {
    final button = row.control is! HubNoControl;
    final toggle = row is HubExtensionRow && row.toggle != null;
    final control = button || toggle;
    int kept(int lines) =>
        before != null && before.control && before.noteLines > lines
        ? before.noteLines
        : lines;
    return switch (row) {
      HubExtensionRow(:final note, :final item) => HubShape(
        badges: HubTexts.badgesOf(item),
        noteLines: switch (note) {
          HubAtSite() ||
          HubNotLoading() ||
          HubNewer(isPaused: true) ||
          HubAtWindow(window: ExtensionWindowFailed()) ||
          HubTestFault() ||
          HubPasswordMissing() ||
          HubLeftOut() => 2,
          HubWorking() || HubTesting() => kept(1),
          _ => 1,
        },
        control: control,
        toggle: toggle && !button,
        switchAfter: toggle,
      ),
      HubRepositoryRow(:final site, :final addedBy, :final changed) => HubShape(
        noteLines: site != null
            ? 2
            : row.control is HubBusy
            ? kept(addedBy == null && changed == null ? 0 : 1)
            : addedBy == null && changed == null
            ? 0
            : 1,
        control: control,
      ),
    };
  }

  final bool tile;
  final int badges;
  final int lineLines;
  final int noteLines;
  final bool control;

  /// Whether a switch is all it has at its end, which takes less room than a
  /// button.
  final bool toggle;

  /// Whether its switch has the place after a button's, with one there or not
  /// ([HubPart.toggle]). It takes no room of its own: a row is as high with both.
  final bool switchAfter;

  /// Whether the row has [part].
  bool has(HubPart part) => switch (part) {
    HubPart.row => true,
    HubPart.control => control && !(toggle && switchAfter),
    HubPart.toggle => switchAfter,
  };

  double extentIn(
    NfTokens tokens,
    TextScaler scaler,
    WindowClass window,
    NfRowPlace place, {
    NfRowFrame frame = NfRowFrame.group,
  }) => NfExtensionRow.extentOf(
    tokens: tokens,
    scaler: scaler,
    window: window,
    place: place,
    frame: frame,
    tile: tile,
    badges: badges,
    lineLines: lineLines,
    noteLines: noteLines,
    control: control,
    toggle: toggle,
  );

  @override
  bool operator ==(Object other) =>
      other is HubShape &&
      other.tile == tile &&
      other.badges == badges &&
      other.lineLines == lineLines &&
      other.noteLines == noteLines &&
      other.control == control &&
      other.toggle == toggle &&
      other.switchAfter == switchAfter;

  @override
  int get hashCode => Object.hash(
    tile,
    badges,
    lineLines,
    noteLines,
    control,
    toggle,
    switchAfter,
  );

  @override
  String toString() =>
      'HubShape(${tile ? 'tile, ' : ''}$badges badges, '
      '$lineLines and $noteLines lines${control ? ', control' : ''}'
      '${toggle ? ', switch' : ''})';
}

/// What a person can ask of a hub's row. The page answers.
typedef HubRowActions = ({
  /// The row is pressed. The context is the row's.
  void Function(BuildContext context, HubRow row) onOpen,

  /// Its options are asked for, with the pointer at a place or with none.
  void Function(BuildContext context, HubRow row, Offset? at) onOptions,

  /// Its control is pressed.
  void Function(HubRow row) onControl,

  /// Its switch is pressed, and would be on then or off.
  void Function(HubExtensionRow row, bool isOn) onSwitch,
});

/// One row of a hub: an extension, a repository or a collection.
///
/// It watches its own row of the hub's state and no other, and of the time the
/// words alone: another row's work and a minute that changes no word build
/// nothing here.
class HubRowView extends ConsumerStatefulWidget {
  const HubRowView({
    super.key,
    required this.hub,
    required this.rowsIn,
    this.repository,
    required this.section,
    required this.index,
    required this.rowKey,
    required this.shapeOf,
    required this.place,
    this.frame = NfRowFrame.group,
    required this.stopId,
    required this.order,
    required this.actions,
  });

  final HubSystem hub;

  /// The rows it is one of: the hub's, or an open repository's.
  final HubRows Function(HubState state) rowsIn;

  /// The token of the repository whose page the row is on; null on the hub.
  final String? repository;

  /// Where the row stands: in this section, at this place. Its [rowKey] says
  /// whether it is still the one.
  final HubSectionKind section;
  final int index;
  final String rowKey;

  /// What the row with a key has room for now. The list is not built again for a
  /// shape that is as high as the last one, so the row asks as it is built.
  final HubShape Function(String key) shapeOf;
  final NfRowPlace place;

  /// What it draws of its card. A row without any stands in the list beside what
  /// it opens.
  final NfRowFrame frame;
  final String stopId;
  final int order;
  final HubRowActions actions;

  @override
  ConsumerState<HubRowView> createState() => _HubRowViewState();
}

class _HubRowViewState extends ConsumerState<HubRowView> {
  HubRow? _row;

  /// The logo that couldn't be fetched: the monogram stands in its place.
  String? _failedIcon;

  /// What the row said as it was built. A screen reader says a line by itself
  /// when it comes later, and not as a person scrolls to it.
  late final HubNote? _firstNote = _noteOf(_row);
  bool _hasChanged = false;

  static HubNote? _noteOf(HubRow? row) => switch (row) {
    HubExtensionRow(:final note) => note,
    HubRepositoryRow(:final site) => site,
    null => null,
  };

  HubRow? _find(HubRows rows) {
    final all = rows.section(widget.section)?.rows ?? const <HubRow>[];
    final at = widget.index;
    if (at < all.length && all[at].key == widget.rowKey) return all[at];
    for (final row in all) {
      if (row.key == widget.rowKey) return row;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // A row that went is drawn as it was until the list drops it.
    final row = _row =
        ref.watch(
          hubControllerProvider(widget.hub)
              .select((hub) => _find(widget.rowsIn(hub))),
        ) ??
        _row;
    if (row == null) return const SizedBox.shrink();
    _hasChanged = _hasChanged || _noteOf(row) != _firstNote;
    final texts = HubTexts.of(AppLocalizations.of(context)!, widget.hub);
    final actions = widget.actions;
    final isOff = ref.watch(
      hubControllerProvider(widget.hub).select((hub) => hub.isOff),
    );
    final control = switch (texts.control(row)) {
      null => null,
      (label: null, :final name) => NfExtensionControl.busy(
        name: name,
        // A TV has no frame to spare for as many spinners as rows.
        spins: context.nf.device != DeviceClass.tv,
      ),
      (label: final label?, :final name) => NfExtensionControl(
        label: label,
        name: name,
        icon: _iconOf(row.control),
        onPressed: isOff ? null : () => actions.onControl(row),
        asks: row.control is HubUpdate,
      ),
    };
    final toggle = switch (row) {
      HubExtensionRow(:final toggle?) => NfExtensionControl.toggle(
        // What it switches is all there is to say.
        name: texts.nameOf(row),
        value: toggle.isOn,
        // It works while the whole system is off too: what is on then is what
        // starts with it.
        onChanged: toggle.isHere ? (on) => actions.onSwitch(row, on) : null,
      ),
      _ => null,
    };
    final (line, note) = switch (row) {
      HubExtensionRow() => (
        NfExtensionLine(texts.extensionLine(row, on: widget.repository) ?? ''),
        _extensionNote(texts, row),
      ),
      HubRepositoryRow() => (
        NfExtensionLine(
          // By its words, which most minutes don't change.
          ref.watch(
            hubMinuteProvider.select((now) => texts.repositoryLine(row, now)),
          ),
          tone: row.state == HubListState.failed && row.control is! HubBusy
              ? NfExtensionTone.failed
              : NfExtensionTone.quiet,
        ),
        _repositoryNote(texts, row),
      ),
    };
    // What it opens stands beside it.
    final place = HubPlace.maybeOf(context);
    final isBeside = place?.half == HubHalf.list;
    final item = row is HubExtensionRow ? row.item : null;
    final icon = item?.icon;
    return NfExtensionRow(
      name: inOwnDirection(context, texts.nameOf(row)),
      version: switch (row) {
        HubExtensionRow(:final version?) => HubTexts.versionOf(version),
        _ => null,
      },
      badges: [
        if (item != null) ...[
          if (texts.statusBadge(item) case final label?)
            NfExtensionBadge(
              label,
              tone: HubTexts.isDown(item)
                  ? NfBadgeTone.danger
                  : NfBadgeTone.filled,
            ),
          if (item.isNew) NfExtensionBadge(texts.l10n.extBadgeNew),
          for (final (:badge, means: _) in texts.marks(item))
            NfExtensionBadge(badge),
        ],
      ],
      picture: icon == null || icon == _failedIcon
          ? null
          : LogoPicture(
              icon,
              onFailed: () => setState(() => _failedIcon = icon),
            ),
      monogram: monogramOf(texts.nameOf(row)),
      line: line,
      note: note,
      // Beside what it opens there is room for the number alone.
      count: row is! HubRepositoryRow
          ? null
          : isBeside
          ? texts.freshNumber(row)
          : texts.freshCount(row),
      countLabel: row is HubRepositoryRow ? texts.freshCount(row) : null,
      // A removed one has no page any more.
      chevron: row is HubRepositoryRow && !row.isFaded && !isBeside,
      chosen: isBeside ? place?.openToken == widget.rowKey : null,
      leavesAtEnd: isBeside,
      control: control,
      toggle: toggle,
      dimmed: switch (row) {
        HubExtensionRow(:final isFaded) => isFaded,
        HubRepositoryRow(:final isFaded) => isFaded,
      },
      place: widget.place,
      frame: widget.frame,
      onTap: () => actions.onOpen(context, row),
      onOptions: (at) => actions.onOptions(context, row, at),
      stopId: widget.stopId,
      order: widget.order,
    );
  }

  NfExtensionLine _extensionNote(HubTexts texts, HubExtensionRow row) {
    final note = row.note;
    final lines = widget.shapeOf(widget.rowKey).noteLines;
    if (note == null) {
      return NfExtensionLine(
        texts.brings(row) ??
            linesInOwnDirection(context, row.item.description ?? ''),
        lines: lines,
      );
    }
    return NfExtensionLine(
      texts.note(note),
      lines: lines,
      live: _hasChanged,
      icon: switch (note) {
        HubSaid(done: HubDone.installed || HubDone.updated || HubDone.saved) ||
        HubAtWindow(window: ExtensionWindowApplied()) => NfIcons.check,
        HubTested(:final count) when count > 0 => NfIcons.check,
        _ => null,
      },
      tone: switch (note) {
        HubWorking() || HubTesting() => NfExtensionTone.work,
        HubAtSite() || HubPasswordMissing() => NfExtensionTone.waiting,
        HubAtWindow(:final window) => switch (window) {
          ExtensionWindowOpening() ||
          ExtensionWindowApplying() => NfExtensionTone.work,
          ExtensionWindowFailed() => NfExtensionTone.failed,
          _ => NfExtensionTone.quiet,
        },
        HubFailed() ||
        HubNotLoading() ||
        HubTestFault() => NfExtensionTone.failed,
        HubSaid() ||
        HubOff() ||
        HubNewer() ||
        HubNewSource() ||
        HubTested() ||
        HubLeftOut() ||
        HubNoLongerListed() => NfExtensionTone.quiet,
      },
    );
  }

  NfExtensionLine? _repositoryNote(HubTexts texts, HubRepositoryRow row) {
    final lines = widget.shapeOf(widget.rowKey).noteLines;
    if (lines == 0) return null;
    return NfExtensionLine(
      texts.repositoryNote(row) ?? '',
      lines: lines,
      live: _hasChanged && row.site != null,
      tone: row.site == null ? NfExtensionTone.quiet : NfExtensionTone.waiting,
    );
  }

  static IconData _iconOf(HubControl control) => switch (control) {
    HubInstall() || HubUpdate() => NfIcons.download,
    HubSettings() => NfIcons.settings,
    HubCancel() => NfIcons.close,
    HubWay(way: FaultWay.verify) => NfIcons.shieldCheck,
    HubWay(way: FaultWay.network) => NfIcons.globe,
    HubWay(way: FaultWay.browser) => NfIcons.external,
    HubWay(way: FaultWay.signIn) => NfIcons.wifi,
    _ => NfIcons.refresh,
  };
}

/// The letter that stands for the extension [name] without a picture.
String monogramOf(String name) {
  final letters = name.trim().characters;
  return letters.isEmpty ? '' : letters.first.toUpperCase();
}
