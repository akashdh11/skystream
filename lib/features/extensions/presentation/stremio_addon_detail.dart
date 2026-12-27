import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show publicHostOf;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/settings/settings.dart' show PrefValue;
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubControllerProvider, hubMinuteProvider;
import 'package:skystream/features/extensions/application/repository_host.dart'
    show repositoryHostOf;
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_detail.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/detail_parts.dart';
import 'package:skystream/features/extensions/presentation/extension_menu.dart'
    show isPageOnTop;
import 'package:skystream/features/extensions/presentation/hub_row.dart'
    show monogramOf;
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/features/extensions/presentation/open_sides.dart';
import 'package:skystream/features/extensions/presentation/stremio_acts.dart';
import 'package:skystream/features/extensions/presentation/stremio_row.dart'
    show stremioPictureOf;
import 'package:skystream/features/extensions/presentation/stremio_texts.dart';
import 'package:skystream/features/settings/settings.dart' show settingSaver;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the detail of the add-on with the token [token] over Stremio's page: a
/// sheet on a phone, a side sheet on a tablet and a desktop, a panel on a TV. It
/// completes as that closes.
///
/// One of Discover's turns into one of the person's as it is added, and one that
/// is removed offers to add it again: the detail stays open through both. Its
/// stops are the group `settings-stremio-detail` with [StremioDetail.stops].
Future<void> showStremioDetail(
  BuildContext context, {
  required String token,
}) async {
  if (!isPageOnTop(context)) return;
  Widget detail(BuildContext _) => _Detail(token: token);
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
}

/// **The focus stays on what was pressed**, also through a move, which the list
/// behind follows (6G-R11): only when that stop goes, or can't be pressed any
/// more, the one that [StremioDetail.stopAfter] names takes it.
///
/// **On a TV** the panel ends in "About this add-on", a step inside: under the
/// last stop no arrow would get to a text. Where the add-on is set up a sentence
/// says, with the host and no address (6G-R10).
class _Detail extends ConsumerStatefulWidget {
  const _Detail({required this.token});

  final String token;

  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  static const String _group = 'settings-stremio-detail';
  static const String _aboutStop = '$_group.about',
      _aboutText = '$_group.about.text';

  /// Kept as the sheet leaves, when the page has gone already.
  StremioDetail? _detail;

  /// The add-on it shows. One of Discover's is the person's own from the moment it
  /// is there, and stays that one when they remove it here.
  late String _token = widget.token;

  /// What it said as it opened: a screen reader says by itself what comes later.
  StremioNote? _firstNote;

  /// The logo that couldn't be fetched.
  String? _failedIcon;

  /// Whether a TV's panel shows what the add-on is, in place of what can be done
  /// with it.
  bool _isAbout = false;

  late final bool _onTv = context.nf.device == DeviceClass.tv;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_detail != null) return;
    ref.listenManual<StremioDetail?>(
      stremioPageControllerProvider.select(
        (page) => stremioDetailOf(
          page.rows,
          page.works,
          _token,
          opensSites: !_onTv,
          isSafeStart: _isSafeStart,
        ),
      ),
      _follow,
      fireImmediately: true,
    );
    _firstNote = _detail?.row?.note;
  }

  /// It is so for the whole launch.
  late final bool _isSafeStart = ref
      .read(hubControllerProvider(HubSystem.stremio))
      .isSafeStart;

  void _follow(StremioDetail? _, StremioDetail? now) {
    final before = _detail;
    if (now == null || now == before) return;
    _token = now.token;
    if (before == null) {
      _detail = now;
      return;
    }
    _handOn(before, now);
    setState(() => _detail = now);
  }

  void _handOn(StremioDetail before, StremioDetail now) {
    if (!focusShowsIn<_DetailState>(this)) return;
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    if (stop == null ||
        !stop.startsWith('$_group.') ||
        stop == _aboutStop ||
        stop == _aboutText) {
      return;
    }
    final id = stop.substring(_group.length + 1);
    if (now.stops.contains(id)) return;
    _focus('$_group.${now.stopAfter(id, before)}');
  }

  void _focus(String stop) => afterFrameFocus(() {
    if (!mounted) return;
    FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);
  });

  void _showAbout({required bool isOn}) {
    if (_isAbout == isOn) return;
    setState(() => _isAbout = isOn);
    // The text takes the focus as it comes.
    if (!isOn) _focus(_aboutStop);
  }

  void _press(StremioDetail detail, StremioAct act) =>
      unawaited(StremioActs(context, ref).act(context, detail, act));

  /// Where [detail]'s add-on is, without what looks like a key.
  static String? _hostOf(StremioDetail detail) {
    if (detail.row case final row?) return row.host;
    final host = repositoryHostOf(detail.entry!.transportUrl);
    return host.isEmpty ? null : publicHostOf(host);
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    if (detail == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final texts = StremioTexts(l10n);
    final spacing = context.nf.spacing;
    final item = detail.item;
    final name = stremioNameOf(l10n, detail);
    final host = _hostOf(detail);
    final description = texts.about(item);
    final about = [
      NfFactList(texts.facts(detail, host: host)),
      if (description.isNotEmpty) ...[
        SizedBox(height: spacing.s8),
        DetailWords(description),
      ],
    ];
    if (_onTv && _isAbout) {
      return HubTvStep(
        title: l10n.extAddonAbout,
        name: texts.named(name),
        stopId: _aboutText,
        onBack: () => _showAbout(isOn: false),
        children: about,
      );
    }
    final stops = detail.stops;
    int orderOf(String id) => stops.indexOf(id);
    Widget button(StremioAct act, {bool isFirst = false}) => _ActButton(
      key: ValueKey<String>(act.id),
      act: act,
      label: texts.act(act),
      name: name,
      isFirst: isFirst,
      onPressed: () => _press(detail, act),
      stopId: '$_group.${act.id}',
      order: act.isOff ? null : orderOf(act.id),
    );
    final said = ref.watch(
      hubMinuteProvider.select((now) => texts.state(detail, now)),
    );
    final note = detail.row?.note;
    return FocusGroup(
      id: _group,
      kind: FocusGroupKind.list,
      // Not on Close, which stands first.
      entryStopId: !_onTv
          ? null
          : switch (stops.elementAtOrNull(1)) {
              final first? => '$_group.$first',
              null => _aboutStop,
            },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailHeader(
            called: texts.named(name),
            version: switch (item?.version) {
              final version? => texts.named(HubTexts.versionOf(version)),
              null => null,
            },
            monogram: monogramOf(name),
            picture: stremioPictureOf(
              item,
              failed: _failedIcon,
              onFailed: (icon) => setState(() => _failedIcon = icon),
            ),
            closeLabel: l10n.close,
            closeStop: '$_group.${StremioDetail.closeStop}',
          ),
          Flexible(
            child: ClipRect(
              clipper: const OpenSides(),
              child: SingleChildScrollView(
                key: const PageStorageKey<String>(_group),
                clipBehavior: Clip.none,
                padding: EdgeInsets.only(top: spacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing.s8,
                  children: [
                    if (_isSafeStart) NfInfoNote(l10n.extensionsOffThisLaunch),
                    if (said case (:final title, :final more))
                      DetailState(
                        title: title,
                        more: more,
                        tone: _toneOf(detail),
                        isNews: detail.failed != null || note != _firstNote,
                      ),
                    if (detail.place case final place?)
                      Text(
                        texts.priority(place),
                        key: const ValueKey<String>('$_group.priority'),
                        style: context.nf.typography.label.copyWith(
                          color: context.nf.colors.text2,
                        ),
                      ),
                    if (_onTv && detail.isConfigurable && host != null)
                      NfInfoNote(
                        l10n.extAddonSetUpElsewhere(texts.named(host)),
                      ),
                    for (final (at, act) in detail.own.indexed)
                      button(act, isFirst: at == 0),
                    if (detail.isOn case final isOn?)
                      NfRow.toggle(
                        title: l10n.enabled,
                        value: isOn,
                        onChanged: (on) => unawaited(
                          StremioActs(
                            context,
                            ref,
                          ).switchTo(detail.row!, on: on),
                        ),
                        stopId: '$_group.${StremioDetail.switchStop}',
                        order: orderOf(StremioDetail.switchStop),
                      ),
                    for (final act in detail.others) button(act),
                    if (detail.canHelp)
                      _HelpsRow(
                        stopId: '$_group.${StremioDetail.helpsStop}',
                        order: orderOf(StremioDetail.helpsStop),
                      ),
                    if (_onTv)
                      NfRow(
                        title: l10n.extAddonAbout,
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

  static DetailTone _toneOf(StremioDetail detail) {
    if (detail.failed != null) return DetailTone.wrong;
    return switch (detail.row?.note) {
      StremioNoAnswer() => DetailTone.wrong,
      StremioAtSite() || StremioNeedsSetup() => DetailTone.waiting,
      StremioAnswered() => DetailTone.good,
      _ => DetailTone.quiet,
    };
  }
}

/// Cinemeta's second switch: whether it gives the other add-ons details and search
/// (6G-R7).
class _HelpsRow extends ConsumerWidget {
  const _HelpsRow({required this.stopId, required this.order});

  final String stopId;
  final int order;

  static const PrefValue<bool> _helps = PrefValue(
    PrefKeys.stremioCinemetaHelps,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return NfRow.toggle(
      title: l10n.extAddonHelps,
      line: l10n.extAddonHelpsLine,
      value: ref.watch(_helps.shown),
      onChanged: settingSaver(context, _helps, rowId: 'stremio.helps'),
      stopId: stopId,
      order: order,
    );
  }
}

/// One thing that can be done. Under way it is a spinner; at an end of the order
/// it is dimmed, and no stop.
class _ActButton extends StatelessWidget {
  const _ActButton({
    super.key,
    required this.act,
    required this.label,
    required this.name,
    required this.isFirst,
    required this.onPressed,
    required this.stopId,
    required this.order,
  });

  final StremioAct act;
  final String label;

  /// What the add-on is called, which a screen reader says with the word.
  final String name;

  /// Whether it is the one thing its state asks for.
  final bool isFirst;
  final VoidCallback onPressed;
  final String stopId;
  final int? order;

  @override
  Widget build(BuildContext context) {
    final isTv = context.nf.device == DeviceClass.tv;
    final isDanger = act.kind == StremioActKind.remove;
    return MergeSemantics(
      child: Semantics(
        liveRegion: act.isBusy,
        child: NfButton(
          label: label,
          semanticLabel: '$label, $name',
          icon: StremioActs.iconOf(act.kind),
          style: isFirst
              ? NfButtonStyle.filled
              : isDanger
              ? NfButtonStyle.text
              : NfButtonStyle.tonal,
          danger: isDanger,
          busy: act.isBusy,
          spins: !isTv,
          onPressed: act.isOff ? null : onPressed,
          // Opened by a key, the detail starts on what its state asks for, and
          // not on Close. A TV's panel says by itself where that goes.
          autofocus: isFirst && !isTv && !act.isOff && focusShows,
          stopId: stopId,
          order: order,
        ),
      ),
    );
  }
}
