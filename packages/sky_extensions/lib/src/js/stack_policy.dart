import 'dart:ffi';

/// How deep the JS stack may grow (Ruling 2D-8).
///
/// A worker thread has a stack of 1 MiB on 64-bit and 512 KiB on 32-bit.
/// QuickJS gets half of it, so a runaway recursion throws a JS error long
/// before the native stack runs out.
abstract final class JsStackPolicy {
  /// The QuickJS stack limit, in bytes: 512 KiB for a [wordSize] of 8 and
  /// 256 KiB for 4. [wordSize] defaults to this platform's pointer size.
  static int maxStackBytes({int? wordSize}) {
    final size = wordSize ?? sizeOf<IntPtr>();
    return (size == 4 ? 512 * 1024 : 1024 * 1024) ~/ 2;
  }
}
