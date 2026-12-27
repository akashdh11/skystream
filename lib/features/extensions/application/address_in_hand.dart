import 'package:clock/clock.dart' show clock;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;

/// The addresses on their way from an Add form to a page (plan 6C-10): to
/// another system's, when the file turned out to be that one's, or back to the
/// form's own, when the person went to Settings' network page from it. So
/// nobody types an address twice.
///
/// An address can hold a key. It is here in memory alone, for one page to take
/// once, and in no place, no log and no text of this. After [_keepsFor] nobody
/// gets it any more: a form that opens by itself in the evening, with what was
/// typed at noon, is no help.
final class AddressInHand {
  static const Duration _keepsFor = Duration(minutes: 10);

  final Map<ExtensionSystem, ({String address, DateTime since})> _addresses =
      {};

  /// Leaves [address] for [system]'s page, in place of one that waits there.
  void leave(ExtensionSystem system, String address) =>
      _addresses[system] = (address: address, since: clock.now());

  /// Takes what waits for [system]'s page; null for nothing.
  String? take(ExtensionSystem system) {
    final held = _addresses.remove(system);
    return held == null || clock.now().difference(held.since) > _keepsFor
        ? null
        : held.address;
  }

  @override
  String toString() => 'AddressInHand(${_addresses.length})';
}

/// The app's one hand.
final addressInHandProvider = Provider<AddressInHand>((_) => AddressInHand());
