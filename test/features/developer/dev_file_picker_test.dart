// The picker the developer page uses when nothing replaces it: it asks
// file_picker for a video or for any file, and answers with what the person
// chose, or with nothing.
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/developer/application/dev_file_picker.dart';

/// A file as the platform reports it: a name and where it is. Nothing else of
/// a [PlatformFile] is asked for.
final class _Chosen extends PlatformFile {
  _Chosen(this.name, this.uri);
  @override
  final String name;
  @override
  final Uri uri;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// What the picker answers when `file_picker` answers [answer], and the file
/// types and titles it asked with. The seam is narrow: one function of the two
/// arguments the page passes, not the platform interface with its dozen options.
Future<(PickedDevFile?, List<(FileType, String)>)> _pick(
  PlatformFile? answer, {
  required bool videoOnly,
}) async {
  final asked = <(FileType, String)>[];
  final picker = SystemDevFilePicker(
    pickFile: ({required type, required title}) async {
      asked.add((type, title));
      return answer;
    },
  );
  final picked = await picker.pick(videoOnly: videoOnly, title: 'A title');
  return (picked, asked);
}

void main() {
  test('a video is asked for as a video, any other file as any file, both in a '
      'window with the title given', () async {
    expect((await _pick(null, videoOnly: true)).$2, [
      (FileType.video, 'A title'),
    ]);
    expect((await _pick(null, videoOnly: false)).$2, [
      (FileType.any, 'A title'),
    ]);
  });

  test('a chosen file is its name and its path', () async {
    final path = Uri.file('/sdcard/Movies/clip.mkv');
    final (picked, _) = await _pick(_Chosen('clip.mkv', path), videoOnly: true);
    expect((picked?.name, picked?.path), ('clip.mkv', path.toFilePath()));
  });

  test('leaving without a choice answers nothing', () async {
    expect((await _pick(null, videoOnly: true)).$1, isNull);
  });

  test('a file that is not on the disk has no path to play', () async {
    final (picked, _) = await _pick(
      _Chosen('clip.mkv', Uri.parse('content://media/external/video/1')),
      videoOnly: true,
    );
    expect(picked, isNull);
  });

  test('the page\'s own picker is the system one, which asks file_picker for '
      'one file', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final picker = c.read(devFilePickerProvider);
    expect(picker, isA<SystemDevFilePicker>());
    // On the test host file_picker has no platform behind it, and says so from
    // `pickFile`: the page asked for a single file, not for several.
    await expectLater(
      picker.pick(videoOnly: true, title: 'A title'),
      throwsA(
        isA<UnimplementedError>().having(
          (e) => e.message,
          'message',
          contains('pickFile()'),
        ),
      ),
    );
  });
}
