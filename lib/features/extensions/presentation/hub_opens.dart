import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SettingsPage;
import 'package:sky_extensions/sky_extensions.dart' show CatalogError;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsBodyPlace;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show openWifiSignIn;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/install_all.dart';
import 'package:skystream/features/extensions/application/left_settings.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/add_repository_form.dart';
import 'package:skystream/features/extensions/presentation/added_text.dart';
import 'package:skystream/features/extensions/presentation/collection_detail.dart';
import 'package:skystream/features/extensions/presentation/extension_detail.dart';
import 'package:skystream/features/extensions/presentation/extension_menu.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart';
import 'package:skystream/features/extensions/presentation/hub_place.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/left_settings_offer.dart';
import 'package:skystream/features/extensions/presentation/repository_removal.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What opens from a hub's rows: an extension's detail and its menu, a
/// repository's page and its menu, a collection's detail, and the Add form. The
/// hub itself only knows these calls.
///
/// Made where it is asked for. What it needs it takes then: a menu stays open while
/// a window is dragged from two halves to one or a tablet is turned, and what is
/// chosen in it is done, also when the page it opened from has gone.
final class HubOpens {
  HubOpens(this._context, this._ref, this._hub)
    : _l10n = AppLocalizations.of(_context)!,
      _controller = _ref.read(hubControllerProvider(_hub).notifier),
      _app = ProviderScope.containerOf(_context, listen: false),
      _over = Navigator.of(_context, rootNavigator: true).context,
      _isTv = _context.nf.device == DeviceClass.tv,
      _toasts = NfToasts.of(_context);

  /// The row's: a menu opens beside it, and gives the focus back to it.
  final BuildContext _context;
  final WidgetRef _ref;
  final HubSystem _hub;
  final ProviderContainer _app;

  /// The app's own navigator, for what outlives the page.
  final BuildContext _over;
  final bool _isTv;
  final AppLocalizations _l10n;
  final HubController _controller;
  final NfToasts _toasts;

  ExtensionSystem get _system => _hub.system;
  HubTexts get _texts => HubTexts.of(_l10n, _hub);

  /// Whether nothing can be installed or checked now: a safe start, or a system
  /// that is switched off. A menu leaves out what that is for.
  bool get _isAtRest {
    final hub = _app.read(hubControllerProvider(_hub));
    return hub.isSafeStart || hub.isOff;
  }

  /// What [row]'s control does. Network is a page of Settings; the rest is the
  /// controller's.
  void control(HubRow row) {
    if (row is HubExtensionRow) {
      return unawaited(_acts.control(_context, row));
    }
    if (row.control case HubWay(way: FaultWay.network)) {
      _controller.touched();
      return _app.read(appNavigatorProvider).openSettings(SettingsPage.network);
    }
    if (row.control case HubWay(way: FaultWay.signIn)) {
      _controller.touched();
      return unawaited(openWifiSignIn(_context, _ref));
    }
    unawaited(_controller.press(row));
  }

  /// "Add repository": the form, with [address] in it, and what came of it,
  /// said once. It gives the tokens of what is there now, for the hub to go to: of
  /// the repositories that a collection brought, else its own; or null for none.
  ///
  /// One that was being written when the person left the form is there all the
  /// same: a toast says so then, and the hub goes nowhere.
  Future<List<String>?> add({String address = ''}) async {
    final done = await showAddRepositoryForm(
      _context,
      system: _system,
      words: addFormWordsOf(_hub.noun),
      add: (address, {required scope, onRead}) async {
        final outcome = await _controller.add(
          address,
          scope: scope,
          onRead: onRead,
        );
        // The form has closed, and hears nothing of it any more.
        if (scope.isCancelled && outcome is AddDone) _sayAdded(outcome);
        return outcome;
      },
      address: address,
    );
    switch (done) {
      case AddDone(:final token, :final brought, :final skipped):
        if (skipped.isEmpty) {
          _sayAdded(done);
        } else if (_over.mounted) {
          // The row that opened the form may be gone when it closes: a first
          // repository takes the place of the button that asked for it.
          await showLeftOut(_over, done);
        }
        return brought.isEmpty ? [token] : brought;
      case AddAlready(:final token):
        _toasts.show(NfToast(alreadyAddedTextOf(_l10n, done)));
        return token == null ? null : [token];
      case AddRefused() || AddDropped() || null:
        return null;
    }
  }

  void _sayAdded(AddDone done) => _toasts.show(
    NfToast(addedTextOf(_l10n, done, hub: _hub), kind: NfToastKind.success),
  );

  ExtensionActs get _acts => ExtensionActs(_context, _ref, _hub);

  /// [row] itself: an extension's or a collection's detail, a repository's page.
  Future<void> open(HubRow row) => switch (row) {
    HubExtensionRow() => showExtensionDetail(
      _context,
      hub: _hub,
      controller: _controller,
      row: row,
    ),
    HubRepositoryRow(isCollection: true) => showCollectionDetail(
      _context,
      hub: _hub,
      row: row,
    ),
    HubRepositoryRow() => _openPage(row),
  };

  Future<void> _openPage(HubRepositoryRow row) async {
    _controller.touched();
    if (!row.isFaded) {
      final pages = HubPlace.read(_context)?.pages;
      return pages != null
          ? pages.open(row.key)
          : SettingsBodyPlace.of(_context).open(row.key);
    }
    // It has no page any more. What it left behind, its menu offers to delete.
    await _openRepository(row);
  }

  /// [row]'s menu, beside the pointer when it came from one. A TV has the detail
  /// in its place.
  Future<void> options(HubRow row, {Offset? at}) => switch (row) {
    HubExtensionRow() when _isTv => open(row),
    HubExtensionRow() => _acts.menu(
      _context,
      row,
      at: at,
      githubProxy: !_ref.read(githubProxyOn),
    ),
    HubRepositoryRow() => _openRepository(row, at: at),
  };

  Future<void> _openRepository(HubRepositoryRow row, {Offset? at}) async {
    _controller.touched();
    final actions = [..._ownOf(row), ..._ofRepository(row)];
    // At work, or gone: there is nothing to ask of it.
    if (actions.isEmpty) return;
    final act = await showNfMenu<VoidCallback>(
      _context,
      title: _texts.named(_texts.nameOf(row)),
      subtitle: row.left > 0 ? _l10n.extLeftBehind(row.left) : _reasonOf(row),
      at: at,
      actions: actions,
    );
    act?.call();
  }

  /// Why what the row says went wrong did: the row has room for the first
  /// sentence at most.
  String? _reasonOf(HubRepositoryRow row) => switch (row.fault) {
    final fault? => _texts.reason(
      fault,
      githubProxy: !_ref.read(githubProxyOn),
      isCollection: row.isCollection,
    ),
    null => null,
  };

  /// The row's own control, where the menu has no Refresh that does the same.
  List<NfMenuAction<VoidCallback>> _ownOf(HubRepositoryRow row) => [
    if (row.control case HubWay(
      way: FaultWay.verify ||
          FaultWay.network ||
          FaultWay.browser ||
          FaultWay.signIn,
    ))
      if (_texts.control(row)?.label case final word? when !_isAtRest)
        NfMenuAction(
          label: word,
          value: () => control(row),
          icon: NfIcons.refresh,
        ),
  ];

  List<NfMenuAction<VoidCallback>> _ofRepository(HubRepositoryRow row) => [
    if (!_isAtRest && row.control is! HubBusy && !row.isFaded)
      NfMenuAction(
        label: _l10n.refreshRepository,
        value: () => refresh(row),
        icon: NfIcons.refresh,
      ),
    if (!row.isFaded)
      NfMenuAction(
        label: row.isCollection
            ? _l10n.extStopFollowing
            : _l10n.cloudStreamRemove,
        value: () => unawaited(remove(row)),
        icon: NfIcons.trash,
        danger: true,
      ),
    if (_controller.leftBy(row.key) case final left? when row.left > 0)
      NfMenuAction(
        label: _texts.forgetLeft(row.left),
        value: () => unawaited(_offerOf(left).ask()),
        icon: NfIcons.trash,
        danger: true,
      ),
  ];

  /// Reads the list of [row]'s repository again, at once.
  void refresh(HubRepositoryRow row) =>
      unawaited(_controller.check(repository: row.key));

  /// Asks whether [row]'s repository may go, by what that does (6C-R15), and
  /// removes it; a collection is only followed no more. Answers whether it is
  /// gone.
  ///
  /// A toast then says that it is gone where [saysGone], for no row is there to say
  /// it, and that extensions which went with it left settings behind, with the way
  /// to delete those (6C-14). Where the row stands on a TV it says that itself.
  Future<bool> remove(HubRepositoryRow row, {bool saysGone = false}) async {
    if (row.isCollection) return _stopFollowing(row);
    final installAll = _app.read(installAllProvider(_system).notifier);
    // The hub, which knows what was left as well, may be gone by the end.
    final (:isGone, :error, :left) = await removeRepositoryAsking(
      _over,
      _app,
      hub: _hub,
      repository: row.key,
      name: _texts.nameOf(row),
    );
    final gone = saysGone
        ? _l10n.cloudStreamUninstalled(_texts.named(_texts.nameOf(row)))
        : null;
    if (isGone) {
      installAll.giveUp(row.key);
      if (left != null && left.row.of.isNotEmpty) {
        if (gone != null || !_isTv) {
          _offerOf(left).show(title: gone);
        }
      } else if (gone != null) {
        _toasts.show(NfToast(gone));
      }
    }
    _say(error);
    return isGone;
  }

  LeftSettingsOffer _offerOf(LeftSettings left) =>
      LeftSettingsOffer(left, system: _system, toasts: _toasts, over: _over);

  Future<bool> _stopFollowing(HubRepositoryRow row) async {
    final agrees = await confirmNf(
      _context.mounted ? _context : _over,
      title: _l10n.extStopFollowingAsk(_texts.named(_texts.nameOf(row))),
      body: _l10n.extStopFollowingBody,
      confirmLabel: _l10n.extStopFollowing,
      danger: true,
    );
    if (!agrees) return false;
    final (:error, left: _) = await _controller.removeRepository(row.key);
    _say(error);
    return error == null;
  }

  /// Says what went wrong, if something did.
  void _say(CatalogError? error) {
    if (error == null) return;
    _toasts.show(
      NfToast(
        faultTextOf(_l10n, error.fault, system: _system),
        kind: NfToastKind.error,
      ),
    );
  }
}
