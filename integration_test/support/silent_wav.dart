/// The silence the title kinds suite's streams play (plan 3K, Task 3K-6;
/// Ruling 3K-22): a WAV made in memory, so a run needs no media file and
/// fetches nothing.
///
/// The core loop's WAV is `PosterServer`'s 10 s, under the 30 s a history
/// row needs (TF§3.1). The suite asks for six minutes: what is shorter than
/// five in the place of a longer title is a clip to the player.
library;

import 'dart:typed_data';

/// The sample rate, in samples a second.
const int _sampleRate = 8000;

/// The bytes a sample: 16-bit, one channel.
const int _bytesPerSample = 2;

/// How many bytes [silentWav] makes of [length].
int silentWavBytes(Duration length) =>
    44 + length.inMilliseconds * _sampleRate * _bytesPerSample ~/ 1000;

/// [length] of silence as a WAV file: the canonical 44-byte RIFF header of
/// 8 kHz, 16-bit mono PCM, then zeros, 16 bytes a millisecond of [length]:
/// 640,044 bytes for 40 s. [length] is not negative, and what it holds past
/// a whole millisecond is left out.
Uint8List silentWav(Duration length) {
  // Zeros throughout, so only the header is written.
  final wav = Uint8List(silentWavBytes(length));
  final dataLength = wav.length - 44;
  final header = ByteData.sublistView(wav, 0, 44);
  void tag(int offset, String text) =>
      wav.setRange(offset, offset + 4, text.codeUnits);
  tag(0, 'RIFF');
  // The RIFF chunk's size: the file, less its tag and this field.
  header.setUint32(4, 36 + dataLength, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header
    // The fmt chunk's size, for PCM.
    ..setUint32(16, 16, Endian.little)
    // The format, PCM, then one channel.
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, _sampleRate, Endian.little)
    // The bytes a second and the bytes a frame, of one channel.
    ..setUint32(28, _sampleRate * _bytesPerSample, Endian.little)
    ..setUint16(32, _bytesPerSample, Endian.little)
    // The bits a sample.
    ..setUint16(34, _bytesPerSample * 8, Endian.little);
  tag(36, 'data');
  header.setUint32(40, dataLength, Endian.little);
  return wav;
}
