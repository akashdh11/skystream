import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfItem, StremioCommunityAddon;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/logo_picture.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubControllerProvider, hubMinuteProvider;
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubWorkFailed, HubWorkRuns;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart'
    show HubShape, monogramOf;
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/stremio_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a person can ask of a row of Stremio's page. The page answers. The
/// context is the row's.
typedef StremioRowActions = ({
  /// The row of the add-on with the token is pressed.
  void Function(BuildContext context, String token) onOpen,

  /// Its options are asked for, with the pointer at a place or with none.
  void Function(BuildContext context, String token, Offset? at) onOptions,

  /// Its switch is pressed.
  void Function(BuildContext context, StremioAddonRow row, bool on) onSwitch,

  /// The button for the website it is set up on.
  void Function(BuildContext context, StremioAddonRow row) onSetUp,

  /// "Add again".
  void Function(BuildContext context, StremioAddonRow row) onAgain,

  /// "Install" or "Set up", of one of Discover's.
  void Function(BuildContext context, StremioCommunityAddon entry) onEntry,

  /// A pointer came down on the grip of the add-on with the token.
  void Function(BuildContext context, String token, PointerDownEvent event)
  onTake,
});

/// How the row of an add-on goes to another place: whether it is in the person's
/// hand, and how far under its place it is drawn on its way there.
typedef StremioRowGoes = ({bool isTaken, ValueListenable<double>? slide});

/// The row of one of the person's add-ons (plan 6G, §4): its name, its version
/// and its switch, with the button before it that opens the website the add-on is
/// set up on, where it has one and the device a browser; what it gives; and how it
/// stands with it.
///
/// It watches its own add-on and no other, and of the time the words alone. One
/// that was removed in this visit steps back and offers "Add again" in their place
/// (6G-R8).
class StremioAddonView extends ConsumerStatefulWidget {
  const StremioAddonView({
    super.key,
    required this.token,
    required this.shapeOf,
    required this.place,
    required this.stopId,
    required this.order,
    required this.goes,
    required this.actions,
  });

  final String token;

  /// What the row has room for now: the list isn't built again for a shape that
  /// is as high as the last one.
  final HubShape Function() shapeOf;
  final NfRowPlace place;
  final String stopId;
  final int order;

  /// Null in a list whose order can't be changed, whose rows have no grip.
  final StremioRowGoes? goes;

  final StremioRowActions actions;

  @override
  ConsumerState<StremioAddonView> createState() => _StremioAddonViewState();
}

class _StremioAddonViewState extends ConsumerState<StremioAddonView> {
  StremioAddonRow? _row;

  /// What it said as it was built: a screen reader says by itself what comes
  /// later, and not what a person scrolls to.
  late final StremioNote? _firstNote = _row?.note;
  bool _hasChanged = false;

  @override
  Widget build(BuildContext context) {
    // A row that went is drawn as it was until the list drops it.
    final row = _row =
        ref.watch(
          stremioPageControllerProvider.select(
            (page) => page.rows.addon(widget.token),
          ),
        ) ??
        _row;
    if (row == null) return const SizedBox.shrink();
    _hasChanged = _hasChanged || row.note != _firstNote;
    final l10n = AppLocalizations.of(context)!;
    final texts = StremioTexts(l10n);
    final actions = widget.actions;
    final item = row.item;
    final name = row.name.isEmpty ? l10n.addonGeneric : row.name;
    final isSafeStart = _isSafeStart(ref);
    final onTv = context.nf.device == DeviceClass.tv;
    return NfExtensionRow(
      handle: switch (widget.goes) {
        (:final isTaken, :final slide) => NfExtensionHandle(
          onTake: row.isGone
              ? null
              : (event) => actions.onTake(context, row.token, event),
          isTaken: isTaken,
          slide: slide,
        ),
        null => null,
      },
      name: inOwnDirection(context, name),
      version: switch (item?.version) {
        final version? => HubTexts.versionOf(version),
        null => null,
      },
      picture: _pictureOf(item),
      monogram: monogramOf(name),
      line: NfExtensionLine(texts.line(item)),
      note: _noteOf(texts, row),
      toggle: row.isGone
          ? null
          : NfExtensionControl.toggle(
              name: name,
              value: row.isOn,
              onChanged: (on) => actions.onSwitch(context, row, on),
            ),
      control: !row.isGone
          ? onTv || !row.isConfigurable
                ? null
                : NfExtensionControl(
                    // As every extension's own settings; one that answers nothing
                    // before that says so.
                    label: row.needsSetup ? l10n.extAddonSetUp : l10n.settings,
                    name: row.needsSetup
                        ? l10n.extAddonSetUpNamed(name)
                        : '${l10n.settings}, $name',
                    icon: NfIcons.settings,
                    onPressed: () => actions.onSetUp(context, row),
                  )
          : row.isBusy
          ? NfExtensionControl.busy(
              name: l10n.extAddonAgainNamed(name),
              spins: !onTv,
            )
          : NfExtensionControl(
              label: l10n.extAddonAgain,
              name: l10n.extAddonAgainNamed(name),
              icon: NfIcons.add,
              onPressed: isSafeStart
                  ? null
                  : () => actions.onAgain(context, row),
            ),
      dimmed: row.isGone || !row.isOn,
      place: widget.place,
      onTap: () => actions.onOpen(context, row.token),
      onOptions: (at) => actions.onOptions(context, row.token, at),
      stopId: widget.stopId,
      order: widget.order,
    );
  }

  NfExtensionLine _noteOf(StremioTexts texts, StremioAddonRow row) {
    final note = row.note;
    final lines = widget.shapeOf().noteLines.clamp(1, 2);
    if (note == null) {
      return NfExtensionLine(
        linesInOwnDirection(context, texts.about(row.item)),
        lines: lines,
      );
    }
    return NfExtensionLine(
      // By its words, which most minutes don't change.
      ref.watch(hubMinuteProvider.select((now) => texts.note(note, now))),
      lines: lines,
      live: _hasChanged,
      tone: switch (note) {
        StremioAsked() => NfExtensionTone.work,
        StremioNeedsSetup() || StremioAtSite() => NfExtensionTone.waiting,
        StremioNoAnswer() => NfExtensionTone.failed,
        StremioRemoved() ||
        StremioOff() ||
        StremioAnswered() => NfExtensionTone.quiet,
      },
    );
  }

  /// The logo that couldn't be fetched: the monogram stands in its place.
  String? _failedIcon;

  Widget? _pictureOf(ShelfItem? item) => stremioPictureOf(
    item,
    failed: _failedIcon,
    onFailed: (icon) => setState(() => _failedIcon = icon),
  );
}

/// The row of one of Discover's add-ons, with "Install", or "Set up" for one that
/// answers nothing before that (6G-R10). Once it is added it says so where it
/// stands.
class StremioEntryView extends ConsumerStatefulWidget {
  const StremioEntryView({
    super.key,
    required this.entry,
    required this.place,
    required this.stopId,
    required this.order,
    required this.actions,
  });

  final StremioCommunityAddon entry;
  final NfRowPlace place;
  final String stopId;
  final int order;

  final StremioRowActions actions;

  @override
  ConsumerState<StremioEntryView> createState() => _StremioEntryViewState();
}

class _StremioEntryViewState extends ConsumerState<StremioEntryView> {
  String? _failedIcon;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final item = entry.item;
    final (:work, :isAdded) = ref.watch(
      stremioPageControllerProvider.select(
        (page) => (
          work: page.works[item.token],
          isAdded: page.rows.added.containsKey(item.token),
        ),
      ),
    );
    final l10n = AppLocalizations.of(context)!;
    final texts = StremioTexts(l10n);
    final actions = widget.actions;
    final isSafeStart = _isSafeStart(ref);
    return NfExtensionRow(
      name: inOwnDirection(context, item.name),
      version: switch (item.version) {
        final version? => HubTexts.versionOf(version),
        null => null,
      },
      picture: stremioPictureOf(
        item,
        failed: _failedIcon,
        onFailed: (icon) => setState(() => _failedIcon = icon),
      ),
      monogram: monogramOf(item.name),
      line: NfExtensionLine(texts.line(item)),
      note: switch (work) {
        HubWorkRuns() => NfExtensionLine(
          l10n.extRowInstalling,
          tone: NfExtensionTone.work,
          live: true,
        ),
        _ when isAdded => NfExtensionLine(
          l10n.installed,
          icon: NfIcons.check,
          live: true,
        ),
        HubWorkFailed() => NfExtensionLine(
          l10n.extRowInstallFailed,
          tone: NfExtensionTone.failed,
          live: true,
        ),
        _ => NfExtensionLine(linesInOwnDirection(context, texts.about(item))),
      },
      control: switch (work) {
        HubWorkRuns() => NfExtensionControl.busy(
          name: '${l10n.extRowInstalling} ${item.name}',
          spins: context.nf.device != DeviceClass.tv,
        ),
        _ when isAdded => null,
        _ when item.needsSetup => NfExtensionControl(
          label: l10n.extAddonSetUp,
          name: l10n.extAddonSetUpNamed(item.name),
          icon: NfIcons.settings,
          onPressed: () => actions.onEntry(context, entry),
        ),
        _ => NfExtensionControl(
          label: l10n.install,
          name: l10n.extInstallNamed(item.name),
          icon: NfIcons.download,
          onPressed: isSafeStart ? null : () => actions.onEntry(context, entry),
        ),
      },
      place: widget.place,
      onTap: () => actions.onOpen(context, item.token),
      onOptions: (at) => actions.onOptions(context, item.token, at),
      stopId: widget.stopId,
      order: widget.order,
    );
  }
}

/// [item]'s logo; null for none, and for the one that [failed].
Widget? stremioPictureOf(
  ShelfItem? item, {
  required String? failed,
  required ValueChanged<String> onFailed,
}) => switch (item?.icon) {
  final icon? when icon != failed => LogoPicture(
    icon,
    onFailed: () => onFailed(icon),
  ),
  _ => null,
};

bool _isSafeStart(WidgetRef ref) => ref.watch(
  hubControllerProvider(HubSystem.stremio).select((hub) => hub.isSafeStart),
);
