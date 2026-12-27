/// The system's own ways to a person's files: what the app makes of the window
/// where a file is chosen. Saving is in report_outlets_test.dart; a TV's folder
/// needs an Android, so it is in the device round.
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/files/user_files.dart';

/// A file in pieces of three bytes.
final class _Picked extends PlatformFile {
  _Picked(this.bytes);

  final Uint8List bytes;

  /// How many of the pieces were read.
  int read = 0;

  @override
  String get name => 'a.skybackup';

  @override
  Uri get uri => Uri.file('/a.skybackup');

  @override
  Never get xFile => throw UnsupportedError('nobody asks for it');

  @override
  int? lengthSync() => null;

  @override
  Future<int?> length() async => null;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() async* {
    for (var from = 0; from < bytes.length; from += 3) {
      read++;
      yield Uint8List.sublistView(
        bytes,
        from,
        from + 3 > bytes.length ? bytes.length : from + 3,
      );
    }
  }
}

final class _Window extends FilePickerPlatform {
  _Window(this._answer);

  final Future<PlatformFile?> Function() _answer;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) => _answer();
}

void main() {
  const files = SystemUserFiles();

  Future<Uint8List?> pick(Future<PlatformFile?> Function() answer) {
    final before = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = before);
    FilePickerPlatform.instance = _Window(answer);
    return files.pick(title: 'Restore from a file', most: 7);
  }

  final seven = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7]);

  test('the file that was chosen comes whole', () async {
    expect(await pick(() async => _Picked(seven)), seven);
  });

  test('one that is too large is not read to its end', () async {
    final large = _Picked(Uint8List(300));
    await expectLater(pick(() async => large), throwsA(isA<FileTooLarge>()));
    expect(large.read, 3);
  });

  test(
    'a window that is left, or stands there already, gives nothing',
    () async {
      expect(await pick(() async => null), isNull);
      expect(
        await pick(() => throw PlatformException(code: 'already_active')),
        isNull,
      );
    },
  );

  test('a device without such a window says so', () async {
    for (final error in [
      PlatformException(code: 'no_activity'),
      MissingPluginException(),
    ]) {
      await expectLater(pick(() => throw error), throwsA(isA<NoFileWindow>()));
    }
  });

  test('a file in the folder is read as far as it may be', () async {
    final folder = Directory.systemTemp.createTempSync('user_files');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/a.skybackup')..writeAsBytesSync(seven);
    final KeptFile kept = (
      name: 'a.skybackup',
      path: file.path,
      changedAt: DateTime(2026),
    );
    expect(await files.read(kept, most: 7), seven);
    await expectLater(files.read(kept, most: 6), throwsA(isA<FileTooLarge>()));
  });
}
