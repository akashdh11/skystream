/// The tests of the links in a sources list (phase 4, 4A-5; 4A-R11).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_extensions/sky_extensions.dart' show CallScope, NuvioStream;
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart' show SourceReach;
import 'package:skystream/core/network/link_probe_service.dart'
    show LinkProbeService, LinkTestOutcome, LinkTestResult;

/// Where the test of one link stands.
@immutable
final class LinkTest {
  const LinkTest(this.result);

  /// What it found, or null while it runs. `SourceLink.tested` takes its height
  /// and its size.
  final LinkTestResult? result;

  /// How its row shows it.
  SourceReach get reach => switch (result?.outcome) {
    null => SourceReach.checking,
    LinkTestOutcome.works => SourceReach.reachable,
    LinkTestOutcome.unseekable => SourceReach.unseekable,
    LinkTestOutcome.notVideo => SourceReach.notVideo,
    LinkTestOutcome.refused ||
    LinkTestOutcome.unreachable ||
    LinkTestOutcome.timedOut => SourceReach.unreachable,
    LinkTestOutcome.untested => SourceReach.notChecked,
  };

  @override
  String toString() => 'LinkTest(${result ?? 'running'})';
}

/// Tests the links of a list a person looks at, [atOnce] at a time: Nuvio's at
/// a web address, as v2 did. A scraper's links are often dead, an add-on's are
/// not tested, and a magnet has no server to ask.
///
/// **What lasts.** A link that works is not tested again while its address
/// stays. Any other answer holds for the stream it was about and no longer: the
/// next answer of its scraper brings another, and that one is tested, at the
/// same address too. Nothing is kept once the list is closed.
///
/// It ends with the scope it is given: every test ends, and nothing is told
/// after.
final class LinkTester {
  LinkTester({
    required LinkProbeService probe,
    required CallScope scope,
    required void Function() onChange,
  }) : _probe = probe,
       _scope = scope,
       _onChange = onChange;

  /// How many tests run at a time, as in v2.
  static const int atOnce = 6;

  final LinkProbeService _probe;
  final CallScope _scope;
  final void Function() _onChange;

  /// The links to test, in the list's order.
  var _links = const <SourceLink>[];

  /// The tests that run and those that have ended, by their link's number.
  final _tests = <int, _Test>{};

  /// Whether [_onChange] was told since [tests] was last read.
  bool _told = false;

  /// The test of each link that has one, by the link's number. Whoever made
  /// this tester is told of a change once, and not again until this is read.
  Map<int, LinkTest> get tests {
    _told = false;
    return {
      for (final MapEntry(key: number, value: test) in _tests.entries)
        number: LinkTest(test.result),
    };
  }

  /// Tests [links], the list as it is now, in its order: the first ones first.
  /// It holds every link, a hidden one too, since the test of one that is not
  /// in it ends and is forgotten.
  ///
  /// It can be told as often as the list changes: what was tested is not
  /// tested again. The tests it starts are in [tests] at once, and not told of.
  void test(Iterable<SourceLink> links) {
    _links = [
      for (final link in links)
        if (link.nuvio?.url.startsWith('http') ?? false) link,
    ];
    _goOn();
  }

  /// Ends the tests that say nothing of the list as it is, and starts the next.
  void _goOn() {
    if (_scope.isCancelled) return;
    final streams = {for (final link in _links) link.id: link.nuvio!};
    _tests.removeWhere((number, test) {
      final stream = streams[number];
      final holds = stream != null && test.holdsFor(stream);
      if (!holds) test.scope.cancel();
      return !holds;
    });
    var running = _tests.values.where((test) => test.result == null).length;
    for (final MapEntry(key: number, value: stream) in streams.entries) {
      if (running == atOnce) return;
      if (_tests.containsKey(number)) continue;
      running++;
      unawaited(_run(_tests[number] = _Test(stream, _scope)));
    }
  }

  Future<void> _run(_Test test) async {
    final result = await _probe.test(
      test.stream.url,
      headers: test.stream.headers,
      scope: test.scope,
    );
    // Its link has gone, or the list has.
    if (test.scope.isCancelled) return;
    test.scope.detach();
    test.result = result;
    _goOn();
    if (_told) return;
    _told = true;
    _onChange();
  }
}

/// The test of [stream].
final class _Test {
  _Test(this.stream, CallScope list) : scope = CallScope(parent: list);

  final NuvioStream stream;
  final CallScope scope;

  /// What it found; null while it runs.
  LinkTestResult? result;

  /// Whether it says something of [now], what its link plays now: the stream it
  /// tests, or one at the same address while it runs or when it found that it
  /// works.
  bool holdsFor(NuvioStream now) =>
      identical(now, stream) ||
      now.url == stream.url &&
          switch (result?.outcome) {
            null || LinkTestOutcome.works || LinkTestOutcome.unseekable => true,
            _ => false,
          };
}
