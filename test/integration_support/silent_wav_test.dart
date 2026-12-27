// The title kinds suite's media (plan 3K, Task 3K-6; Ruling 3K-22):
// integration_test/support/silent_wav.dart's silentWav, the silence every
// stream of the suite plays. It is a canonical 44-byte RIFF header of 8 kHz,
// 16-bit mono PCM, then zeros for as long as asked: 40 s, long enough for a
// history row, which needs 30 s (TF§3.1).
//
// Pure Dart: bytes in memory, no server and no player.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/silent_wav.dart';

/// The four ASCII letters at [offset] of [bytes].
String _tag(Uint8List bytes, int offset) =>
    String.fromCharCodes(bytes.sublist(offset, offset + 4));

/// Expects [wav] to be [dataLength] bytes of 8 kHz, 16-bit mono silence
/// after the canonical header, every field read where a WAV reader reads it.
void _expectSilence(Uint8List wav, int dataLength) {
  expect(wav, hasLength(44 + dataLength));
  final header = ByteData.sublistView(wav, 0, 44);
  expect(_tag(wav, 0), 'RIFF');
  // The RIFF chunk's size: the file, less its tag and this field.
  expect(header.getUint32(4, Endian.little), 36 + dataLength);
  expect(_tag(wav, 8), 'WAVE');
  expect(_tag(wav, 12), 'fmt ');
  // The fmt chunk's size, for PCM.
  expect(header.getUint32(16, Endian.little), 16);
  expect(header.getUint16(20, Endian.little), 1, reason: 'PCM');
  expect(header.getUint16(22, Endian.little), 1, reason: 'one channel');
  expect(header.getUint32(24, Endian.little), 8000, reason: 'the rate');
  expect(
    header.getUint32(28, Endian.little),
    16000,
    reason: 'the bytes a second',
  );
  expect(header.getUint16(32, Endian.little), 2, reason: 'the block');
  expect(header.getUint16(34, Endian.little), 16, reason: 'the bits a sample');
  expect(_tag(wav, 36), 'data');
  expect(header.getUint32(40, Endian.little), dataLength);
  expect(
    wav.skip(44).every((byte) => byte == 0),
    isTrue,
    reason: 'the samples are silence',
  );
}

void main() {
  test('silentWav is a RIFF WAVE of 8 kHz, 16-bit, mono silence, as long as '
      'asked', () {
    // 40 s: 640,044 bytes, 640,000 of them samples.
    final wav = silentWav(const Duration(seconds: 40));
    expect(wav, hasLength(640044));
    _expectSilence(wav, 640000);
    // As long as asked: another length is its own, 16 bytes a millisecond.
    _expectSilence(silentWav(const Duration(milliseconds: 1500)), 24000);
  });
}
