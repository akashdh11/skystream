// Plan 5B, 5B-R22: the system's window for a folder, and the TVs that have only a
// stand-in for it.
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/folder_chooser.dart';
import 'package:skystream/common/downloads/free_space.dart' show storageChannel;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What comes of a choice when Android answers with [hasWindow].
  Future<(String?, List<String>)> chosen(
    Object? hasWindow, {
    bool isAndroid = true,
    String? answer = '/stick',
  }) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final asked = <String>[];
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      asked.add(call.method);
      if (hasWindow is Exception) throw hasWindow;
      return hasWindow;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storageChannel, null));
    final choose = systemFolderChooser(
      isAndroid: isAndroid,
      open: (title) async {
        asked.add('window $title');
        return answer;
      },
    );
    return (await choose(title: 'Folder'), asked);
  }

  test(
    'it opens where the system has one, and an empty answer is none',
    () async {
      final (path, asked) = await chosen(true);
      expect(path, '/stick');
      expect(asked, ['hasFolderWindow', 'window Folder']);
      expect((await chosen(true, answer: null)).$1, isNull);
      expect((await chosen(true, answer: ' ')).$1, isNull);
      final (other, others) = await chosen(null, isAndroid: false);
      expect(other, '/stick');
      expect(others, ['window Folder']);
    },
  );

  test("a TV's stand-in is not opened, since its toast would look like a "
      'Cancel', () async {
    await expectLater(chosen(false), throwsUnsupportedError);
  });

  test('where nobody knows, it is tried', () async {
    expect((await chosen(null)).$1, '/stick');
    expect((await chosen(PlatformException(code: 'none'))).$1, '/stick');
  });
}
