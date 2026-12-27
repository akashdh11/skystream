import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerWidget, WidgetRef;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfButtonSize,
        NfCodeBox,
        NfContext,
        NfIcons,
        NfOwnWay,
        NfQrCode,
        NfRowCaption,
        NfToast,
        NfToasts,
        tvPx;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/links/share_words.dart'
    show shareWordsProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/party/application/party_session.dart'
    show PartyGoing;
import 'package:skystream/features/party/domain/party_invitation.dart';
import 'package:skystream/features/party/domain/party_line.dart' show PartyNow;
import 'package:skystream/features/party/domain/party_room.dart'
    show PartyMember, PartyRoom;
import 'package:skystream/features/party/presentation/party_face.dart';
import 'package:skystream/features/party/presentation/party_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Puts the party's code into the clipboard, and says whether that worked: the whole
/// invitation where the code alone doesn't say which server it is on.
Future<bool> copyPartyCode(PartyGoing going) async {
  try {
    await Clipboard.setData(
      ClipboardData(text: going.invitation?.link ?? going.shownCode),
    );
    return true;
  } on Object catch (error) {
    talker.warning('A code could not be copied (${error.runtimeType})');
    return false;
  }
}

/// The code that lets others in, to copy and, on a phone or a tablet, to send.
///
/// For a party that isn't on SkyStream's server all three are the invitation, with a
/// picture of it to scan: the code alone leads nobody there.
///
/// It is the party's key as well: it goes into no log, and into nothing but what
/// the viewer presses for.
class PartyInvite extends ConsumerWidget {
  const PartyInvite({super.key, required this.going});

  final PartyGoing going;

  static bool get _shares => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  Future<void> _copy(BuildContext context) async {
    final toasts = NfToasts.maybeOf(context);
    final copied = AppLocalizations.of(context)!.titleNameCopied;
    if (await copyPartyCode(going)) toasts?.show(NfToast(copied));
  }

  Future<void> _share(BuildContext context, WidgetRef ref, String title) async {
    final box = context.findRenderObject() as RenderBox?;
    final l10n = AppLocalizations.of(context)!;
    try {
      await ref.read(shareWordsProvider)(switch (going.invitation) {
        final invitation? => l10n.partyInvitationLink(title, invitation.link),
        null => l10n.partyInvitation(title, going.shownCode),
      }, from: box == null ? null : box.localToGlobal(Offset.zero) & box.size);
    } on Object catch (error) {
      talker.warning('An invitation was not shared (${error.runtimeType})');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final title = going.state.title;
    final invitation = going.room == null ? null : going.invitation;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfRowCaption(l10n.partyCode),
        // Until the room is there, the code may still turn out to be another's.
        if (going.room == null)
          NfCodeBox.waiting(
            waitingLabel: l10n.partyConnecting,
            stopId: 'party-code',
          )
        else
          NfCodeBox(
            code: going.shownCode,
            copyLabel: isTv
                ? null
                : invitation == null
                ? l10n.accountCodeCopy
                : l10n.partyInviteCopy,
            onCopy: isTv ? null : () => unawaited(_copy(context)),
            stopId: 'party-code',
          ),
        if (invitation != null) ...[
          SizedBox(height: tokens.spacing.s12),
          _Picture(invitation),
        ],
        if (_shares && !isTv && going.room != null && title != null) ...[
          SizedBox(height: tokens.spacing.s12),
          Builder(
            builder: (context) => NfButton(
              label: l10n.partyShare,
              icon: NfIcons.send,
              size: NfButtonSize.l,
              stopId: 'party-share',
              onPressed: () => unawaited(_share(context, ref, title.name)),
            ),
          ),
        ],
      ],
    );
  }
}

/// The invitation as a picture, and why the code isn't enough: side by side where
/// there is room for both.
class _Picture extends StatelessWidget {
  const _Picture(this.invitation);

  final PartyInvitation invitation;

  static const double _size = 160, _onTv = 200;

  /// The least width for the words beside it.
  static const double _words = 180;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final size = tokens.device == DeviceClass.tv ? _onTv : _size;
    final picture = NfQrCode(
      data: invitation.link,
      size: size,
      semanticLabel: l10n.syncPicture,
    );
    final words = Text(
      '${l10n.partyOn(partyServerName(l10n, invitation.server))}\n'
      '${l10n.partyInviteLine}',
      style: tokens.typography.label.copyWith(color: tokens.colors.text2),
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= size + spacing.s16 + _words
          ? Row(
              spacing: spacing.s16,
              children: [
                picture,
                Expanded(child: words),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s12,
              children: [
                words,
                Center(child: picture),
              ],
            ),
    );
  }
}

/// Who is here, and how far each of them is.
class PartyPeople extends StatelessWidget {
  const PartyPeople({super.key, required this.now});

  final PartyNow now;

  @override
  Widget build(BuildContext context) {
    final room = now.room;
    if (room == null) return const SizedBox.shrink();
    final tokens = context.nf;
    final colors = tokens.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfRowCaption(AppLocalizations.of(context)!.partyHere),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface1,
            borderRadius: BorderRadius.circular(tokens.radii.group),
            border: Border.all(
              color: colors.hairline,
              width: tokens.sizes.hairline,
            ),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.symmetric(
              vertical: tokens.spacing.s8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final member in room.members)
                  _Person(
                    key: ValueKey(member.id),
                    now: now,
                    room: room,
                    member: member,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Person extends StatelessWidget {
  const _Person({
    super.key,
    required this.now,
    required this.room,
    required this.member,
  });

  final PartyNow now;
  final PartyRoom room;
  final PartyMember member;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final name = inOwnDirection(context, partyNameOf(l10n, now, member.id));
    final shown = member.id == room.you ? l10n.partyYou(name) : name;
    final way = NfOwnWay.of(context, shown);
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: spacing.s16,
          vertical: spacing.s8,
        ),
        child: Row(
          spacing: spacing.s12,
          children: [
            PartyFace(
              now,
              member.id,
              size: tokens.device == DeviceClass.tv ? tvPx(64) : 40,
              isHost: member.id == room.host,
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shown,
                    textDirection: way.textDirection,
                    textAlign: way.textAlign,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.body,
                  ),
                  Text(
                    partyStateOf(l10n, room, member),
                    style: tokens.typography.label.copyWith(
                      color: tokens.colors.text2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
