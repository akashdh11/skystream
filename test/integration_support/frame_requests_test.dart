import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/perf/support/frame_requests.dart';

void main() {
  test('a request while one is pending counts once', () {
    final c = FrameRequestCounter()
      ..record(alreadyScheduled: false)
      ..record(alreadyScheduled: true)
      ..record(alreadyScheduled: true);
    expect(c.total, 1);
  });
  test('a forced frame always counts', () {
    final c = FrameRequestCounter()
      ..record(alreadyScheduled: true, forced: true)
      ..record(alreadyScheduled: false);
    expect(c.total, 2);
  });

  // The tests below pin what the two above leave open.

  test('nothing recorded is no request', () {
    expect(FrameRequestCounter().total, 0);
  });
  test('each request made with none pending counts', () {
    final c = FrameRequestCounter()
      ..record(alreadyScheduled: false)
      ..record(alreadyScheduled: false)
      ..record(alreadyScheduled: false);
    expect(c.total, 3);
  });
  test('a forced frame with none pending counts once', () {
    final c = FrameRequestCounter()
      ..record(alreadyScheduled: false, forced: true);
    expect(c.total, 1);
  });

  // Plan 3C (Ruling 3C-25): the kit idle suite leaves the hero's slide
  // changes out of its count by recording what is asked for during one as
  // excluded.
  test('a request recorded as excluded counts in total and not in outside', () {
    final c = FrameRequestCounter();
    expect((c.total, c.outside), (0, 0));
    c
      ..record(alreadyScheduled: false, excluded: true)
      ..record(alreadyScheduled: true, forced: true, excluded: true);
    expect((c.total, c.outside), (2, 0));
    c
      ..record(alreadyScheduled: false)
      ..record(alreadyScheduled: true, forced: true);
    expect(
      (c.total, c.outside),
      (4, 2),
      reason: 'a request not excluded counts in both',
    );
    c
      ..record(alreadyScheduled: true)
      ..record(alreadyScheduled: true, excluded: true);
    expect(
      (c.total, c.outside),
      (4, 2),
      reason:
          'a request while one is pending asks for nothing, excluded or not',
    );
  });
}
