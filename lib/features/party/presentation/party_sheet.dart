import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlertAction,
        NfAlertRole,
        NfButton,
        NfButtonStyle,
        NfForm,
        NfInfoNote,
        NfTextField,
        NfToast,
        NfToastAction,
        NfToasts,
        OverlayIntent,
        confirmNf,
        showNfAdaptive;
import 'package:sky_data/seal.dart' show kPartyCodeLetters, readCode, showCode;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/features/party/application/party_course.dart'
    show OwnFilm;
import 'package:skystream/features/party/application/party_me.dart';
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/domain/party_invitation.dart';
import 'package:skystream/features/party/domain/party_line.dart'
    show PartyEnd, PartyLink;
import 'package:skystream/features/party/presentation/party_lobby.dart';
import 'package:skystream/features/party/presentation/party_start.dart';
import 'package:skystream/features/party/presentation/party_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the party that runs. Where none does, it is the way into one: with [film]
/// it is to begin one that watches that, and without it asks for somebody's code.
///
/// An [invitation] that was opened or scanned stands in the form for a code then, and
/// goes nowhere before the viewer has pressed the button there. Whoever is in a party
/// already sees that one, and is told that they are.
///
/// Whoever closes it is still in the party, and is told so.
Future<void> showParty(
  BuildContext context, {
  OwnFilm? film,
  PartyInvitation? invitation,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final session = container.read(partySessionProvider.notifier);
  final running = container.read(partySessionProvider);
  if (running != null && running.state.isOver) {
    session.leave();
  } else if (running != null &&
      invitation != null &&
      invitation.code != running.code) {
    final l10n = AppLocalizations.of(context)!;
    NfToasts.maybeOf(context)?.show(NfToast(l10n.partyGoesOn));
  }
  final goesOn = await showNfAdaptive<bool>(
    context,
    intent: OverlayIntent.form,
    title: AppLocalizations.of(context)!.watchParty,
    builder: (_) => PartySheet(film: film, invitation: invitation),
  );
  final now = container.read(partySessionProvider);
  if (now == null) return;
  // Nobody is in it yet, or no more.
  if (now.room == null || now.state.isOver) return session.leave();
  if (goesOn ?? false) return;
  if (!context.mounted) return;
  if (container.read(playerUpProvider).value) return;
  final l10n = AppLocalizations.of(context)!;
  NfToasts.maybeOf(context)?.show(
    NfToast(
      l10n.partyGoesOn,
      action: NfToastAction(
        label: l10n.sourcesOpen,
        onPressed: () {
          if (context.mounted) unawaited(showParty(context));
        },
      ),
    ),
  );
}

/// What [showParty] opens.
class PartySheet extends ConsumerStatefulWidget {
  const PartySheet({super.key, this.film, this.invitation});

  /// What the page shows that it was opened on, or null.
  final OwnFilm? film;

  /// The way into somebody's party, or null to ask for one.
  final PartyInvitation? invitation;

  @override
  ConsumerState<PartySheet> createState() => _PartySheetState();
}

class _PartySheetState extends ConsumerState<PartySheet> {
  /// Whether the party has watched the page's film since this opened. It stays under
  /// the player, and by the time that closes the others are episodes further: nobody
  /// is to be led back by a button then.
  bool _hasBeenOn = false;

  @override
  Widget build(BuildContext context) {
    final film = widget.film;
    ref.listen(partySessionProvider, (was, now) {
      if (was != null && now == null) NfForm.close(context);
    });
    final going = ref.watch(partySessionProvider);
    final session = ref.read(partySessionProvider.notifier);
    if (going == null && film != null) {
      return PartyStart(
        asksAtOnce: true,
        onStart: (me) => session.begin(film, me: me),
      );
    }
    if (going == null || !going.isMine && going.room == null) {
      return PartyJoinForm(going: going, invitation: widget.invitation);
    }
    if (film != null && going.state.title == film.title) _hasBeenOn = true;
    return PartyLobby(going: going, other: _hasBeenOn ? null : film);
  }
}

/// The text of the code's field. A [TextEditingController] says its text in a dump
/// of the widgets, which a report can hold; this one doesn't.
class _CodeText extends TextEditingController {
  _CodeText({super.text});

  @override
  String toString() => describeIdentity(this);
}

/// The way into somebody's party: its code, and the viewer's name.
///
/// The field takes a whole invitation as well, with the words round it: the code
/// stays in it then, and a line below names the server. The first way to somebody
/// else's server leads past a question that names it, however the invitation came.
class PartyJoinForm extends ConsumerStatefulWidget {
  const PartyJoinForm({super.key, required this.going, this.invitation});

  /// The party that this device is on its way into, or didn't get into, or null.
  final PartyGoing? going;

  /// What stands in the form as it opens, unless there is such a party.
  final PartyInvitation? invitation;

  @override
  ConsumerState<PartyJoinForm> createState() => _PartyJoinFormState();
}

class _PartyJoinFormState extends ConsumerState<PartyJoinForm> {
  /// The invitation whose code stands in the field, or null for a code alone.
  late PartyInvitation? _invitation = switch (widget.going) {
    final going? => going.invitation,
    null => widget.invitation,
  };
  late final _code = _CodeText(
    text: switch (widget.going?.code ?? _invitation?.code) {
      final code? => showCode(code),
      null => null,
    },
  );
  late final _name = TextEditingController(
    text: ref.read(partyMeProvider)?.name,
  );

  /// What was typed is no code.
  bool _isNone = false;

  /// The code was changed since the last answer.
  bool _isNew = false;

  /// The question about a server is open.
  bool _isAsking = false;

  /// The servers of others that the viewer has said yes to here.
  final Set<ServerAddress> _agreed = {};

  @override
  void didUpdateWidget(PartyJoinForm old) {
    super.didUpdateWidget(old);
    if (old.going != widget.going) _isNew = false;
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _isBusy =>
      _isAsking ||
      switch (widget.going) {
        final going? => !going.state.isOver,
        null => false,
      };

  /// Finds an invitation in what was typed or pasted, and leaves its code there.
  void _changed(String text) => setState(() {
    _isNone = false;
    _isNew = true;
    if (PartyInvitation.find(text) case final invitation?) {
      _invitation = invitation;
      final code = showCode(invitation.code);
      _code.value = TextEditingValue(
        text: code,
        selection: TextSelection.collapsed(offset: code.length),
      );
    } else if (_invitation?.code != readCode(text, kPartyCodeLetters)) {
      _invitation = null;
    }
  });

  /// Joins [at] a server, or else where the invitation says, or else over the one
  /// that this device uses.
  Future<void> _join({ServerAddress? at}) async {
    if (_isBusy) return;
    final code = readCode(_code.text, kPartyCodeLetters);
    if (code == null) return setState(() => _isNone = true);
    final server = at ?? _invitation?.server;
    if (server != null && !await _mayGoTo(server)) return;
    if (!mounted) return;
    ref
        .read(partySessionProvider.notifier)
        .join(
          code,
          me: ref.read(partyMeProvider.notifier).take(_name.text),
          at: server,
        );
  }

  /// Whether the viewer lets this device go to [server]. SkyStream's and the one it
  /// uses anyway need no question. It begins on Cancel: the address comes from
  /// somebody else, and until the yes nothing has gone there.
  Future<bool> _mayGoTo(ServerAddress server) async {
    if (server == ref.read(skyStreamServerProvider) ||
        server == ref.read(serverInUseProvider) ||
        _agreed.contains(server)) {
      return true;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isAsking = true);
    final isSure = await confirmNf(
      context,
      title: l10n.partyAskTitle(partyServerName(l10n, server)),
      body: l10n.partyAskBody,
      confirmLabel: l10n.syncConnect,
      startOnCancel: true,
      settle: const Duration(milliseconds: 600),
    );
    if (!mounted) return false;
    setState(() => _isAsking = false);
    if (isSure) _agreed.add(server);
    return isSure;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final now = widget.going?.now;
    final ours = ref.watch(skyStreamServerProvider);
    final isUnknown = !_isNew && now?.end == PartyEnd.notThere;
    // A code alone says nothing of the server that it is on.
    final wasOnOurs = widget.going?.server == null;
    return NfForm(
      help: l10n.partyJoinLine,
      fields: [
        NfTextField(
          controller: _code,
          label: l10n.partyCode,
          autofocus: true,
          // No corrections, no suggestions, and letters beside the numbers.
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          error: _isNone
              ? l10n.partyCodeWrong
              : now != null && now.link == PartyLink.ended && !_isNew
              ? partyEndOf(l10n, now.end!, wasIn: false)
              : null,
          onChanged: _changed,
          onSubmitted: (_) => unawaited(_join()),
          stopId: 'party-code',
        ),
        if (_invitation?.server case final server? when server != ours)
          NfInfoNote(l10n.partyOn(partyServerName(l10n, server))),
        if (isUnknown && _invitation == null)
          if (wasOnOurs)
            NfInfoNote(l10n.partyPasteInvitation)
          else if (ours != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: NfButton(
                label: l10n.partyTryOurs,
                style: NfButtonStyle.tonal,
                stopId: 'party-ours',
                onPressed: () => unawaited(_join(at: ours)),
              ),
            ),
        PartyNameField(
          controller: _name,
          onSubmitted: () => unawaited(_join()),
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'join',
          label: _isBusy && !_isAsking
              ? l10n.partyConnecting
              : l10n.partyJoinNow,
          role: NfAlertRole.main,
          busy: _isBusy,
          onPressed: () => unawaited(_join()),
        ),
      ],
    );
  }
}
