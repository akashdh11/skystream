/// The system's own ways out for a report: what the share sheet and the save
/// dialog are given, and what is left of it on the device afterwards. A TV's way,
/// Android's shared storage, needs an Android: it is in the device round.
library;

import 'dart:convert' show utf8;
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/diagnostics/report_outlets.dart';
import 'package:skystream/core/storage/app_temp_directory.dart'
    show debugTempIsShared;

const _share = MethodChannel('dev.fluttercommunity.plus/share');
const _paths = MethodChannel('plugins.flutter.io/path_provider');

/// A save dialog that ends with what [_answer] gives.
final class _Dialog extends FilePickerPlatform {
  _Dialog(this._answer);

  final Future<Uri?> Function(String name, Uint8List bytes, String type)
  _answer;

  /// What stands in the window's bar.
  String? title;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
    String? initialDirectory,
    void Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WebOptions webOptions = const WebOptions(),
    List<String>? allowedExtensions,
  }) {
    title = dialogTitle;
    return _answer(fileName, bytes, mimeType);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const outlets = SystemReportOutlets();
  const text = 'SkyStream 3.0.0\nಕನ್ನಡ हिन्दी';
  late Directory temp;

  void answer(
    MethodChannel channel,
    Future<Object?>? Function(MethodCall)? to,
  ) => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, to);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('report_outlets');
    answer(_paths, (_) async => temp.path);
    // As on a phone, the only devices that share.
    debugTempIsShared = false;
  });
  tearDown(() {
    debugTempIsShared = null;
    answer(_paths, null);
    answer(_share, null);
    temp.deleteSync(recursive: true);
  });

  _Dialog dialog(
    Future<Uri?> Function(String name, Uint8List bytes, String type) answer,
  ) {
    final before = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = before);
    return FilePickerPlatform.instance = _Dialog(answer);
  }

  group('the share sheet', () {
    test('gets a text file with the name, and hangs on the button', () async {
      Map<Object?, Object?>? given;
      String? held;
      answer(_share, (call) async {
        given = call.arguments as Map<Object?, Object?>;
        held = File((given!['paths']! as List).single as String)
            .readAsStringSync();
        return 'done';
      });
      await outlets.share(
        'skystream-report.txt',
        text,
        from: const Rect.fromLTWH(10, 20, 30, 40),
      );
      expect(held, text);
      expect(
        p.basename((given!['paths']! as List).single as String),
        'skystream-report.txt',
      );
      expect(given!['mimeTypes'], ['text/plain']);
      expect([given!['originX'], given!['originY']], [10.0, 20.0]);
    });

    test('still has its file after an answer, for a second app chosen in it, '
        'and the next share takes it away', () async {
      final given = <String>[];
      answer(_share, (call) async {
        final paths = (call.arguments as Map<Object?, Object?>)['paths']!;
        given.add((paths as List).single as String);
        // An iPhone's answer when a person leaves the app they chose.
        return '';
      });
      await outlets.share('first.txt', text, from: null);
      expect(File(given.single).readAsStringSync(), text);

      await outlets.share('second.txt', 'another', from: null);
      expect(File(given.last).readAsStringSync(), 'another');
      expect(File(given.first).existsSync(), isFalse);
      final files = temp.listSync(recursive: true).whereType<File>();
      expect(files.map((file) => p.basename(file.path)), ['second.txt']);
    });

    test('that fails says so, and nothing stays', () async {
      answer(_share, (_) async => throw PlatformException(code: 'no sheet'));
      await expectLater(
        outlets.share('report.txt', text, from: null),
        throwsA(isA<PlatformException>()),
      );
      expect(temp.listSync(), isEmpty);
    });

    test('with no room for the file fails before it opens', () async {
      var opened = false;
      answer(_share, (_) async => opened = true);
      // A file in the folder's place: nothing can be written.
      final file = File(p.join(temp.path, 'full'))..createSync();
      answer(_paths, (_) async => file.path);
      await expectLater(
        outlets.share('report.txt', text, from: null),
        throwsA(isA<FileSystemException>()),
      );
      expect(opened, isFalse);
    });
  });

  group('the save dialog', () {
    Future<String?> save() =>
        outlets.save('report.txt', text, title: 'Save report');

    test(
      'starts from the name, and the answer is the name it was given',
      () async {
        final asked = <Object>[];
        final window = dialog((name, bytes, type) async {
          asked.addAll([name, utf8.decode(bytes), type]);
          return Uri.file('/somewhere/else/my report.txt', windows: false);
        });
        expect(await save(), 'my report.txt');
        expect(asked, ['report.txt', text, 'text/plain']);
        // Without one, Linux says "flutter picker" (Ubuntu, 25 December).
        expect(window.title, 'Save report');
      },
    );

    test(
      "where the place isn't a file, as Android's, the answer is the name it "
      'started from',
      () async {
        dialog(
          (_, _, _) async =>
              Uri.parse('content://com.example.documents/doc/17'),
        );
        expect(await save(), 'report.txt');
      },
    );

    test('that is closed gives nothing', () async {
      dialog((_, _, _) async => null);
      expect(await save(), isNull);
    });

    test('with no room fails', () async {
      dialog(
        (_, _, _) async => throw const FileSystemException('No space left'),
      );
      await expectLater(save(), throwsA(isA<FileSystemException>()));
    });
  });
}
