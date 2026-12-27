// What the sites of a list's links are asked while somebody chooses one (all in
// 3.0, line 1). Every address is synthetic.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/link_looks.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadCheck, DownloadProblem;

import 'support/download_bench.dart' show BenchSites;

StreamResult _on(String site, [int n = 1]) =>
    StreamResult(url: 'https://$site.test/$n.mkv', source: '$site $n');

typedef _Asked = ({
  String source,
  CallScope scope,
  Completer<DownloadCheck?> answer,
});

void main() {
  late List<_Asked> asked;
  late LinkLooks looks;
  late int told;

  setUp(() {
    asked = [];
    told = 0;
  });

  LinkLooks build() => LinkLooks((link, {required scope}) {
    final one = (
      source: link.source,
      scope: scope,
      answer: Completer<DownloadCheck?>(),
    );
    asked.add(one);
    return one.answer.future;
  })..addListener(() => told++);

  /// [body] in a time that it moves itself: [looks] are made in it, because they
  /// measure how long a site has had its pause.
  void inTime(void Function(FakeAsync async) body) => fakeAsync((async) {
    looks = build();
    body(async);
  });

  List<String> sources() => [for (final one in asked) one.source];

  test('three at a time, and each link once', () {
    inTime((async) {
      for (final site in ['a', 'b', 'c', 'd', 'e']) {
        looks
          ..want(_on(site))
          ..want(_on(site));
      }
      expect(sources(), ['a 1', 'b 1', 'c 1']);
      asked[1].answer.complete(const DownloadCheck(bytes: 5));
      async.flushMicrotasks();
      expect(sources(), ['a 1', 'b 1', 'c 1', 'd 1']);
      expect(told, 1);
      expect(looks.of(_on('b'))!.bytes, 5);
      expect(looks.of(_on('a')), isNull);
      looks.want(_on('b'));
      async.elapse(const Duration(minutes: 1));
      expect(sources(), hasLength(4));
      expect(async.pendingTimers, isEmpty, reason: 'nobody waits for a site');
      looks.dispose();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('one site hears one question at a time, with a pause between', () {
    inTime((async) {
      looks
        ..want(_on('a'))
        ..want(_on('a', 2))
        ..want(_on('b'));
      expect(sources(), ['a 1', 'b 1']);
      asked.first.answer.complete(null);
      // As long as a site may count a line that is closed.
      async.elapse(const Duration(milliseconds: 4900));
      expect(sources(), ['a 1', 'b 1']);
      async.elapse(const Duration(milliseconds: 100));
      expect(sources(), ['a 1', 'b 1', 'a 2']);
      looks.dispose();
    });
  });

  test('two hosts of one site are one site', () {
    fakeAsync((async) {
      final asked = <String>[];
      final looks = LinkLooks((link, {required scope}) {
        asked.add(link.source);
        return Completer<DownloadCheck?>().future;
      }, sites: BenchSites());
      for (final host in ['s1.cdn', 's2.cdn', 's1.other']) {
        looks.want(_on(host));
      }
      expect(asked, ['s1.cdn 1', 's1.other 1']);
      looks.dispose();
    });
  });

  test('a site that says it is busy is asked no more', () {
    inTime((async) {
      looks
        ..want(_on('a'))
        ..want(_on('a', 2));
      asked.single.answer.complete(
        const DownloadCheck(problem: DownloadProblem.siteBusy),
      );
      async.elapse(const Duration(minutes: 1));
      looks
        ..want(_on('a', 3))
        ..want(_on('b'));
      expect(sources(), ['a 1', 'b 1']);
      looks.dispose();
    });
  });

  test('a link that the list no longer shows is not asked for', () {
    inTime((async) {
      looks
        ..want(_on('a'))
        ..want(_on('a', 2))
        ..want(_on('a', 3))
        ..leave(_on('a'))
        ..leave(_on('a', 2));
      asked.single.answer.complete(const DownloadCheck(bytes: 5));
      async.elapse(const Duration(seconds: 5));
      expect(sources(), ['a 1', 'a 3']);
      expect(looks.of(_on('a'))!.bytes, 5);
      asked.last.answer.complete(null);
      async.flushMicrotasks();
      looks.want(_on('a', 4));
      expect(async.pendingTimers, hasLength(1));
      looks.leave(_on('a', 4));
      expect(async.pendingTimers, isEmpty, reason: 'the list has gone');
      looks.dispose();
    });
  });

  test('a pick ends the others, and takes the answer that is on its way', () {
    inTime((async) {
      looks
        ..want(_on('a'))
        ..want(_on('b'))
        ..want(_on('a', 2));
      DownloadCheck? taken;
      unawaited(looks.take(_on('a')).then((check) => taken = check));
      expect(asked[0].scope.isCancelled, isFalse);
      expect(asked[1].scope.isCancelled, isTrue);
      asked[1].answer.complete(null);
      asked[0].answer.complete(const DownloadCheck(bytes: 7));
      async.elapse(const Duration(minutes: 1));
      expect(taken!.bytes, 7);
      expect(sources(), ['a 1', 'b 1']);

      // What is known is given at once, and the next list goes on.
      unawaited(looks.take(_on('a')).then((check) => taken = check));
      async.flushMicrotasks();
      expect(taken!.bytes, 7);
      looks.want(_on('b'));
      expect(sources(), ['a 1', 'b 1', 'b 1']);
      looks.dispose();
    });
  });

  test('nothing is known of a link that nobody has asked for', () async {
    looks = build();
    expect(await looks.take(_on('a')), isNull);
    expect(await looks.take(null), isNull);
    expect(asked, isEmpty);
    looks.dispose();
  });

  test('once it is over it asks nobody, and tells nobody', () {
    inTime((async) {
      looks
        ..want(_on('a'))
        ..want(_on('a', 2))
        ..dispose();
      expect(asked.single.scope.isCancelled, isTrue);
      asked.single.answer.complete(const DownloadCheck());
      looks.want(_on('b'));
      async.elapse(const Duration(minutes: 1));
      expect(asked, hasLength(1));
      expect(told, 0);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
