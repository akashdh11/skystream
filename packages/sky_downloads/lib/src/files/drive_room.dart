import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// What a drive still takes: how many bytes are [free] for this app, and how
/// large one file may be there ([largestFile]). Null is what the system doesn't
/// say.
typedef DriveRoom = ({int? free, int? largestFile});

/// Nothing is known.
const DriveRoom unknownRoom = (free: null, largestFile: null);

/// The largest file on a drive with FAT32, as a USB stick for a TV often is:
/// one byte less than 4 GB.
const int kLargestOnFat32 = 0xFFFFFFFF;

/// The room on the drive that [folder] is on, by Windows' own calls. They can
/// hang with their drive, so they belong on an isolate of their own.
DriveRoom roomOnWindows(String folder) => using((arena) {
  final kernel = DynamicLibrary.open('kernel32.dll');
  final readRoom = kernel
      .lookupFunction<
        Int32 Function(
          Pointer<Utf16>,
          Pointer<Uint64>,
          Pointer<Uint64>,
          Pointer<Uint64>,
        ),
        int Function(
          Pointer<Utf16>,
          Pointer<Uint64>,
          Pointer<Uint64>,
          Pointer<Uint64>,
        )
      >('GetDiskFreeSpaceExW');
  final readRoot = kernel
      .lookupFunction<
        Int32 Function(Pointer<Utf16>, Pointer<Utf16>, Uint32),
        int Function(Pointer<Utf16>, Pointer<Utf16>, int)
      >('GetVolumePathNameW');
  final readVolume = kernel
      .lookupFunction<
        Int32 Function(
          Pointer<Utf16>,
          Pointer<Utf16>,
          Uint32,
          Pointer<Uint32>,
          Pointer<Uint32>,
          Pointer<Uint32>,
          Pointer<Utf16>,
          Uint32,
        ),
        int Function(
          Pointer<Utf16>,
          Pointer<Utf16>,
          int,
          Pointer<Uint32>,
          Pointer<Uint32>,
          Pointer<Uint32>,
          Pointer<Utf16>,
          int,
        )
      >('GetVolumeInformationW');

  // A folder of another computer needs its last stroke.
  final path = (folder.endsWith(r'\') ? folder : '$folder\\').toNativeUtf16(
    allocator: arena,
  );
  final free = arena<Uint64>();
  final hasRoom = readRoom(path, free, nullptr, nullptr) != 0;

  const letters = 1024;
  Pointer<Utf16> text() => arena<Uint16>(letters).cast();
  final root = text();
  final kind = text();
  final hasKind =
      readRoot(path, root, letters) != 0 &&
      readVolume(root, nullptr, 0, nullptr, nullptr, nullptr, kind, letters) !=
          0;
  return (
    free: hasRoom ? free.value : null,
    largestFile: hasKind ? largestFileOn(kind.toDartString()) : null,
  );
});

/// The room on the drive that [folder] is on, by `df`, which every Linux has.
/// It never throws for what `df` says or that it isn't there.
Future<DriveRoom> roomOnLinux(String folder) async {
  try {
    final answer = await Process.run(
      'df',
      ['-PTk', '--', folder],
      environment: {'LC_ALL': 'C'},
      stdoutEncoding: systemEncoding,
    );
    return roomFromDf(answer.stdout as String);
  } on Object {
    // No `df`, or a name that this system can't write.
    return unknownRoom;
  }
}

/// What `df -PTk` says of one folder, in the last line of [output]: the drive,
/// its kind, its size in KB, what is used, what is free, the share and where it
/// is mounted. The first and the last can have spaces in them.
///
/// Some folders of other computers don't tell their size and say 0 for all of
/// it: nothing is known then, and the drive isn't full.
DriveRoom roomFromDf(String output) {
  final line = output.trimRight().split('\n').last;
  final found = RegExp(r'\s(\S+)\s+(\d+)\s+-?\d+\s+(-?\d+)\s+(?:\d+%|-)\s+/')
      .firstMatch(line);
  if (found == null) return unknownRoom;
  final free = int.parse(found[3]!);
  return (
    // What only the system itself may still use counts as a debt.
    free: int.parse(found[2]!) == 0
        ? null
        : free < 0
        ? 0
        : free * 1024,
    largestFile: largestFileOn(found[1]!),
  );
}

/// The largest file on a drive of the [kind] that the system names, or null
/// where none that a film reaches is known.
int? largestFileOn(String kind) => switch (kind.toLowerCase()) {
  'fat32' || 'vfat' || 'msdos' => kLargestOnFat32,
  // A small old stick or card.
  'fat' || 'fat16' => 0x7FFFFFFF,
  _ => null,
};
