import 'dart:async' show Timer, unawaited;

import 'package:clock/clock.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohStatus;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, dohStatusProvider;

part 'doh_watch.g.dart';

/// Whether the DNS over HTTPS service in force doesn't answer, for a page that
/// says so (plan 6B, Ruling 6B-R12).
///
/// While somebody watches this and lookups go by the device's own DNS, the
/// service is asked again: at once, and each time the resolver's pause ends. So
/// the page tells of a service that is back without anything having to be looked
/// up. Nobody asks once the page has closed.
///
/// It is false while the device has no network, whatever failed before: the
/// service isn't at fault, and somebody might go and change one that works.
@riverpod
class DohSilent extends _$DohSilent {
  @override
  bool build() {
    // This build's own, which is over once another one has begun.
    final ref = this.ref;
    final resolver = ref.watch(dohResolverProvider);
    if (ref.watch(dohStatusProvider) != DohStatus.degraded) return false;

    Timer? next;
    ref.onDispose(() => next?.cancel());
    Future<void> ask() async {
      await resolver.check();
      if (!ref.mounted) return;
      state = resolver.isKnownBroken;
      next = Timer(_pauseOf(resolver), () => unawaited(ask()));
    }

    // Not while the page is being built: an answer that is there at once would
    // change what it is being built from.
    next = Timer(Duration.zero, () => unawaited(ask()));
    return resolver.isKnownBroken;
  }
}

/// How long the resolver leaves its service alone from now on. A pause that is
/// over and has not begun anew is a device without a network: it is asked again
/// after as long as the shortest one.
Duration _pauseOf(DohResolver resolver) {
  final left = resolver.pausedUntil?.difference(clock.now()) ?? Duration.zero;
  return left > Duration.zero
      ? left + const Duration(milliseconds: 1)
      : DohResolver.kBreakerCooldown;
}
