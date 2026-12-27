import 'dart:async';

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:sky_core/sky_core.dart';

import '../../../../common/extensions/host_checks.dart';
import '../../../../common/navigation/app_navigator_provider.dart';
import '../../../../common/net/net_providers.dart' show clearanceProvider;
import '../../../../common/playback/external_call.dart' show ExternalVideo;
import '../../../../common/playback/external_start.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart' show playerSettingsProvider;
import '../../application/every_second.dart';
import '../../application/player_controller.dart';
import '../../application/player_notice.dart' show LinkGoneFailure;
import '../../application/player_providers.dart';
import '../../application/player_session.dart';
import '../../application/player_view_state.dart';
import '../../data/player_platform_service.dart' show PlayerFormFactor;
import '../../domain/source_row_status.dart';
import '../leave_player.dart';
import '../links_check.dart';
import '../player_keys.dart';
import '../view_models/player_labels.dart';
import '../view_models/player_messages.dart';
import '../view_models/startup_elsewhere.dart';
import '../view_models/startup_model.dart';
import 'startup_view.dart';

/// The view of a player that has no picture, with all it needs from the app
/// around it: the session, the check of the site that the links wait for, and
/// the other player that a link can go to.
///
/// It is there only until there is a picture, and so is all that it listens to.
@Dependencies([playerSession])
class PlayerStartup extends ConsumerStatefulWidget {
  const PlayerStartup({
    super.key,
    required this.view,
    required this.controller,
    required this.onBack,
    required this.locked,
    this.logo,
  });

  final PlayerViewState view;
  final PlayerController controller;
  final VoidCallback onBack;

  /// Whether the player's lock is on.
  final ValueListenable<bool> locked;

  /// The title's logo, where the page that the player opens from has shown one.
  final LaunchLogo? logo;

  @override
  ConsumerState<PlayerStartup> createState() => _PlayerStartupState();
}

class _PlayerStartupState extends ConsumerState<PlayerStartup> {
  late final PlayerSession _session = ref.read(playerSessionProvider);
  late final HostChecks _checks = ref.read(hostChecksProvider);
  StreamSubscription<void>? _changes;

  /// The player that was asked last and didn't open.
  StartupRefused? _refused;

  /// The link that is a file, once it is known to be our own saved copy.
  StreamResult? _saved;

  /// The check whose Verify was pressed, until its page is gone again.
  HostCheck? _verifying;

  /// The hosts whose check stood in the way at the last change, whoever met it.
  Set<String> _inTheWay = const {};

  /// Those that have let us in since. Whatever waited for them may have given up
  /// by then, which shows only once the page has failed.
  final Set<String> _passed = {};

  /// Those after which the page has gone on by itself: once each, until somebody
  /// presses something, or a site that asks again and again would keep it going.
  final Set<String> _wentOn = {};

  @override
  void initState() {
    super.initState();
    _noteChecks();
    _changes = _checks.changes.listen((_) => _onChecks());
    _askWhetherSaved();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(PlayerStartup old) {
    super.didUpdateWidget(old);
    final startup = widget.view.startup;
    if (startup.failures != old.view.startup.failures) _askWhetherSaved();
    // These links came with those checks passed.
    if (startup.sources.isNotEmpty && old.view.startup.sources.isEmpty) {
      _passed.clear();
    }
    if (_failed && old.view.stage != PlayerStage.failed) {
      // Not from here: it changes what is being built.
      scheduleMicrotask(_goOnOncePassed);
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    unawaited(_changes?.cancel());
    super.dispose();
  }

  bool get _failed => widget.view.stage == PlayerStage.failed;

  static const _escape = SingleActivator(
    LogicalKeyboardKey.escape,
    includeRepeats: false,
  );

  /// Escape goes back, as it does over the film. On a computer nothing here has
  /// the focus before somebody presses Tab, so the keyboard itself tells it.
  bool _onKey(KeyEvent event) {
    if (!_escape.accepts(event, HardwareKeyboard.instance) ||
        widget.locked.value ||
        !(ModalRoute.isCurrentOf(context) ?? true)) {
      return false;
    }
    widget.onBack();
    return true;
  }

  // ------------------------------------------------------------- a site's check

  /// The check that the links wait for ([checkOfLinks]). The page stands still
  /// behind the site's, and so does the button that the focus comes back to.
  HostCheck? get _check =>
      _verifying ??
      checkOfLinks(
        _checks,
        _session,
        ref.read,
        failed: _failed,
        goneFrom: _goneFrom,
      );

  /// Who gave the links that ran out, once nothing plays any more.
  Set<String> get _goneFrom =>
      _failed ? {..._expiredOf(widget.view.startup).values} : const {};

  void _onChecks() {
    if (!mounted) return;
    setState(_noteChecks);
    _goOnOncePassed();
  }

  /// Whose checks these are is asked only once one matters ([_goOnOncePassed]):
  /// that another add-on's link has run out shows as the page fails, and its
  /// check may be under way long before.
  void _noteChecks() {
    final inTheWay = <String>{};
    for (final check in checksMet(_checks, _session)) {
      if (check.pending || check.wantsPerson) {
        inTheWay.add(check.host);
        _passed.remove(check.host);
      } else if (check.state != HostCheckState.cleared) {
        // It has let us in, and refuses us all the same.
        _passed.remove(check.host);
      } else if (_inTheWay.contains(check.host)) {
        _passed.add(check.host);
      }
    }
    _inTheWay = inTheWay;
  }

  /// A request waits for a check for less than a minute, and a person may take
  /// longer over the site's page. Nothing but this page waits then, so it goes
  /// on by itself once the check is passed, as after Verify.
  void _goOnOncePassed() {
    if (!mounted || !_failed || _verifying != null) return;
    // Another check's going on is not drawn yet.
    if (_session.viewState.value.stage != PlayerStage.failed) return;
    final startup = widget.view.startup;
    final expired = _expiredOf(startup).values;
    // A plugin's own link names nobody, and the checks are its own then.
    final ownExpired = _runOut(startup).any((gone) => gone.link.finder == null);
    final (:met, many: _) = checksOfLinks(
      _checks,
      _session,
      ref.read,
      _goneFrom,
    );
    for (final check in met) {
      if (!_passed.contains(check.host)) continue;
      // Nobody has asked for the links that are there to be thrown away.
      if (startup.sources.isNotEmpty &&
          !ownExpired &&
          !expired.any(check.metBy)) {
        continue;
      }
      if (!_wentOn.add(check.host)) continue;
      return _goOnAfter(check);
    }
  }

  /// The links that ran out while whoever gave them had no new one, from the
  /// top. What debrid made of a link is asked of debrid.
  static Iterable<({int row, StreamResult link})> _runOut(
    PlayerStartupModel startup,
  ) sync* {
    for (final (row, link) in startup.sources.indexed) {
      if (startup.failures[row] case LinkGoneFailure(notRenewed: true)
          when link.madeFrom == null) {
        yield (row: row, link: link);
      }
    }
  }

  /// The rows of [_runOut], each with whom its giver's checks are filed under: a
  /// list can hold the links of several add-ons, and each is asked for its own.
  static Map<int, String> _expiredOf(PlayerStartupModel startup) => {
    for (final (:row, :link) in _runOut(startup)) row: ?link.finder?.label,
  };

  /// The site's page, for a person. While the plugin still waits it goes on by
  /// itself after that; one that has given up is asked once more.
  Future<void> _verify(HostCheck check) async {
    if (_verifying != null) return;
    _wentOn.clear();
    setState(() => _verifying = check);
    final bool cleared;
    try {
      // It may come only once the film plays, or the person has left.
      cleared = await _checks.verify(check.host, stillWanted: () => mounted);
    } finally {
      if (mounted) setState(() => _verifying = null);
    }
    if (!mounted) return;
    if (cleared && _failed) return _goOnAfter(check);
    if (cleared) _passed.add(check.host);
    // Another site's check may have been passed meanwhile.
    _goOnOncePassed();
  }

  /// Asks once more for what [check] has kept from us.
  void _goOnAfter(HostCheck check) {
    _passed.remove(check.host);
    for (final MapEntry(key: row, value: finder) in _expiredOf(
      widget.view.startup,
    ).entries) {
      if (!check.metBy(finder)) continue;
      // It is the link that this check has kept from us, so it is the one to
      // open, and the only one to ask for: the title's own add-on knows nothing
      // of another one's.
      _refused = null;
      return widget.controller.renewLink(row);
    }
    _again();
  }

  void _again() {
    _refused = null;
    _passed.clear();
    widget.controller.retry();
  }

  // ------------------------------------------------------------ another player

  /// The link that another player may be able to play.
  StreamResult? get _linkForElsewhere {
    if (!_failed) return null;
    final startup = widget.view.startup;
    final row = rowForElsewhere(
      startup.failures,
      links: startup.sources,
      endsWithPlayer: (link) => _session.torrent.pickedAt(link.url) != null,
    );
    return row == null ? null : startup.sources.elementAtOrNull(row);
  }

  /// Which link a path belongs to takes a look at the disk.
  void _askWhetherSaved() {
    final link = _linkForElsewhere;
    if (link == null || link == _saved || isAddressForElsewhere(link.url)) {
      return;
    }
    unawaited(
      _session.isSavedCopy(link).then((ours) {
        if (ours && mounted) setState(() => _saved = link);
      }),
    );
  }

  Elsewhere? _elsewhere(AppLocalizations l10n) {
    final chosen = ref.watch(
      playerSettingsProvider.select(
        (settings) => settings.asData?.value.preferredPlayer,
      ),
    );
    final link = _linkForElsewhere;
    if (link == null || chosen == null) return null;
    final address = isAddressForElsewhere(link.url);
    if (!address && link != _saved) return null;
    final uri = address ? Uri.tryParse(link.url) : null;
    final own = link.headers ?? const <String, String>{};
    final clearance = ref.read(clearanceProvider);
    final view = widget.view;
    final place = _session.isLive
        ? Duration.zero
        : _session.history.placeIn(link.url);
    return elsewhereFor(
      ExternalVideo(
        address: link.url,
        title: playerChromeTitle(l10n, item: view.item, episode: view.episode),
        at: place == Duration.zero ? null : place,
        headers: own,
      ),
      chosen: chosen,
      platform: defaultTargetPlatform,
      // What a passed check adds stays here: another program never gets it.
      sent: uri == null || !clearance.isReady
          ? own
          : clearance.withClearance(uri, {...own}),
      refused: _refused?.why,
    );
  }

  /// Hands the link over, and leaves once the other player has it.
  Future<bool> _open(Elsewhere to) async {
    final outcome = await ref.read(externalStarterProvider).start(to.call);
    final started = outcome == ExternalOutcome.started;
    if (!mounted) return started;
    if (started) {
      // Back may have been quicker, or something opened over the player.
      if (ModalRoute.of(context)?.isCurrent ?? true) widget.onBack();
      return true;
    }
    setState(() {
      _refused = (
        name: to.player.name,
        why: outcome == ExternalOutcome.notInstalled
            ? StartupRefusal.notInstalled
            : StartupRefusal.failed,
      );
    });
    return false;
  }

  // ------------------------------------------------------------------ the view

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final PlayerStartup(:view, :controller) = widget;
    final startup = view.startup;
    final sources = startup.sources;
    final current = startup.currentIndex;
    final hasCurrent = current != null && current < sources.length;
    final failReason = _failed ? null : view.failReason;
    final plugin = startup.pluginName;
    final check = _check;
    // One that is still being tried is no reason yet for having found nothing.
    final said = check == null || _failed && check.pending
        ? null
        : saidOfCheck(check, l10n, ref.read(clearanceProvider));
    // The seconds of a check that is being tried run.
    if (check != null && check.pending && sources.isEmpty && !_failed) {
      ref.watch(everySecondProvider);
    }
    final elsewhere = _elsewhere(l10n);
    // As the bars have them: over the film they are in the same place.
    final (:title, :rest) = playerTitle(
      l10n,
      item: view.item,
      episode: view.episode,
      torrentFileLabel: view.torrentFileLabel,
    );
    return PlayerStartupView(
      key: PlayerKeys.startupView,
      title: title,
      episodeLine: rest,
      logo: widget.logo,
      sourceName: hasCurrent
          ? view.torrentFileLabel ?? sourceRowLabel(sources[current])
          : null,
      status: _failed || plugin == null || sources.isNotEmpty
          ? null
          : l10n.playerGettingLinks(plugin),
      notice: view.notice,
      detail: torrentPeersLine(
        l10n,
        status: view.torrentStatus,
        attemptIsTorrent: startup.isTorrent,
        pictureUp: view.pictureUp,
        failed: _failed,
      ),
      reason: failReason == null
          ? null
          : '${sourceRowLabel(failReason.source)} · '
                '${describePlayerFailure(l10n, failReason.failure)}',
      attempt: hasCurrent ? (index: current + 1, total: sources.length) : null,
      rows: startupRows(
        sources: sources,
        probes: startup.probes,
        playedRows: startup.playedRows,
        failedRows: startup.failedRows,
        reasons: {
          for (final MapEntry(key: row, value: failure)
              in startup.failures.entries)
            row: describePlayerFailure(l10n, failure),
        },
        currentIndex: current,
        pictureUp: view.pictureUp,
      ),
      currentIndex: current,
      failed: _failed,
      failure: view.failure,
      check: said,
      onVerify: check == null ? null : () => unawaited(_verify(check)),
      onExtensions: () {
        final app = ref.read(appNavigatorProvider);
        leavePlayerFor(
          context,
          controller,
          () => app.openSettings(SettingsPage.extensions),
        );
      },
      signInWanted: view.signInWanted,
      onSignIn: controller.signIn,
      players: [?elsewhere?.player],
      refused: _refused,
      onElsewhere: elsewhere == null ? null : (_) => _open(elsewhere),
      files: startup.files,
      onFile: (file) => _session.question.answer(file.index),
      onPick: (row) {
        _refused = null;
        _wentOn.clear();
        controller.pickFromStartup(row);
      },
      onHold: controller.holdStartup,
      onBack: widget.onBack,
      locked: widget.locked,
      onRetry: () {
        _wentOn.clear();
        _again();
      },
      // Desktop only, like the gesture over the video it mirrors: a phone or
      // a television has no window to full-screen.
      onDoubleClick: view.capabilities.fullscreen
          ? controller.toggleFullscreen
          : null,
      isTv: view.capabilities.form == PlayerFormFactor.tv,
      inPip: view.appInPip,
    );
  }
}
