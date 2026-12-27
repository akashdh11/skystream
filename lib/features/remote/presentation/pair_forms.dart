import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlertAction, NfAlertRole, NfForm, NfTextField, showNfForm;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/data/remote_opening.dart'
    show RemoteRefusal;
import 'package:skystream/features/remote/domain/home_address.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:skystream/features/remote/presentation/remote_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Connects this phone to [host] by the six digits on its screen; whether it is
/// connected now.
Future<bool> showCodeForm(BuildContext context, NearbyHost host) async {
  final l10n = AppLocalizations.of(context)!;
  final isDone = await showNfForm<bool>(
    context,
    title: l10n.accountConnect(inOwnDirection(context, host.name)),
    builder: (_) => _CodeForm(host),
  );
  return isDone ?? false;
}

/// Asks for the address of a device that the phone doesn't find by itself; the
/// device there, or null when the person left it.
Future<NearbyHost?> showAddressForm(BuildContext context) =>
    showNfForm<NearbyHost>(
      context,
      title: AppLocalizations.of(context)!.remoteTypeAddress,
      builder: (_) => const _AddressForm(),
    );

/// The text of the digits' field. A [TextEditingController] says its text in a
/// dump of the widgets; this one doesn't.
class _DigitsText extends TextEditingController {
  @override
  String toString() => describeIdentity(this);
}

class _CodeForm extends ConsumerStatefulWidget {
  const _CodeForm(this.host);

  final NearbyHost host;

  @override
  ConsumerState<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends ConsumerState<_CodeForm> {
  final _text = _DigitsText();
  bool _isAsking = false;
  RemoteRefusal? _why;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _edited(String text) {
    final digits = RemoteInvitation.digitsIn(text);
    if (digits != text) {
      _text.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    }
    if (_why != null && digits.isNotEmpty) setState(() => _why = null);
    // The sixth is the last: nobody has to press a button too.
    if (RemoteInvitation.isDigits(digits)) unawaited(_connect());
  }

  Future<void> _connect() async {
    final digits = _text.text;
    if (_isAsking || !RemoteInvitation.isDigits(digits)) return;
    setState(() {
      _isAsking = true;
      _why = null;
    });
    final why = await ref
        .read(remoteSessionProvider.notifier)
        .pair(widget.host, digits);
    if (!mounted) return;
    if (why == null) return NfForm.close(context, true);
    setState(() {
      _isAsking = false;
      _why = why;
      if (why == RemoteRefusal.digits) _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = inOwnDirection(context, widget.host.name);
    return NfForm(
      help: l10n.remoteCodeHelp(name),
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.debridCode,
          error: switch (_why) {
            null => null,
            final why => refusalText(l10n, why, name),
          },
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onChanged: _edited,
          onSubmitted: (_) => unawaited(_connect()),
          stopId: 'form.code',
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'connect',
          label: l10n.remoteConnect,
          role: NfAlertRole.main,
          busy: _isAsking,
          onPressed: () => unawaited(_connect()),
        ),
      ],
    );
  }
}

class _AddressForm extends ConsumerStatefulWidget {
  const _AddressForm();

  @override
  ConsumerState<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<_AddressForm> {
  final _text = TextEditingController();
  bool _isAsking = false;
  String Function(AppLocalizations l10n)? _fault;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _edited(String _) {
    if (_fault != null) setState(() => _fault = null);
  }

  Future<void> _ask() async {
    if (_isAsking) return;
    final place = homePlaceOf(_text.text);
    if (place == null) {
      return setState(() => _fault = (l10n) => l10n.remoteAddressWrong);
    }
    setState(() {
      _isAsking = true;
      _fault = null;
    });
    final host = await ref
        .read(remoteSessionProvider.notifier)
        .hostAt(place.address, place.port);
    if (!mounted) return;
    if (host != null) return NfForm.close(context, host);
    setState(() {
      _isAsking = false;
      _fault = (l10n) => l10n.remoteNobodyThere;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfForm(
      help: l10n.remoteTypeAddressLine,
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.remoteAddress,
          hint: '192.168.1.20:40123',
          error: _fault?.call(l10n),
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onChanged: _edited,
          onSubmitted: (_) => unawaited(_ask()),
          stopId: 'form.address',
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'next',
          label: l10n.next,
          role: NfAlertRole.main,
          busy: _isAsking,
          onPressed: () => unawaited(_ask()),
        ),
      ],
    );
  }
}
