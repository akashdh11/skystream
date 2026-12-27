/// The Mac's file windows open in the released app too, whose signature holds
/// no entitlement: file_picker is told once not to look for one.
library;

import 'package:file_picker/file_picker.dart' show FilePickerPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/bootstrap/file_windows.dart';

final class _Windows extends FilePickerPlatform {
  _Windows({this.fails = false});

  final bool fails;
  int calls = 0;

  @override
  Future<void> skipEntitlementsChecks() async {
    calls++;
    if (fails) throw StateError('no such call');
  }
}

void main() {
  _Windows use(_Windows windows) {
    final before = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = before);
    return FilePickerPlatform.instance = windows;
  }

  test("the package doesn't look for the sandbox's leave", () async {
    final windows = use(_Windows());
    await allowFileWindows();
    expect(windows.calls, 1);
  });

  test('a call that fails stops nothing', () async {
    final windows = use(_Windows(fails: true));
    await allowFileWindows();
    expect(windows.calls, 1);
  });
}
