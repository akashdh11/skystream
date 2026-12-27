import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show AppNavigator, ExtensionId, SettingsPage;
import 'package:sky_extensions/sky_extensions.dart' show CatalogError;
import 'package:skystream/common/extensions/extension_windows.dart'
    show ExtensionWindowFailed;
import 'package:skystream/common/links/open_link.dart' show openLink;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show openWifiSignIn;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a person asks of an extension on an extension system's pages: by its
/// row's control, its menu and its detail (plan 6C-7). It asks first where
/// something is replaced or goes, does it, and says how it ended.
///
/// Made where it is asked for. What it needs it takes then: the work goes on
/// when the page has gone, and **its end is told in a toast only then** (6C-R14);
/// while the page shows the rows, they say it.
final class ExtensionActs {
  /// For a widget below the app's toasts, [context]'s.
  ExtensionActs(BuildContext context, WidgetRef ref, this.hub)
    : _l10n = AppLocalizations.of(context)!,
      _toasts = NfToasts.of(context),
      _controller = ref.read(hubControllerProvider(hub).notifier),
      _works = ref.read(hubWorksProvider(hub.system).notifier),
      _navigator = ref.read(appNavigatorProvider),
      _ref = ref;

  final HubSystem hub;
  final WidgetRef _ref;
  final AppLocalizations _l10n;
  final NfToasts _toasts;
  final HubController _controller;
  final HubWorks _works;
  final AppNavigator _navigator;

  late final HubTexts _texts = HubTexts.of(_l10n, hub);

  /// What [row]'s own control does.
  Future<void> control(BuildContext context, HubExtensionRow row) async {
    switch (row.control) {
      case HubWay(way: FaultWay.network):
        _controller.touched();
        _navigator.openSettings(SettingsPage.network);
      case HubWay(way: FaultWay.signIn):
        _controller.touched();
        await openWifiSignIn(context, _ref);
      case HubInstall(copy: true, :final from):
        _controller.touched();
        final detail = await _controller.detailOf(row);
        // A second press while that was read asks nothing more.
        if (!context.mounted || !isPageOnTop(context)) return;
        final copy = _copyIn(detail, from);
        if (copy == null) return _sayNotListed(row);
        if (!await _agreesToSwap(context, detail, copy)) return;
        _tell(
          await _controller.install(row, from: from, version: copy.version),
          row,
        );
      case HubSettings():
        await _openSettings(context, row);
      default:
        _tell(await _controller.press(row), row);
    }
  }

  /// The repository that the button named lists [row]'s extension no more: the
  /// row that could say it has gone, or is about to.
  void _sayNotListed(HubExtensionRow row) => _toasts.show(
    NfToast(
      _l10n.catalogErrorNotListed,
      title: _l10n.extToastInstallFailed(_texts.named(row.item.name)),
      kind: NfToastKind.error,
    ),
  );

  static HubCopy? _copyIn(HubDetail detail, String from) {
    for (final copy in detail.alsoIn) {
      if (copy.source.token == from) return copy;
    }
    return null;
  }

  /// [row]'s menu: what its detail offers, but for what needs a system that is
  /// switched off. Beside the pointer when it came from one, [at].
  ///
  /// [githubProxy] as in [namesGithubProxy].
  Future<void> menu(
    BuildContext context,
    HubExtensionRow row, {
    Offset? at,
    bool githubProxy = false,
  }) async {
    _controller.touched();
    final detail = await _controller.detailOf(row);
    // Under way, there is nothing to ask of it.
    if (!context.mounted || detail.isAtWork || !isPageOnTop(context)) return;
    final before = FocusManager.instance.primaryFocus;
    final over = Navigator.of(context, rootNavigator: true).context;
    // It stands over a row, and says no more than that of what the extension wrote
    // itself.
    final state = _texts.state(
      detail,
      githubProxy: githubProxy,
      quotes: hub.quotes,
    );
    final lines = [
      ?switch (state) {
        (:final title, :final more?) => '$title. $more',
        (:final title, more: null) => title,
        null => null,
      },
      if (detail.isInstalled && hub.hasForm)
        ?providersOffText(_ref, _l10n, detail.item.id),
    ];
    final id = detail.item.id;
    final isOff = _ref.read(hubControllerProvider(hub)).isOff;
    List<NfMenuAction<VoidCallback>> linesOf(List<HubAct> acts) => [
      for (final act in acts)
        if (act.nothing == null &&
            !act.isOff &&
            (!isOff || !act.kind.needsSystem))
          _line(context, over, detail, act, before),
    ];
    final actions = [
      ...linesOf(detail.own),
      if (detail.enabled case final isOn? when detail.canSwitch)
        NfMenuAction(
          label: isOn ? _l10n.switchOff : _l10n.switchOn,
          value: () => unawaited(setEnabled(id, !isOn)),
          icon: isOn ? Icons.toggle_off_outlined : Icons.toggle_on_outlined,
        ),
      ...linesOf(detail.others),
    ];
    // One that isn't installed has nothing to offer while the system is off.
    if (actions.isEmpty) return;
    final act = await showNfMenu<VoidCallback>(
      context,
      title: _texts.named(detail.item.name),
      subtitle: lines.isEmpty ? null : lines.join('\n'),
      at: at,
      actions: actions,
    );
    act?.call();
  }

  /// The row under the menu may be another one by the time a line is pressed: a
  /// window was dragged from two halves to one. What it does stands [over] the page
  /// then.
  NfMenuAction<VoidCallback> _line(
    BuildContext context,
    BuildContext over,
    HubDetail detail,
    HubAct act,
    FocusNode? before,
  ) => NfMenuAction(
    label: _texts.act(act, detail),
    value: () {
      final at = context.mounted ? context : over;
      if (at.mounted) unawaited(this.act(at, detail, act, backTo: before));
    },
    icon: iconOf(act),
    danger: act.isDanger,
  );

  /// Does [act] of [detail]. What it asks first it asks over [context], and what
  /// it opens stands there too; from a menu, that gives the focus back to what
  /// had it before the menu, [backTo].
  Future<void> act(
    BuildContext context,
    HubDetail detail,
    HubAct act, {
    FocusNode? backTo,
  }) async {
    if (act.isBusy || act.isOff || act.nothing != null) return;
    final row = detail.row;
    if (act.isCancel) return _controller.cancelWindow(row.item.id);
    if (act.kind == HubActKind.settings) {
      return _openSettings(context, row, backTo: backTo);
    }
    if (act.kind == HubActKind.support) {
      return _openWindow(row, messages: true);
    }
    if (act.kind == HubActKind.link) {
      final address = _controller.linkOf(row.item.id, shown: act.host);
      return address == null ? null : openLink(context, address);
    }
    if (act.kind == HubActKind.signIn) return openWifiSignIn(context, _ref);
    var now = detail;
    if (act.kind == HubActKind.installFrom && detail.isInstalled) {
      // Whose its settings are may not have been read yet as [detail] came. A
      // second press meanwhile asks nothing more.
      now = await _controller.detailOf(row);
      if (!context.mounted || !isPageOnTop(context)) return;
    }
    final agrees = await switch (act.kind) {
      HubActKind.installFrom when now.isInstalled || now.isRemoved =>
        _agreesToSwap(context, now, act.from!),
      HubActKind.remove => _agreesToRemove(context, row),
      HubActKind.forget => _agreesToForget(context, row),
      HubActKind.useKept => _agreesToUseKept(context, row, act.kept!),
      _ => Future.value(true),
    };
    if (!agrees) return;
    Future<HubWork?> install() => _controller.install(
      row,
      from: act.from!.source.token,
      version: act.from!.version,
    );
    final end = switch (act.kind) {
      HubActKind.settings ||
      HubActKind.support ||
      HubActKind.link ||
      HubActKind.signIn => null,
      HubActKind.network => _openNetwork(),
      HubActKind.verify || HubActKind.browser => await _controller.press(row),
      HubActKind.test => await _test(row.item.id),
      HubActKind.stopTest => _stopTest(row.item.id),
      HubActKind.again => await _controller.again(row, act.way!),
      HubActKind.install ||
      HubActKind.update ||
      HubActKind.installFrom => await install(),
      HubActKind.remove => await _controller.remove(row.item.id),
      HubActKind.forget => await _forget(row),
      HubActKind.useKept => await _useKept(row, act.kept!),
    };
    _tell(end, row);
  }

  /// Its row says what it gave, and nothing else does: whoever leaves ends it.
  Future<HubWork?> _test(ExtensionId id) async {
    await _controller.test(id);
    return null;
  }

  HubWork? _stopTest(ExtensionId id) {
    _controller.stopTest(id);
    return null;
  }

  /// The own settings of [row]'s extension.
  Future<void> _openSettings(
    BuildContext context,
    HubExtensionRow row, {
    FocusNode? backTo,
  }) async {
    _controller.touched();
    if (hub.windows) return _openWindow(row);
    await openExtensionForm(
      context,
      hub: hub,
      id: row.item.id,
      name: _texts.nameOf(row),
      // One that is off has settings too, where none is installed by itself.
      version: hub.installs
          ? _controller.installedOf(row.item.id)?.version
          : row.version,
      backTo: backTo,
    );
    _controller.settingsClosed();
  }

  /// Opens [row]'s own window, for its settings or its [messages]. Its row says
  /// what comes of it; a toast does when nobody sees that any more (6C-R14).
  Future<void> _openWindow(HubExtensionRow row, {bool messages = false}) async {
    final end = await _controller.openWindow(row.item.id, messages: messages);
    if (end == null) return;
    // A window over the whole screen covers the rows up to the frame it goes in.
    await WidgetsBinding.instance.endOfFrame;
    if (_works.isShown()) return;
    _toasts.show(
      NfToast(
        _texts.note(end),
        title: _texts.named(_texts.nameOf(row)),
        kind: end.window is ExtensionWindowFailed
            ? NfToastKind.error
            : NfToastKind.success,
      ),
    );
  }

  HubWork? _openNetwork() {
    _navigator.openSettings(SettingsPage.network);
    return null;
  }

  /// Switches [id] on or off. No row says why that couldn't be done.
  Future<void> setEnabled(ExtensionId id, bool enabled) async {
    if (await _controller.setEnabled(id, enabled) case final error?) {
      _toasts.show(
        NfToast(_texts.reason(error.fault), kind: NfToastKind.error),
      );
    }
  }

  /// Whether [copy] may take the place of the one that is there, or was until it
  /// was removed: what goes, where updates come from then, and that what the
  /// person set in it stays with its source, a password too (plan 6C, 6C-13). That
  /// is where the copy came from, and not always where its updates come from by
  /// now: it is named, and the new copy may be its own. Where nobody knows it, the
  /// new copy's code may get it: so it is with what v2 left without an address. A
  /// repository chooses its name, so each is named by where it is as well.
  Future<bool> _agreesToSwap(
    BuildContext context,
    HubDetail detail,
    HubCopy copy,
  ) {
    final to = _texts.trusted(copy.source.name);
    final version = copy.version ?? '';
    final swap = switch (detail.settingsOf ?? detail.updatesFrom) {
      _ when detail.isRemoved => _l10n.extSwapRemoved(version, to),
      final from? => _l10n.installFromThisRepositoryMessage(
        _texts.trusted(from.name),
        version,
        to,
      ),
      null => _l10n.extSwapUnknown(version, to),
    };
    final from = detail.updatesFrom;
    final keeps = switch (detail.settingsOf) {
      _ when detail.isRemoved => _l10n.extSwapLeft(to),
      null => _l10n.extSwapMayKeep(to),
      final own when own.token == copy.source.token => _l10n.extSwapGets(to),
      final own when from != null && own.token != from.token =>
        _l10n.extSwapKeepsFor(_texts.trusted(own.name), to),
      _ when detail.keepsFor(copy.source) => _l10n.extSwapGoesBack(to),
      _ => _l10n.extSwapKeeps(to),
    };
    return confirmNf(
      context,
      title: _l10n.installFromThisRepositoryTitle(
        _texts.named(detail.item.name),
      ),
      body: '$swap\n\n$keeps',
      confirmLabel: _l10n.install,
      startOnCancel: true,
    );
  }

  Future<bool> _agreesToRemove(BuildContext context, HubExtensionRow row) {
    final name = _texts.named(row.item.name);
    return confirmNf(
      context,
      title: _l10n.removeRepoConfirm(name),
      body: _texts.removeBody(name),
      confirmLabel: _l10n.cloudStreamRemove,
      danger: true,
    );
  }

  Future<bool> _agreesToForget(BuildContext context, HubExtensionRow row) =>
      confirmNf(
        context,
        title: _l10n.extForgetTitle(_texts.named(row.item.name)),
        body: _l10n.extForgetBody,
        confirmLabel: _l10n.delete,
        danger: true,
      );

  /// Whether the copy that is there may read the settings that are kept for
  /// another source's, passwords too: it is trust in where it is from, as at a
  /// swap. What was set in it goes.
  Future<bool> _agreesToUseKept(
    BuildContext context,
    HubExtensionRow row,
    HubKept kept,
  ) {
    final name = _texts.named(row.item.name);
    final to = _texts.trusted(kept.to?.name);
    return confirmNf(
      context,
      title: _l10n.extKeptTitle(name),
      body: switch (kept.name) {
        final source? => _l10n.extKeptBody(name, _texts.trusted(source), to),
        null => _l10n.extKeptBodyOld(name, to),
      },
      confirmLabel: _l10n.extKeptUse,
      startOnCancel: true,
    );
  }

  /// "Use them here". The sentence about them is gone by then.
  Future<HubWork?> _useKept(HubExtensionRow row, HubKept kept) async {
    final (:isDone, :error) = await _controller.useKept(row.item.id, kept);
    // Another copy came while the question stood: the detail says what is now.
    if (!isDone && error == null) return null;
    _toasts.show(
      error == null
          ? NfToast(
              _l10n.extKeptUsed(_texts.named(row.item.name)),
              kind: NfToastKind.success,
            )
          : NfToast(_texts.reason(error.fault), kind: NfToastKind.error),
    );
    return null;
  }

  /// "Delete its settings". The row that says how it went is gone by then.
  Future<HubWork?> _forget(HubExtensionRow row) async {
    final CatalogError? error = await _controller.removeData(row.item.id);
    _toasts.show(
      error == null
          ? NfToast(
              _l10n.extForgotten(_texts.named(row.item.name)),
              kind: NfToastKind.success,
            )
          : NfToast(_texts.reason(error.fault), kind: NfToastKind.error),
    );
    return null;
  }

  /// Tells how a work on [row] ended, when the person has left the page that
  /// would say it.
  void _tell(HubWork? end, HubExtensionRow row) {
    if (_works.isShown()) return;
    final told = _texts.told(end, row.item.name);
    if (told == null) return;
    _toasts.show(
      NfToast(
        told.text,
        title: told.title,
        kind: end is HubWorkFailed ? NfToastKind.error : NfToastKind.success,
      ),
    );
  }

  /// The glyph of [act].
  static IconData iconOf(HubAct act) => switch (act.kind) {
    HubActKind.install ||
    HubActKind.update ||
    HubActKind.installFrom => NfIcons.download,
    HubActKind.again => NfIcons.refresh,
    HubActKind.verify => NfIcons.shieldCheck,
    HubActKind.network => NfIcons.globe,
    HubActKind.signIn => NfIcons.wifi,
    HubActKind.test => NfIcons.play,
    HubActKind.stopTest => NfIcons.close,
    _ when act.isCancel => NfIcons.close,
    HubActKind.settings || HubActKind.useKept => NfIcons.settings,
    HubActKind.support => NfIcons.chat,
    HubActKind.link || HubActKind.browser => NfIcons.external,
    HubActKind.remove || HubActKind.forget => NfIcons.trash,
  };
}

/// Whether no route lies over [context]'s page: a second press in the same frame
/// opens nothing.
bool isPageOnTop(BuildContext context) =>
    ModalRoute.of(context)?.isCurrent ?? true;
