import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfTextField,
        kNoListCount,
        tvPx;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/features/party/presentation/party_face.dart';
import 'package:skystream/features/party/presentation/party_lobby.dart'
    show PartyRights;
import 'package:skystream/features/party/presentation/party_people.dart';
import 'package:skystream/features/party/presentation/party_start.dart'
    show PartyStart;
import 'package:skystream/features/party/presentation/party_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the player shows of the party beside its film: what people write to each
/// other, and, a press away, the code and who is there. Without a party it is the
/// way to begin one with this film.
class PartyPanel extends ConsumerStatefulWidget {
  const PartyPanel({super.key, required this.onStart, required this.onClose});

  /// Begins one with the film in the player.
  final ValueChanged<PartyPerson> onStart;
  final VoidCallback onClose;

  @override
  ConsumerState<PartyPanel> createState() => _PartyPanelState();
}

class _PartyPanelState extends ConsumerState<PartyPanel> {
  bool _showsPeople = false;

  void _start(PartyPerson me) {
    // Right after it has begun, the code is what the others wait for.
    setState(() => _showsPeople = true);
    widget.onStart(me);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final going = ref.watch(partySessionProvider);
    final isOn = going != null && !going.state.isOver;
    final showsPeople = isOn && (_showsPeople || going.room == null);
    final side = _sideOf(tokens.device);
    final inset = EdgeInsetsDirectional.symmetric(horizontal: side);
    final byDrag = _keyboardByDrag(tokens.device);
    return _KeyboardAway(
      child: _Under(
        least: 180,
        head: _Head(
          title: showsPeople && going.room != null
              ? l10n.partyHere
              : l10n.watchParty,
          onBack: showsPeople && going.room != null
              ? () => setState(() => _showsPeople = false)
              : null,
          code: showsPeople || !isOn ? null : going.shownCode,
          onClose: widget.onClose,
        ),
        children: [
          Expanded(
            child: switch (going) {
              final going? when isOn && !showsPeople => _Chat(
                going: going,
                onPeople: () => setState(() => _showsPeople = true),
              ),
              final going? when isOn => ListView(
                semanticChildCount: kNoListCount,
                keyboardDismissBehavior: byDrag,
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: side,
                  vertical: spacing.s8,
                ),
                children: [
                  PartyInvite(going: going),
                  SizedBox(height: spacing.s16),
                  PartyPeople(now: going.now),
                  SizedBox(height: spacing.s16),
                  PartyRights(going: going, onLeave: widget.onClose),
                ],
              ),
              _ => ListView(
                semanticChildCount: kNoListCount,
                keyboardDismissBehavior: byDrag,
                padding: inset,
                children: [
                  if (going != null) ...[
                    Text(
                      partyEndOf(
                        l10n,
                        going.now.end!,
                        wasIn: going.room != null,
                      ),
                      style: tokens.typography.body,
                    ),
                    SizedBox(height: spacing.s16),
                  ],
                  PartyStart(onStart: _start),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// How far the words are from the panel's sides, as in the player's other panels.
double _sideOf(DeviceClass device) => device == DeviceClass.tv ? tvPx(48) : 20;

/// Whether a drag over a list puts the keyboard away, as in a phone's own messages.
/// A computer's trackpad drags too, and there one writes on.
ScrollViewKeyboardDismissBehavior _keyboardByDrag(DeviceClass device) =>
    switch (device) {
      DeviceClass.phone ||
      DeviceClass.tablet => ScrollViewKeyboardDismissBehavior.onDrag,
      DeviceClass.desktop ||
      DeviceClass.tv => ScrollViewKeyboardDismissBehavior.manual,
    };

/// While a keyboard is on the screen, a tap beside the panel puts it away and does
/// nothing else; the next one closes the panel. An iPhone's keyboard has no key for
/// that, and over the one of a phone that lies the panel has no room for its Close.
class _KeyboardAway extends StatelessWidget {
  const _KeyboardAway({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // The player has taken the keyboard out of what the panel is told; the panel's
    // room changes as it comes and goes.
    builder: (context, _) => TextFieldTapRegion(
      // One group with the field: a tap on Paste, which stands over it, is none
      // beside it.
      enabled: View.of(context).viewInsets.bottom > 0,
      consumeOutsideTaps: true,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      child: child,
    ),
  );
}

/// [children] under [head], which gives its place away where the panel is lower than
/// [least]: over the keyboard of a phone that lies, there is room for the last words
/// and for the line that one writes in, and for nothing else.
class _Under extends StatelessWidget {
  const _Under({
    required this.least,
    required this.head,
    required this.children,
  });

  final double least;
  final Widget head;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // It keeps its place in the list: what is under it stays what it is.
        if (room.maxHeight >= least) head else const SizedBox.shrink(),
        ...children,
      ],
    ),
  );
}

class _Head extends StatelessWidget {
  const _Head({
    required this.title,
    required this.onBack,
    required this.code,
    required this.onClose,
  });

  final String title;

  /// What lets others in, to read out: it is copied and sent from the list of those
  /// who are here.
  final String? code;
  final VoidCallback? onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final isTv = tokens.device == DeviceClass.tv;
    final side = _sideOf(tokens.device);
    // The sign of a button without a disc is in line with the words.
    final buttonSide = isTv ? side : side - 14;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: onBack == null ? side : buttonSide,
        end: buttonSide,
        // A TV's panel has its room above already.
        top: isTv ? 0 : spacing.s8,
        bottom: spacing.s4,
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            NfIconButton(
              icon: NfIcons.back,
              tooltip: l10n.partyChat,
              stopId: 'party-chat',
              onPressed: onBack,
            ),
            // With a remote's focus on it, it grows.
            if (isTv) SizedBox(width: spacing.s12),
          ],
          Expanded(
            child: Semantics(
              container: true,
              header: true,
              headingLevel: 2,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.titleM,
              ),
            ),
          ),
          if (code case final code?
              when !tokens.typography.isLarge(MediaQuery.textScalerOf(context)))
            Semantics(
              label: l10n.partyCode,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.colors.surface4,
                  borderRadius: BorderRadius.circular(spacing.s16),
                ),
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: spacing.s12,
                    vertical: spacing.s4,
                  ),
                  child: Text(
                    code,
                    textDirection: TextDirection.ltr,
                    style: tokens.typography.label.copyWith(
                      color: tokens.colors.text2,
                    ),
                  ),
                ),
              ),
            ),
          // A remote has Back.
          if (!isTv)
            NfIconButton(
              icon: NfIcons.close,
              tooltip: l10n.close,
              stopId: 'party-close',
              onPressed: onClose,
            ),
        ],
      ),
    );
  }
}

class _Chat extends ConsumerStatefulWidget {
  const _Chat({required this.going, required this.onPeople});

  final PartyGoing going;
  final VoidCallback onPeople;

  @override
  ConsumerState<_Chat> createState() => _ChatState();
}

class _ChatState extends ConsumerState<_Chat> {
  late final PartySession _session;
  late final TextEditingController _text;
  final _field = FocusNode(debugLabel: 'party message');

  @override
  void initState() {
    super.initState();
    _session = ref.read(partySessionProvider.notifier);
    _text = TextEditingController(text: _session.draft)..addListener(_keep);
  }

  void _keep() => _session.draft = _text.text;

  @override
  void dispose() {
    _text.dispose();
    _field.dispose();
    super.dispose();
  }

  /// What is too long for one message stays in the field, and so does what didn't
  /// go out.
  void _send() {
    final rest = _session.write(_text.text);
    if (rest == _text.text) return;
    _text.text = rest;
    // The keyboard's own Send takes the focus away.
    if (context.nf.device != DeviceClass.tv) _field.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final now = widget.going.now;
    final chats = now.chats;
    final side = _sideOf(tokens.device);
    final byDrag = _keyboardByDrag(tokens.device);
    return _Under(
      least: 200,
      head: switch (now.room) {
        final room? => Padding(
          // The control has room of its own round the faces.
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: side - spacing.s8,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Faces(now: now, room: room, onPressed: widget.onPeople),
          ),
        ),
        null => const SizedBox.shrink(),
      },
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            // A few words are no list to drag.
            onTap: byDrag == ScrollViewKeyboardDismissBehavior.onDrag
                ? _field.unfocus
                : null,
            child: chats.isEmpty
                ? Center(
                    child: Text(
                      l10n.partyNoMessages,
                      style: tokens.typography.body.copyWith(
                        color: tokens.colors.text2,
                      ),
                    ),
                  )
                : ListView.builder(
                    semanticChildCount: kNoListCount,
                    keyboardDismissBehavior: byDrag,
                    reverse: true,
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: side,
                      vertical: spacing.s8,
                    ),
                    itemCount: chats.length,
                    itemBuilder: (context, i) {
                      final at = chats.length - 1 - i;
                      final chat = chats[at];
                      final before = at == 0 ? null : chats[at - 1];
                      return _Message(
                        key: ValueKey(chat.number),
                        now: now,
                        chat: chat,
                        goesOn:
                            before != null &&
                            !before.isPause &&
                            before.from == chat.from,
                      );
                    },
                  ),
          ),
        ),
        if (now.link != PartyLink.there)
          Padding(
            padding: EdgeInsetsDirectional.symmetric(horizontal: side),
            child: Text(
              l10n.partyAgain,
              style: tokens.typography.label.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
        Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: side,
            vertical: spacing.s12,
          ),
          child: Row(
            spacing: spacing.s8,
            children: [
              Expanded(
                child: NfTextField(
                  controller: _text,
                  filled: true,
                  hint: l10n.partyMessage,
                  focusNode: _field,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  stopId: 'party-message',
                ),
              ),
              NfIconButton(
                icon: NfIcons.send,
                tooltip: l10n.partySend,
                style: tokens.device == DeviceClass.tv
                    ? NfIconButtonStyle.tonal
                    : NfIconButtonStyle.filled,
                stopId: 'party-send',
                onPressed: _send,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The faces of who is here, which open the list of them, with the code.
class _Faces extends StatelessWidget {
  const _Faces({
    required this.now,
    required this.room,
    required this.onPressed,
  });

  final PartyNow now;
  final PartyRoom room;
  final VoidCallback onPressed;

  /// As many as a narrow panel has room for.
  static const int _most = 6;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final size = tokens.device == DeviceClass.tv ? tvPx(48) : 28.0;
    final count = room.members.length;
    return NfInteractive(
      kind: NfInteractionKind.control,
      onTap: onPressed,
      semanticLabel: '${l10n.partyPeople(count)}, ${l10n.partyInvite}',
      tooltip: l10n.partyInvite,
      stopId: 'party-people',
      builder: (context, state) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: tokens.sizes.buttonM),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: spacing.s8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s4,
            children: [
              for (final member in room.members.take(_most))
                PartyFace(
                  now,
                  member.id,
                  size: size,
                  isHost: member.id == room.host,
                ),
              if (count > _most)
                Text('+${count - _most}', style: tokens.typography.label),
              SizedBox.square(
                dimension: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.colors.surface4,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    NfIcons.add,
                    size: size * .6,
                    color: tokens.colors.text1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One message: others' at the start with their face and name, the viewer's own at
/// the end; and who paused, in the middle.
class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.now,
    required this.chat,
    required this.goesOn,
  });

  final PartyNow now;
  final PartyChat chat;

  /// Whether the message before it is of the same person.
  final bool goesOn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final colors = tokens.colors;
    final isMine = chat.from == now.room?.you;
    final name = inOwnDirection(context, partyNameOf(l10n, now, chat.from));
    final quiet = tokens.typography.label.copyWith(color: colors.text2);
    if (chat.isPause) {
      return Padding(
        padding: EdgeInsetsDirectional.only(top: spacing.s12),
        child: Text(
          partyPauseOf(l10n, name, isMine: isMine),
          textAlign: TextAlign.center,
          style: quiet,
        ),
      );
    }
    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: isMine ? colors.text1 : colors.surface4,
        borderRadius: BorderRadius.circular(spacing.s16),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: spacing.s12,
          vertical: spacing.s8,
        ),
        child: Text(
          inOwnDirection(context, chat.text),
          style: tokens.typography.body.copyWith(
            color: isMine ? colors.onWhite1 : colors.text1,
          ),
        ),
      ),
    );
    final face = tokens.device == DeviceClass.tv ? tvPx(48) : 28.0;
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          top: goesOn ? spacing.s4 : spacing.s12,
          start: isMine ? spacing.s48 : 0,
          end: isMine ? 0 : spacing.s24,
        ),
        child: isMine
            ? Align(alignment: AlignmentDirectional.centerEnd, child: bubble)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: spacing.s4,
                children: [
                  if (!goesOn)
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: face + spacing.s8,
                      ),
                      child: Text(name, style: quiet),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: spacing.s8,
                    children: [
                      if (goesOn)
                        SizedBox(width: face)
                      else
                        PartyFace(now, chat.from, size: face),
                      Flexible(child: bubble),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
