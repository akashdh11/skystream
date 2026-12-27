/// The system's own window for choosing a folder.
library;

import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart' show FilePicker;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/downloads/free_space.dart' show storageChannel;

part 'folder_chooser.g.dart';

/// Opens the system's window for choosing a folder, under [title] where the
/// system shows one. Answers with the folder's path, or with null when nobody
/// chose any. It throws where the system has no such window, as many TVs.
typedef FolderChooser = Future<String?> Function({required String title});

/// The system's [FolderChooser].
@Riverpod(keepAlive: true)
FolderChooser folderChooser(Ref ref) => systemFolderChooser();

/// Many an Android TV has only a stand-in for that window: it shows a toast and
/// answers as if the person had pressed Cancel. So Android is asked before.
@visibleForTesting
FolderChooser systemFolderChooser({
  bool? isAndroid,
  Future<String?> Function(String title) open = _open,
}) => ({required title}) async {
  if ((isAndroid ?? Platform.isAndroid) && !await _hasWindow()) {
    throw UnsupportedError('No window for a folder.');
  }
  final path = (await open(title))?.trim();
  return path == null || path.isEmpty ? null : path;
};

// The app keeps the folder as a path, on Android too. `pickDirectory`, its
// successor, gives a content:// address there.
Future<String?> _open(String title) =>
    // ignore: deprecated_member_use
    FilePicker.getDirectoryPath(dialogTitle: title);

Future<bool> _hasWindow() async {
  try {
    return await storageChannel.invokeMethod<bool>('hasFolderWindow') ?? true;
  } on Object {
    // Nobody knows, so it is tried.
    return true;
  }
}
