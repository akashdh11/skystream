/// By what bytes are known again where they must not stand themselves: equal for
/// equal ones, one [stretches] after the other. Nothing can be read from it.
String markOf(Iterable<List<int>> stretches) {
  // FNV-1a, in the 64 bits of an int.
  var mark = 0xcbf29ce484222325;
  for (final stretch in stretches) {
    for (final byte in stretch) {
      mark = (mark ^ byte) * 0x100000001b3;
    }
  }
  String half(int bits) => bits.toRadixString(16).padLeft(8, '0');
  return '${half(mark >>> 32)}${half(mark & 0xffffffff)}';
}
