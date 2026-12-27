import 'dart:async' show Timer, scheduleMicrotask;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfIcons,
        NfToast,
        NfToastKind,
        NfToasts,
        showNfAlert;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sync.dart' show SyncDevice;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/common/sync/this_device.dart' show thisDeviceProvider;
import 'package:skystream/features/sync/presentation/add_device_form.dart';
import 'package:skystream/features/sync/presentation/join_form.dart';
import 'package:skystream/features/sync/presentation/server_form.dart';
import 'package:skystream/features/sync/presentation/sync_icons.dart';
import 'package:skystream/features/sync/presentation/sync_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

part 'sync_rows.g.dart';

/// The sync's rows, for the page Backup & sync: they come first there. Without a
/// server there is only the row to enter one.
final List<SettingsGroup> syncGroups = [
  SettingsGroup(
    id: 'default',
    rows: [_switch, _enterCode, _addonsByHand, _server],
  ),
  SettingsGroup(
    id: 'sync-devices',
    title: (l10n) => l10n.syncYourDevices,
    aside: (l10n, scope) =>
        switch (scope.watch(syncProvider.select((sync) => sync.syncedAt))) {
          final at? => l10n.syncSynced(_ago(l10n, scope, at)),
          null => '',
        },
    rowsOf: _devices,
    rows: [_add],
  ),
];

/// Changes twice a minute, for a page that says how long ago something was. Once,
/// as that page opens, the others' news is asked for.
@riverpod
class SyncMinute extends _$SyncMinute {
  @override
  int build() {
    final timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => state = state + 1,
    );
    ref.onDispose(timer.cancel);
    scheduleMicrotask(() {
      if (ref.mounted) ref.read(syncProvider.notifier).look();
    });
    return 0;
  }
}

String _ago(AppLocalizations l10n, SettingsScope scope, DateTime at) {
  scope.watch(syncMinuteProvider);
  return syncAgo(l10n, at, clock.now());
}

bool _isOffered(SettingsScope scope) => scope.watch(syncOfferedProvider);

bool _isOn(SettingsScope scope) =>
    _isOffered(scope) && scope.watch(syncProvider.select((sync) => sync.isOn));

/// Whether this device shares with no other yet.
bool _isAlone(SettingsScope scope) =>
    _isOffered(scope) &&
    scope.watch(syncProvider.select((sync) => sync.others.isEmpty));

/// The switch. How the sync stands is its line, where it needs saying.
final SettingsRow _switch = SwitchRow(
  id: 'backup.sync',
  icon: NfIcons.sync,
  title: (l10n) => l10n.sync,
  searchText: (l10n) => l10n.syncLine,
  shownWhen: _isOffered,
  value: const _IsOn(),
  line: (l10n, scope) =>
      switch (scope.watch(syncProvider.select((sync) => sync.notice))) {
        final notice? => syncNoticeText(l10n, notice),
        null => l10n.syncLine,
      },
  onChanged: (context, ref, isOn) =>
      isOn ? _turnOn(context, ref) : _turnOff(context, ref),
);

/// The switch's value. The row's own press changes it: turning off asks first.
final class _IsOn extends SettingValue<bool> {
  const _IsOn();

  @override
  ProviderListenable<bool> get current =>
      syncProvider.select((sync) => sync.isOn);

  @override
  bool get initial => false;

  @override
  Set<String> get names => const {};

  @override
  Future<void> save(SettingsReader read, bool value) {
    final sync = read(syncProvider.notifier);
    return value ? sync.turnOn() : sync.leave();
  }
}

Future<void> _turnOn(BuildContext context, WidgetRef ref) async {
  final toasts = NfToasts.of(context);
  final l10n = AppLocalizations.of(context)!;
  try {
    await ref.read(syncProvider.notifier).turnOn();
  } on Object {
    // The device's secure store refuses the key.
    toasts.show(NfToast(l10n.syncNotKept, kind: NfToastKind.error));
  }
}

/// Where the sync is to end.
enum _Ends { here, everywhere }

/// Alone it ends without a question: nothing is lost by it.
Future<void> _turnOff(BuildContext context, WidgetRef ref) async {
  final toasts = NfToasts.of(context);
  final l10n = AppLocalizations.of(context)!;
  final sync = ref.read(syncProvider.notifier);
  if (ref.read(syncProvider).others.isEmpty) return sync.leave();
  final ends = await showNfAlert<_Ends>(
    context,
    builder: (context) => NfAlert(
      title: l10n.syncOffTitle,
      body: l10n.syncOffLine,
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfAlert.close(context),
        ),
        NfAlertAction(
          id: 'everywhere',
          label: l10n.syncOffAll,
          role: NfAlertRole.danger,
          onPressed: () => NfAlert.close(context, _Ends.everywhere),
        ),
        NfAlertAction(
          id: 'here',
          label: l10n.syncOffHere,
          role: NfAlertRole.main,
          onPressed: () => NfAlert.close(context, _Ends.here),
        ),
      ],
    ),
  );
  switch (ends) {
    case null:
      return;
    case _Ends.here:
      await sync.leave();
    case _Ends.everywhere:
      if (await sync.endEverywhere()) return;
      toasts.show(NfToast(l10n.syncUnreachable, kind: NfToastKind.error));
  }
}

final SettingsRow _enterCode = ActionRow(
  id: 'backup.sync-code',
  icon: NfIcons.keyboard,
  title: (l10n) => l10n.syncEnter,
  line: (l10n, _) => l10n.syncEnterLine,
  shownWhen: _isAlone,
  opens: true,
  onPressed: (context, _) => showJoinForm(context),
);

/// The add-ons and repositories of other devices whose address may hold a
/// person's key: it isn't synced, so they are named, until the person says that
/// they know.
final SettingsRow _addonsByHand = ActionRow(
  id: 'backup.sync-addons',
  icon: NfIcons.addons,
  title: (l10n) => l10n.syncAddons,
  line: (l10n, scope) => syncNames(
    l10n,
    scope.watch(syncProvider.select((sync) => sync.addonsWithoutAddress)),
  ),
  shownWhen: (scope) =>
      _isOn(scope) &&
      scope.watch(
        syncProvider.select((sync) => sync.addonsWithoutAddress.isNotEmpty),
      ),
  opens: true,
  onPressed: (context, ref) async {
    final l10n = AppLocalizations.of(context)!;
    final names = ref.read(syncProvider).addonsWithoutAddress;
    final isDone = await showNfAlert<bool>(
      context,
      builder: (context) => NfAlert(
        title: l10n.syncAddons,
        body: l10n.syncAddonsBody(l10n.extensions, syncNames(l10n, names)),
        actions: [
          NfAlertAction(
            id: 'close',
            label: l10n.close,
            onPressed: () => NfAlert.close(context),
          ),
          NfAlertAction(
            id: 'done',
            label: l10n.exploreDone,
            role: NfAlertRole.main,
            onPressed: () => NfAlert.close(context, true),
          ),
        ],
      ),
    );
    if (isDone != true) return;
    await ref.read(syncProvider.notifier).addonsAreAdded(names);
  },
);

/// The server that it goes over, and the watch parties with it. It is there in every
/// build: with one of a person's own, an app without SkyStream's has both too.
final SettingsRow _server = ActionRow(
  id: 'backup.sync-server',
  icon: NfIcons.server,
  title: (l10n) => l10n.server,
  line: (l10n, scope) => serverLine(
    l10n,
    scope.watch(serverInUseProvider),
    ours: scope.watch(skyStreamServerProvider),
  ),
  searchText: (l10n) => l10n.serverUse,
  opens: true,
  writes: const {'sync_server'},
  onPressed: (context, _) => showServerForm(context),
);

/// This device and the others.
List<SettingsRow> _devices(SettingsScope scope) {
  if (!_isOn(scope)) return const [];
  final others = scope.watch(syncProvider.select((sync) => sync.others));
  final me = scope.watch(thisDeviceProvider).value;
  return [
    if (me != null)
      FactRow(
        id: 'backup.sync-here',
        icon: syncDeviceIcon(me.kind),
        title: (l10n) => syncDeviceName(l10n, me.name, me.kind),
        value: (l10n, _) => l10n.syncThisDevice,
        valueAtEnd: true,
      ),
    for (final device in others)
      FactRow(
        id: _rowOf(device),
        icon: syncDeviceIcon(device.kind),
        title: (l10n) => syncDeviceName(l10n, device.name, device.kind),
        value: (l10n, scope) => switch (device.seenAt) {
          final at? => _ago(l10n, scope, at),
          null => '',
        },
        valueAtEnd: true,
      ),
  ];
}

/// The id of a [device]'s row, in the letters that a row's id may have. It is
/// chance, and says nothing of the device.
String _rowOf(SyncDevice device) =>
    'backup.sync-device-'
    '${[for (final unit in device.id.codeUnits) unit.toRadixString(16)].join()}';

/// The way to add a device.
final SettingsRow _add = ActionRow(
  id: 'backup.sync-add',
  icon: NfIcons.add,
  title: (l10n) => l10n.syncAdd,
  line: (l10n, _) => l10n.syncAddLine,
  shownWhen: _isOn,
  opens: true,
  onPressed: (context, _) => showAddDevice(context),
);
