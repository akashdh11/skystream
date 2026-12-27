/// A stack as a release writes it: its names lie in the build's symbol files
/// (`--split-debug-info`), and the places are addresses. The reader that finds
/// the names again (`docs/reading-a-crash.md`) needs the lines with the build's
/// id and the addresses, whole.
///
/// The form is what a release of Dart 3.14 wrote on Android; the numbers are
/// made up. [places] are the ends of the addresses, the innermost call first.
String stackWithoutNames(List<int> places) => [
  'Warning: This VM has been configured to produce stack traces that violate '
      'the Dart standard.',
  List.filled(16, '***').join(' '),
  'pid: 4321, tid: 4388, name 1.ui',
  'os: android arch: arm64 comp: yes sim: no',
  "build_id: '00112233445566778899aabbccddeeff'",
  'isolate_dso_base: 7a10000000, vm_dso_base: 0',
  'isolate_instructions: 7a10660000, vm_instructions: 0',
  for (final (i, place) in places.indexed)
    '    #${'$i'.padLeft(2, '0')} abs ${_hex(0x7a10000000 + place)} '
        'virt ${_hex(place)} '
        '_kDartSnapshotText+0x${place.toRadixString(16)}',
  '',
].join('\n');

String _hex(int address) => address.toRadixString(16).padLeft(16, '0');
