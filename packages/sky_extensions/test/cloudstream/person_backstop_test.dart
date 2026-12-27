// A CloudStream person call's backstop (plan 2F, Rulings 2F-94 and 2F-99),
// alone: what it counts across several stand-stills, which the runtime's
// tests show one at a time. Its time is fake_async's, a monotonic time as a
// Stopwatch's is.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/cloudstream/cloudstream_person_backstop.dart';

void main() {
  test('it counts only the time no full-screen window shows, across any '
      'number of stand-stills, and ends once that reaches its limit, once', () {
    fakeAsync((async) {
      var still = false;
      var ends = 0;
      final backstops = CloudStreamPersonBackstops(() => async.elapsed);
      final backstop = backstops.start(
        const Duration(seconds: 60),
        standsStill: () => still,
        expire: () => ends++,
      );
      void window({required bool shows}) {
        still = shows;
        backstops.check();
      }

      async.elapse(const Duration(seconds: 20));
      window(shows: true);
      async.elapse(const Duration(hours: 2));
      window(shows: false);
      async.elapse(const Duration(seconds: 30));
      window(shows: true);
      async.elapse(const Duration(minutes: 5));
      window(shows: false);
      async.elapse(const Duration(seconds: 9));
      expect((ends, backstop.expired), (0, false), reason: '59 s counted');
      async.elapse(const Duration(seconds: 1));
      expect((ends, backstop.expired), (1, true));
      expect(backstop.limit, const Duration(seconds: 60));
      window(shows: true);
      window(shows: false);
      async.elapse(const Duration(hours: 1));
      expect(ends, 1, reason: 'ended once');
    });
  });

  test('it stands still from its start when a full-screen window already '
      'shows', () {
    fakeAsync((async) {
      var still = true;
      var ends = 0;
      final backstops = CloudStreamPersonBackstops(() => async.elapsed);
      backstops.start(
        const Duration(seconds: 60),
        standsStill: () => still,
        expire: () => ends++,
      );
      async.elapse(const Duration(hours: 3));
      expect(ends, 0);
      still = false;
      backstops.check();
      async.elapse(const Duration(seconds: 60));
      expect(ends, 1);
    });
  });

  test('a call that ends first ends its backstop: it never runs out, and a '
      'change of windows no longer reaches it', () {
    fakeAsync((async) {
      var ends = 0;
      final backstops = CloudStreamPersonBackstops(() => async.elapsed);
      final backstop = backstops.start(
        const Duration(seconds: 60),
        standsStill: () => false,
        expire: () => ends++,
      );
      async.elapse(const Duration(seconds: 30));
      backstops
        ..end(backstop)
        ..check();
      async.elapse(const Duration(minutes: 5));
      expect((ends, backstop.expired), (0, false));
    });
  });
}
