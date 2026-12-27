import 'dart:async' show Completer, unawaited;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlertAction,
        NfAlertRole,
        NfForm,
        NfInfoNote,
        NfTextField,
        NfToast,
        NfToastKind,
        NfToasts,
        confirmNf,
        showNfForm;
import 'package:sky_data/seal.dart' show kDeviceCodeLetters, readCode, showCode;
import 'package:sky_data/sync.dart' show SyncTrouble;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/features/sync/application/sync_key_place.dart';
import 'package:skystream/features/sync/presentation/sync_held.dart';
import 'package:skystream/features/sync/presentation/sync_locks.dart';
import 'package:skystream/features/sync/presentation/sync_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Asks for the code that another device shows, and joins that one's sync.
Future<void> showJoinForm(BuildContext context) async {
  if (syncIsHeld(context)) return;
  await _open(context);
}

/// Joins with the [code] of a link that opened the app, if the person says yes
/// to the same question as after typing it.
///
/// The link names a [server] where the others don't use SkyStream's. From the yes on
/// this device uses the same one as they do: the question says so where that is
/// another than now.
///
/// Anybody can send such a link. So nothing is asked of any server before that
/// yes, and a device that shares with others already stays where it is. And a yes is
/// one to what the question said: where that isn't so any more, it is put again.
Future<void> joinByLink(
  BuildContext context,
  String code, {
  ServerAddress? server,
}) async {
  final read = ProviderScope.containerOf(context, listen: false).read;
  final there = server ?? read(skyStreamServerProvider);
  final l10n = AppLocalizations.of(context)!;
  if (there == null) {
    return NfToasts.of(context).show(NfToast(l10n.serverLineNone));
  }
  if (read(syncProvider).others.isNotEmpty) {
    NfToasts.of(
      context,
    ).show(NfToast(l10n.syncAlreadyLine(l10n.sync), title: l10n.syncAlready));
    return;
  }
  if (syncIsHeld(context)) return;
  final inUse = read(serverInUseProvider);
  final taken = _taken;
  if (!await _ask(context, over: there) || !context.mounted) return;
  // Another link's question can have stood over this one, and somebody can have come
  // to this device meanwhile.
  if (taken != _taken ||
      inUse != read(serverInUseProvider) ||
      read(syncProvider).others.isNotEmpty) {
    return joinByLink(context, code, server: server);
  }
  _taken++;
  await _open(context, code: code, server: there);
}

/// How often somebody has said yes to a link, or come to others by a code.
int _taken = 0;

Future<void> _open(
  BuildContext context, {
  String? code,
  ServerAddress? server,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final toasts = NfToasts.of(context);
  final hasJoined = await showNfForm<bool>(
    context,
    title: l10n.syncEnter,
    builder: (_) => _JoinForm(code: code, server: server),
  );
  if (hasJoined != true) return;
  toasts.show(NfToast(l10n.syncJoined, kind: NfToastKind.success));
}

/// The question before a device joins: what is shared from then on, what can't
/// be parted again, and what stays here. It begins on Cancel, because a yes to
/// somebody else's code would give a person's data away. Where the others' sync is
/// [over] another server than this device uses, it names that one too.
///
/// A link never passes the page that says where the key lies, so it is said here.
Future<bool> _ask(BuildContext context, {ServerAddress? over}) async {
  final l10n = AppLocalizations.of(context)!;
  final read = ProviderScope.containerOf(context, listen: false).read;
  final store = read(profileStoreProvider);
  final other = over == read(serverInUseProvider) ? null : over;
  final isOurs = other == read(skyStreamServerProvider);
  String name;
  try {
    name = (await store.list()).first.name?.trim() ?? '';
  } on Object {
    name = '';
  }
  if (!context.mounted) return false;
  return confirmNf(
    context,
    title: l10n.syncAskTitle,
    body: [
      l10n.syncAskShared,
      if (name.isEmpty)
        l10n.syncAskHistories
      else
        l10n.syncAskProfile(inOwnDirection(context, name)),
      l10n.syncAskStays,
      if (other != null)
        isOurs
            ? l10n.syncAskServerOurs
            : l10n.syncAskServer(serverName(l10n, other)),
      if (over != null && read(syncKeyInTheOpenProvider))
        l10n.syncKeyUnprotected,
      l10n.syncAskOwn,
    ].join('\n\n'),
    confirmLabel: l10n.syncConnect,
    startOnCancel: true,
    settle: const Duration(milliseconds: 600),
  );
}

/// The text of the code's field. A [TextEditingController] says its text in a
/// dump of the widgets, which a report can hold; this one doesn't.
class _CodeText extends TextEditingController {
  _CodeText({super.text});

  @override
  String toString() => describeIdentity(this);
}

class _JoinForm extends ConsumerStatefulWidget {
  const _JoinForm({this.code, this.server});

  /// The code of a link, which the person has said yes to; null to type one.
  final String? code;

  /// The server that the others use, by that link; null for this device's.
  final ServerAddress? server;

  @override
  ConsumerState<_JoinForm> createState() => _JoinFormState();
}

class _JoinFormState extends ConsumerState<_JoinForm> {
  late final _CodeText _text = _CodeText(
    text: widget.code == null ? null : showCode(widget.code!),
  );
  bool _isBusy = false;

  /// Whether the code is tried, which takes a weak device seconds.
  bool _isJoining = false;

  /// Whether the last code was none that the server knows.
  bool _isUnknown = false;

  /// The profiles whose PIN was given.
  final Set<String> _unlocked = {};

  /// Done as the form goes: Back ends the wait, and nothing is joined.
  final Completer<void> _left = Completer();
  String Function(AppLocalizations l10n)? _fault;

  @override
  void initState() {
    super.initState();
    if (widget.code case final code?) {
      _isBusy = true;
      // Not while the tree is built: it changes a provider.
      WidgetsBinding.instance.addPostFrameCallback((_) => _join(code));
    }
  }

  @override
  void dispose() {
    _left.complete();
    _text.dispose();
    super.dispose();
  }

  void _edited(String _) {
    if (_fault == null) return;
    setState(() {
      _fault = null;
      _isUnknown = false;
    });
  }

  Future<void> _go() async {
    if (_isBusy) return;
    final code = readCode(_text.text, kDeviceCodeLetters);
    if (code == null) {
      return setState(() => _fault = (l10n) => l10n.syncCodeShort);
    }
    setState(() {
      _isBusy = true;
      _fault = null;
      _isUnknown = false;
    });
    // Another code than the link's is one more to say yes to, over the same server.
    if (await _ask(context, over: widget.server)) return _join(code);
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _join(String code) async {
    if (!mounted) return;
    String Function(AppLocalizations l10n)? fault;
    var isUnknown = false;
    // The form can go meanwhile, and a device that has come in goes on.
    final read = ProviderScope.containerOf(context, listen: false).read;
    try {
      final isFree = await unlockProfiles(context, ref, _unlocked);
      if (!mounted) return;
      if (!isFree) return setState(() => _isBusy = _isJoining = false);
      if (!_isJoining) setState(() => _isJoining = true);
      final server = widget.server ?? read(serverInUseProvider);
      final trouble = server == null
          ? SyncTrouble.unreachable
          : await joinOver(
              read,
              server,
              code,
              unlocked: _unlocked,
              left: _left.future,
            );
      isUnknown = trouble == SyncTrouble.wrongCode;
      if (trouble == null) {
        _taken++;
      } else {
        fault = (l10n) => syncTroubleText(l10n, trouble);
      }
    } on Object {
      fault = (l10n) => syncTroubleText(l10n, SyncTrouble.stuck);
    }
    if (!mounted) return;
    if (fault == null) return NfForm.close(context, true);
    setState(() {
      _isBusy = _isJoining = false;
      _fault = fault;
      _isUnknown = isUnknown;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfForm(
      help: l10n.syncEnterHelp(l10n.settings, l10n.backupAndSync, l10n.syncAdd),
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.debridCode,
          error: _fault?.call(l10n),
          // A link's code needs no keyboard, unless it doesn't work.
          autofocus: widget.code == null,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          onChanged: _edited,
          onSubmitted: (_) => unawaited(_go()),
          stopId: 'form.code',
        ),
        // A code says nothing of the server that it is on.
        if (_isUnknown && widget.server == null)
          NfInfoNote(l10n.syncOtherServer(l10n.server)),
        if (_isJoining)
          Semantics(
            container: true,
            liveRegion: true,
            child: NfInfoNote(l10n.syncConnecting),
          ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'go',
          label: l10n.next,
          role: NfAlertRole.main,
          busy: _isBusy,
          onPressed: () => unawaited(_go()),
        ),
      ],
    );
  }
}
