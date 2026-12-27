import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/extensions/extension_windows.dart'
    show ExtensionWindowApplied, ExtensionWindowFailed;
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/logo_picture.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart'
    show HubDone;
import 'package:skystream/features/extensions/presentation/detail_parts.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';
import 'package:skystream/features/extensions/presentation/extension_menu.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart'
    show githubProxyOn;
import 'package:skystream/features/extensions/presentation/hub_row.dart'
    show monogramOf;
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/features/extensions/presentation/open_sides.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the detail of [row]'s extension over the hub's page (plan 6C, §4): a
/// sheet on a phone, a side sheet on a tablet and a desktop. Completes as it
/// closes.
///
/// It stays while the extension changes under it, a removal included. Its stops
/// are the group `settings-<system>-detail` with `.close`, an act's id
/// ([HubAct.id]) and `.enabled`.
Future<void> showExtensionDetail(
  BuildContext context, {
  required HubSystem hub,
  required HubController controller,
  required HubExtensionRow row,
}) async {
  if (!isPageOnTop(context)) return;
  controller.openDetail(row);
  Widget detail(BuildContext _) => ExtensionDetail(hub: hub);
  try {
    await switch (FormFactor.of(context).overlayFor(OverlayIntent.detail)) {
      OverlayKind.tvPanel720 => showNfTvPanel<void>(
        context,
        scrollable: false,
        builder: detail,
      ),
      OverlayKind.sideSheet400 => showNfSideSheet<void>(
        context,
        scrollable: false,
        builder: detail,
      ),
      _ => showNfSheet<void>(context, scrollable: false, builder: detail),
    };
  } finally {
    controller.closeDetail();
  }
}

/// What the hub's open detail shows (`HubState.detail`).
///
/// **The focus stays on what was pressed.** A button turns into a spinner where
/// it stands, and the others wait; when it goes, the stop that `stopAfter` names
/// takes the focus. Nothing else moves it.
///
/// **On a TV** the panel starts on the first thing to do, and ends in "About this
/// provider": the facts and the description are a step inside, a text that ↑ and ↓
/// go through, for under the last stop no arrow would get to them. Back leads out
/// of it to where it was opened.
class ExtensionDetail extends ConsumerStatefulWidget {
  const ExtensionDetail({super.key, required this.hub});

  final HubSystem hub;

  @override
  ConsumerState<ExtensionDetail> createState() => _ExtensionDetailState();
}

class _ExtensionDetailState extends ConsumerState<ExtensionDetail> {
  /// Kept as the sheet leaves, when none is open any more.
  HubDetail? _detail;

  /// What it said before something was under way: it stays there until that has
  /// ended, so that no button goes from under a finger.
  ({String title, String? more})? _said;
  HubNote? _note;

  /// Whether that is another than as the sheet opened: a screen reader says it
  /// by itself then.
  bool _isNews = false;

  /// The logo that couldn't be fetched.
  String? _failedIcon;

  /// Whether a TV's panel shows what the extension is, in place of what can be
  /// done with it.
  bool _isAbout = false;

  String get _aboutStop => '$_group.about';
  String get _aboutText => '$_group.about.text';

  void _showAbout({required bool isOn}) {
    if (_isAbout == isOn) return;
    setState(() => _isAbout = isOn);
    // The text takes the focus as it comes.
    if (isOn) return;
    afterFrameFocus(() {
      if (!mounted) return;
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), _aboutStop);
    });
  }

  String get _group => 'settings-${widget.hub.system.name}-detail';

  @override
  void initState() {
    super.initState();
    ref.listenManual<HubDetail?>(
      hubControllerProvider(widget.hub).select((hub) => hub.detail),
      _follow,
      fireImmediately: true,
    );
  }

  void _follow(HubDetail? _, HubDetail? now) {
    final before = _detail;
    if (now == null || now == before) return;
    // As it slides out, another one's may be open already.
    if (before != null && now.item.id != before.item.id) return;
    if (before != null) _handOn(before, now);
    if (before == null) {
      _detail = now;
    } else {
      setState(() => _detail = now);
    }
  }

  void _handOn(HubDetail before, HubDetail now) {
    if (!focusShowsIn<_ExtensionDetailState>(this)) return;
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    // What a TV's panel says of the extension is always there.
    if (stop == null ||
        !stop.startsWith('$_group.') ||
        stop == _aboutStop ||
        stop == _aboutText) {
      return;
    }
    final id = stop.substring(_group.length + 1);
    if (now.stops.contains(id)) return;
    final next = '$_group.${now.stopAfter(id, before)}';
    afterFrameFocus(() {
      if (!mounted) return;
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), next);
    });
  }

  ExtensionActs get _acts => ExtensionActs(context, ref, widget.hub);

  void _press(HubDetail detail, HubAct act) {
    final acts = _acts;
    if (act.kind == HubActKind.network) Navigator.of(context).pop();
    unawaited(acts.act(context, detail, act));
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    if (detail == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, widget.hub);
    final isSafeStart = ref.watch(
      hubControllerProvider(widget.hub).select((hub) => hub.isSafeStart),
    );
    final isOff = ref.watch(
      hubControllerProvider(widget.hub).select((hub) => hub.isOff),
    );
    final offersProxy = !ref.watch(githubProxyOn);
    if (!detail.isAtWork) {
      _said = texts.state(detail, githubProxy: offersProxy);
      _note = detail.row.note;
    } else {
      _isNews = true;
    }
    // What a test gives is news as well, though nothing waits for it.
    if (detail.row.note is HubTesting) _isNews = true;
    final spacing = context.nf.spacing;
    final isTv = context.nf.device == DeviceClass.tv;
    final stops = detail.stops;
    final first = detail.startStop;
    int orderOf(String id) => stops.indexOf(id);
    Widget button(HubAct act) => _ActButton(
      key: ValueKey(act.id),
      act: act,
      label: texts.act(act, detail),
      shortLabel: act.isBusy ? null : texts.verb(act),
      waitsFor: texts.waits(act, detail.row.note),
      isFirst: act.id == first,
      takesFocus: !isTv,
      isPaused: isOff && act.kind.needsSystem,
      onPressed: () => _press(detail, act),
      stopId: '$_group.${act.id}',
      order: orderOf(act.id),
    );
    final facts = texts.facts(
      detail,
      providers: widget.hub.windows
          ? texts.providers(detail.row)
          : widget.hub.hasForm && detail.isInstalled && !isSafeStart
          ? watchProvidersOffText(ref, l10n, detail.item.id)
          : null,
    );
    final item = detail.item;
    final description = item.description?.trim() ?? '';
    final about = [
      NfFactList(facts),
      if (description.isNotEmpty) ...[
        SizedBox(height: spacing.s8),
        DetailWords(description),
      ],
    ];
    if (isTv && _isAbout) {
      return HubTvStep(
        title: texts.about,
        name: texts.named(detail.item.name),
        stopId: _aboutText,
        onBack: () => _showAbout(isOn: false),
        children: about,
      );
    }
    return FocusGroup(
      id: _group,
      kind: FocusGroupKind.list,
      // Not on Close, which stands first.
      entryStopId: switch (first) {
        // What the system does is dimmed then, and the rest takes away.
        _ when isOff && detail.isInstalled => '$_group.${HubDetail.switchStop}',
        final first? when !isOff => '$_group.$first',
        _ => isTv ? _aboutStop : null,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailHeader(
            called: texts.named(item.name),
            version: switch (detail.row.version) {
              final version? => texts.named(HubTexts.versionOf(version)),
              null => null,
            },
            badges: [
              if (texts.statusBadge(item) case final label?)
                NfBadge(
                  label: label,
                  tone: HubTexts.isDown(item)
                      ? NfBadgeTone.danger
                      : NfBadgeTone.filled,
                ),
              if (item.isNew) NfBadge(label: l10n.extBadgeNew),
              for (final (:badge, means: _) in texts.marks(item))
                NfBadge(label: badge),
            ],
            under: switch (detail.row.source) {
              final source? => texts.sourceOf(source),
              null => null,
            },
            monogram: monogramOf(item.name),
            picture: switch (item.icon) {
              final icon? when icon != _failedIcon => LogoPicture(
                icon,
                onFailed: () => setState(() => _failedIcon = icon),
              ),
              _ => null,
            },
            closeLabel: l10n.close,
            closeStop: '$_group.${HubDetail.closeStop}',
          ),
          Flexible(
            child: ClipRect(
              clipper: const OpenSides(),
              child: SingleChildScrollView(
                key: PageStorageKey<String>(_group),
                clipBehavior: Clip.none,
                padding: EdgeInsets.only(top: spacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing.s8,
                  children: [
                    if (isSafeStart)
                      NfInfoNote(l10n.extensionsOffThisLaunch)
                    else if (isOff)
                      NfInfoNote(texts.systemIsOff),
                    if (_said case final said?)
                      DetailState(
                        title: said.title,
                        more: said.more,
                        tone: _toneOf(_note),
                        isNews: _isNews,
                      ),
                    for (final (badge: _, :means) in texts.marks(item))
                      NfInfoNote(means),
                    for (final act in detail.own) button(act),
                    if (detail.enabled case final isOn?)
                      // While it waits it says why, and keeps its stop.
                      NfRow.toggle(
                        title: l10n.enabled,
                        line: detail.isSwitchOff ? l10n.extRowRemoving : null,
                        value: isOn,
                        enabled: detail.canSwitch,
                        onChanged: detail.isSwitchOff
                            ? null
                            : (on) => unawaited(
                                _acts.setEnabled(detail.item.id, on),
                              ),
                        stopId: '$_group.${HubDetail.switchStop}',
                        order: orderOf(HubDetail.switchStop),
                      ),
                    for (final act in detail.others) ...[
                      if (act.kept case final kept?)
                        NfInfoNote(texts.kept(kept)),
                      button(act),
                    ],
                    if (isTv)
                      NfRow(
                        title: texts.about,
                        icon: NfIcons.info,
                        end: NfRowEnd.chevron,
                        onTap: () => _showAbout(isOn: true),
                        stopId: _aboutStop,
                        order: stops.length,
                      )
                    else ...[
                      SizedBox(height: spacing.s8),
                      ...about,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How [note] looks, which is null for an extension that no repository lists.
DetailTone _toneOf(HubNote? note) => switch (note) {
  HubFailed() ||
  HubNotLoading() ||
  HubTestFault() ||
  HubAtWindow(window: ExtensionWindowFailed()) => DetailTone.wrong,
  HubAtSite() => DetailTone.waiting,
  HubPasswordMissing() => DetailTone.locked,
  HubTested(count: 0) => DetailTone.quiet,
  HubTested() ||
  HubSaid(done: HubDone.installed || HubDone.updated) ||
  HubAtWindow(window: ExtensionWindowApplied()) => DetailTone.good,
  _ => DetailTone.quiet,
};

/// One thing that can be done. Under way it is a spinner; what has to wait for
/// that keeps its place among the stops and says what for.
class _ActButton extends StatelessWidget {
  const _ActButton({
    super.key,
    required this.act,
    required this.label,
    required this.shortLabel,
    required this.waitsFor,
    required this.isFirst,
    required this.takesFocus,
    required this.isPaused,
    required this.onPressed,
    required this.stopId,
    required this.order,
  });

  final HubAct act;
  final String label;

  /// The verb alone, for a [label] that names something.
  final String? shortLabel;
  final String? waitsFor;

  /// Whether it is the first thing to do here.
  final bool isFirst;

  /// Whether it takes the focus as it comes, being the first. A TV's panel says
  /// by itself where that goes.
  final bool takesFocus;

  /// Whether it waits for the whole system to be switched on: it is dimmed, and
  /// no stop.
  final bool isPaused;
  final VoidCallback onPressed;
  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context) {
    final whole = switch (waitsFor) {
      final reason? => '$label, $reason',
      null => label,
    };
    return LayoutBuilder(
      builder: (context, box) {
        // A button has one line, which large text or a long name can outgrow:
        // then it is said whole over it, and the button says the verb.
        final short = shortLabel;
        final isLong =
            short != null &&
            NfButton.widthOf(context, label, icon: true) > box.maxWidth;
        final said = isLong ? short : label;
        final button = MergeSemantics(
          child: Semantics(
            liveRegion: act.isBusy,
            child: NfButton(
              label: said,
              semanticLabel: said == whole ? null : whole,
              icon: ExtensionActs.iconOf(act),
              // What stands there always is never what its state asks for.
              style: isFirst && !act.kind.isAside
                  ? NfButtonStyle.filled
                  : act.isDanger
                  ? NfButtonStyle.text
                  : NfButtonStyle.tonal,
              danger: act.isDanger,
              busy: act.isBusy,
              spins: context.nf.device != DeviceClass.tv,
              onPressed: act.isOff || act.nothing != null || isPaused
                  ? null
                  : onPressed,
              focusableWhenOff: !isPaused,
              // Opened by a key or a remote, the detail starts on what its state
              // asks for, and not on Close.
              autofocus: isFirst && takesFocus && !isPaused && focusShows,
              stopId: stopId,
              order: order,
            ),
          ),
        );
        final NfTokens(:colors, :spacing, :typography) = context.nf;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing.s4,
          children: [
            if (isLong)
              ExcludeSemantics(
                child: Text(
                  label,
                  style: typography.label.copyWith(color: colors.text1),
                ),
              ),
            KeyedSubtree(key: const ValueKey('button'), child: button),
          ],
        );
      },
    );
  }
}
