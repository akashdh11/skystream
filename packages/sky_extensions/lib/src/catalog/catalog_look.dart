/// What a look at the extensions' files can tell, and what it can't (plan 6C-3).
library;

import 'dart:io';

/// What a look at a folder found.
enum FolderLook {
  /// It can be read, so what isn't in it is gone.
  read,

  /// It isn't there, or a file stands in its place.
  missing,

  /// It is there, and nobody can say what is in it: it is locked, or its disk
  /// answers with an error.
  unreadable,
}

/// Looks whether [folder] can be read, by reading its first entry. A file that
/// can't be seen and one that isn't there both don't "exist", so a file is gone
/// only where the folder it belongs in says so.
Future<FolderLook> lookAtFolder(Directory folder) async {
  try {
    await folder.list(followLinks: false).isEmpty;
    return FolderLook.read;
  } on PathNotFoundException {
    return FolderLook.missing;
  } on FileSystemException {
    // A file where the folder belongs: nothing can be in it.
    final isFile = await FileSystemEntity.isFile(folder.path);
    return isFile ? FolderLook.missing : FolderLook.unreadable;
  }
}

/// Whether a look at the files may tell what is gone under [root], the folder of
/// all of a system's extensions.
///
/// It may not while the folder can't be read. Nor may it when the folder isn't
/// there and nothing fetches all of them again after the look ([alone]), as
/// after a reading of lists or a check of one repository: a folder that is gone
/// as a whole is a disk that isn't there, more likely than extensions that are.
/// The look of a pass over the whole system may.
Future<bool> mayTellGone(Directory root, {required bool alone}) async =>
    switch (await lookAtFolder(root)) {
      FolderLook.read => true,
      FolderLook.missing => !alone,
      FolderLook.unreadable => false,
    };
