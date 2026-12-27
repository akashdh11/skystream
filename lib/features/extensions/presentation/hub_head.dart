import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/settings/settings.dart'
    show PrefValue, SettingsBodyLink, SettingsBodyPlace, SettingsPageHead;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_pages.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/repository_page.dart';
import 'package:skystream/features/settings/settings.dart' show settingSaver;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Whether the header over an extension page has room for a system's switch and
/// for "Add repository" in words.
bool hubHeadIsWide(BuildContext context) =>
    FormFactor.of(context).windowSize.width >= 900;

/// What the header over the extension pages of [hub] has beside the name (owner,
/// 26 December 2026: "add repo should come at the top"): how its extensions
/// stand, its switch, the search, "Check for updates" and "Add repository". Over
/// a page that stands in the hub's place it has that page's search and menu.
///
/// What it watches builds the header alone. A button reaches the page through
/// [SettingsBodyPlace.link] as it is pressed.
SettingsPageHead hubHead(BuildContext context, WidgetRef ref, HubSystem hub) {
  final SettingsBodyPlace(:page, :isBeside, :link) = SettingsBodyPlace.of(
    context,
  );
  final acts = HubHeadActs(link);
  return page == null || isBeside
      ? _hubHead(context, ref, hub, acts, isBeside: isBeside)
      : _pageHead(context, ref, hub, acts, page);
}

/// What the header's buttons ask of the page, once it is there.
final class HubHeadActs {
  const HubHeadActs(this._link);

  final SettingsBodyLink? _link;

  HubPagesState? get _pages => _link?.page as HubPagesState?;

  void search() => _pages?.search();
  void add() => _pages?.add();
  void options(BuildContext button) => _pages?.options(button);
}

SettingsPageHead _hubHead(
  BuildContext context,
  WidgetRef ref,
  HubSystem hub,
  HubHeadActs acts, {
  required bool isBeside,
}) {
  final provider = hubControllerProvider(hub);
  final (
    :status,
    :isReading,
    :canSearch,
    :count,
    :canCheck,
    :isChecking,
    :canAdd,
  ) = ref.watch(
    provider.select(
      (state) => (
        status: state.status,
        isReading: state.hub.isReading && !state.hasFailed,
        // Its place from the first frame on: a narrow header's name has less
        // room beside it, and would be laid out anew as the lists come.
        canSearch:
            !state.hasFailed && (state.searchable > 0 || state.hub.isReading),
        count: state.searchable,
        canCheck: state.canCheck && !state.hasFailed,
        isChecking: state.isChecking,
        canAdd: !state.isSafeStart,
      ),
    ),
  );
  final l10n = AppLocalizations.of(context)!;
  final texts = HubTexts.of(l10n, hub);
  final group = 'settings-${hub.system.name}';
  final isWide = hubHeadIsWide(context);
  return SettingsPageHead(
    line: switch (status) {
      // The page says it, with more room.
      HubSafeStart() => null,
      _ when !isWide && !isBeside => null,
      // Its place while the lists are read, so that nothing moves as the words
      // come. With nothing added there are none, and the buttons stand in line
      // with the name.
      null => isReading ? '\u00A0' : null,
      final status => ref.watch(
        // The words alone, so a minute that changes none of them draws nothing.
        hubMinuteProvider.select((now) {
          final said = texts.status(status, now);
          return [said.text, ?said.when].join(' · ');
        }),
      ),
    },
    beside: switch (hub.switched) {
      final switched? when isWide => HubSystemSwitch(
        hub: hub,
        switched: switched,
        stopId: '$group.switch',
      ),
      _ => null,
    },
    end: [
      if (canSearch)
        NfPageHeaderPart.iconButton(
          NfIconButton(
            key: const ValueKey<String>('find'),
            icon: NfIcons.search,
            tooltip: count == 0 ? l10n.search : texts.searchHint(count),
            style: NfIconButtonStyle.floating,
            onPressed: count == 0 ? null : acts.search,
            stopId: '$group.find',
          ),
        ),
      // A narrow window has it over the rows, beside how they stand.
      if (canCheck && isWide)
        NfPageHeaderPart.iconButton(
          _CheckButton(hub: hub, stopId: '$group.check', isBusy: isChecking),
        ),
      if (canAdd)
        isWide
            ? NfPageHeaderPart(
                NfButton(
                  key: const ValueKey<String>('add'),
                  label: l10n.extAddRepository,
                  icon: NfIcons.add,
                  style: NfButtonStyle.filled,
                  onPressed: acts.add,
                  stopId: '$group.add-new',
                ),
              )
            : NfPageHeaderPart.iconButton(
                NfIconButton(
                  key: const ValueKey<String>('add'),
                  icon: NfIcons.add,
                  tooltip: l10n.extAddRepository,
                  style: NfIconButtonStyle.filled,
                  onPressed: acts.add,
                  stopId: '$group.add-new',
                ),
              ),
    ],
  );
}

SettingsPageHead _pageHead(
  BuildContext context,
  WidgetRef ref,
  HubSystem hub,
  HubHeadActs acts,
  String token,
) {
  final isInstalled = token == RepositoryPage.installed;
  final (:count, :canSearch, :canCheck, :isChecking, :isThere) = ref.watch(
    hubControllerProvider(hub).select((state) {
      final page = state.repository?.token == token ? state.repository : null;
      final count = page?.listed ?? 0;
      return (
        count: count,
        canSearch: count >= RepositoryPage.searchFrom,
        canCheck: state.canCheck,
        isChecking: state.isChecking,
        isThere: page?.row != null,
      );
    }),
  );
  final l10n = AppLocalizations.of(context)!;
  final group = 'settings-${hub.system.name}-$token';
  return SettingsPageHead(
    end: [
      if (canSearch)
        NfPageHeaderPart.iconButton(
          NfIconButton(
            key: const ValueKey<String>('find'),
            icon: NfIcons.search,
            tooltip: HubTexts.of(l10n, hub).searchHint(count),
            style: NfIconButtonStyle.floating,
            onPressed: acts.search,
            stopId: '$group.find',
          ),
        ),
      if (isInstalled && canCheck)
        NfPageHeaderPart.iconButton(
          _CheckButton(hub: hub, stopId: '$group.check', isBusy: isChecking),
        ),
      if (!isInstalled && isThere)
        NfPageHeaderPart.iconButton(
          Builder(
            key: const ValueKey<String>('options'),
            builder: (button) => NfIconButton(
              icon: NfIcons.more,
              tooltip: l10n.moreOptions,
              style: NfIconButtonStyle.floating,
              onPressed: () => acts.options(button),
              stopId: '$group.options',
            ),
          ),
        ),
    ],
  );
}

/// "Check for updates", which turns while the person's check runs.
class _CheckButton extends ConsumerWidget {
  const _CheckButton({
    required this.hub,
    required this.stopId,
    required this.isBusy,
  }) : super(key: const ValueKey<String>('check'));

  final HubSystem hub;
  final String stopId;
  final bool isBusy;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NfIconButton(
    icon: NfIcons.refresh,
    tooltip: AppLocalizations.of(context)!.checkForUpdates,
    style: NfIconButtonStyle.floating,
    busy: isBusy,
    onPressed: () =>
        unawaited(ref.read(hubControllerProvider(hub).notifier).check()),
    stopId: stopId,
  );
}

/// The switch of a whole system beside its name. It shows what was pressed at
/// once, and says so when that can't be kept, as every row of Settings does.
class HubSystemSwitch extends ConsumerWidget {
  const HubSystemSwitch({
    super.key,
    required this.hub,
    required this.switched,
    required this.stopId,
  });

  final HubSystem hub;
  final PrefValue<bool> switched;
  final String stopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOn = ref.watch(switched.shown);
    return NfSwitchButton(
      name: HubTexts.of(
        AppLocalizations.of(context)!,
        hub,
      ).systemSwitch(isOn: isOn).title,
      value: isOn,
      onChanged: settingSaver(
        context,
        switched,
        rowId: '${hub.system.name}.switch',
      ),
      stopId: stopId,
    );
  }
}
