import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioAddress, StremioBuiltIns, StremioCommunityAddon;
import 'package:skystream/common/extensions/host_checks.dart'
    show updateBrowser;
import 'package:skystream/common/links/open_link.dart';
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show openWifiSignIn;
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubControllerProvider, hubMinuteProvider;
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_detail.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/add_repository_form.dart';
import 'package:skystream/features/extensions/presentation/added_text.dart'
    show alreadyAddedTextOf;
import 'package:skystream/features/extensions/presentation/extension_menu.dart'
    show isPageOnTop;
import 'package:skystream/features/extensions/presentation/stremio_addon_detail.dart';
import 'package:skystream/features/extensions/presentation/stremio_texts.dart';
import 'package:skystream/features/extensions/presentation/where_it_shows.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a person asks of an add-on on Stremio's page: by its row, its menu and
/// its detail. It asks first where something goes, does it, and says what the
/// rows can't.
///
/// Made where it is asked for. What it needs it takes then, for the work goes on
/// when the page has gone.
///
/// **An add-on's address is opened, and never shown** (6G-R8): on a TV, which has
/// no browser, a sentence names the host.
final class StremioActs {
  StremioActs(BuildContext context, WidgetRef ref)
    : _l10n = AppLocalizations.of(context)!,
      _toasts = NfToasts.of(context),
      _container = ProviderScope.containerOf(context, listen: false),
      _root = Navigator.of(context, rootNavigator: true),
      _controller = ref.read(stremioPageControllerProvider.notifier),
      _ref = ref;

  final AppLocalizations _l10n;
  final NfToasts _toasts;
  final ProviderContainer _container;
  final NavigatorState _root;
  final StremioPageController _controller;
  final WidgetRef _ref;

  late final StremioTexts _texts = StremioTexts(_l10n);

  /// The add-on with the token [token] as it is now; null when it is nowhere.
  StremioDetail? detailOf(BuildContext context, String token) {
    final page = _ref.read(stremioPageControllerProvider);
    return stremioDetailOf(
      page.rows,
      page.works,
      token,
      opensSites: context.nf.device != DeviceClass.tv,
      isSafeStart: _ref
          .read(hubControllerProvider(HubSystem.stremio))
          .isSafeStart,
    );
  }

  /// "Add add-on": the form, with [address] in it, and what came of it, said
  /// once. It gives the token of the add-on that is there now; null for none.
  Future<String?> add(BuildContext context, {String address = ''}) async {
    StremioAdded? added;
    final done = await showAddRepositoryForm(
      context,
      system: ExtensionSystem.stremio,
      words: addsByLink,
      add: (address, {required scope, onRead}) async {
        final one = added = await _controller.add(address, scope: scope);
        // The form has closed, and hears nothing of it any more.
        if (scope.isCancelled) _sayAdded(one);
        return one.outcome;
      },
      address: address,
    );
    switch (done) {
      case AddDone(:final token):
        if (added case final one?) _sayAdded(one);
        return token;
      case final AddAlready already:
        _sayAlready(already);
        return already.token;
      case AddRefused() || AddDropped() || null:
        return null;
    }
  }

  void _sayAlready(AddAlready already) => _toasts.show(
    NfToast(alreadyAddedTextOf(_l10n, already, nameless: _l10n.addonGeneric)),
  );

  void _sayAdded(StremioAdded added) {
    if (added.outcome case AddDone(:final name)) {
      final who = _texts.named(name.isEmpty ? _l10n.addonGeneric : name);
      final said = added.replaced
          ? _l10n.extAddonReplaced(who)
          : _l10n.extAddAddedNamed(who);
      _toasts.show(
        _isNewOnExplore(added)
            ? catalogsOnExplore(
                said,
                container: _container,
                root: _root,
                l10n: _l10n,
              )
            : NfToast(said, kind: NfToastKind.success),
      );
    }
  }

  /// Whether [added] shows on Explore alone. One that took another setup's place
  /// was there before, and one that has to be set up shows nothing yet.
  static bool _isNewOnExplore(StremioAdded added) =>
      added.onlyBrowses && !added.replaced && !added.needsSetup;

  /// Switches [row]'s add-on. No row says why that couldn't be done.
  Future<void> switchTo(StremioAddonRow row, {required bool on}) async {
    if (await _controller.setEnabled(row, on: on) case final error?) {
      _sayWrong(_texts.reason(error.fault));
    }
  }

  /// "Add again".
  Future<void> addAgain(StremioAddonRow row) async {
    final added = await _controller.addAgain(row.token);
    switch (added.outcome) {
      case AddRefused(:final fault):
        _sayWrong(
          _texts.reason(fault),
          title: _l10n.extToastInstallFailed(_texts.named(row.name)),
        );
      // Its row says that it is back, and not that another setup went for it.
      case AddDone() when added.replaced || !_controller.hasPage():
        _sayAdded(added);
      case _:
    }
  }

  /// "Install", or "Set up" for one that has to be.
  Future<void> entry(BuildContext context, StremioCommunityAddon entry) async {
    if (entry.item.needsSetup) return setUp(context, entry.item.token);
    final added = await _controller.install(entry);
    switch (added.outcome) {
      // Its row says "Installed", and not that this is one they had.
      case final AddAlready already:
        _sayAlready(already);
      // No row says where it shows.
      case AddDone() when _isNewOnExplore(added):
        _sayAdded(added);
      // The rest its row says, while the page is there.
      case _ when _controller.hasPage():
        return;
      case AddRefused(:final fault):
        _sayWrong(
          _texts.reason(fault),
          title: _l10n.extToastInstallFailed(_texts.named(entry.item.name)),
        );
      case AddDone() || AddDropped():
        _sayAdded(added);
    }
  }

  /// Opens the website that the add-on [token] is set up on. On a TV its detail,
  /// which says where to go.
  Future<void> setUp(BuildContext context, String token) async {
    if (context.nf.device == DeviceClass.tv) return open(context, token);
    final page = _ref.read(stremioPageControllerProvider);
    if (page.rows.addon(token) != null) {
      if (_controller.configureOf(token) case final address?) {
        await openLink(context, address, hidesAddress: true);
      }
      return;
    }
    for (final entry in page.rows.entries) {
      if (entry.item.token != token) continue;
      if (StremioAddress.configureOf(entry.transportUrl) case final address?) {
        await openLink(context, address);
      }
      return;
    }
  }

  /// The detail of the add-on [token]. It is over as that closes.
  Future<void> open(BuildContext context, String token) =>
      showStremioDetail(context, token: token);

  /// Its menu, beside the pointer when it came from one, [at]. A TV has the
  /// detail in its place.
  Future<void> menu(BuildContext context, String token, {Offset? at}) async {
    if (context.nf.device == DeviceClass.tv) return open(context, token);
    final detail = detailOf(context, token);
    if (detail == null || !isPageOnTop(context)) return;
    final said = _texts.state(detail, _ref.read(hubMinuteProvider));
    final act = await showNfMenu<VoidCallback>(
      context,
      title: _nameOf(detail),
      subtitle: switch (said) {
        (:final title, :final more?) => '$title. $more',
        (:final title, more: null) => title,
        null => null,
      },
      at: at,
      actions: [
        for (final one in detail.own) _line(context, detail, one),
        if (detail.row case final row? when !row.isGone)
          NfMenuAction(
            label: row.isOn ? _l10n.switchOff : _l10n.switchOn,
            value: () => unawaited(switchTo(row, on: !row.isOn)),
            icon: row.isOn
                ? Icons.toggle_off_outlined
                : Icons.toggle_on_outlined,
          ),
        for (final one in detail.others) _line(context, detail, one),
      ],
    );
    act?.call();
  }

  NfMenuAction<VoidCallback> _line(
    BuildContext context,
    StremioDetail detail,
    StremioAct act,
  ) => NfMenuAction(
    label: _texts.act(act),
    value: () {
      if (context.mounted) unawaited(this.act(context, detail, act));
    },
    icon: iconOf(act.kind),
    danger: act.kind == StremioActKind.remove,
    enabled: !act.isOff && !act.isBusy,
  );

  /// Does [act] of [detail]. What it asks first it asks over [context].
  Future<void> act(
    BuildContext context,
    StremioDetail detail,
    StremioAct act,
  ) async {
    if (act.isBusy || act.isOff) return;
    final token = detail.token;
    switch (act.kind) {
      case StremioActKind.addAgain:
        if (detail.row case final row?) await addAgain(row);
      case StremioActKind.install:
        if (detail.entry case final one?) await entry(context, one);
      case StremioActKind.setUp || StremioActKind.configure:
        await setUp(context, token);
      case StremioActKind.verify:
        await _controller.verify(token);
      case StremioActKind.browser:
        await updateBrowser();
      case StremioActKind.signIn:
        await openWifiSignIn(context, _ref);
      case StremioActKind.check:
        await _controller.check(token);
      case StremioActKind.moveUp:
        await moveBy(context, token, -1);
      case StremioActKind.moveDown:
        await moveBy(context, token, 1);
      case StremioActKind.remove:
        await _remove(context, detail);
    }
  }

  /// Moves the add-on [by] so many places, up for less than 0, and tells a screen
  /// reader where it is now (6G-R11).
  Future<void> moveBy(BuildContext context, String token, int by) async {
    final view = View.of(context);
    final direction = Directionality.of(context);
    final (:at, :error) = await _controller.move(token, by: by);
    // It stands where it stood, and no row says why.
    if (error != null) return _sayWrong(_texts.reason(error.fault));
    if (at == null) return;
    NfLive.sayIn(view, _texts.priority(at), direction);
  }

  Future<void> _remove(BuildContext context, StremioDetail detail) async {
    final name = _nameOf(detail);
    final helps =
        detail.item?.builtIn == StremioBuiltIns.cinemeta.id &&
        _ref.read(storedPrefProvider(PrefKeys.stremioCinemetaHelps));
    final agrees = await confirmNf(
      context,
      title: _l10n.removeRepoConfirm(name),
      body: _texts.removal(helps: helps),
      confirmLabel: _l10n.cloudStreamRemove,
      danger: true,
    );
    if (!agrees) return;
    if (await _controller.remove(detail.token) case final error?) {
      _sayWrong(
        _texts.reason(error.fault),
        title: _l10n.extToastRemoveFailed(name),
      );
    }
  }

  String _nameOf(StremioDetail detail) =>
      _texts.named(stremioNameOf(_l10n, detail));

  void _sayWrong(String text, {String? title}) =>
      _toasts.show(NfToast(text, title: title, kind: NfToastKind.error));

  /// The glyph of [kind].
  static IconData iconOf(StremioActKind kind) => switch (kind) {
    StremioActKind.addAgain => NfIcons.add,
    StremioActKind.install => NfIcons.download,
    StremioActKind.setUp || StremioActKind.configure => NfIcons.settings,
    StremioActKind.verify => NfIcons.shieldCheck,
    StremioActKind.browser => NfIcons.external,
    StremioActKind.signIn => NfIcons.wifi,
    StremioActKind.check => NfIcons.refresh,
    StremioActKind.moveUp => Icons.arrow_upward,
    StremioActKind.moveDown => Icons.arrow_downward,
    StremioActKind.remove => NfIcons.trash,
  };
}

/// What [detail]'s add-on is called.
String stremioNameOf(AppLocalizations l10n, StremioDetail detail) =>
    switch (detail.row?.name ?? detail.entry?.item.name ?? '') {
      '' => l10n.addonGeneric,
      final name => name,
    };
