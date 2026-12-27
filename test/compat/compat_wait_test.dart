// The compatibility suite's drivers wait by listening, never by polling
// (plan 2K, Task 2K-7; Ruling 2K-30, M9; Ruling 2K-38, m3): their own wait
// (integration_test/compat/compat_rows.dart, `untilRegistered`) looks at
// once and at each registryChanged event, and at nothing between.
//
// In fake time a polling wait gives itself away: a change no event tells is
// one only a clock would find. So the case records each look the wait makes
// and what it saw, makes such a change, runs the clock to just before the
// wait's bound, and expects no look; then one event, and one look, which
// finds the change. Found, the wait stops listening, and looks no more.
//
// The looks are what the case reads, not the wait's future: the wait ends by
// cancelling its subscription and awaiting that, and a broadcast stream's
// cancel gives a future of the root zone, which fake time never runs.
//
// A registry of the test's own stands in for a runtime: RegistryChanges is
// all the wait reads.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show RegistryChanges;

import '../../integration_test/compat/compat_rows.dart' show untilRegistered;

/// A runtime's registry, as the wait sees one: its change events, which the
/// test fires.
final class _Registry implements RegistryChanges {
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get registryChanged => _changes.stream;

  /// Tells the wait the registry changed.
  void changed() => _changes.add(null);
}

void main() {
  test(
    'the wait looks at once and at each registryChanged event, and at '
    'nothing between: a change no event tells is not seen until one does',
    () {
      fakeAsync((async) {
        // Already registered: one look, at once, finds it.
        var servedLooks = 0;
        unawaited(
          untilRegistered(_Registry(), () {
            servedLooks++;
            return 'served';
          }),
        );
        async.flushMicrotasks();
        expect(servedLooks, 1);

        // Not registered yet. Each look is kept, as what it saw.
        final registry = _Registry();
        var registered = false;
        final looks = <bool>[];
        unawaited(
          untilRegistered(registry, () {
            looks.add(registered);
            return registered ? 'served' : null;
          }, within: const Duration(minutes: 1)),
        );
        async.flushMicrotasks();
        expect(looks, [false], reason: 'one look, at once');

        // A change no event tells, and the clock run to just before the bound.
        registered = true;
        async.elapse(const Duration(seconds: 59));
        expect(
          looks,
          equals([false]),
          reason: 'no look between events: the wait looks on no clock',
        );

        // The event: one look, which finds it.
        registry.changed();
        async.flushMicrotasks();
        expect(looks, [false, true]);

        // Found, it has stopped listening.
        registry.changed();
        async.flushMicrotasks();
        expect(looks, [false, true]);
      });
    },
  );
}
