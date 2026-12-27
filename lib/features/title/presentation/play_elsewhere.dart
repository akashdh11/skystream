import 'dart:async' show Timer;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, BuildContext, VoidCallback;
import 'package:nightfall/nightfall.dart' show NfIcons, NfToast, NfToasts;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/features/title/presentation/pick_link.dart'
    show askForLink;
import 'package:skystream/features/title/presentation/prepare_torrent.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The page of [context] as a play in another player needs it (plan 4E, Task
/// 4E-11): the dialogs that ask for a link, and toasts for what became of it.
final class PlayElsewhere implements OtherPlayerPage {
  const PlayElsewhere(this.context);

  final BuildContext context;

  @override
  Future<PickedLink?> pickLink(
    SourcesRequest request,
    OtherPlayer player,
  ) async {
    if (!context.mounted) return null;
    return askForLink(
      context,
      request,
      LinkPurpose(
        title: AppLocalizations.of(context)!.selectSourceForPlayer(player.name),
        icon: NfIcons.play,
      ),
    );
  }

  @override
  Future<T?> whilePreparing<T extends Object>(
    Future<T> Function(CallScope scope) work,
  ) => context.mounted ? whilePreparingTorrent(context, work) : Future.value();

  @override
  void tell(OtherPlayerNote note, OtherPlayer player) {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final words = switch (note) {
      OtherPlayerNote.notInstalled => l10n.titlePlayerNotInstalled(player.name),
      OtherPlayerNote.failed => l10n.titlePlayerFailed(player.name),
      OtherPlayerNote.mayNotPlay => l10n.titlePlayerMayFail(player.name),
      OtherPlayerNote.torrentStays => l10n.titleTorrentsStay,
      OtherPlayerNote.torrentRefused => l10n.titleTorrentRefused(player.name),
      OtherPlayerNote.torrentUnclear => l10n.titleTorrentUnclear(player.name),
    };
    void say() => toasts.show(NfToast(words, duration: _shown));
    say();
    if (note == OtherPlayerNote.mayNotPlay) _againOnReturn(say);
  }
}

/// How long a note stays.
const _shown = Duration(seconds: 5);

/// Within what time a person who comes back from another player hasn't watched
/// anything there.
const _soon = Duration(minutes: 1);

/// Calls [say] again as the person comes back [_soon], if they leave while the
/// note still stands: a phone's other player opens over the app at once, and
/// over the note, which is about just that player. Whoever stays longer is
/// watching, and the note was wrong.
void _againOnReturn(VoidCallback say) {
  DateTime? leftAt;
  late final AppLifecycleListener life;
  final stands = Timer(_shown, () {
    if (leftAt == null) life.dispose();
  });
  life = AppLifecycleListener(
    onHide: () {
      leftAt = clock.now();
      stands.cancel();
    },
    onShow: () {
      life.dispose();
      if (clock.now().difference(leftAt!) < _soon) say();
    },
  );
}
