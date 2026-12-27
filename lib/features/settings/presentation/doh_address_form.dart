import 'dart:async' show Completer, unawaited;

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlertAction, NfAlertRole, NfForm, NfTextField, showNfForm;
import 'package:sky_net/sky_net.dart' show DohFailureReason;
import 'package:skystream/common/net/doh_trial.dart'
    show dohAddressOf, dohTrialProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Asks for the address of a DNS over HTTPS service of the person's own,
/// starting from [address], the one they have or an empty text. Completes with
/// the one to keep, or with null when they leave it as it was (plan 6B, Ruling
/// 6B-R13).
///
/// **Save tries it first:** the service is asked once, for five seconds at most.
/// If it answers, the form closes. If it doesn't, the reason stands under the
/// field, and "Save anyway" keeps it all the same: a service may only be there
/// at home, and the app goes by the device's own DNS meanwhile. Only an address
/// that was tried can be kept so.
///
/// Leaving the form, or changing the text, stops the question.
///
/// The address may hold an id of the person's. It is in the field, where they
/// typed it, and nowhere else: a reason names the host.
Future<String?> showDohAddressForm(
  BuildContext context, {
  required String address,
}) => showNfForm<String>(
  context,
  title: AppLocalizations.of(context)!.customDohUrlLabel,
  builder: (_) => _DohAddressForm(address: address),
);

class _DohAddressForm extends ConsumerStatefulWidget {
  const _DohAddressForm({required this.address});

  final String address;

  @override
  ConsumerState<_DohAddressForm> createState() => _DohAddressFormState();
}

class _DohAddressFormState extends ConsumerState<_DohAddressForm> {
  late final TextEditingController _text = TextEditingController(
    text: widget.address,
  );

  /// Ends the question that is on its way, while one is.
  Completer<void>? _asking;

  /// What is wrong with the text as it stands.
  String Function(AppLocalizations l10n)? _fault;

  /// The address that was tried and didn't work, until the text changes.
  Uri? _tried;

  @override
  void dispose() {
    _stop();
    _text.dispose();
    super.dispose();
  }

  void _stop() {
    final asking = _asking;
    if (asking != null && !asking.isCompleted) asking.complete();
  }

  void _edited(String _) {
    if (_asking == null && _fault == null) return;
    _stop();
    setState(() {
      _asking = null;
      _fault = null;
      _tried = null;
    });
  }

  Future<void> _save() async {
    if (_asking != null) return;
    final service = dohAddressOf(_text.text);
    if (service == null) {
      return setState(() => _fault = (l10n) => l10n.settingsDnsAddressNeeded);
    }
    final asking = Completer<void>();
    setState(() {
      _asking = asking;
      _fault = null;
      _tried = null;
    });
    final reason = await ref.read(dohTrialProvider)(
      service,
      stopped: asking.future,
    );
    if (asking.isCompleted || !mounted) return;
    asking.complete();
    if (reason == null) {
      NfForm.close(context, '$service');
      return;
    }
    final host = service.host;
    setState(() {
      _asking = null;
      _tried = service;
      _fault = (l10n) => switch (reason) {
        DohFailureReason.noAnswer => l10n.settingsDnsNoAnswer(host),
        DohFailureReason.notDns => l10n.settingsDnsNotDns(host),
        DohFailureReason.refused => l10n.settingsDnsRefused(host),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tried = _tried;
    return NfForm(
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.enterCustomDohUrl,
          hint: 'https://…',
          error: _fault?.call(l10n),
          autofocus: true,
          // An address is taken as typed: no corrections, no suggestions.
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onChanged: _edited,
          onSubmitted: (_) => unawaited(_save()),
          stopId: 'form.address',
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        if (tried != null)
          NfAlertAction(
            id: 'anyway',
            label: l10n.settingsSaveAnyway,
            onPressed: () => NfForm.close(context, '$tried'),
          ),
        NfAlertAction(
          id: 'save',
          label: tried == null ? l10n.save : l10n.retry,
          role: NfAlertRole.main,
          busy: _asking != null,
          onPressed: () => unawaited(_save()),
        ),
      ],
    );
  }
}
