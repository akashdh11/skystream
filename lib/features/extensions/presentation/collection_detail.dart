import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart' show ShelfRepository;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubName;
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_menu.dart'
    show isPageOnTop;
import 'package:skystream/features/extensions/presentation/fault_text.dart'
    show githubProxyOn;
import 'package:skystream/features/extensions/presentation/hub_opens.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/features/extensions/presentation/open_sides.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the detail of [row], a collection, over the hub's page (6C-R11): what
/// it follows, which repositories it brought, what is wrong with its list, and
/// "Stop following". It has no page: its repositories stand on the hub as any
/// other does. Completes as it closes.
///
/// Its stops are the group `settings-<system>-detail`, as an extension's
/// detail's: `.close`, `.way`, `.refresh` and `.stop`, and on a TV `.about`, which
/// opens what the collection is as a step inside.
Future<void> showCollectionDetail(
  BuildContext context, {
  required HubSystem hub,
  required HubRepositoryRow row,
}) async {
  if (!isPageOnTop(context)) return;
  Widget detail(BuildContext _) => CollectionDetail(hub: hub, row: row);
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

/// What stands on a collection's detail ([showCollectionDetail]).
class CollectionDetail extends ConsumerStatefulWidget {
  const CollectionDetail({super.key, required this.hub, required this.row});

  final HubSystem hub;

  /// The collection as it was when the detail was opened.
  final HubRepositoryRow row;

  @override
  ConsumerState<CollectionDetail> createState() => _CollectionDetailState();
}

class _CollectionDetailState extends ConsumerState<CollectionDetail> {
  /// As it was last on the hub: it stays on the detail when it goes from there.
  late HubRepositoryRow _row = widget.row;

  String get _group => 'settings-${widget.hub.system.name}-detail';

  /// Whether a TV's panel shows what the collection is, in place of what can be
  /// done with it: under the last stop no arrow would get to that.
  bool _isAbout = false;

  String get _aboutStop => '$_group.about';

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

  HubRepositoryRow? _find(HubRows rows) {
    for (final row
        in rows.section(HubSectionKind.collections)?.rows ?? const <HubRow>[]) {
      if (row.key == widget.row.key) return row as HubRepositoryRow;
    }
    return null;
  }

  Future<void> _stop(BuildContext context) async {
    final isGone = await HubOpens(context, ref, widget.hub).remove(_row);
    // Back can have closed it meanwhile, and a pop would close what is under it.
    if (isGone && context.mounted && isPageOnTop(context)) {
      Navigator.of(context).pop();
    }
  }

  void _press(BuildContext context) {
    final opens = HubOpens(context, ref, widget.hub);
    if (_row.control case HubWay(way: FaultWay.network)) {
      Navigator.of(context).pop();
    }
    opens.control(_row);
  }

  @override
  Widget build(BuildContext context) {
    final provider = hubControllerProvider(widget.hub);
    final row = _row =
        ref.watch(provider.select((state) => _find(state.rows))) ?? _row;
    final isSafeStart = ref.watch(
      provider.select((state) => state.isSafeStart),
    );
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, widget.hub);
    final offersProxy = !ref.watch(githubProxyOn);
    // By its words, which most minutes don't change.
    final line = ref.watch(
      hubMinuteProvider.select((now) => texts.repositoryLine(row, now)),
    );
    final brought = ref.watch(
      extensionShelfProvider(widget.hub.system).select(
        (shelf) => _Names([
          for (final one
              in shelf.value?.repositories ?? const <ShelfRepository>[])
            if (one.from != null &&
                one.from == (row.name.name ?? row.name.host))
              HubName.of(one).shown ?? l10n.repositoryGeneric,
        ]),
      ),
    );
    // The shelf names one collection for each repository: with a second one that
    // lists it too, nobody can say what is missing of either.
    final isOnly = ref.watch(
      extensionShelfProvider(widget.hub.system).select(
        (shelf) =>
            (shelf.value?.repositories ?? const <ShelfRepository>[])
                .where((one) => one.follows != null)
                .length <
            2,
      ),
    );
    final tokens = context.nf;
    final NfTokens(:colors, :spacing, :typography) = tokens;
    final quiet = typography.label.copyWith(
      fontWeight: FontWeight.w400,
      color: colors.text2,
    );
    final description = row.description?.trim() ?? '';
    final way = isSafeStart || row.control is HubBusy
        ? null
        : texts.control(row)?.label;
    final isBusy = row.control is HubBusy;
    final isTv = tokens.device == DeviceClass.tv;
    final about = <Widget>[
      if (description.isNotEmpty) ...[
        SizedBox(height: spacing.s8),
        Text(
          texts.named(description),
          style: typography.body.copyWith(color: colors.text2),
        ),
      ],
      // Nobody knows yet what a list brings that wasn't read.
      if (row.lists != null) ...[
        SizedBox(height: spacing.s8),
        Semantics(
          container: true,
          header: true,
          headingLevel: 2,
          child: Text(
            brought.all.isEmpty
                ? l10n.extCollectionBroughtNone
                : l10n.extCollectionBrought,
            style: typography.label.copyWith(color: colors.text2),
          ),
        ),
        for (final name in brought.all)
          Text(
            texts.named(name),
            style: typography.body.copyWith(color: colors.text1),
          ),
        if (row.lists! - brought.all.length case final missing
            when isOnly && missing > 0 && brought.all.isNotEmpty)
          Text(
            l10n.extCollectionMissing(missing),
            style: typography.body.copyWith(color: colors.text2),
          ),
      ],
    ];
    if (isTv && _isAbout) {
      return HubTvStep(
        title: l10n.about,
        name: texts.named(texts.nameOf(row)),
        stopId: '$_aboutStop.text',
        onBack: () => _showAbout(isOn: false),
        children: about,
      );
    }
    return FocusGroup(
      id: _group,
      kind: FocusGroupKind.list,
      // Not on Close, which stands first.
      entryStopId: switch (null) {
        _ when !isTv => null,
        _ when way != null => '$_group.way',
        _ when row.isFaded => _aboutStop,
        _ when isSafeStart => '$_group.stop',
        _ => '$_group.refresh',
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: spacing.s12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.s4,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      headingLevel: 1,
                      namesRoute: true,
                      child: Text(
                        texts.named(texts.nameOf(row)),
                        style: typography.titleM.copyWith(color: colors.text1),
                      ),
                    ),
                    if (row.name.place case final place?
                        when place != row.name.shown)
                      Text(texts.named(place), style: quiet),
                    Semantics(
                      liveRegion: isBusy,
                      child: Text(line, style: quiet),
                    ),
                  ],
                ),
              ),
              NfIconButton(
                icon: NfIcons.close,
                tooltip: l10n.close,
                onPressed: () => Navigator.of(context).pop(),
                stopId: '$_group.close',
                order: 0,
              ),
            ],
          ),
          Flexible(
            child: ClipRect(
              clipper: const OpenSides(),
              child: SingleChildScrollView(
                key: PageStorageKey<String>('$_group-collection'),
                clipBehavior: Clip.none,
                padding: EdgeInsets.only(top: spacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing.s8,
                  children: [
                    if (isSafeStart) NfInfoNote(l10n.extensionsOffThisLaunch),
                    if (texts.listFault(row, githubProxy: offersProxy)
                        case final reason?)
                      NfInfoNote(reason, icon: NfIcons.alert),
                    if (way != null)
                      NfButton(
                        label: way,
                        style: NfButtonStyle.filled,
                        onPressed: () => _press(context),
                        stopId: '$_group.way',
                        order: 1,
                      ),
                    if (!isSafeStart && !row.isFaded)
                      NfButton(
                        label: l10n.refreshRepository,
                        icon: NfIcons.refresh,
                        busy: isBusy,
                        onPressed: () =>
                            HubOpens(context, ref, widget.hub).refresh(row),
                        stopId: '$_group.refresh',
                        order: 2,
                      ),
                    if (!row.isFaded)
                      NfButton(
                        label: l10n.extStopFollowing,
                        danger: true,
                        onPressed: () => unawaited(_stop(context)),
                        stopId: '$_group.stop',
                        order: 3,
                      ),
                    if (!isTv)
                      ...about
                    else if (about.isNotEmpty)
                      NfRow(
                        title: l10n.about,
                        icon: NfIcons.info,
                        end: NfRowEnd.chevron,
                        onTap: () => _showAbout(isOn: true),
                        stopId: _aboutStop,
                        order: 4,
                      ),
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

/// The names of the repositories a collection brought, compared by what they are:
/// a step of the shelf that changes none of them builds nothing.
@immutable
final class _Names {
  const _Names(this.all);

  final List<String> all;

  @override
  bool operator ==(Object other) =>
      other is _Names && all.join('\n') == other.all.join('\n');

  @override
  int get hashCode => all.join('\n').hashCode;
}
