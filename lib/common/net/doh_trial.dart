import 'dart:async' show Future, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_net/sky_net.dart'
    show DohClient, DohFailure, DohFailureReason;

part 'doh_trial.g.dart';

/// Asks the DNS over HTTPS service at an address once, whatever service is in
/// force: null when it works, else why it doesn't. It answers within
/// `DohClient.kTimeout`, or as soon as `stopped` completes, and never fails.
typedef DohTrial = Future<DohFailureReason?> Function(
  Uri service, {
  required Future<void> stopped,
});

/// How an address is tried before it is kept (plan 6B, Ruling 6B-R13).
@Riverpod(keepAlive: true)
DohTrial dohTrial(Ref ref) => _ask;

Future<DohFailureReason?> _ask(
  Uri service, {
  required Future<void> stopped,
}) async {
  final client = DohClient();
  unawaited(stopped.whenComplete(client.close));
  try {
    // A name that exists for good, as the resolver's own check asks.
    final answer = await client.ask(service, 'example.com');
    return answer.address == null ? DohFailureReason.notDns : null;
  } on DohFailure catch (failure) {
    return failure.reason;
  } finally {
    client.close();
  }
}

/// The address of a DNS over HTTPS service that somebody typed or pasted, or
/// null when it can't be one.
///
/// It has to be https. An address without `https://` gets it, since nothing else
/// can be meant and it is long to type on a TV. Many services write
/// theirs as a template that ends with `{?dns}` (RFC 8484), which isn't part of
/// the address.
Uri? dohAddressOf(String typed) {
  var text = typed.trim();
  if (text.endsWith(_template)) {
    text = text.substring(0, text.length - _template.length);
  }
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  final address = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  return address == null || !address.isScheme('https') || address.host.isEmpty
      ? null
      : address.removeFragment();
}

const String _template = '{?dns}';
