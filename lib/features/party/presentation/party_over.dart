import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfOverArt, tvPx;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/party/application/party_glance.dart';
import 'package:skystream/features/party/domain/party_line.dart' show PartyNow;
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/features/party/presentation/party_face.dart';
import 'package:skystream/features/party/presentation/party_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The last messages, over the film. They are read, and can't be pressed.
class PartyMessages extends StatelessWidget {
  const PartyMessages({super.key, required this.now, required this.chats});

  final PartyNow now;
  final List<PartyChat> chats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: context.nf.device == DeviceClass.tv ? tvPx(640) : 320,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: spacing.s8,
        children: [
          for (final chat in chats)
            _Pill(
              key: ValueKey(chat.number),
              face: PartyFace(now, chat.from, size: _faceOf(context)),
              name: chat.isPause ? null : _nameOf(context, l10n, chat.from),
              text: chat.isPause
                  ? l10n.partyPaused(_nameOf(context, l10n, chat.from))
                  : inOwnDirection(context, chat.text),
            ),
        ],
      ),
    );
  }

  String _nameOf(BuildContext context, AppLocalizations l10n, String id) =>
      inOwnDirection(context, partyNameOf(l10n, now, id));
}

double _faceOf(BuildContext context) =>
    context.nf.device == DeviceClass.tv ? tvPx(40) : 24;

/// What stands at the top of the film: whom it waits for, or what is the matter.
class PartySignPill extends StatelessWidget {
  const PartySignPill({super.key, required this.now, required this.sign});

  final PartyNow now;
  final PartySign sign;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _Pill(
      face: switch (sign) {
        SignWaits(:final first, count: 1) => PartyFace(
          now,
          first,
          size: _faceOf(context),
        ),
        _ => null,
      },
      text: partySignOf(
        l10n,
        now,
        sign,
        own: (name) => inOwnDirection(context, name),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.text, this.name, this.face});

  final String text;
  final String? name;
  final Widget? face;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final style = tokens.typography.label.copyWith(color: tokens.colors.text1);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: NfOverArt.ground,
          borderRadius: BorderRadius.circular(spacing.s16),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: spacing.s12,
            vertical: spacing.s8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s8,
            children: [
              ?face,
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (name case final name?)
                        TextSpan(
                          text: '$name  ',
                          style: const TextStyle(color: NfOverArt.quiet),
                        ),
                      TextSpan(text: text),
                    ],
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
