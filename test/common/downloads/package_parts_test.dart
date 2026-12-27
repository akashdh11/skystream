// What the package background_downloader does with a part on iOS, asked of the
// package itself: only the system's side of its channels is made up here. Our
// storage has to be given each part, and be asked for it when a film goes on.
//
// Version 9.8 kept the parts in a database of its own instead. All tests of ours
// stayed green, and on an iPhone every pause threw away what had arrived.
//
// The package has one downloader for the life of the process, so this is one
// test in a file of its own. What Apple's side does is seen on a device
// (`integration_test/library/ios_downloads_test.dart`).
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart'
    show TaskStatus;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/package_downloader.dart';
import 'package:skystream/common/downloads/package_executor.dart';

const _package = 'com.bbflight.background_downloader';

/// iOS, as the package sees it: it takes orders, and says what becomes of them.
final class _Apple {
  _Apple(this._messenger) {
    _messenger
      ..setMockMethodCallHandler(const MethodChannel(_package), _answer)
      ..setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (_) async => ['wifi'],
      )
      ..setMockStreamHandler(
        const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
  }

  final TestDefaultBinaryMessenger _messenger;

  /// Each film that was handed over: its task, and the part it goes on with.
  final List<({String task, String? part})> handed = [];

  /// The part that is there when the next one stops.
  String part = '';

  Future<Object?> _answer(MethodCall call) async {
    switch (call.method) {
      case 'enqueue':
        final given = call.arguments as List<Object?>;
        handed.add((
          task: given.first! as String,
          part: given.length > 2 ? given[2] as String? : null,
        ));
        return true;
      case 'pause':
        await ends(TaskStatus.paused);
        return true;
      case 'popResumeData' || 'popStatusUpdates' || 'popProgressUpdates':
        return '{}';
      case 'allTasks':
        return <String>[];
      default:
        return null;
    }
  }

  /// The film that was handed over last ends as [status], and its part is kept:
  /// iOS tells of the part first.
  Future<void> ends(TaskStatus status) async {
    await _say('resumeData', part);
    await _say('statusUpdate', status.index);
  }

  Future<void> _say(String what, Object how) =>
      _messenger.handlePlatformMessage(
        '$_package.background',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(what, [handed.last.task, how]),
        ),
        (_) {},
      );
}

void main() {
  test('a part comes to our storage, and the film goes on with it', () async {
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final container = await Directory.systemTemp.createTemp('package_parts_');
    addTearDown(() => container.delete(recursive: true));
    final documents = p.join(container.path, 'Documents');
    final apple = _Apple(messenger);

    hearDownloadsOnIos(
      Directory(p.join(container.path, 'Library', 'Application Support')),
    );
    final downloader = PackageDownloader(documents: documents);
    addTearDown(downloader.close);
    expect(await downloader.open(), isEmpty);

    SystemOrder order(int number) => SystemOrder(
      id: 'film',
      number: number,
      linkMark: 'mark',
      address: 'http://127.0.0.1/film.mp4',
      headers: const {'Referer': 'http://127.0.0.1/'},
      file: p.join(documents, 'parts', 'film.part'),
    );
    String kept(String what) => base64Encode(utf8.encode(what));

    expect(await downloader.hand(order(1), withPart: false), isTrue);
    expect(apple.handed.single.part, isNull);

    // Paused by the person.
    apple.part = kept('after the pause');
    await downloader.stop('film', keepsPart: true);
    expect(await downloader.partOf('film'), isNotNull);
    expect(await downloader.hand(order(2), withPart: true), isTrue);
    expect(apple.handed.last.part, kept('after the pause'));

    // And cut off half way.
    apple.part = kept('after the cut');
    final failed = downloader.news.firstWhere((news) => news is SystemFailed);
    await apple.ends(TaskStatus.failed);
    await failed;
    expect(await downloader.partOf('film'), isNotNull);
    expect(await downloader.hand(order(3), withPart: true), isTrue);
    expect(apple.handed.last.part, kept('after the cut'));
    expect(apple.handed, hasLength(3));
  });
}
