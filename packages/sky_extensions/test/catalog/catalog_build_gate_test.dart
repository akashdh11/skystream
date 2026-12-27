// The app's one gate for the building of listings (plan 6C-1): one at a time,
// first in, first out, and never shut by a build that failed.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/catalog/catalog_build_gate.dart';
import 'package:sky_extensions/src/catalog/cloudstream_listing.dart';
import 'package:sky_extensions/src/catalog/skystream_listing.dart';
import 'package:sky_extensions/src/runtime/extension_worker.dart'
    show debugExtensionWorkersOut;

import 'catalog_rig.dart' show expectBuiltInsideGate;

Uint8List _bytes(String text) => utf8.encode(text);

const _url = 'https://a.test/repo.json';

/// A CloudStream listing whose one list is kept, so its build asks for
/// [stored].
Future<CloudStreamBuiltListing> _cloudStream(
  Future<String?> Function() stored,
) => buildCloudStreamListing(
  url: _url,
  name: 'R',
  description: null,
  iconUrl: null,
  stored: stored,
  lists: const [CloudStreamListKept('https://a.test/plugins.json')],
);

void main() {
  test('one build at a time, in the order they asked', () async {
    final gate = CatalogBuildGate();
    final steps = <String>[];
    final ends = [for (var i = 0; i < 3; i++) Completer<int>()];
    final answers = [
      for (final (index, end) in ends.indexed)
        gate.run(() async {
          steps.add('$index in');
          final answer = await end.future;
          steps.add('$index out');
          return answer;
        }),
    ];
    // The last may end first: it hasn't begun.
    ends[2].complete(2);
    await pumpEventQueue();
    expect(steps, ['0 in']);
    ends[0].complete(0);
    expect(await answers[0], 0);
    await pumpEventQueue();
    expect(steps, ['0 in', '0 out', '1 in']);
    ends[1].complete(1);
    expect(await Future.wait(answers), [0, 1, 2]);
    expect(steps, ['0 in', '0 out', '1 in', '1 out', '2 in', '2 out']);
  });

  test('a gate that is free runs a build at once, in whatever zone the last '
      'one ran: tests in fake time share the app\'s gate', () {
    final gate = CatalogBuildGate();
    for (var i = 0; i < 3; i++) {
      fakeAsync((time) {
        int? answer;
        var begun = false;
        unawaited(
          gate
              .run(() async {
                begun = true;
                await Future<void>.delayed(const Duration(seconds: 1));
                return i;
              })
              .then((built) => answer = built),
        );
        expect(begun, isTrue, reason: 'build $i');
        time.elapse(const Duration(seconds: 1));
        expect(answer, i);
      });
    }
  });

  test('one that asks as another ends waits for those that asked before '
      'it', () async {
    final gate = CatalogBuildGate();
    final steps = <String>[];
    Future<void> build(String name) => gate.run(() async => steps.add(name));
    final first = gate.run(() async {
      await pumpEventQueue();
      steps.add('first');
    });
    final waiting = build('waiting');
    late Future<void> late_;
    final asked = first.then((_) => late_ = build('late'));
    await Future.wait([first, waiting, asked]);
    await late_;
    expect(steps, ['first', 'waiting', 'late']);
  });

  test('a build that throws, at once or later, fails its own caller alone and '
      'lets the next one in', () async {
    final gate = CatalogBuildGate();
    final atOnce = gate.run<int>(() => throw StateError('no worker'));
    final later = gate.run<int>(() async {
      await pumpEventQueue();
      throw StateError('no answer');
    });
    final next = gate.run(() async => 3);
    await expectLater(atOnce, throwsStateError);
    await expectLater(later, throwsStateError);
    expect(await next, 3);
  });

  test("SkyStream's two builds go through the app's gate, and read a stored "
      'text only inside it', () async {
    final hold = Completer<void>();
    final held = catalogBuildGate.run(() => hold.future);
    var asked = false;
    var built = 0;
    final listing = buildSkyStreamListing(
      manifest: null,
      stored: () async {
        asked = true;
        return '{"manifest":{"name":"R"},"lists":[]}';
      },
      lists: const [],
    ).whenComplete(() => built++);
    final collection = buildSkyStreamCollectionListing(_bytes('{"name":"C"}'))
        .whenComplete(() => built++);
    await pumpEventQueue();
    // A build past the gate would have a worker out, counted as it starts.
    expect(debugExtensionWorkersOut, 0);
    expect(asked, isFalse);
    expect(built, 0);

    hold.complete();
    await held;
    expect((await listing).listing, '{"manifest":{"name":"R"},"lists":[]}');
    expect((await collection).listing, '{"manifest":{"name":"C"}}');
  });

  test("CloudStream's builds go through it: a check's, which reads the stored "
      'text only inside it, and a document that is a bare list; one that is '
      'none is only read, and waits for nobody', () async {
    var asked = false;
    final built = await expectBuiltInsideGate(() {
      final built = _cloudStream(() async {
        asked = true;
        return null;
      });
      expect(asked, isFalse);
      return built;
    });
    expect(asked, isTrue);
    expect(built.refusal, isNull);

    Future<CloudStreamDocument> document(String text) =>
        readCloudStreamDocument(_bytes(text), url: _url, at: Uri.parse(_url));
    final bare = await expectBuiltInsideGate(() => document(' []'));
    expect(bare.built?.entries, isEmpty);

    final hold = Completer<void>();
    final held = catalogBuildGate.run(() => hold.future);
    final map = await document('{"pluginLists":["https://a.test/l.json"]}');
    expect(map.pluginLists, hasLength(1));
    hold.complete();
    await held;
  });

  test('two systems never build at once, and one whose build throws lets the '
      'other in', () async {
    final sky = Completer<String?>();
    var cloudAsked = false;
    final first = buildSkyStreamListing(
      manifest: null,
      stored: () => sky.future,
      lists: const [],
    );
    final second = _cloudStream(() async {
      cloudAsked = true;
      return null;
    });
    await pumpEventQueue();
    expect(cloudAsked, isFalse);

    final failed = expectLater(first, throwsStateError);
    sky.completeError(StateError('the store is closed'));
    await failed;
    expect((await second).refusal, isNull);
    expect(cloudAsked, isTrue);
  });

  test('a build whose stored text cannot be read throws it to its caller, and '
      'the next one is built', () async {
    await expectLater(
      buildSkyStreamListing(
        manifest: null,
        stored: () async => throw StateError('the store is closed'),
        lists: const [],
      ),
      throwsStateError,
    );
    final next = await buildSkyStreamCollectionListing(_bytes('{}'));
    expect(next.listing, '{"manifest":{}}');
  });
}
