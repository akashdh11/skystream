import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/diagnostics/diagnostics_directory.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  setUp(
    () => support = Directory.systemTemp.createTempSync('diagnostics_dir_'),
  );
  tearDown(() => support.deleteSync(recursive: true));

  test('is <support>/diagnostics, and exists afterwards', () async {
    final dir = await diagnosticsDirectory(
      supportDirectory: () async => support,
    );
    expect(dir.path, p.join(support.path, 'diagnostics'));
    expect(Directory(dir.path).existsSync(), isTrue);
  });

  test('creates the missing parents, and leaves a folder that exists and '
      'what is in it alone', () async {
    final nested = Directory(p.join(support.path, 'a', 'b'));
    final dir = await diagnosticsDirectory(
      supportDirectory: () async => nested,
    );
    expect(dir.path, p.join(nested.path, 'diagnostics'));
    expect(Directory(dir.path).existsSync(), isTrue);

    final file = File(p.join(dir.path, 'crashes.jsonl'))
      ..writeAsStringSync('keep me');
    final again = await diagnosticsDirectory(
      supportDirectory: () async => nested,
    );
    expect([again.path, file.readAsStringSync()], [dir.path, 'keep me']);
  });

  test('a file in the way of the folder still gives its path, and does not '
      'throw', () async {
    final inTheWay = File(p.join(support.path, 'diagnostics'))
      ..writeAsStringSync('not a folder');
    final dir = await diagnosticsDirectory(
      supportDirectory: () async => support,
    );
    expect(dir.path, inTheWay.path);
    expect(inTheWay.readAsStringSync(), 'not a folder');
  });

  test('asks the platform for the application support directory unless it is '
      'given one', () async {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final asked = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      asked.add(call.method);
      return support.path;
    });
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final dir = await diagnosticsDirectory();
    expect(asked, ['getApplicationSupportDirectory']);
    expect(dir.path, p.join(support.path, 'diagnostics'));
  });
}
